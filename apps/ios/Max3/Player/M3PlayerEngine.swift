@preconcurrency import AVFoundation
import AVKit
import Observation
import SwiftUI
import UIKit

/// Player 3's playback engine: ONE AVPlayer for the modal player, whatever page
/// is showing. It fixes the audit's player findings that applied to the Max 2
/// modal player (docs/audits/PLAYER_AND_FAVORITES.md):
///
/// - P7: the item status and `timeControlStatus` observations are kept for the
///   item's life, so a failure after start shows the failure card and a
///   rebuffer shows the spinner (after 300 ms), instead of a frozen frame.
/// - P8: no `playImmediately(atRate:)`; `defaultRate` + `play()` keeps stall
///   avoidance on.
/// - P6: end of item is handled (replay / Play Next / Flow Mode), and the
///   play glyph always matches the real player state.
/// - P10: positions are remembered per item, so swiping back resumes where
///   you left.
@MainActor
@Observable
final class M3PlayerEngine {
  let player = AVPlayer()

  private(set) var itemID: String?
  private(set) var position: Double = 0
  private(set) var duration: Double = 0
  /// The real state (intent while waiting counts as playing).
  private(set) var isPlaying = false
  private(set) var isBuffering = false
  private(set) var isFinished = false
  private(set) var failed = false
  /// Why playback failed, in words the player can show.
  private(set) var failure: MxPlaybackFailure?
  /// The demo world (and screenshots) run a simulated clock over the poster.
  private(set) var isSimulated = false
  /// A frame is on screen: the poster above may fade out.
  var frameReady = false
  private(set) var rate: Float = 1
  private(set) var isPictureInPictureActive = false
  private(set) var canPictureInPicture = false
  var isScrubbing = false

  /// Called when the item plays to its end.
  @ObservationIgnored var onFinished: (@MainActor () -> Void)?
  /// Called with (media id, seconds) when leaving an item mid-way.
  @ObservationIgnored var onPersist: (@MainActor (String, Double) -> Void)?

  @ObservationIgnored private var statusToken: NSKeyValueObservation?
  @ObservationIgnored private var controlToken: NSKeyValueObservation?
  @ObservationIgnored private var endObserver: NSObjectProtocol?
  @ObservationIgnored private var timeObserver: Any?
  @ObservationIgnored private var bufferingTask: Task<Void, Never>?
  @ObservationIgnored private var clockTask: Task<Void, Never>?
  @ObservationIgnored private var positions: [String: Double] = [:]
  @ObservationIgnored private var wantsPlay = true
  @ObservationIgnored private var pictureInPicture: AVPictureInPictureController?
  @ObservationIgnored private weak var pictureInPictureLayer: AVPlayerLayer?
  @ObservationIgnored private let pictureInPictureDelegate = M3PictureInPictureDelegate()

  init() {
    player.automaticallyWaitsToMinimizeStalling = true
    player.actionAtItemEnd = .pause
    controlToken = player.observe(\.timeControlStatus, options: [.new]) { @Sendable [weak self] player, _ in
      let status = player.timeControlStatus
      guard let engine = self else { return }
      Task { @MainActor in engine.controlStatusChanged(status) }
    }
    timeObserver = player.addPeriodicTimeObserver(
      forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
      queue: .main
    ) { @Sendable [weak self] time in
      let seconds = time.seconds
      guard let engine = self else { return }
      MainActor.assumeIsolated { engine.tick(seconds) }
    }
    pictureInPictureDelegate.onChange = { [weak self] active in
      self?.isPictureInPictureActive = active
    }
  }

  // MARK: Loading

  /// Loads an item (no-op when it is already loaded). `simulated` runs the
  /// demo clock; a nil URL outside the demo is an offline failure.
  func load(_ item: MaxMediaItem, url: URL?, simulated: Bool) {
    guard item.id != itemID else { return }
    persistCurrent()
    detachItem()
    itemID = item.id
    isFinished = false
    failed = false
    failure = nil
    frameReady = false
    isBuffering = false
    duration = item.duration ?? 0
    let resume = positions[item.id] ?? item.lastPosition
    position = (duration > 0 && resume > duration - 3) ? 0 : max(resume, 0)
    isSimulated = simulated
    canPictureInPicture = !simulated && AVPictureInPictureController.isPictureInPictureSupported()

    if simulated {
      if duration <= 0 { duration = 30 }
      isPlaying = wantsPlay
      if wantsPlay { startClock() }
      return
    }
    guard let url else {
      failure = .noSource
      failed = true
      isPlaying = false
      return
    }
    configureAudioSession()
    let playerItem = AVPlayerItem(url: url)
    statusToken = playerItem.observe(\.status, options: [.new]) { @Sendable [weak self] item, _ in
      let status = item.status
      let seconds = item.duration.seconds
      let error = item.error as NSError?
      let underlying = error?.userInfo[NSUnderlyingErrorKey] as? NSError
      let code = MxPlaybackFailure.Code(
        domain: error?.domain, code: error?.code,
        underlyingDomain: underlying?.domain, underlyingCode: underlying?.code
      )
      guard let engine = self else { return }
      Task { @MainActor in engine.itemStatusChanged(status, duration: seconds, error: code) }
    }
    endObserver = NotificationCenter.default.addObserver(
      forName: AVPlayerItem.didPlayToEndTimeNotification,
      object: playerItem,
      queue: .main
    ) { @Sendable [weak self] _ in
      guard let engine = self else { return }
      MainActor.assumeIsolated { engine.reachedEnd() }
    }
    player.replaceCurrentItem(with: playerItem)
    if position > 1 {
      player.seek(to: CMTime(seconds: position, preferredTimescale: 600),
                  toleranceBefore: .zero, toleranceAfter: .positiveInfinity)
    }
    if wantsPlay { startPlayback() }
  }

  /// Screenshots: show a failure without a real one.
  func showFailure(_ failure: MxPlaybackFailure) {
    self.failure = failure
    failed = true
    isPlaying = false
  }

  /// Loads the same item again (Retry), optionally on a freshly signed URL.
  func reload(_ item: MaxMediaItem, url: URL?, simulated: Bool) {
    itemID = nil
    load(item, url: url, simulated: simulated)
  }

  // MARK: Transport

  func togglePlay() {
    if isFinished {
      seek(to: 0)
      play()
    } else if isPlaying {
      pause()
    } else {
      play()
    }
  }

  func play() {
    wantsPlay = true
    if isFinished { seek(to: 0) }
    if isSimulated {
      isPlaying = true
      startClock()
    } else {
      startPlayback()
    }
  }

  func pause() {
    wantsPlay = false
    if isSimulated {
      isPlaying = false
      clockTask?.cancel()
    } else {
      player.pause()
    }
  }

  func seek(to seconds: Double) {
    let upper = duration > 0 ? duration : seconds
    let target = min(max(seconds, 0), upper)
    position = target
    if isFinished, target < duration - 0.5 { isFinished = false }
    guard !isSimulated else { return }
    player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
  }

  func skip(by seconds: Double) {
    seek(to: position + seconds)
  }

  func setRate(_ value: Float) {
    rate = value
    player.defaultRate = value
    if !isSimulated, player.timeControlStatus != .paused {
      player.rate = value
    }
  }

  // MARK: Picture in Picture

  func attachPictureInPicture(to layer: AVPlayerLayer) {
    guard AVPictureInPictureController.isPictureInPictureSupported(),
          pictureInPictureLayer !== layer else { return }
    pictureInPictureLayer = layer
    let controller = AVPictureInPictureController(playerLayer: layer)
    controller?.canStartPictureInPictureAutomaticallyFromInline = true
    controller?.delegate = pictureInPictureDelegate
    pictureInPicture = controller
  }

  func togglePictureInPicture() {
    guard let pictureInPicture else { return }
    if pictureInPicture.isPictureInPictureActive {
      pictureInPicture.stopPictureInPicture()
    } else if pictureInPicture.isPictureInPicturePossible {
      pictureInPicture.startPictureInPicture()
    }
  }

  // MARK: Teardown

  func tearDown() {
    persistCurrent()
    pictureInPicture?.stopPictureInPicture()
    detachItem()
    itemID = nil
    isPlaying = false
  }

  private func detachItem() {
    clockTask?.cancel()
    clockTask = nil
    bufferingTask?.cancel()
    bufferingTask = nil
    statusToken?.invalidate()
    statusToken = nil
    if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    endObserver = nil
    player.pause()
    player.replaceCurrentItem(with: nil)
  }

  private func persistCurrent() {
    guard let itemID else { return }
    let finishedNearEnd = duration > 0 && position > duration - 3
    positions[itemID] = finishedNearEnd ? 0 : position
    if position > 2 || finishedNearEnd {
      onPersist?(itemID, finishedNearEnd ? 0 : position)
    }
  }

  // MARK: Observation

  private func startPlayback() {
    player.defaultRate = rate
    player.play()
  }

  private func configureAudioSession() {
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, mode: .moviePlayback)
    try? session.setActive(true)
  }

  private func controlStatusChanged(_ status: AVPlayer.TimeControlStatus) {
    guard !isSimulated else { return }
    switch status {
    case .playing:
      isPlaying = true
      isBuffering = false
      bufferingTask?.cancel()
    case .paused:
      isPlaying = false
      isBuffering = false
      bufferingTask?.cancel()
    case .waitingToPlayAtSpecifiedRate:
      isPlaying = true
      bufferingTask?.cancel()
      bufferingTask = Task { [weak self] in
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled, let self,
              self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate else { return }
        self.isBuffering = true
      }
    @unknown default:
      break
    }
  }

  private func itemStatusChanged(_ status: AVPlayerItem.Status, duration seconds: Double, error: MxPlaybackFailure.Code) {
    switch status {
    case .failed:
      failure = MxPlaybackFailure(error)
      failed = true
      isPlaying = false
      isBuffering = false
    case .readyToPlay:
      if seconds.isFinite, seconds > 0 { duration = seconds }
    default:
      break
    }
  }

  private func tick(_ seconds: Double) {
    guard !isSimulated, !isScrubbing, itemID != nil, seconds.isFinite else { return }
    position = seconds
    if duration <= 0, let total = player.currentItem?.duration.seconds, total.isFinite, total > 0 {
      duration = total
    }
  }

  private func reachedEnd() {
    isFinished = true
    isPlaying = false
    isBuffering = false
    position = duration
    if let itemID { positions[itemID] = 0 }
    onFinished?()
  }

  private func startClock() {
    clockTask?.cancel()
    clockTask = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled, let self else { return }
        guard !self.isScrubbing else { continue }
        let next = self.position + 0.25 * Double(self.rate)
        if next >= self.duration {
          self.reachedEnd()
          return
        }
        self.position = next
      }
    }
  }
}

@MainActor
final class M3PictureInPictureDelegate: NSObject, @preconcurrency AVPictureInPictureControllerDelegate {
  var onChange: (@MainActor (Bool) -> Void)?

  func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
    onChange?(true)
  }

  func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
    onChange?(false)
  }
}

/// The video surface of the modal player: the same layer stack as the Watch
/// feed (fit or fill over an ambient blurred copy of the same frame), reporting
/// when a frame is on screen and lending its layer to Picture in Picture.
struct M3PlayerSurface: UIViewRepresentable {
  let engine: M3PlayerEngine
  let fill: Bool

  func makeUIView(context: Context) -> M3FeedVideoUIView {
    let view = M3FeedVideoUIView(frame: .zero)
    view.configure(player: engine.player, fill: fill)
    let engine = self.engine
    view.onReadyForDisplay = { ready in
      if ready { engine.frameReady = true }
    }
    engine.attachPictureInPicture(to: view.playerLayer)
    if view.isReadyForDisplay { engine.frameReady = true }
    return view
  }

  func updateUIView(_ view: M3FeedVideoUIView, context: Context) {
    view.configure(player: engine.player, fill: fill)
  }
}

/// AirPlay: the system route picker, tinted for the dark chrome.
struct M3RoutePicker: UIViewRepresentable {
  var tint: Color = .white

  func makeUIView(context: Context) -> AVRoutePickerView {
    let view = AVRoutePickerView()
    view.tintColor = UIColor(tint)
    view.activeTintColor = UIColor(Color.accentColor)
    view.prioritizesVideoDevices = true
    view.backgroundColor = .clear
    return view
  }

  func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}

/// Asks the window scene for an orientation (the rotate / fullscreen button).
@MainActor
enum M3Orientation {
  static func request(_ mask: UIInterfaceOrientationMask) {
    guard let scene = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .first(where: { $0.activationState == .foregroundActive })
      ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
    else { return }
    scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
  }

  static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }
}

/// Why a video would not play, sorted into what the person can do about it.
enum MxPlaybackFailure: Equatable, Sendable {
  case noSource
  case offline
  case linkExpired
  case unsupportedFormat
  case damaged
  case missing
  case unknown(String)

  struct Code: Sendable {
    let domain: String?
    let code: Int?
    let underlyingDomain: String?
    let underlyingCode: Int?
  }

  init(_ error: Code) {
    let codes = [(error.domain, error.code), (error.underlyingDomain, error.underlyingCode)]
    for case let (domain?, code?) in codes {
      if domain == NSURLErrorDomain {
        switch code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorTimedOut,
             NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
          self = .offline
          return
        case NSURLErrorUserAuthenticationRequired, NSURLErrorNoPermissionsToReadFile:
          self = .linkExpired
          return
        default: break
        }
      }
      if domain == AVFoundationErrorDomain {
        switch code {
        case AVError.Code.fileFormatNotRecognized.rawValue, AVError.Code.decoderNotFound.rawValue,
             AVError.Code.decoderTemporarilyUnavailable.rawValue,
             AVError.Code.contentIsUnavailable.rawValue, AVError.Code.noCompatibleAlternatesForExternalDisplay.rawValue:
          self = .unsupportedFormat
          return
        case AVError.Code.decodeFailed.rawValue, AVError.Code.fileFailedToParse.rawValue:
          self = .damaged
          return
        case AVError.Code.serverIncorrectlyConfigured.rawValue, AVError.Code.contentIsProtected.rawValue:
          self = .linkExpired
          return
        default: break
        }
      }
      if domain == "CoreMediaErrorDomain", code == -12938 || code == -12660 {
        self = .linkExpired
        return
      }
    }
    let shown = codes.compactMap { pair -> String? in
      guard let domain = pair.0, let code = pair.1 else { return nil }
      return "\(domain.replacingOccurrences(of: "ErrorDomain", with: "")) \(code)"
    }
    self = .unknown(shown.joined(separator: " · "))
  }

  var titleKey: LocalizedStringKey {
    switch self {
    case .noSource: "mx.fail.noSource"
    case .offline: "mx.fail.offline"
    case .linkExpired: "mx.fail.linkExpired"
    case .unsupportedFormat: "mx.fail.format"
    case .damaged: "mx.fail.damaged"
    case .missing: "mx.fail.missing"
    case .unknown: "mx.fail.unknown"
    }
  }

  var detailKey: LocalizedStringKey {
    switch self {
    case .noSource: "mx.fail.noSource.detail"
    case .offline: "mx.fail.offline.detail"
    case .linkExpired: "mx.fail.linkExpired.detail"
    case .unsupportedFormat: "mx.fail.format.detail"
    case .damaged: "mx.fail.damaged.detail"
    case .missing: "mx.fail.missing.detail"
    case .unknown: "mx.fail.unknown.detail"
    }
  }

  var symbol: String {
    switch self {
    case .noSource: "film.stack"
    case .offline: "wifi.slash"
    case .linkExpired: "link.badge.plus"
    case .unsupportedFormat: "film.circle"
    case .damaged: "bandage"
    case .missing: "questionmark.folder"
    case .unknown: "exclamationmark.triangle"
    }
  }

  var code: String? {
    if case .unknown(let code) = self, !code.isEmpty { return code }
    return nil
  }

  /// The media engine's own verdict (media.failure_code), which explains a
  /// failure better than the player's error when the server already knew.
  init?(serverCode: String?) {
    switch serverCode {
    case "source_missing": self = .missing
    case "unsupported_codec": self = .unsupportedFormat
    case "corrupt": self = .damaged
    default: return nil
    }
  }
}

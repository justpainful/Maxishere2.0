import AVFoundation
import Observation
import SwiftUI
import UIKit

/// The feed's players (docs/audits/PLAYER_AND_FAVORITES.md P5, spec §3.9):
/// at most three exist (previous, current, next); only the current one plays
/// and has sound; neighbours stay paused with a short buffer so the next swipe
/// shows a frame immediately. Every item loops (AVPlayerLooper).
@MainActor
@Observable
final class M3FeedPlayerPool {
  private(set) var players: [String: AVQueuePlayer] = [:]
  var isMuted = false {
    didSet { applyActive() }
  }
  @ObservationIgnored private var loopers: [String: AVPlayerLooper] = [:]
  @ObservationIgnored private var activeID: String?
  private var isPaused = false

  func player(for id: String) -> AVQueuePlayer? { players[id] }

  func sync(window: [MaxMediaItem], active: String?, urlFor: (MaxMediaItem) -> URL?) {
    let keep = Set(window.map(\.id))
    for (id, player) in players where !keep.contains(id) {
      player.pause()
      loopers[id]?.disableLooping()
      loopers[id] = nil
      player.removeAllItems()
      players[id] = nil
    }
    for item in window where players[item.id] == nil {
      guard item.isVideo, let url = urlFor(item) else { continue }
      let player = AVQueuePlayer()
      player.automaticallyWaitsToMinimizeStalling = true
      player.isMuted = true
      let template = AVPlayerItem(asset: AVURLAsset(url: url))
      template.preferredForwardBufferDuration = item.id == active ? 8 : 3
      loopers[item.id] = AVPlayerLooper(player: player, templateItem: template)
      players[item.id] = player
    }
    activeID = active
    applyActive()
  }

  /// Tap to pause / play the current item.
  func togglePause() {
    isPaused.toggle()
    applyActive()
  }

  var isCurrentPaused: Bool { isPaused }

  func resetPause() {
    isPaused = false
    applyActive()
  }

  func pauseAll() {
    for player in players.values { player.pause() }
  }

  func tearDown() {
    for player in players.values {
      player.pause()
      player.removeAllItems()
    }
    for looper in loopers.values { looper.disableLooping() }
    players = [:]
    loopers = [:]
  }

  private func applyActive() {
    for (id, player) in players {
      if id == activeID {
        player.isMuted = isMuted
        if isPaused { player.pause() } else { player.play() }
      } else {
        player.isMuted = true
        player.pause()
      }
    }
  }
}

/// Holds the UIKit view so SwiftUI can ask whether a frame is on screen.
@MainActor
final class M3PlayerLayerBox {
  weak var view: M3FeedVideoUIView?
}

/// The video surface: the main layer letterboxed (fit) or filled, over an
/// ambient copy of the same frame (a second AVPlayerLayer on the same player,
/// no second decode) under a blur — the "no black bars" backdrop.
final class M3FeedVideoUIView: UIView {
  let playerLayer = AVPlayerLayer()
  private let backdropLayer = AVPlayerLayer()
  // The thinnest dark material: a strong blur with the system's saturation
  // boost and only a light tint, so the spill matches the frame's brightness.
  private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
  private let dim = UIView()
  /// Fires when a frame is (or stops being) on screen, so the poster above can
  /// stay until the first frame is really displayed (audit P3).
  var onReadyForDisplay: (@MainActor (Bool) -> Void)?
  private var readyToken: NSKeyValueObservation?

  override init(frame: CGRect) {
    super.init(frame: frame)
    readyToken = playerLayer.observe(\.isReadyForDisplay, options: [.new]) { @Sendable [weak self] layer, _ in
      let ready = layer.isReadyForDisplay
      guard let view = self else { return }
      Task { @MainActor in view.onReadyForDisplay?(ready) }
    }
    backgroundColor = .clear
    backdropLayer.videoGravity = .resizeAspectFill
    layer.addSublayer(backdropLayer)
    addSubview(blur)
    dim.backgroundColor = UIColor.black.withAlphaComponent(0.12)
    addSubview(dim)
    playerLayer.videoGravity = .resizeAspect
    layer.addSublayer(playerLayer)
    isUserInteractionEnabled = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  func configure(player: AVPlayer?, fill: Bool) {
    if playerLayer.player !== player {
      playerLayer.player = player
      backdropLayer.player = player
    }
    let gravity: AVLayerVideoGravity = fill ? .resizeAspectFill : .resizeAspect
    if playerLayer.videoGravity != gravity {
      CATransaction.begin()
      CATransaction.setAnimationDuration(0.22)
      CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1))
      playerLayer.videoGravity = gravity
      CATransaction.commit()
    }
  }

  var isReadyForDisplay: Bool { playerLayer.isReadyForDisplay }

  override func layoutSubviews() {
    super.layoutSubviews()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    backdropLayer.frame = bounds
    blur.frame = bounds
    dim.frame = bounds
    playerLayer.frame = bounds
    CATransaction.commit()
    // Keep the player layer above the blur view's layer.
    layer.insertSublayer(playerLayer, above: dim.layer)
  }
}

struct M3FeedVideoSurface: UIViewRepresentable {
  let player: AVPlayer?
  let fill: Bool
  let box: M3PlayerLayerBox

  func makeUIView(context: Context) -> M3FeedVideoUIView {
    let view = M3FeedVideoUIView(frame: .zero)
    box.view = view
    view.configure(player: player, fill: fill)
    return view
  }

  func updateUIView(_ view: M3FeedVideoUIView, context: Context) {
    box.view = view
    view.configure(player: player, fill: fill)
  }
}

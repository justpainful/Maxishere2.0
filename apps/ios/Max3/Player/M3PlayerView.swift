import AVFoundation
import SwiftUI
import UIKit

/// Player 3: the modal player (docs/MAX3_PLAN.md §4, audit §3).
///
/// - The whole frame, always: aspect-fit over an ambient blurred copy of the
///   same frame (the Watch feed's surface); double-tap or pinch toggles Fill,
///   remembered per orientation.
/// - Poster and video share one box; the poster stays until a frame is on
///   screen (`isReadyForDisplay`), then fades in 180 ms. No black flash.
/// - The pager is keyed by id, never by value: a heart or a rating can never
///   move it (audit P9).
/// - Liquid Glass chrome that auto-hides while playing; tap to toggle.
/// - Everything the Max 2 player did lives behind "…" (M3PlayerActionsSheet):
///   Watch Together (start, join, invite, leave; the room drives playback
///   here), clips (make, play with bounds, export, delete), Save to Photos,
///   Add to Collection, Send, Download, Move to Recently Deleted.
struct M3PlayerView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(DuoRequestStore.self) private var requests
  @Environment(MaxIslandCenter.self) private var island
  @Environment(MaxRouter.self) private var router
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var engine = M3PlayerEngine()
  @State private var selectedID: String?
  @State private var controlsVisible = true
  @State private var hideTask: Task<Void, Never>?
  @State private var fillPortrait = false
  @State private var fillLandscape = false
  @State private var rating: MaxMediaItem?
  @State private var sending: MaxMediaItem?
  @State private var collecting: MaxMediaItem?
  @State private var upNext: MaxMediaItem?
  @State private var upNextTask: Task<Void, Never>?
  @State private var heartPop = 0
  @State private var didRefreshURL: Set<String> = []
  @State private var refreshedURLs: [String: URL] = [:]

  // The "…" sheet and what it asks for once it has left.
  @State private var actionsItem: MaxMediaItem?
  @State private var pendingAction: M3PlayerAction?
  @State private var watchStart: WatchStartContext?
  @State private var showsJoin = false
  @State private var trashing: MaxMediaItem?
  @State private var isSavingToPhotos = false
  // Clips: the range being made, and a saved clip playing with bounds.
  @State private var clipDraft: PlayerClipDraft?
  @State private var clipRange: PlayerClipRange?
  @State private var namingClip = false
  @State private var clipName = ""
  // Transient feedback inside the player (the island lives under the cover).
  @State private var toast: M3PlayerToast?
  @State private var toastTask: Task<Void, Never>?

  private var queue: [MaxMediaItem] { model.currentPlayerQueue }
  private var room: WatchRoomStore { model.watchRoomStore }

  private var current: MaxMediaItem? {
    queue.first { $0.id == selectedID } ?? model.activePlayer
  }

  /// This page is the live Watch Together room: playback follows the room.
  private var isInRoom: Bool {
    guard !model.isDemoMode, room.isInRoom, let selectedID else { return false }
    return (room.state?.mediaId ?? room.room?.mediaId) == selectedID
  }

  var body: some View {
    GeometryReader { proxy in
      let landscape = proxy.size.width > proxy.size.height
      let fill = landscape ? fillLandscape : fillPortrait
      ZStack {
        Color.black.ignoresSafeArea()

        pager(fill: fill)
          .ignoresSafeArea()

        if let item = current {
          statusLayer(item)
          MxPlayerChrome(
            item: item,
            engine: engine,
            landscape: landscape,
            compactHeight: proxy.size.height < 500,
            heartPop: heartPop,
            canAsk: canAsk(item),
            hasAsked: requests.hasAsked(item.id),
            upNext: upNext,
            room: room.isInRoom && !model.isDemoMode ? room : nil,
            transportLocked: isInRoom && !room.canControl,
            clipDraft: clipDraft,
            clipRange: clipRange,
            onClose: close,
            onMore: { openActions(item) },
            onHeart: { heart(item) },
            onRate: { rating = item },
            onSend: { sending = item },
            onAsk: { ask(item) },
            onRotate: { M3Orientation.request(landscape ? .portrait : .landscapeRight) },
            onPlayUpNext: playUpNextNow,
            onCancelUpNext: cancelUpNext,
            onInteract: poke,
            onTogglePlay: togglePlay,
            onSkip: skip(by:),
            onSeek: seek(to:),
            onSetRate: setRate(_:),
            onStampClip: stampClip(_:),
            onSaveClip: { beginNamingClip(item) },
            onCancelClip: cancelClip,
            onToggleClipLoop: toggleClipLoop,
            onExitClip: exitClipRange
          )
          .opacity(controlsVisible ? 1 : 0)
          .allowsHitTesting(controlsVisible)
          .animation(reduceMotion ? .easeInOut(duration: 0.2) : MaxTokens.Motion.popoverFade, value: controlsVisible)
        }

        toastLayer(compactHeight: proxy.size.height < 500)
      }
      .background(keyboardShortcuts)
    }
    .preferredColorScheme(.dark)
    .statusBarHidden(!controlsVisible)
    .persistentSystemOverlays(controlsVisible ? .automatic : .hidden)
    .accessibilityIdentifier("ui_max3_player")
    .onAppear {
      engine.setRate(Float(model.preferencesStore.playbackSpeed))
      engine.onFinished = handleFinished
      engine.onPersist = persist
      selectedID = model.activePlayer?.id
      loadSelected()
      scheduleHide()
      if router.mxFailLaunch {
        router.mxFailLaunch = false
        engine.showFailure(.unsupportedFormat)
      }
      if router.wantsPlayerMenuOnLaunch {
        router.wantsPlayerMenuOnLaunch = false
        Task {
          try? await Task.sleep(for: .milliseconds(900))
          if let item = current { actionsItem = item }
        }
      }
    }
    .onDisappear {
      hideTask?.cancel()
      upNextTask?.cancel()
      toastTask?.cancel()
      engine.tearDown()
    }
    .onChange(of: selectedID) { _, id in
      cancelUpNext()
      clipDraft = nil
      clipRange = nil
      guard let id, let item = queue.first(where: { $0.id == id }) else { return }
      if model.activePlayer?.id != id {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { model.activePlayer = item }
      }
      loadSelected()
      poke()
    }
    .onChange(of: model.activePlayer?.id) { _, id in
      // Play Next (or anything else) swapped the item from outside.
      if let id, id != selectedID { selectedID = id }
    }
    .onChange(of: engine.isPlaying) { _, playing in
      if playing { scheduleHide() } else { showControls() }
    }
    .onChange(of: engine.position) { _, position in
      enforceClipRange(position)
    }
    .onChange(of: engine.isBuffering) { _, buffering in
      guard isInRoom, !room.applyingRemote else { return }
      Task { await room.setBuffering(buffering) }
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .background, !engine.isPictureInPictureActive { engine.pause() }
    }
    // Watch Together: the room drives playback while this page is its media.
    .task(id: room.isInRoom) {
      guard room.isInRoom, !model.isDemoMode else { return }
      while !Task.isCancelled, room.isInRoom {
        syncWithRoom()
        try? await Task.sleep(for: .milliseconds(500))
      }
    }
    .onChange(of: room.endedEvent) { _, event in
      guard event != nil else { return }
      showToast(symbol: "shareplay.slash", tint: .white, String(localized: "max3.watch.ended"))
      room.acknowledgeTerminalState()
      engine.setRate(Float(model.preferencesStore.playbackSpeed))
    }
    .onChange(of: room.wasKicked) { _, kicked in
      guard kicked else { return }
      showToast(symbol: "person.fill.xmark", tint: .white, String(localized: "max3.watch.removed"))
      room.acknowledgeTerminalState()
    }
    .sheet(item: $rating) { item in
      MxRateSheet(item: item)
    }
    .sheet(item: $sending) { item in
      PlayerSendToChatSheet(item: item)
    }
    .sheet(item: $collecting) { item in
      M3CollectionPickerSheet(item: item)
    }
    .sheet(item: $actionsItem, onDismiss: runPendingAction) { item in
      M3PlayerActionsSheet(item: item, fill: isFill) { action in
        pendingAction = action
      }
    }
    .sheet(item: $watchStart) { context in
      WatchInviteSheet(context: context)
    }
    .sheet(isPresented: $showsJoin) {
      M3WatchJoinSheet { media in
        if let media { follow(media) }
        showToast(symbol: "shareplay", tint: MaxTokens.Role.success, String(localized: "max3.watch.joined"))
      }
    }
    .confirmationDialog(
      "max3.player.moveToTrashConfirm",
      isPresented: Binding(get: { trashing != nil }, set: { if !$0 { trashing = nil } }),
      titleVisibility: .visible,
      presenting: trashing
    ) { item in
      Button("max3.player.moveToTrash", role: .destructive) { moveToTrash(item) }
      Button("max3.cancel", role: .cancel) {}
    } message: { _ in
      Text("max3.player.moveToTrashFooter")
    }
    .alert("max3.clips.name", isPresented: $namingClip) {
      TextField("max3.clips.namePlaceholder", text: $clipName)
      Button("max3.cancel", role: .cancel) {}
      Button("max3.clips.save") { saveClip() }
    } message: {
      Text("max3.clips.nameDetail")
    }
  }

  private var isFill: Bool {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    let landscape = scene?.effectiveGeometry.interfaceOrientation.isLandscape ?? false
    return landscape ? fillLandscape : fillPortrait
  }

  // MARK: Pager

  private func pager(fill: Bool) -> some View {
    GeometryReader { proxy in
      let page = proxy.size
      ScrollView(.horizontal) {
        LazyHStack(spacing: 0) {
          ForEach(queue) { item in
            M3PlayerPage(
              item: item,
              isActive: item.id == selectedID,
              engine: engine,
              fill: fill,
              size: page
            )
            .frame(width: page.width, height: page.height)
            .id(item.id)
          }
        }
        .scrollTargetLayout()
      }
      .scrollTargetBehavior(.paging)
      .scrollPosition(id: $selectedID)
      .scrollIndicators(.hidden)
      // In a room the room picks the item; nobody swipes away from it.
      .scrollDisabled(queue.count < 2 || isInRoom || clipDraft != nil)
      .contentShape(Rectangle())
      .onTapGesture(count: 2) {
        let landscape = page.width > page.height
        toggleFill(landscape: landscape)
      }
      .onTapGesture {
        toggleControls()
      }
      .simultaneousGesture(
        MagnifyGesture().onEnded { value in
          let landscape = page.width > page.height
          let isFill = landscape ? fillLandscape : fillPortrait
          if (value.magnification > 1.12 && !isFill) || (value.magnification < 0.9 && isFill) {
            toggleFill(landscape: landscape)
          }
        }
      )
    }
  }

  // MARK: Buffering, failure, toast

  @ViewBuilder
  private func statusLayer(_ item: MaxMediaItem) -> some View {
    if engine.failed {
      MxPlayerFailureCard(
        failure: MxPlaybackFailure(serverCode: item.engine?.failureCode) ?? engine.failure,
        onRetry: { Task { await retry(item) } },
        onClose: close
      )
      .transition(.opacity.combined(with: .scale(scale: 0.96)))
    } else if engine.isBuffering, !controlsVisible {
      ProgressView()
        .controlSize(.large)
        .tint(.white)
        .padding(18)
        .m3Glass(in: Circle())
        .transition(.opacity)
        .allowsHitTesting(false)
    }
  }

  private func toastLayer(compactHeight: Bool) -> some View {
    VStack {
      if let toast {
        M3PlayerToastView(toast: toast) { action in
          switch action {
          case .askForControl:
            Task { await room.requestControl() }
            showToast(symbol: "hand.raised.fill", tint: .white, String(localized: "max3.watch.askedControl"))
          }
        }
        .padding(.horizontal, 20)
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        .id(toast.id)
      }
      Spacer(minLength: 0)
    }
    .padding(.top, compactHeight ? 56 : 66)
    .animation(reduceMotion ? .easeInOut(duration: 0.2) : MaxTokens.Motion.island, value: toast)
  }

  private func showToast(
    symbol: String,
    tint: Color,
    _ message: String,
    actionKey: LocalizedStringKey? = nil,
    action: M3PlayerToastAction? = nil,
    seconds: Double = 2.6
  ) {
    toast = M3PlayerToast(symbol: symbol, tint: tint, message: message, actionKey: actionKey, action: action)
    toastTask?.cancel()
    let shown = toast?.id
    toastTask = Task {
      try? await Task.sleep(for: .seconds(seconds))
      guard !Task.isCancelled, toast?.id == shown else { return }
      toast = nil
    }
  }

  // MARK: Keyboard (iPad)

  private var keyboardShortcuts: some View {
    Group {
      Button("") { togglePlay() }
        .keyboardShortcut(.space, modifiers: [])
      Button("") { skip(by: -10) }
        .keyboardShortcut(.leftArrow, modifiers: [])
      Button("") { skip(by: 10) }
        .keyboardShortcut(.rightArrow, modifiers: [])
      Button("") { close() }
        .keyboardShortcut(.escape, modifiers: [])
    }
    .opacity(0)
    .accessibilityHidden(true)
  }

  // MARK: Transport (local, or through the Watch Together room)

  private func togglePlay() {
    defer { poke() }
    guard isInRoom else {
      engine.togglePlay()
      return
    }
    guard room.canControl else { return askForControl() }
    if room.state?.playing == true {
      let target = room.computeTarget() ?? engine.position
      room.applyingRemote = true
      engine.pause()
      room.applyingRemote = false
      Task { await room.pause(atPosition: target) }
    } else {
      // Signal only: the server stamps the start, and the sync loop starts
      // everyone on the same beat.
      let position = engine.position
      Task { await room.play(atPosition: position) }
    }
  }

  private func skip(by seconds: Double) {
    defer { poke() }
    guard isInRoom else {
      engine.skip(by: seconds)
      return
    }
    guard room.canControl else { return askForControl() }
    let base = room.computeTarget() ?? engine.position
    let upper = engine.duration > 0 ? engine.duration : base + seconds
    let target = min(max(base + seconds, 0), upper)
    engine.seek(to: target)
    let playing = room.state?.playing ?? engine.isPlaying
    Task { await room.seek(to: target, playing: playing) }
  }

  private func seek(to seconds: Double) {
    defer { poke() }
    guard isInRoom else {
      engine.seek(to: seconds)
      return
    }
    guard room.canControl else { return askForControl() }
    engine.seek(to: seconds)
    let playing = room.state?.playing ?? engine.isPlaying
    Task { await room.seek(to: seconds, playing: playing) }
  }

  private func setRate(_ rate: Float) {
    defer { poke() }
    guard isInRoom else {
      engine.setRate(rate)
      return
    }
    guard room.canControl else { return askForControl() }
    Task { await room.setRate(Double(rate)) }
  }

  private func askForControl() {
    showToast(
      symbol: "lock.fill",
      tint: .white,
      String(localized: "max3.watch.hostControls"),
      actionKey: "max3.watch.ask",
      action: .askForControl,
      seconds: 4
    )
  }

  /// Reconciles the engine with the room every 500 ms: follow the room's
  /// media, freeze on the shared frame while paused (or counting down), play
  /// at the room's rate, and seek once when more than a second apart.
  private func syncWithRoom() {
    guard let roomMedia = room.state?.mediaId ?? room.room?.mediaId else { return }
    if roomMedia != selectedID {
      if queue.contains(where: { $0.id == roomMedia }) {
        selectedID = roomMedia
      } else if let media = room.currentMediaItem, media.id == roomMedia {
        follow(media)
      }
      return
    }
    guard engine.itemID == roomMedia, !engine.isScrubbing,
          let state = room.state, let target = room.computeTarget() else { return }
    let shouldPlay = state.playing && room.startCountdownRemaining == nil
    room.applyingRemote = true
    defer { room.applyingRemote = false }
    if !shouldPlay {
      if engine.isPlaying { engine.pause() }
      if abs(engine.position - state.position) > 0.6 { engine.seek(to: state.position) }
      return
    }
    if engine.rate != Float(state.rate) { engine.setRate(Float(state.rate)) }
    if !engine.isPlaying { engine.play() }
    if engine.duration > 0, target >= engine.duration - 0.3 { return }
    if abs(target - engine.position) > 1.0 { engine.seek(to: target + 0.15) }
  }

  /// Opens (or switches to) the room's media.
  private func follow(_ media: MaxMediaItem) {
    if queue.contains(where: { $0.id == media.id }) {
      selectedID = media.id
    } else {
      model.openPlayer(for: media)
    }
  }

  // MARK: Actions sheet

  private func openActions(_ item: MaxMediaItem) {
    pendingAction = nil
    actionsItem = item
    hideTask?.cancel()
  }

  /// Runs what the actions sheet asked for, after it has gone.
  private func runPendingAction() {
    guard let action = pendingAction, let item = current else {
      scheduleHide()
      return
    }
    pendingAction = nil
    switch action {
    case .toggleFill:
      let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
      toggleFill(landscape: scene?.effectiveGeometry.interfaceOrientation.isLandscape ?? false)
    case .startWatchTogether:
      watchStart = WatchStartContext(mediaItem: item)
    case .joinWatchTogether:
      showsJoin = true
    case .inviteToRoom:
      watchStart = WatchStartContext()
    case .leaveRoom:
      Task {
        await room.leave()
        engine.setRate(Float(model.preferencesStore.playbackSpeed))
      }
      showToast(symbol: "rectangle.portrait.and.arrow.right", tint: .white, String(localized: "max3.watch.left"))
    case .endRoom:
      Task { await room.end() }
    case .makeClip:
      startClip()
    case .playClip(let clip):
      playClip(clip)
    case .exportClip(let clip, let format):
      exportClip(clip, format: format)
    case .deleteClip(let clip):
      Task { await model.clipsStore.removeClip(clipID: clip.id, mediaID: clip.mediaId) }
      if clipRange?.clipID == clip.id { clipRange = nil }
    case .saveToPhotos:
      saveToPhotos(item)
    case .addToCollection:
      collecting = item
    case .send:
      sending = item
    case .download:
      download(item)
    case .moveToTrash:
      trashing = item
    }
  }

  // MARK: Clips

  private func startClip() {
    clipRange = nil
    clipDraft = PlayerClipDraft(a: engine.position, b: nil)
    showControls()
    hideTask?.cancel()
  }

  private func stampClip(_ point: PlayerClipPoint) {
    guard var draft = clipDraft else { return }
    switch point {
    case .a: draft.a = engine.position
    case .b: draft.b = engine.position
    }
    clipDraft = draft
    poke()
  }

  private func cancelClip() {
    clipDraft = nil
    poke()
  }

  private func beginNamingClip(_ item: MaxMediaItem) {
    clipName = ""
    namingClip = true
    hideTask?.cancel()
  }

  private func saveClip() {
    guard let item = current, let a = clipDraft?.a, let b = clipDraft?.b, abs(b - a) >= 1 else { return }
    let start = min(a, b)
    let end = max(a, b)
    let trimmed = clipName.trimmingCharacters(in: .whitespacesAndNewlines)
    let title = trimmed.isEmpty ? "\(item.displayTitle) \u{00B7} \(M3Time.format(start))" : trimmed
    clipDraft = nil
    Task {
      let saved = await model.clipsStore.addClip(mediaID: item.id, title: title, startSeconds: start, endSeconds: end)
      if saved != nil {
        showToast(symbol: "scissors", tint: .purple, String(localized: "max3.clips.saved"))
      } else {
        showToast(symbol: "exclamationmark.triangle", tint: MaxTokens.Role.warning, String(localized: "max3.clips.saveFailed"))
      }
    }
    scheduleHide()
  }

  private func playClip(_ clip: MediaClip) {
    clipDraft = nil
    clipRange = PlayerClipRange(clipID: clip.id, title: clip.title, start: clip.startSeconds, end: clip.endSeconds)
    engine.seek(to: clip.startSeconds)
    engine.play()
    poke()
  }

  private func toggleClipLoop() {
    clipRange?.loop.toggle()
    poke()
  }

  private func exitClipRange() {
    clipRange = nil
    poke()
  }

  /// Saved clips play inside their range: stop (or loop) at the end.
  private func enforceClipRange(_ position: Double) {
    guard let range = clipRange, engine.itemID == selectedID, !engine.isScrubbing else { return }
    guard position >= range.end - 0.05 else { return }
    if range.loop {
      engine.seek(to: range.start)
    } else {
      engine.pause()
      engine.seek(to: range.end)
      showControls()
    }
  }

  /// The server renders the export; it lands with the media when ready.
  private func exportClip(_ clip: MediaClip, format: String) {
    Task {
      do {
        _ = try await model.apiClient.exportClip(clipID: clip.id, format: format)
        showToast(symbol: "square.and.arrow.up", tint: .white, String(localized: "max3.clips.exportQueued"))
      } catch {
        showToast(symbol: "exclamationmark.triangle", tint: MaxTokens.Role.warning, String(localized: "max3.clips.exportFailed"))
      }
    }
  }

  // MARK: Photos, download, trash

  private func saveToPhotos(_ item: MaxMediaItem) {
    guard !isSavingToPhotos else { return }
    isSavingToPhotos = true
    showToast(symbol: "arrow.down.circle", tint: .white, String(localized: "max3.player.savingToPhotos"), seconds: 30)
    Task {
      do {
        try await MediaPhotoExporter.save(item, transferStore: model.transferStore)
        showToast(symbol: "checkmark.circle.fill", tint: MaxTokens.Role.success, String(localized: "max3.player.savedToPhotos"))
      } catch {
        showToast(symbol: "exclamationmark.triangle", tint: MaxTokens.Role.warning, error.localizedDescription, seconds: 4)
      }
      isSavingToPhotos = false
    }
  }

  private func download(_ item: MaxMediaItem) {
    if !model.preferencesStore.allowsCellularDownloads, model.networkMonitor.isExpensive {
      showToast(symbol: "antenna.radiowaves.left.and.right.slash", tint: MaxTokens.Role.warning,
                String(localized: "max3.player.downloadWifiOnly"), seconds: 4)
      return
    }
    showToast(symbol: "arrow.down.circle", tint: .white, String(localized: "max3.player.downloading"))
    Task { await model.transferStore.download(item) }
  }

  /// Recently Deleted keeps it for 30 days. The player moves on to the
  /// neighbour, or closes when it was the last item.
  private func moveToTrash(_ item: MaxMediaItem) {
    let before = queue
    Task {
      guard await model.libraryStore.trash(item) else {
        showToast(symbol: "exclamationmark.triangle", tint: MaxTokens.Role.warning, String(localized: "max3.player.trashFailed"))
        return
      }
      let index = before.firstIndex { $0.id == item.id } ?? 0
      let remaining = before.filter { $0.id != item.id }
      model.removeFromPlayerQueue(id: item.id)
      guard !remaining.isEmpty else {
        close()
        return
      }
      selectedID = remaining[min(index, remaining.count - 1)].id
      showToast(symbol: "trash", tint: .white, String(localized: "max3.player.movedToTrash"))
    }
  }

  // MARK: Loading

  private func loadSelected() {
    guard let item = current else { return }
    engine.load(item, url: playbackURL(for: item), simulated: model.isDemoMode)
    // A clip armed by the Clips shelf plays within its range.
    if let armed = model.consumePendingClip(for: item.id) {
      clipRange = PlayerClipRange(
        clipID: armed.clipID,
        title: armed.title,
        start: armed.startSeconds,
        end: armed.endSeconds
      )
      engine.seek(to: armed.startSeconds)
    }
    if item.isVideo {
      Task { await model.clipsStore.load(mediaID: item.id) }
    }
  }

  /// Local download, then the media engine's instant-start file, then HLS,
  /// then the (re-signed) original.
  private func playbackURL(for item: MaxMediaItem) -> URL? {
    guard item.isVideo else { return nil }
    if let local = model.transferStore.localURL(for: item) { return local }
    guard !model.isDemoMode, model.networkMonitor.isOnline else { return nil }
    let base = MaxConfiguration.fromBundle().baseURL
    if let refreshed = refreshedURLs[item.id] { return refreshed.resolved(against: base) }
    if let engineURL = item.engine?.applePlaybackURL { return engineURL.resolved(against: base) }
    if let hls = item.hlsUrl { return hls.resolved(against: base) }
    return (refreshedURLs[item.id] ?? item.mediaUrl)?.resolved(against: base)
  }

  /// Retry once on a freshly signed URL, then plainly.
  private func retry(_ item: MaxMediaItem) async {
    if !didRefreshURL.contains(item.id), !model.isDemoMode {
      didRefreshURL.insert(item.id)
      if let fresh = try? await model.apiClient.mediaItem(id: item.id),
         let url = fresh.engine?.applePlaybackURL ?? fresh.mediaUrl {
        refreshedURLs[item.id] = url
      }
    }
    engine.reload(item, url: playbackURL(for: item), simulated: model.isDemoMode)
  }

  private func persist(_ id: String, _ seconds: Double) {
    guard let item = queue.first(where: { $0.id == id }) ?? model.activePlayer else { return }
    Task { await model.persistPlayback(for: item, position: seconds) }
  }

  private func close() {
    hideTask?.cancel()
    upNextTask?.cancel()
    toastTask?.cancel()
    // Closing the player leaves the room (the Max 2 "minimize = leave").
    if room.isInRoom, !model.isDemoMode {
      Task { await room.leave() }
    }
    engine.tearDown()
    if M3Orientation.isPhone, UIDevice.current.orientation.isLandscape || isLandscapeNow {
      M3Orientation.request(.portrait)
    }
    model.activePlayer = nil
  }

  private var isLandscapeNow: Bool {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    return scene?.effectiveGeometry.interfaceOrientation.isLandscape ?? false
  }

  private func toggleFill(landscape: Bool) {
    withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : MaxTokens.Motion.selection) {
      if landscape { fillLandscape.toggle() } else { fillPortrait.toggle() }
    }
    poke()
  }

  private func heart(_ item: MaxMediaItem) {
    let wasFavorite = model.favorites.isFavorite(item)
    model.favorites.toggle(item, meID: model.sessionStore.user?.id)
    if !wasFavorite { heartPop += 1 }
    poke()
  }

  private func canAsk(_ item: MaxMediaItem) -> Bool {
    let meID = model.sessionStore.user?.id
    let subjects = model.ratingStore.subjects(for: item.id)
    guard subjects.contains(where: { $0.user.id != meID }) || M3Pair.partner(model) != nil else { return false }
    let theirs = subjects.first { $0.user.id != meID }?.score
    return theirs == nil
  }

  private func ask(_ item: MaxMediaItem) {
    poke()
    if requests.hasAsked(item.id) {
      Task { await requests.withdraw(item.id, api: model.apiClient) }
      return
    }
    Task { await requests.ask(item.id, api: model.apiClient) }
    let name = M3Pair.partner(model)?.firstName ?? String(localized: "max3.duo.partnerFallback")
    island.post(
      MaxIslandActivity(
        id: "ask-\(item.id)",
        kind: .request,
        symbol: "paperplane.fill",
        tint: MaxTokens.Duo.partner,
        compactTitle: String(localized: "max3.island.asked"),
        compactValue: nil,
        title: String(localized: "max3.island.askedDetail \(name)"),
        detail: item.displayTitle,
        mediaID: item.id
      ),
      for: 4
    )
  }

  // MARK: End of item

  private func handleFinished() {
    showControls()
    // In a room the host's queue decides what comes next.
    guard !isInRoom else { return }
    if clipRange != nil { return }
    if model.playQueuedNextIfAny() { return }
    guard model.preferencesStore.flowModeAutoAdvance,
          let index = queue.firstIndex(where: { $0.id == selectedID }),
          index + 1 < queue.count else { return }
    let next = queue[index + 1]
    upNext = next
    upNextTask?.cancel()
    upNextTask = Task {
      try? await Task.sleep(for: .seconds(5))
      guard !Task.isCancelled, upNext?.id == next.id else { return }
      playUpNextNow()
    }
  }

  private func playUpNextNow() {
    guard let next = upNext else { return }
    upNextTask?.cancel()
    upNext = nil
    withAnimation(MaxTokens.Motion.smooth) { selectedID = next.id }
  }

  private func cancelUpNext() {
    upNextTask?.cancel()
    upNextTask = nil
    upNext = nil
  }

  // MARK: Auto-hide

  private func toggleControls() {
    if controlsVisible {
      hideTask?.cancel()
      controlsVisible = false
    } else {
      showControls()
    }
  }

  private func showControls() {
    controlsVisible = true
    scheduleHide()
  }

  /// Any interaction keeps the chrome up a little longer.
  private func poke() {
    controlsVisible = true
    scheduleHide()
  }

  private func scheduleHide() {
    hideTask?.cancel()
    let seconds = model.preferencesStore.controlsHideSeconds
    guard seconds > 0, !UIAccessibility.isVoiceOverRunning, !model.isScreenshotMode else { return }
    hideTask = Task {
      try? await Task.sleep(for: .seconds(Double(seconds)))
      guard !Task.isCancelled, engine.isPlaying, rating == nil, sending == nil, upNext == nil,
            actionsItem == nil, clipDraft == nil, !namingClip else { return }
      controlsVisible = false
    }
  }
}

/// One page: the ambient backdrop, then the poster and the video in the same box.
struct M3PlayerPage: View {
  let item: MaxMediaItem
  let isActive: Bool
  let engine: M3PlayerEngine
  let fill: Bool
  let size: CGSize

  private var showsVideo: Bool {
    isActive && !engine.isSimulated && engine.itemID == item.id && item.isVideo
  }

  var body: some View {
    ZStack {
      M3Poster(item: item)
        .frame(width: size.width, height: size.height)
        .clipped()
        .blur(radius: MaxTokens.Player.ambientBlur, opaque: true)
        .saturation(MaxTokens.Player.ambientSaturation)
        .overlay(Color.black.opacity(MaxTokens.Player.ambientDim))

      M3Poster(item: item)
        .aspectRatio(item.displayAspect, contentMode: fill ? .fill : .fit)
        .frame(width: size.width, height: size.height)
        .clipped()
        .opacity(showsVideo && engine.frameReady ? 0 : 1)

      if showsVideo {
        M3PlayerSurface(engine: engine, fill: fill)
          .frame(width: size.width, height: size.height)
          .opacity(engine.frameReady ? 1 : 0)
          .allowsHitTesting(false)
      }
    }
    .frame(width: size.width, height: size.height)
    .clipped()
    .animation(.easeOut(duration: 0.18), value: engine.frameReady)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: item.displayTitle))
  }
}

/// "Can't play this" with Retry and Close.
struct M3PlayerFailureCard: View {
  let onRetry: () -> Void
  let onClose: () -> Void

  var body: some View {
    VStack(spacing: 14) {
      Image(systemName: "exclamationmark.triangle")
        .font(.system(size: 30, weight: .semibold))
        .foregroundStyle(MaxTokens.Role.warning)
      VStack(spacing: 4) {
        Text("max3.player.failed")
          .font(.headline)
        Text("max3.player.failedDetail")
          .font(.subheadline)
          .foregroundStyle(.white.opacity(0.7))
          .multilineTextAlignment(.center)
      }
      HStack(spacing: 10) {
        Button(action: onClose) {
          Text("max3.close")
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .frame(height: 40)
        }
        .buttonStyle(.plain)
        .background(Color.white.opacity(0.14), in: Capsule())
        Button(action: onRetry) {
          Label("max3.player.retry", systemImage: "arrow.clockwise")
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .frame(height: 40)
        }
        .buttonStyle(.plain)
        .background(Color.white, in: Capsule())
        .foregroundStyle(.black)
      }
    }
    .foregroundStyle(.white)
    .padding(20)
    .frame(maxWidth: 320)
    .m3Glass(in: RoundedRectangle(cornerRadius: MaxTokens.Radius.panel, style: .continuous))
    .padding(24)
  }
}

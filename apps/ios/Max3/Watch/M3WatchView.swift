import AVFoundation
import SwiftUI

/// Watch: the vertical feed (Player 3 spec, docs/audits/PLAYER_AND_FAVORITES.md §3).
/// Every item is shown whole (aspect-fit) over an ambient blurred copy of the
/// same frame; double-tap or pinch toggles Fill for the whole feed. Paging is
/// keyed by id. Chrome respects the safe area; the media alone runs edge to edge.
struct M3WatchView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxRouter.self) private var router
  @Environment(\.scenePhase) private var scenePhase
  @State private var pool = M3FeedPlayerPool()
  @State private var activeID: String?
  @State private var fill = false
  @State private var rating: MaxMediaItem?
  @State private var sending: MaxMediaItem?

  private var items: [MaxMediaItem] {
    M3HomeData.recentlyAdded(model)
  }

  private var isActiveTab: Bool { router.selection == .place(.watch) }

  private var activeItem: MaxMediaItem? {
    items.first { $0.id == activeID }
  }

  var body: some View {
    ZStack(alignment: .top) {
      Color.black.ignoresSafeArea()
      if items.isEmpty {
        emptyState
      } else {
        // Only the media runs edge to edge; the chrome below respects the
        // safe area (and the tab bar) on its own.
        GeometryReader { proxy in
          let page = proxy.size
          ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
              ForEach(items) { item in
                M3FeedPage(
                  item: item,
                  isActive: item.id == activeID,
                  fill: $fill,
                  pool: pool,
                  pageSize: page
                )
                .frame(width: page.width, height: page.height)
                .id(item.id)
              }
            }
            .scrollTargetLayout()
          }
          .scrollTargetBehavior(.paging)
          .scrollPosition(id: $activeID)
          .scrollIndicators(.hidden)
          .defersSystemGestures(on: .bottom)
        }
        .ignoresSafeArea()
      }
      topBar
    }
    .overlay(alignment: .bottom) {
      if let item = activeItem {
        M3FeedChrome(
          item: item,
          fill: $fill,
          onRate: { rating = item },
          onSend: { sending = item }
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .id(item.id)
        .transition(.opacity)
      }
    }
    .animation(MaxTokens.Motion.tab, value: activeID)
    .toolbar(.hidden, for: .navigationBar)
    .environment(\.colorScheme, .dark)
    .onAppear {
      if activeID == nil { activeID = items.first?.id }
      syncPlayers()
    }
    .onChange(of: activeID) { _, _ in
      pool.resetPause()
      syncPlayers()
    }
    .onChange(of: items.map(\.id)) { _, ids in
      if activeID == nil || !ids.contains(activeID ?? "") { activeID = ids.first }
      syncPlayers()
    }
    .onChange(of: isActiveTab) { _, active in
      if active { syncPlayers() } else { pool.pauseAll() }
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active, isActiveTab { syncPlayers() } else { pool.pauseAll() }
    }
    .onChange(of: model.activePlayer?.id) { _, id in
      if id == nil, isActiveTab { syncPlayers() } else { pool.pauseAll() }
    }
    .onDisappear { pool.pauseAll() }
    .task {
      if model.libraryStore.catalogItems.isEmpty {
        await model.libraryStore.load(currentUserID: model.sessionStore.user?.id)
      }
      if router.wantsPlayerOnLaunch {
        router.wantsPlayerOnLaunch = false
        let videos = items.filter(\.isVideo)
        if let first = videos.first { model.openPlayer(for: first, in: videos) }
      }
    }
    .sheet(item: $rating) { item in
      M3RateSheet(item: item)
    }
    .sheet(item: $sending) { item in
      PlayerSendToChatSheet(item: item)
    }
  }

  private func syncPlayers() {
    guard isActiveTab, model.activePlayer == nil else {
      pool.pauseAll()
      return
    }
    let list = items
    guard let index = list.firstIndex(where: { $0.id == activeID }) else {
      pool.sync(window: [], active: nil, urlFor: { _ in nil })
      return
    }
    let window = Array(list[max(index - 1, 0)...min(index + 1, list.count - 1)])
    pool.sync(window: window, active: activeID, urlFor: playbackURL(for:))
  }

  /// Local download, then HLS, then the original (same order as the modal player).
  private func playbackURL(for item: MaxMediaItem) -> URL? {
    if let local = model.transferStore.localURL(for: item) { return local }
    guard !model.isDemoMode, model.networkMonitor.isOnline else { return nil }
    let base = MaxConfiguration.fromBundle().baseURL
    if let hls = item.hlsUrl { return hls.resolved(against: base) }
    return item.mediaUrl?.resolved(against: base)
  }

  /// Title leading; one trailing capsule (sound, avatar). Fill lives on
  /// double-tap / pinch and in the item's "…" menu.
  private var topBar: some View {
    HStack(spacing: 10) {
      Text("max3.place.watch")
        .font(.title2.weight(.bold))
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.4), radius: 6)
      Spacer(minLength: 8)
      HStack(spacing: 2) {
        Button {
          pool.isMuted.toggle()
        } label: {
          Image(systemName: pool.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
            .font(.system(size: 16, weight: .semibold))
            .frame(width: 40, height: 36)
            .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityLabel(Text(m3Key(pool.isMuted, "max3.watch.unmute", "max3.watch.mute")))
        M3AvatarButton()
          .padding(.trailing, 6)
      }
      .foregroundStyle(.white)
      .padding(.horizontal, 4)
      .m3GlassCapsule(interactive: true)
    }
    .padding(.horizontal, 16)
    .padding(.top, 6)
  }

  private var emptyState: some View {
    VStack(spacing: 10) {
      Image(systemName: "play.rectangle.on.rectangle")
        .font(.system(size: 38, weight: .light))
      Text("max3.watch.empty")
        .font(.headline)
    }
    .foregroundStyle(.white.opacity(0.8))
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

/// One page of the feed: ambient backdrop, then poster and video in the same
/// box (aspect-fit, or fill when the person asked for it).
struct M3FeedPage: View {
  let item: MaxMediaItem
  let isActive: Bool
  @Binding var fill: Bool
  let pool: M3FeedPlayerPool
  let pageSize: CGSize

  @Environment(MaxAppModel.self) private var model
  @State private var box = M3PlayerLayerBox()
  @State private var frameReady = false

  private var player: AVQueuePlayer? { pool.player(for: item.id) }
  private var isLandscape: Bool { item.displayAspect > 1.05 }

  var body: some View {
    ZStack {
      // Ambient backdrop: the same frame, blurred and dimmed, filling the page.
      M3Poster(item: item)
        .frame(width: pageSize.width, height: pageSize.height)
        .clipped()
        .blur(radius: MaxTokens.Player.ambientBlur, opaque: true)
        .saturation(MaxTokens.Player.ambientSaturation)
        .overlay(Color.black.opacity(MaxTokens.Player.ambientDim))

      // Poster and video share one box: no jump from poster to first frame.
      mediaBox

      if pool.isCurrentPaused, isActive, player != nil {
        Image(systemName: "play.fill")
          .font(.system(size: 54, weight: .semibold))
          .foregroundStyle(.white.opacity(0.85))
          .shadow(radius: 10)
          .transition(.opacity.combined(with: .scale(scale: 0.8)))
          .allowsHitTesting(false)
      }

      if isLandscape && !fill {
        Button {
          model.openPlayer(for: item)
        } label: {
          Label("max3.watch.fullscreen", systemImage: "rotate.right")
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .foregroundStyle(.white)
        .m3GlassCapsule(interactive: true)
        .offset(y: min(pageSize.width / item.displayAspect, pageSize.height) / 2 + 34)
      }
    }
    .frame(width: pageSize.width, height: pageSize.height)
    .m3ZoomSource(id: item.id)
    .contentShape(Rectangle())
    .onTapGesture(count: 2) {
      withAnimation(MaxTokens.Motion.selection) { fill.toggle() }
    }
    .onTapGesture {
      if player != nil {
        withAnimation(MaxTokens.Motion.hover) { pool.togglePause() }
      }
    }
    .simultaneousGesture(
      MagnifyGesture()
        .onEnded { value in
          if value.magnification > 1.12, !fill {
            withAnimation(MaxTokens.Motion.selection) { fill = true }
          } else if value.magnification < 0.9, fill {
            withAnimation(MaxTokens.Motion.selection) { fill = false }
          }
        }
    )
    .task(id: "\(item.id)-\(isActive)-\(player != nil)") {
      await watchReadiness()
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("ui_max3_watch_page_\(item.id)")
  }

  private var mediaBox: some View {
    ZStack {
      M3Poster(item: item)
        .aspectRatio(item.displayAspect, contentMode: fill ? .fill : .fit)
        .frame(width: pageSize.width, height: pageSize.height)
        .clipped()
        .opacity(frameReady ? 0 : 1)
      if let player {
        M3FeedVideoSurface(player: player, fill: fill, box: box)
          .frame(width: pageSize.width, height: pageSize.height)
          .opacity(frameReady ? 1 : 0)
          .allowsHitTesting(false)
      }
    }
    .animation(.easeOut(duration: 0.18), value: frameReady)
    .frame(width: pageSize.width, height: pageSize.height)
  }

  private func watchReadiness() async {
    guard player != nil else {
      frameReady = false
      return
    }
    while !Task.isCancelled {
      let layerReady = box.view?.isReadyForDisplay ?? false
      let time = player?.currentTime().seconds ?? 0
      if layerReady && (time > 0.02 || !isActive) {
        frameReady = true
        return
      }
      try? await Task.sleep(for: .milliseconds(80))
    }
  }
}

/// The active item's chrome: caption leading, the action column trailing.
/// Laid out in the safe area, so it never sits under the tab bar, the home
/// indicator or the display corners.
struct M3FeedChrome: View {
  let item: MaxMediaItem
  @Binding var fill: Bool
  let onRate: () -> Void
  let onSend: () -> Void

  @Environment(MaxAppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var heartPop = false

  var body: some View {
    HStack(alignment: .bottom, spacing: 16) {
      caption
      Spacer(minLength: 0)
      actionColumn
    }
  }

  private var caption: some View {
    VStack(alignment: .leading, spacing: 5) {
      if let name = item.uploader.name {
        HStack(spacing: 8) {
          M3Avatar(url: item.uploader.avatarUrl, name: name, size: 26)
          Text(verbatim: name)
            .font(.subheadline.weight(.semibold))
        }
      }
      HStack(spacing: 8) {
        Text(verbatim: item.displayTitle)
          .font(.headline)
          .lineLimit(2)
        M3SavedByAvatars(item: item, size: 20)
      }
      if let date = item.uploadedDate {
        Text(date, format: .relative(presentation: .named))
          .font(.caption)
          .opacity(0.75)
      }
    }
    .foregroundStyle(.white)
    .shadow(color: .black.opacity(0.45), radius: 6)
    .frame(maxWidth: 420, alignment: .leading)
  }

  private var actionColumn: some View {
    let isFavorite = model.favorites.isFavorite(item)
    return VStack(spacing: 4) {
      actionButton(
        symbol: isFavorite ? "heart.fill" : "heart",
        tint: isFavorite ? MaxTokens.Duo.partner : .white,
        labelKey: isFavorite ? "max3.saves.unsave" : "max3.saves.save"
      ) {
        model.favorites.toggle(item, meID: model.sessionStore.user?.id)
        if !isFavorite, !reduceMotion {
          heartPop.toggle()
        }
      }
      .symbolEffect(.bounce, value: heartPop)

      actionButton(symbol: "star", tint: .white, labelKey: "max3.duo.rate", action: onRate)
      actionButton(symbol: "paperplane", tint: .white, labelKey: "max3.watch.send", action: onSend)
      Menu {
        Button {
          model.openPlayer(for: item)
        } label: {
          Label("max3.watch.openPlayer", systemImage: "play.rectangle")
        }
        Button {
          withAnimation(MaxTokens.Motion.selection) { fill.toggle() }
        } label: {
          Label(m3Key(fill, "max3.watch.fit", "max3.watch.fill"), systemImage: "aspectratio")
        }
        Button {
          model.queuePlayNext(item)
        } label: {
          Label("max3.watch.playNext", systemImage: "text.line.first.and.arrowtriangle.forward")
        }
      } label: {
        Image(systemName: "ellipsis")
          .font(.system(size: 20, weight: .semibold))
          .foregroundStyle(.white)
          .frame(width: 46, height: 46)
          .contentShape(Rectangle())
      }
      .accessibilityLabel(Text("max3.more"))
    }
    .padding(.vertical, 4)
    .m3Glass(in: Capsule(style: .continuous))
  }

  private func actionButton(symbol: String, tint: Color, labelKey: LocalizedStringKey, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 21, weight: .semibold))
        .foregroundStyle(tint)
        .frame(width: 46, height: 46)
        .contentShape(Rectangle())
    }
    .buttonStyle(M3PressStyle(scale: 0.88))
    .accessibilityLabel(Text(labelKey))
  }
}


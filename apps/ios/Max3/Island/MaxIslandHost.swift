import SwiftUI
import UIKit

/// Where the island lives on this screen (docs/design/MOTION_REFERENCE.md 3.2).
///
/// - iPhone with a Dynamic Island (portrait): the pill rests EXACTLY on the
///   hardware island (same width, height and corner radius), widens sideways
///   into the compact pill with the glyph left of the camera and the value
///   right of it, and grows downward into the card.
/// - iPhone with a notch: the same grammar, hanging from the notch.
/// - iPad, home-button iPhones and landscape: a small pill centred in the
///   status-bar band, so it never lands on the large title or the toolbar.
struct M3IslandMetrics {
  enum Style { case hardware, band }

  let style: Style
  let rest: CGRect
  let restRadius: CGFloat
  let compact: CGRect
  let compactRadius: CGFloat
  let expanded: CGRect
  let expandedRadius: CGFloat
  /// The middle of the compact pill that the camera covers.
  let cutoutWidth: CGFloat
  /// Top padding inside the card, below the camera.
  let expandedContentTop: CGFloat

  init(size: CGSize, safeTop: CGFloat, isPhone: Bool) {
    let width = size.width
    let portrait = size.height >= size.width
    let cardWidth = min(width - 20, 380)
    if isPhone, portrait, safeTop >= 51 {
      // Dynamic Island: 126 x 37 pt, about 11 pt from the top (59 pt inset),
      // a little lower on the 62 pt inset models.
      let islandWidth: CGFloat = 126
      let islandHeight: CGFloat = 37
      let top = max(safeTop - 48, 10)
      style = .hardware
      rest = CGRect(x: (width - islandWidth) / 2, y: top, width: islandWidth, height: islandHeight)
      restRadius = islandHeight / 2
      let compactWidth = min(islandWidth + 2 * 58, width - 150)
      compact = CGRect(x: (width - compactWidth) / 2, y: top, width: compactWidth, height: islandHeight)
      compactRadius = islandHeight / 2
      expanded = CGRect(x: (width - cardWidth) / 2, y: top, width: cardWidth, height: 178)
      expandedRadius = 44
      cutoutWidth = islandWidth
      expandedContentTop = islandHeight + 8
    } else if isPhone, portrait, safeTop >= 40 {
      // Notch: about 160 x 31 pt at the very top.
      let notchWidth: CGFloat = 162
      let notchHeight: CGFloat = 32
      style = .hardware
      rest = CGRect(x: (width - notchWidth) / 2, y: -notchHeight, width: notchWidth, height: notchHeight)
      restRadius = 16
      let compactWidth = min(notchWidth + 2 * 52, width - 150)
      compact = CGRect(x: (width - compactWidth) / 2, y: 0, width: compactWidth, height: notchHeight)
      compactRadius = 16
      expanded = CGRect(x: (width - cardWidth) / 2, y: 0, width: cardWidth, height: 176)
      expandedRadius = 38
      cutoutWidth = notchWidth
      expandedContentTop = notchHeight + 4
    } else {
      // Status-bar band (iPad: 24 pt; the tab bar starts below it).
      let band = max(min(safeTop, 32), 20)
      let height = max(band - 2, 20)
      let compactWidth: CGFloat = min(220, width - 220)
      style = .band
      rest = CGRect(x: (width - 36) / 2, y: 0, width: 36, height: 10)
      restRadius = 5
      compact = CGRect(x: (width - compactWidth) / 2, y: max((band - height) / 2, 1), width: compactWidth, height: height)
      compactRadius = height / 2
      // iPad: top-centre, under the status bar AND under the floating tab
      // bar (about 50 pt tall), so the card never covers a tab. 420 at most.
      // (Narrow iPad windows put the tab bar at the bottom instead.)
      let tabBarOnTop = !isPhone && width >= 640
      let bandWidth = isPhone ? cardWidth : min(width - 40, 420)
      let top = tabBarOnTop ? band + 62 : max(band, 8)
      expanded = CGRect(x: (width - bandWidth) / 2, y: top, width: bandWidth, height: 132)
      expandedRadius = MaxTokens.Radius.island
      cutoutWidth = 0
      expandedContentTop = 16
    }
  }

  @MainActor
  static func windowSafeTop() -> CGFloat {
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first { $0.isKeyWindow }
    return window?.safeAreaInsets.top ?? 0
  }
}

/// The morphing black pill. Rest (the hardware shape, or a hidden sliver) to
/// compact to the card, on the `island` spring; content blur-swaps in after
/// the shape has mostly arrived. Tap to expand or collapse, swipe up to dismiss.
struct MaxIslandHost: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxIslandCenter.self) private var center
  @Environment(MaxRouter.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private enum Stage { case rest, compact, expanded }

  @State private var shown: MaxIslandActivity?
  @State private var stage: Stage = .rest
  @State private var collapseTask: Task<Void, Never>?
  /// The expanded card hugs its content (island recipe: 16-18 pt padding,
  /// actions 12 pt under the text), measured off screen.
  @State private var expandedHeight: CGFloat?

  var body: some View {
    GeometryReader { proxy in
      let metrics = M3IslandMetrics(
        size: proxy.size,
        safeTop: M3IslandMetrics.windowSafeTop(),
        isPhone: UIDevice.current.userInterfaceIdiom == .phone
      )
      ZStack(alignment: .topLeading) {
        if let activity = shown {
          // Off-screen measurement of the card's natural height.
          expandedContent(activity, metrics: metrics)
            .frame(width: metrics.expanded.width)
            .fixedSize(horizontal: false, vertical: true)
            .hidden()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
              expandedHeight = height
            }
            .offset(y: -2000)
          island(activity, metrics: metrics)
        }
      }
      .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
    }
    .ignoresSafeArea()
    // Like a system Live Activity: while the pill is out of the hardware
    // island, the status bar items beside it step aside instead of being
    // half covered by the pill.
    .statusBarHidden(hidesStatusBar)
    .animation(.easeOut(duration: 0.18), value: hidesStatusBar)
    .onChange(of: currentActivity, initial: true) { old, new in
      update(from: old, to: new)
    }
  }

  private var hidesStatusBar: Bool {
    shown != nil && stage != .rest
      && UIDevice.current.userInterfaceIdiom == .phone
      && M3IslandMetrics.windowSafeTop() >= 40
  }

  // MARK: Shape

  private func island(_ activity: MaxIslandActivity, metrics: M3IslandMetrics) -> some View {
    let rect: CGRect
    let radius: CGFloat
    switch stage {
    case .rest:
      rect = metrics.rest
      radius = metrics.restRadius
    case .compact:
      rect = metrics.compact
      radius = metrics.compactRadius
    case .expanded:
      var card = metrics.expanded
      if let expandedHeight { card.size.height = ceil(expandedHeight) }
      rect = card
      radius = min(metrics.expandedRadius, card.height / 2)
    }
    let hidden = stage == .rest && metrics.style == .band
    return RoundedRectangle(cornerRadius: radius, style: .continuous)
      .fill(Color.black)
      .overlay {
        ZStack {
          if stage == .compact {
            compactContent(activity, metrics: metrics)
              .transition(contentTransition)
          } else if stage == .expanded {
            expandedContent(activity, metrics: metrics)
              .transition(contentTransition)
          }
        }
        .frame(width: rect.width, height: rect.height, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
      }
      .frame(width: rect.width, height: rect.height)
      .shadow(color: .black.opacity(stage == .expanded ? 0.3 : 0), radius: 18, y: 8)
      .opacity(hidden ? 0 : 1)
      .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
      .onTapGesture { toggle() }
      .gesture(
        DragGesture(minimumDistance: 12).onEnded { value in
          if value.translation.height < -18 { dismiss() }
          else if value.translation.height > 18, stage == .compact { setStage(.expanded) }
        }
      )
      .offset(x: rect.minX, y: rect.minY)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(Text(verbatim: activity.title))
      .accessibilityAddTraits(.isButton)
      .accessibilityIdentifier(stage == .expanded ? "ui_max3_island_expanded" : "ui_max3_island")
  }

  private var contentTransition: AnyTransition {
    reduceMotion
      ? .opacity
      : .asymmetric(
          insertion: AnyTransition(.blurReplace).animation(MaxTokens.Motion.swapIn.delay(0.08)),
          removal: .opacity.animation(.easeOut(duration: 0.1))
        )
  }

  // MARK: Content

  @ViewBuilder
  private func compactContent(_ activity: MaxIslandActivity, metrics: M3IslandMetrics) -> some View {
    if metrics.style == .hardware {
      // Glyph left of the camera, value (or a short name) right of it.
      HStack(spacing: 0) {
        Image(systemName: activity.symbol)
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(activity.tint)
          .symbolEffect(.pulse, isActive: activity.kind == .upload || activity.kind == .download)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.leading, 14)
        Color.clear.frame(width: metrics.cutoutWidth)
        trailingValue(activity)
          .frame(maxWidth: .infinity, alignment: .trailing)
          .padding(.trailing, 14)
      }
      .frame(maxHeight: .infinity)
      .environment(\.layoutDirection, .leftToRight)
    } else {
      HStack(spacing: 7) {
        Image(systemName: activity.symbol)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(activity.tint)
        Text(verbatim: String(activity.compactTitle.prefix(18)))
          .font(.caption.weight(.semibold))
          .foregroundStyle(.white)
          .lineLimit(1)
        Spacer(minLength: 4)
        if let value = activity.compactValue {
          Text(verbatim: value)
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(activity.tint)
            .contentTransition(.numericText())
        }
      }
      .padding(.horizontal, 12)
      .frame(maxHeight: .infinity)
    }
  }

  @ViewBuilder
  private func trailingValue(_ activity: MaxIslandActivity) -> some View {
    if let value = activity.compactValue {
      Text(verbatim: value)
        .font(.footnote.weight(.bold).monospacedDigit())
        .foregroundStyle(activity.tint)
        .contentTransition(.numericText())
    } else {
      Text(verbatim: String(activity.compactTitle.prefix(8)))
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white)
        .lineLimit(1)
    }
  }

  private func expandedContent(_ activity: MaxIslandActivity, metrics: M3IslandMetrics) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 12) {
        Image(systemName: activity.symbol)
          .font(.system(size: 21, weight: .semibold))
          .foregroundStyle(activity.tint)
          .frame(width: 42, height: 42)
          .background(activity.tint.opacity(0.18), in: Circle())
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: activity.title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .lineLimit(2)
          Text(verbatim: activity.detail)
            .font(.caption)
            .foregroundStyle(.white.opacity(0.65))
            .lineLimit(1)
        }
        Spacer(minLength: 0)
      }
      if let progress = activity.progress {
        ProgressView(value: progress)
          .tint(activity.tint)
      }
      HStack(spacing: 8) {
        if activity.kind == .partner || activity.kind == .request {
          cardButton("max3.island.openDuo", symbol: "person.2.fill") {
            setStage(.compact)
            router.open(.duo)
          }
        } else if activity.kind == .upload || activity.kind == .download {
          cardButton("max3.island.openTransfers", symbol: "arrow.up.arrow.down") {
            setStage(.compact)
            model.openTransfers()
          }
        }
        Button {
          dismiss()
        } label: {
          Image(systemName: "xmark")
            .font(.footnote.weight(.bold))
            .frame(width: 36, height: 36)
            .background(Color.white.opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .accessibilityLabel(Text("max3.close"))
      }
    }
    .padding(.horizontal, 18)
    .padding(.top, metrics.expandedContentTop)
    .padding(.bottom, 16)
    .frame(maxWidth: .infinity, alignment: .topLeading)
  }

  private func cardButton(_ key: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Label(key, systemImage: symbol)
        .font(.footnote.weight(.semibold))
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .background(Color.white.opacity(0.14), in: Capsule())
    }
    .buttonStyle(.plain)
    .foregroundStyle(.white)
  }

  // MARK: State

  private var currentActivity: MaxIslandActivity? {
    if let transfer = model.transferStore.activeRecords.first {
      let progress = transfer.progress ?? 0
      let percent = Int((progress * 100).rounded())
      let isUpload = transfer.kind == .upload
      return MaxIslandActivity(
        id: "transfer-\(transfer.id.uuidString)",
        kind: isUpload ? .upload : .download,
        symbol: isUpload ? "arrow.up.circle.fill" : "arrow.down.circle.fill",
        tint: isUpload ? MaxTokens.Duo.me : MaxTokens.Role.success,
        compactTitle: isUpload ? String(localized: "max3.island.uploading") : String(localized: "max3.island.downloading"),
        compactValue: "\(percent)%",
        title: transfer.displayName,
        detail: isUpload ? String(localized: "max3.island.uploadDetail") : String(localized: "max3.island.downloadDetail"),
        progress: progress
      )
    }
    if let posted = center.posted { return posted }
    if let playing = model.miniPlayerStore.item, model.miniPlayerStore.playing {
      return MaxIslandActivity(
        id: "playing-\(playing.id)",
        kind: .nowPlaying,
        symbol: "waveform",
        tint: MaxTokens.Brand.lavender,
        compactTitle: String(localized: "max3.island.nowPlaying"),
        compactValue: nil,
        title: playing.displayTitle,
        detail: String(localized: "max3.island.nowPlaying"),
        mediaID: playing.id
      )
    }
    return nil
  }

  private func update(from old: MaxIslandActivity?, to new: MaxIslandActivity?) {
    if let new, new.id == shown?.id {
      // Same activity, fresh values (progress): no morph.
      shown = new
      return
    }
    if let new {
      let expand = center.expandNext
      center.expandNext = false
      var transaction = Transaction()
      transaction.disablesAnimations = true
      withTransaction(transaction) {
        shown = new
        stage = .rest
      }
      Task {
        try? await Task.sleep(for: .milliseconds(40))
        guard shown?.id == new.id else { return }
        setStage(expand ? .expanded : .compact)
      }
    } else if shown != nil {
      let leaving = shown?.id
      setStage(.rest, animation: reduceMotion ? .easeInOut(duration: 0.2) : MaxTokens.Motion.snappy)
      Task {
        try? await Task.sleep(for: .milliseconds(420))
        if shown?.id == leaving, currentActivity == nil { shown = nil }
      }
    }
  }

  private func toggle() {
    setStage(stage == .expanded ? .compact : .expanded)
  }

  private func dismiss() {
    center.dismissPosted()
    setStage(.rest, animation: reduceMotion ? .easeInOut(duration: 0.2) : .easeOut(duration: 0.13))
  }

  private func setStage(_ next: Stage, animation: Animation? = nil) {
    withAnimation(animation ?? (reduceMotion ? .easeInOut(duration: 0.2) : MaxTokens.Motion.island)) {
      stage = next
    }
    collapseTask?.cancel()
    if next == .expanded, !model.isScreenshotMode {
      collapseTask = Task {
        try? await Task.sleep(for: .seconds(8))
        guard !Task.isCancelled, stage == .expanded else { return }
        setStage(.compact)
      }
    }
  }
}

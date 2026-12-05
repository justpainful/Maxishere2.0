import SwiftUI

/// The player's chrome, in the spirit of the TV app: a close button and the
/// picture controls up top, bare transport symbols in the middle, and at the
/// bottom the title, a thin full-width timeline with times under it, and one
/// row of glass buttons (heart, score, send, ask | speed, rotate).
/// Same inputs as the Max 3 chrome, so the player's logic is untouched.
struct MxPlayerChrome: View {
  let item: MaxMediaItem
  let engine: M3PlayerEngine
  let landscape: Bool
  let compactHeight: Bool
  let heartPop: Int
  let canAsk: Bool
  let hasAsked: Bool
  let upNext: MaxMediaItem?
  let room: WatchRoomStore?
  let transportLocked: Bool
  let clipDraft: PlayerClipDraft?
  let clipRange: PlayerClipRange?
  let onClose: () -> Void
  let onMore: () -> Void
  let onHeart: () -> Void
  let onRate: () -> Void
  let onSend: () -> Void
  let onAsk: () -> Void
  let onRotate: () -> Void
  let onPlayUpNext: () -> Void
  let onCancelUpNext: () -> Void
  let onInteract: () -> Void
  let onTogglePlay: () -> Void
  let onSkip: (Double) -> Void
  let onSeek: (Double) -> Void
  let onSetRate: (Float) -> Void
  let onStampClip: (PlayerClipPoint) -> Void
  let onSaveClip: () -> Void
  let onCancelClip: () -> Void
  let onToggleClipLoop: () -> Void
  let onExitClip: () -> Void

  @Environment(MaxAppModel.self) private var model

  private var edge: CGFloat { compactHeight ? 14 : 20 }

  var body: some View {
    VStack(spacing: 0) {
      topBar
      if let room {
        M3RoomCapsule(store: room, action: onMore)
          .padding(.top, 10)
          .transition(.move(edge: .top).combined(with: .opacity))
      }
      Spacer(minLength: 12)
      // The failure card takes the centre when playback failed.
      if item.isVideo, !engine.failed {
        transport
      }
      Spacer(minLength: 12)
      VStack(alignment: .leading, spacing: compactHeight ? 10 : 14) {
        if let upNext {
          upNextCard(upNext)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        if let clipRange, clipDraft == nil {
          M3ClipRangeCapsule(range: clipRange, onToggleLoop: onToggleClipLoop, onExit: onExitClip)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        titleBlock
        if item.isVideo {
          MxScrubber(engine: engine, onInteract: onInteract, onSeek: onSeek,
                     isLocked: transportLocked, clipDraft: clipDraft, clipRange: clipRange)
        }
        if let clipDraft {
          M3ClipBar(draft: clipDraft, onStamp: onStampClip, onSave: onSaveClip, onCancel: onCancelClip)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
          actionRow
        }
      }
      .frame(maxWidth: landscape ? 760 : .infinity, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .padding(.horizontal, edge)
    .padding(.top, compactHeight ? 6 : 4)
    .padding(.bottom, compactHeight ? 8 : 12)
    .foregroundStyle(.white)
    .background(alignment: .top) {
      LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom)
        .frame(height: 170)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
    .background(alignment: .bottom) {
      LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
        .frame(height: compactHeight ? 230 : 320)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
    .animation(.smooth(duration: 0.3), value: upNext?.id)
    .animation(.smooth(duration: 0.3), value: clipDraft == nil)
    .animation(.smooth(duration: 0.3), value: clipRange?.clipID)
    .animation(.smooth(duration: 0.3), value: room == nil)
  }

  // MARK: Top

  private var topBar: some View {
    HStack(spacing: 10) {
      circleButton("xmark", label: "mx.action.close", action: onClose)
        .accessibilityIdentifier("ui_max3_player_close")
      Spacer(minLength: 0)
      if item.isVideo {
        HStack(spacing: 0) {
          if engine.canPictureInPicture {
            Button {
              engine.togglePictureInPicture()
              onInteract()
            } label: {
              Image(systemName: engine.isPictureInPictureActive ? "pip.exit" : "pip.enter")
                .font(.system(size: 17, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("max3.player.pip"))
          }
          M3RoutePicker()
            .frame(width: 44, height: 44)
            .accessibilityLabel(Text("max3.player.airplay"))
        }
        .padding(.horizontal, 2)
        .glassEffect(.regular.interactive(), in: Capsule())
      }
      circleButton("ellipsis", label: "max3.more", action: onMore)
        .accessibilityIdentifier("ui_max3_player_more")
    }
  }

  // MARK: Centre

  private var transport: some View {
    HStack(spacing: compactHeight ? 40 : 56) {
      Button {
        onSkip(-10)
      } label: {
        Image(systemName: "gobackward.10")
          .font(.system(size: compactHeight ? 26 : 30, weight: .regular))
          .frame(width: 60, height: 60)
          .contentShape(Circle())
      }
      .accessibilityLabel(Text("max3.player.back10"))

      Button {
        onTogglePlay()
      } label: {
        ZStack {
          if engine.isBuffering {
            ProgressView()
              .controlSize(.large)
              .tint(.white)
          } else {
            Image(systemName: playSymbol)
              .font(.system(size: compactHeight ? 44 : 54, weight: .regular))
              .contentTransition(.symbolEffect(.replace.downUp))
          }
        }
        .frame(width: 84, height: 84)
        .contentShape(Circle())
      }
      .accessibilityLabel(Text(playLabel))
      .accessibilityIdentifier("ui_max3_player_play")

      Button {
        onSkip(10)
      } label: {
        Image(systemName: "goforward.10")
          .font(.system(size: compactHeight ? 26 : 30, weight: .regular))
          .frame(width: 60, height: 60)
          .contentShape(Circle())
      }
      .accessibilityLabel(Text("max3.player.forward10"))
    }
    .buttonStyle(MxPressStyle())
    .symbolRenderingMode(.hierarchical)
    .shadow(color: .black.opacity(0.35), radius: 12)
    .opacity(transportLocked ? 0.5 : 1)
    // Back stays on the left in every language, like the timeline.
    .environment(\.layoutDirection, .leftToRight)
  }

  private var playSymbol: String {
    if engine.isFinished { return "arrow.counterclockwise" }
    return engine.isPlaying ? "pause.fill" : "play.fill"
  }

  private var playLabel: LocalizedStringKey {
    if engine.isFinished { return "max3.player.replay" }
    return engine.isPlaying ? "max3.player.pause" : "max3.player.play"
  }

  // MARK: Bottom

  private var titleBlock: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(verbatim: item.displayTitle)
        .font(compactHeight ? .title3.weight(.bold) : .title2.weight(.bold))
        .lineLimit(2)
      if !item.mxDetail.isEmpty {
        Text(verbatim: item.mxDetail)
          .font(.subheadline)
          .foregroundStyle(.white.opacity(0.72))
          .lineLimit(1)
      }
    }
    .shadow(color: .black.opacity(0.35), radius: 8)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var actionRow: some View {
    let isFavorite = model.favorites.isFavorite(item)
    return GlassEffectContainer(spacing: 10) {
      HStack(spacing: 10) {
        Button(action: onHeart) {
          Image(systemName: isFavorite ? "heart.fill" : "heart")
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(isFavorite ? Mx.partner : .white)
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.bounce, value: heartPop)
            .frame(width: 46, height: 46)
            .contentShape(Circle())
        }
        .buttonStyle(MxPressStyle())
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel(Text(m3Key(isFavorite, "mx.action.unheart", "mx.action.heart")))
        .accessibilityIdentifier("ui_max3_player_heart")

        Button(action: onRate) {
          rateLabel
            .frame(minHeight: 46)
            .padding(.horizontal, 14)
            .contentShape(Capsule())
        }
        .buttonStyle(MxPressStyle())
        .glassEffect(.regular.interactive(), in: Capsule())
        .accessibilityIdentifier("ui_max3_player_rate")

        circleButton("paperplane", label: "max3.watch.send", action: onSend)

        if canAsk || hasAsked {
          Button(action: onAsk) {
            Image(systemName: hasAsked ? "bell.badge.fill" : "bell")
              .font(.system(size: 18, weight: .semibold))
              .foregroundStyle(hasAsked ? Mx.partner : .white)
              .contentTransition(.symbolEffect(.replace))
              .frame(width: 46, height: 46)
              .contentShape(Circle())
          }
          .buttonStyle(MxPressStyle())
          .glassEffect(.regular.interactive(), in: Circle())
          .accessibilityLabel(Text(m3Key(hasAsked, "max3.duo.asked", "max3.player.askPartner")))
        }

        Spacer(minLength: 0)

        if item.isVideo {
          Menu {
            Picker(selection: Binding(
              get: { engine.rate },
              set: { onSetRate($0) }
            )) {
              ForEach(M3PlayerSpeeds.all, id: \.self) { speed in
                Text(verbatim: M3PlayerSpeeds.label(speed)).tag(speed)
              }
            } label: {
              Text("max3.player.speed")
            }
          } label: {
            Text(verbatim: M3PlayerSpeeds.label(engine.rate))
              .font(.subheadline.weight(.semibold).monospacedDigit())
              .frame(width: 46, height: 46)
              .contentShape(Circle())
          }
          .glassEffect(.regular.interactive(), in: Circle())
          .accessibilityLabel(Text("max3.player.speed"))
        }
        if M3Orientation.isPhone {
          circleButton(landscape ? "rectangle.portrait.rotate" : "rectangle.landscape.rotate",
                       label: m3Key(landscape, "max3.player.portrait", "max3.player.landscape"),
                       action: onRotate)
        }
      }
    }
  }

  /// Your score once you have rated (and your partner's beside it); before
  /// that "Rate", with a dot when your partner has rated (hidden until you do).
  @ViewBuilder
  private var rateLabel: some View {
    let meID = model.sessionStore.user?.id
    let subjects = model.ratingStore.subjects(for: item.id)
    let mine = subjects.first { $0.user.id == meID }
    let theirs = subjects.first { $0.user.id != meID }
    if let score = mine?.score {
      HStack(spacing: 5) {
        MxScorePill(score: score, who: mine?.user.displayName)
        if let partnerScore = theirs?.score {
          MxScorePill(score: partnerScore, who: theirs?.user.displayName)
        }
      }
    } else {
      HStack(spacing: 6) {
        Image(systemName: "star")
          .font(.system(size: 17, weight: .semibold))
        Text("mx.action.rate")
          .font(.subheadline.weight(.semibold))
        if theirs?.score != nil {
          Circle()
            .fill(Mx.partner)
            .frame(width: 7, height: 7)
        }
      }
    }
  }

  private func circleButton(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 17, weight: .semibold))
        .frame(width: 46, height: 46)
        .contentShape(Circle())
    }
    .buttonStyle(MxPressStyle())
    .glassEffect(.regular.interactive(), in: Circle())
    .accessibilityLabel(Text(label))
  }

  private func upNextCard(_ next: MaxMediaItem) -> some View {
    HStack(spacing: 12) {
      MxPoster(item: next, aspect: 16.0 / 9.0, cornerRadius: 8)
        .frame(width: 84)
      VStack(alignment: .leading, spacing: 1) {
        Text("max3.player.upNext")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.white.opacity(0.7))
        Text(verbatim: next.displayTitle)
          .font(.subheadline.weight(.semibold))
          .lineLimit(1)
      }
      Spacer(minLength: 8)
      Button(action: onCancelUpNext) {
        Image(systemName: "xmark")
          .font(.footnote.weight(.bold))
          .frame(width: 34, height: 34)
          .background(Color.white.opacity(0.14), in: Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("mx.action.cancel"))
      Button(action: onPlayUpNext) {
        Image(systemName: "play.fill")
          .font(.footnote.weight(.bold))
          .foregroundStyle(.black)
          .frame(width: 34, height: 34)
          .background(Color.white, in: Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("max3.player.playNow"))
    }
    .padding(8)
    .frame(maxWidth: 440)
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }
}

/// Press feedback: a quick shrink, released with a spring.
struct MxPressStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.88 : 1)
      .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
  }
}

/// The TV timeline: a thin full-width track that thickens while you drag,
/// with the elapsed and remaining time underneath. Left to right everywhere.
struct MxScrubber: View {
  let engine: M3PlayerEngine
  let onInteract: () -> Void
  var onSeek: ((Double) -> Void)? = nil
  var isLocked = false
  var clipDraft: PlayerClipDraft? = nil
  var clipRange: PlayerClipRange? = nil

  @State private var dragValue: Double?

  private var shown: Double { dragValue ?? engine.position }

  var body: some View {
    VStack(spacing: 6) {
      GeometryReader { proxy in
        let width = proxy.size.width
        let fraction = engine.duration > 0 ? min(max(shown / engine.duration, 0), 1) : 0
        let dragging = dragValue != nil
        ZStack(alignment: .leading) {
          Capsule().fill(.white.opacity(0.28))
          if let band = band, engine.duration > 0 {
            let start = min(max(band.lowerBound / engine.duration, 0), 1)
            let end = min(max(band.upperBound / engine.duration, 0), 1)
            Capsule()
              .fill(Mx.lavender.opacity(0.9))
              .frame(width: max(width * (end - start), 3))
              .offset(x: width * start)
          }
          Capsule().fill(.white)
            .frame(width: max(width * fraction, dragging ? 10 : 6))
        }
        .frame(height: dragging ? 12 : 6)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .gesture(
          DragGesture(minimumDistance: 0)
            .onChanged { drag in
              guard engine.duration > 0 else { return }
              engine.isScrubbing = true
              dragValue = min(max(drag.location.x / max(width, 1), 0), 1) * engine.duration
              onInteract()
            }
            .onEnded { _ in
              if let dragValue {
                if let onSeek { onSeek(dragValue) } else { engine.seek(to: dragValue) }
              }
              dragValue = nil
              engine.isScrubbing = false
              onInteract()
            }
        )
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: dragging)
        .allowsHitTesting(!isLocked)
      }
      .frame(height: 22)

      HStack {
        Text(verbatim: M3Time.format(shown))
        Spacer()
        Text(verbatim: "-" + M3Time.format(max(engine.duration - shown, 0)))
      }
      .font(.caption.weight(.medium).monospacedDigit())
      .foregroundStyle(.white.opacity(0.75))
    }
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("max3.player.position"))
    .accessibilityValue(Text(verbatim: "\(M3Time.format(engine.position)) / \(M3Time.format(engine.duration))"))
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: engine.skip(by: 10)
      case .decrement: engine.skip(by: -10)
      @unknown default: break
      }
    }
  }

  private var band: ClosedRange<Double>? {
    if let clipDraft, let a = clipDraft.a {
      let b = clipDraft.b ?? (dragValue ?? engine.position)
      return min(a, b)...max(a, b)
    }
    if let clipRange { return clipRange.start...clipRange.end }
    return nil
  }
}

/// "Can't play this", with the reason in plain words, Retry and Close.
struct MxPlayerFailureCard: View {
  let failure: MxPlaybackFailure?
  let onRetry: () -> Void
  let onClose: () -> Void

  var body: some View {
    let failure = failure ?? .unknown("")
    VStack(spacing: 16) {
      Image(systemName: failure.symbol)
        .font(.system(size: 34, weight: .regular))
        .symbolRenderingMode(.hierarchical)
      VStack(spacing: 6) {
        Text(failure.titleKey)
          .font(.title3.weight(.bold))
        Text(failure.detailKey)
          .font(.subheadline)
          .foregroundStyle(.white.opacity(0.75))
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
        if let code = failure.code {
          Text(verbatim: code)
            .font(.caption.monospaced())
            .foregroundStyle(.white.opacity(0.5))
            .textSelection(.enabled)
        }
      }
      HStack(spacing: 10) {
        Button(action: onClose) {
          Text("mx.action.close")
            .font(.headline)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        Button(action: onRetry) {
          Label("mx.action.retry", systemImage: "arrow.clockwise")
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .foregroundStyle(.black)
        }
        .buttonStyle(.glassProminent)
        .tint(.white)
      }
      .controlSize(.large)
    }
    .foregroundStyle(.white)
    .padding(22)
    .frame(maxWidth: 340)
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    .accessibilityIdentifier("ui_mx_player_failure")
  }
}

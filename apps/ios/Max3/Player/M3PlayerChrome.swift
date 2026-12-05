import SwiftUI

/// The player's Liquid Glass chrome. Related buttons share one capsule:
/// top: close, then title, then [PiP, AirPlay, More]; centre: [-10, play, +10];
/// bottom: the scrubber with times, then [heart, rate, send, ask] and
/// [speed, rotate]. Everything sits in the safe area. "…" opens the actions
/// sheet; in a Watch Together room a capsule under the top bar shows it, and
/// the transport goes through the room (onTogglePlay / onSkip / onSeek).
struct M3PlayerChrome: View {
  let item: MaxMediaItem
  let engine: M3PlayerEngine
  let landscape: Bool
  let compactHeight: Bool
  let heartPop: Int
  let canAsk: Bool
  let hasAsked: Bool
  let upNext: MaxMediaItem?
  /// The live room, when there is one.
  let room: WatchRoomStore?
  /// A viewer without control: transport taps ask instead of acting.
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

  private var edge: CGFloat { compactHeight ? 12 : 16 }

  var body: some View {
    VStack(spacing: 0) {
      topBar
      if let room {
        M3RoomCapsule(store: room, action: onMore)
          .padding(.top, 10)
          .transition(.move(edge: .top).combined(with: .opacity))
      }
      Spacer(minLength: 12)
      if item.isVideo {
        transport
      }
      Spacer(minLength: 12)
      VStack(spacing: compactHeight ? 8 : 12) {
        if let upNext {
          upNextCapsule(upNext)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        if let clipRange, clipDraft == nil {
          M3ClipRangeCapsule(range: clipRange, onToggleLoop: onToggleClipLoop, onExit: onExitClip)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        if item.isVideo {
          M3Scrubber(engine: engine, onInteract: onInteract, onSeek: onSeek,
                     isLocked: transportLocked, clipDraft: clipDraft, clipRange: clipRange)
        }
        if let clipDraft {
          M3ClipBar(draft: clipDraft, onStamp: onStampClip, onSave: onSaveClip, onCancel: onCancelClip)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
          actionRow
        }
      }
    }
    .padding(.horizontal, edge)
    .padding(.top, compactHeight ? 6 : 4)
    .padding(.bottom, compactHeight ? 6 : 10)
    .foregroundStyle(.white)
    .background(alignment: .top) {
      LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom)
        .frame(height: 160)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
    .background(alignment: .bottom) {
      LinearGradient(colors: [.clear, .black.opacity(0.5)], startPoint: .top, endPoint: .bottom)
        .frame(height: 240)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
    .animation(MaxTokens.Motion.morph, value: upNext?.id)
    .animation(MaxTokens.Motion.morph, value: clipDraft == nil)
    .animation(MaxTokens.Motion.morph, value: clipRange?.clipID)
    .animation(MaxTokens.Motion.morph, value: room == nil)
  }

  // MARK: Top

  private var topBar: some View {
    HStack(spacing: 12) {
      Button(action: onClose) {
        Image(systemName: "xmark")
          .font(.system(size: 17, weight: .semibold))
          .frame(width: 44, height: 44)
          .contentShape(Circle())
      }
      .buttonStyle(M3PressStyle(scale: 0.9))
      .m3Glass(in: Circle(), interactive: true)
      .accessibilityLabel(Text("max3.close"))
      .accessibilityIdentifier("ui_max3_player_close")

      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
          Text(verbatim: item.displayTitle)
            .font(.headline)
            .lineLimit(1)
          M3SavedByAvatars(item: item, size: 18, onMedia: false)
        }
        if !compactHeight, let subtitle {
          Text(verbatim: subtitle)
            .font(.caption)
            .foregroundStyle(.white.opacity(0.7))
            .lineLimit(1)
        }
      }
      .shadow(color: .black.opacity(0.4), radius: 6)
      .frame(maxWidth: .infinity, alignment: .leading)

      HStack(spacing: 0) {
        if engine.canPictureInPicture, item.isVideo {
          Button {
            engine.togglePictureInPicture()
            onInteract()
          } label: {
            Image(systemName: engine.isPictureInPictureActive ? "pip.exit" : "pip.enter")
              .font(.system(size: 17, weight: .medium))
              .frame(width: 42, height: 44)
              .contentShape(Rectangle())
          }
          .accessibilityLabel(Text("max3.player.pip"))
        }
        if item.isVideo {
          M3RoutePicker()
            .frame(width: 42, height: 44)
            .accessibilityLabel(Text("max3.player.airplay"))
        }
        moreMenu
      }
      .padding(.horizontal, 4)
      .m3GlassCapsule(interactive: true)
    }
  }

  private var subtitle: String? {
    var parts: [String] = []
    if let name = item.uploader.name { parts.append(name) }
    if let date = item.uploadedDate {
      parts.append(date.formatted(.relative(presentation: .named)))
    }
    return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
  }

  private var moreMenu: some View {
    Button(action: onMore) {
      Image(systemName: "ellipsis")
        .font(.system(size: 17, weight: .semibold))
        .frame(width: 42, height: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(M3PressStyle(scale: 0.9))
    .accessibilityLabel(Text("max3.more"))
    .accessibilityIdentifier("ui_max3_player_more")
  }

  // MARK: Centre

  private var transport: some View {
    HStack(spacing: compactHeight ? 18 : 26) {
      Button {
        onSkip(-10)
      } label: {
        Image(systemName: "gobackward.10")
          .font(.system(size: 24, weight: .medium))
          .frame(width: 52, height: 52)
          .contentShape(Circle())
      }
      .buttonStyle(M3PressStyle(scale: 0.88))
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
              .font(.system(size: 34, weight: .semibold))
              .contentTransition(.symbolEffect(.replace.downUp))
          }
        }
        .frame(width: 68, height: 68)
        .contentShape(Circle())
      }
      .buttonStyle(M3PressStyle(scale: 0.9))
      .accessibilityLabel(Text(playLabel))
      .accessibilityIdentifier("ui_max3_player_play")

      Button {
        onSkip(10)
      } label: {
        Image(systemName: "goforward.10")
          .font(.system(size: 24, weight: .medium))
          .frame(width: 52, height: 52)
          .contentShape(Circle())
      }
      .buttonStyle(M3PressStyle(scale: 0.88))
      .accessibilityLabel(Text("max3.player.forward10"))
    }
    .padding(.horizontal, 10)
    .opacity(transportLocked ? 0.55 : 1)
    .m3GlassCapsule(interactive: true)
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

  private var actionRow: some View {
    HStack(spacing: 10) {
      duoCapsule
      Spacer(minLength: 0)
      utilityCapsule
    }
  }

  private var duoCapsule: some View {
    let isFavorite = model.favorites.isFavorite(item)
    return HStack(spacing: 0) {
      Button(action: onHeart) {
        Image(systemName: isFavorite ? "heart.fill" : "heart")
          .font(.system(size: 20, weight: .semibold))
          .foregroundStyle(isFavorite ? MaxTokens.Duo.partner : .white)
          .contentTransition(.symbolEffect(.replace))
          .symbolEffect(.bounce, value: heartPop)
          .frame(width: 46, height: 46)
          .contentShape(Rectangle())
      }
      .buttonStyle(M3PressStyle(scale: 0.88))
      .accessibilityLabel(Text(m3Key(isFavorite, "max3.saves.unsave", "max3.saves.save")))
      .accessibilityIdentifier("ui_max3_player_heart")

      Button(action: onRate) {
        rateLabel
          .frame(minWidth: 46, minHeight: 46)
          .contentShape(Rectangle())
      }
      .buttonStyle(M3PressStyle(scale: 0.9))
      .accessibilityLabel(Text("max3.duo.rate"))
      .accessibilityIdentifier("ui_max3_player_rate")

      Button(action: onSend) {
        Image(systemName: "paperplane")
          .font(.system(size: 19, weight: .semibold))
          .frame(width: 46, height: 46)
          .contentShape(Rectangle())
      }
      .buttonStyle(M3PressStyle(scale: 0.88))
      .accessibilityLabel(Text("max3.watch.send"))

      if canAsk || hasAsked {
        Button(action: onAsk) {
          Image(systemName: hasAsked ? "checkmark.bubble" : "star.bubble")
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(hasAsked ? MaxTokens.Duo.partner : .white)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 46, height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(M3PressStyle(scale: 0.88))
        .accessibilityLabel(Text(m3Key(hasAsked, "max3.duo.asked", "max3.player.askPartner")))
      }
    }
    .padding(.horizontal, 4)
    .m3GlassCapsule(interactive: true)
  }

  /// Your score once you have rated (and then your partner's beside it);
  /// before that a star, with a pink dot when your partner has already rated
  /// (their score stays hidden until you rate).
  @ViewBuilder
  private var rateLabel: some View {
    let meID = model.sessionStore.user?.id
    let subjects = model.ratingStore.subjects(for: item.id)
    let mine = subjects.first { $0.user.id == meID }?.score
    let theirs = subjects.first { $0.user.id != meID }?.score
    if let mine {
      HStack(spacing: -6) {
        M3ScoreBadge(score: mine, tint: MaxTokens.Duo.me, size: 28)
        if let theirs {
          M3ScoreBadge(score: theirs, tint: MaxTokens.Duo.partner, size: 28)
        }
      }
      .padding(.horizontal, 6)
    } else {
      Image(systemName: "star")
        .font(.system(size: 20, weight: .semibold))
        .overlay(alignment: .topTrailing) {
          if theirs != nil {
            Circle()
              .fill(MaxTokens.Duo.partner)
              .frame(width: 8, height: 8)
              .offset(x: 4, y: -2)
          }
        }
    }
  }

  private var utilityCapsule: some View {
    HStack(spacing: 0) {
      if item.isVideo {
        Menu {
          Picker(selection: Binding(
            get: { engine.rate },
            set: { value in
              onSetRate(value)
            }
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
            .frame(minWidth: 46, minHeight: 46)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("max3.player.speed"))
      }
      if M3Orientation.isPhone {
        Button(action: onRotate) {
          Image(systemName: landscape ? "rotate.left" : "rotate.right")
            .font(.system(size: 19, weight: .medium))
            .frame(width: 46, height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(M3PressStyle(scale: 0.88))
        .accessibilityLabel(Text(m3Key(landscape, "max3.player.portrait", "max3.player.landscape")))
      }
    }
    .padding(.horizontal, 4)
    .m3GlassCapsule(interactive: true)
  }

  private func upNextCapsule(_ next: MaxMediaItem) -> some View {
    HStack(spacing: 10) {
      M3Poster(item: next)
        .frame(width: 34, height: 34)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      VStack(alignment: .leading, spacing: 1) {
        Text("max3.player.upNext")
          .font(.caption)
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
      .accessibilityLabel(Text("max3.cancel"))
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
    .padding(.leading, 8)
    .padding(.trailing, 6)
    .padding(.vertical, 6)
    .frame(maxWidth: 420)
    .m3GlassCapsule(interactive: true)
  }
}

enum M3PlayerSpeeds {
  static let all: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 2]

  static func label(_ speed: Float) -> String {
    let value = Double(speed)
    let text = value == value.rounded() ? String(Int(value)) : String(format: "%g", value)
    return text + "\u{00D7}"
  }
}

/// A thin scrubber with the elapsed and remaining time, in one glass capsule.
/// Timelines run left to right in both languages.
struct M3Scrubber: View {
  let engine: M3PlayerEngine
  let onInteract: () -> Void
  /// Where a finished drag lands (the room, or the engine by default).
  var onSeek: ((Double) -> Void)? = nil
  /// A Watch Together viewer without control cannot scrub.
  var isLocked = false
  /// The clip being made / played, drawn as a band on the track.
  var clipDraft: PlayerClipDraft? = nil
  var clipRange: PlayerClipRange? = nil

  @State private var dragValue: Double?

  private var shown: Double { dragValue ?? engine.position }

  var body: some View {
    HStack(spacing: 12) {
      Text(verbatim: M3Time.format(shown))
        .font(.caption.weight(.semibold).monospacedDigit())
        .frame(minWidth: 40, alignment: .leading)
      GeometryReader { proxy in
        let width = proxy.size.width
        let fraction = engine.duration > 0 ? min(max(shown / engine.duration, 0), 1) : 0
        let knob: CGFloat = dragValue == nil ? 12 : 18
        ZStack(alignment: .leading) {
          Capsule().fill(Color.white.opacity(0.25))
          if let band = band, engine.duration > 0 {
            let start = min(max(band.lowerBound / engine.duration, 0), 1)
            let end = min(max(band.upperBound / engine.duration, 0), 1)
            Capsule()
              .fill(Color.purple.opacity(0.85))
              .frame(width: max(width * (end - start), 3))
              .offset(x: width * start)
          }
          Capsule().fill(Color.white)
            .frame(width: width * fraction)
          Circle()
            .fill(Color.white)
            .frame(width: knob, height: knob)
            .shadow(color: .black.opacity(0.3), radius: 3)
            .offset(x: width * fraction - knob / 2)
        }
        .frame(height: dragValue == nil ? 4 : 7)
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
        .animation(MaxTokens.Motion.snappy, value: dragValue == nil)
        .allowsHitTesting(!isLocked)
      }
      .frame(height: 30)
      Text(verbatim: "-" + M3Time.format(max(engine.duration - shown, 0)))
        .font(.caption.weight(.semibold).monospacedDigit())
        .frame(minWidth: 44, alignment: .trailing)
    }
    .padding(.horizontal, 16)
    .frame(height: 46)
    .m3GlassCapsule()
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
}

extension M3Scrubber {
  /// The clip band: the saved range playing, or the draft's two points.
  fileprivate var band: ClosedRange<Double>? {
    if let clipDraft, let a = clipDraft.a {
      let b = clipDraft.b ?? (dragValue ?? engine.position)
      return min(a, b)...max(a, b)
    }
    if let clipRange { return clipRange.start...clipRange.end }
    return nil
  }
}

enum M3Time {
  static func format(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds.rounded(.down))
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let secs = total % 60
    if hours > 0 {
      return String(format: "%d:%02d:%02d", hours, minutes, secs)
    }
    return String(format: "%d:%02d", minutes, secs)
  }
}

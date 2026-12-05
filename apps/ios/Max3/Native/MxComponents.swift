import SwiftUI

// Max 3 native building blocks (Photos + TV direction): system type, system
// materials and SF Symbols, with lavender as the only brand colour.

enum Mx {
  static let ink = Color(hex: 0x15121D)
  static let lavender = MaxTokens.Brand.lavender
  /// Lavender that keeps contrast on white (light) and glows on black (dark).
  static let accent = MaxTokens.dynamic(light: 0x7B5CF0, dark: 0xC6A4F8)
  static let partner = MaxTokens.dynamic(light: 0xE0457B, dark: 0xFF7AA8)

  static let rainbow: [Color] = [
    Color(hex: 0xFF5E7E), Color(hex: 0xFF9F0A), Color(hex: 0xFFD60A), Color(hex: 0x30D158),
    Color(hex: 0x40C8E0), Color(hex: 0x0A84FF), Color(hex: 0xA48CFF), Color(hex: 0xFF5E7E),
  ]

  static func duration(_ seconds: Double?) -> String? {
    guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
    let total = Int(seconds.rounded())
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let secs = total % 60
    if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, secs) }
    return String(format: "%d:%02d", minutes, secs)
  }

  static func firstName(_ name: String?) -> String {
    let name = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return name.split(separator: " ").first.map(String.init) ?? name
  }
}

/// Every score has its own colour, word and symbol; 10 has all the colours.
enum MxScore {
  static func color(_ score: Int?) -> Color {
    switch score ?? 0 {
    case 1: Color(hex: 0x8E8E93)
    case 2: Color(hex: 0xA2845E)
    case 3: Color(hex: 0xFF453A)
    case 4: Color(hex: 0xFF6B3D)
    case 5: Color(hex: 0xFF9F0A)
    case 6: Color(hex: 0xE5B800)
    case 7: Color(hex: 0x8BC34A)
    case 8: Color(hex: 0x30D158)
    case 9: Color(hex: 0x40C8E0)
    case 10: Color(hex: 0xA48CFF)
    default: Color.secondary
    }
  }

  static func style(_ score: Int?) -> AnyShapeStyle {
    if score == 10 {
      return AnyShapeStyle(LinearGradient(colors: Mx.rainbow, startPoint: .leading, endPoint: .trailing))
    }
    return AnyShapeStyle(color(score))
  }

  static func word(_ score: Int?) -> LocalizedStringKey {
    switch score ?? 0 {
    case 1: "mx.score.1"
    case 2: "mx.score.2"
    case 3: "mx.score.3"
    case 4: "mx.score.4"
    case 5: "mx.score.5"
    case 6: "mx.score.6"
    case 7: "mx.score.7"
    case 8: "mx.score.8"
    case 9: "mx.score.9"
    case 10: "mx.score.10"
    default: "mx.score.none"
    }
  }

  static func symbol(_ score: Int?) -> String {
    switch score ?? 0 {
    case 1: "hand.thumbsdown"
    case 2: "cloud.rain"
    case 3: "cloud"
    case 4: "cloud.sun"
    case 5: "sun.min"
    case 6: "sun.max"
    case 7: "hand.thumbsup"
    case 8: "heart"
    case 9: "star"
    case 10: "crown"
    default: "star"
    }
  }
}

/// Round avatar: the photo when there is one, an initial on lavender otherwise.
struct MxAvatar: View {
  let name: String
  let url: URL?
  var size: CGFloat = 32
  var tint: Color = Mx.lavender

  var body: some View {
    ZStack {
      Circle().fill(tint.gradient)
      Text(verbatim: initial)
        .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
        .foregroundStyle(Mx.ink)
      if let url {
        MaxAsyncImage(url: url) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          Color.clear
        }
      }
    }
    .frame(width: size, height: size)
    .clipShape(Circle())
    .accessibilityHidden(true)
  }

  private var initial: String {
    String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased()
  }
}

/// Two avatars overlapping: the pair.
struct MxPairAvatars: View {
  let me: (name: String, url: URL?)
  let partner: (name: String, url: URL?)?
  var size: CGFloat = 32

  var body: some View {
    HStack(spacing: -size * 0.3) {
      MxAvatar(name: me.name, url: me.url, size: size)
        .overlay(Circle().stroke(Color(uiColor: .systemBackground), lineWidth: 2))
      if let partner {
        MxAvatar(name: partner.name, url: partner.url, size: size, tint: Mx.partner)
          .overlay(Circle().stroke(Color(uiColor: .systemBackground), lineWidth: 2))
      }
    }
  }
}

/// A small filled score pill, optionally led by whose score it is.
struct MxScorePill: View {
  let score: Int
  var who: String? = nil

  var body: some View {
    HStack(spacing: 3) {
      if let who {
        Text(verbatim: String(who.prefix(1)).uppercased())
          .font(.caption2.weight(.heavy))
          .opacity(0.75)
      }
      Text(verbatim: "\(score)")
        .font(.caption.weight(.bold).monospacedDigit())
    }
    .foregroundStyle(score == 10 ? Mx.ink : .white)
    .padding(.horizontal, 7)
    .padding(.vertical, 3)
    .background(MxScore.style(score), in: Capsule())
  }
}

/// A poster with rounded corners and an optional progress line.
struct MxPoster: View {
  let item: MaxMediaItem
  var aspect: CGFloat
  var cornerRadius: CGFloat = 12
  var progress: Double? = nil

  var body: some View {
    Color.clear
      .aspectRatio(aspect, contentMode: .fit)
      .overlay { M3Poster(item: item) }
      .overlay(alignment: .bottom) {
        if let progress, progress > 0 {
          GeometryReader { proxy in
            ZStack(alignment: .leading) {
              Capsule().fill(.white.opacity(0.35))
              Capsule().fill(.white).frame(width: proxy.size.width * min(max(progress, 0), 1))
            }
          }
          .frame(height: 4)
          .padding(.horizontal, 10)
          .padding(.bottom, 9)
          .shadow(color: .black.opacity(0.3), radius: 3)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
  }
}

/// A TV-style card: poster, then title and one line of detail under it.
struct MxCard<Badge: View>: View {
  let item: MaxMediaItem
  let width: CGFloat
  var aspect: CGFloat = 16.0 / 9.0
  var progress: Double? = nil
  var detail: String? = nil
  @ViewBuilder var badge: Badge

  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      MxPoster(item: item, aspect: aspect, progress: progress)
        .overlay(alignment: .topLeading) {
          badge.padding(8)
        }
        .m3ZoomSource(id: item.id)
      VStack(alignment: .leading, spacing: 1) {
        Text(verbatim: item.displayTitle)
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.primary)
          .lineLimit(1)
        if let detail {
          Text(verbatim: detail)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }
    }
    .frame(width: width, alignment: .leading)
  }
}

extension MxCard where Badge == EmptyView {
  init(item: MaxMediaItem, width: CGFloat, aspect: CGFloat = 16.0 / 9.0, progress: Double? = nil, detail: String? = nil) {
    self.init(item: item, width: width, aspect: aspect, progress: progress, detail: detail) { EmptyView() }
  }
}

/// A TV-style shelf: a bold title row and a horizontal, snapping row of cards.
struct MxShelf<Content: View>: View {
  let titleKey: LocalizedStringKey
  var subtitle: String? = nil
  var spacing: CGFloat = 14
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 1) {
        Text(titleKey)
          .font(.title3.weight(.bold))
        if let subtitle {
          Text(verbatim: subtitle)
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
      }
      .padding(.horizontal, 20)
      .accessibilityAddTraits(.isHeader)

      ScrollView(.horizontal) {
        LazyHStack(alignment: .top, spacing: spacing) {
          content
        }
        .scrollTargetLayout()
      }
      .contentMargins(.horizontal, 20, for: .scrollContent)
      .scrollTargetBehavior(.viewAligned)
      .scrollIndicators(.hidden)
    }
  }
}

/// The account button every root screen carries (top trailing), like TV and Photos.
struct MxAccountButton: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxRouter.self) private var router

  var body: some View {
    Button {
      router.isProfilePresented = true
    } label: {
      MxAvatar(
        name: model.sessionStore.user?.displayName ?? "Max",
        url: model.sessionStore.user?.avatarUrl,
        size: 30
      )
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text("mx.profile.title"))
    .accessibilityIdentifier("ui_mx_account")
  }
}

/// An empty state in the system's own voice.
struct MxEmpty: View {
  let symbol: String
  let titleKey: LocalizedStringKey
  let messageKey: LocalizedStringKey

  var body: some View {
    ContentUnavailableView {
      Label(titleKey, systemImage: symbol)
    } description: {
      Text(messageKey)
    }
  }
}

extension MaxMediaItem {
  /// 0...1 when part watched, nil otherwise.
  var mxProgress: Double? {
    guard let duration, duration > 0, lastPosition > 3, lastPosition < duration - 3 else { return nil }
    return lastPosition / duration
  }

  var mxDetail: String {
    var parts: [String] = []
    if let name = uploader.name, !name.isEmpty { parts.append(Mx.firstName(name)) }
    if isVideo, let length = Mx.duration(duration) { parts.append(length) }
    if let date = uploadedDate {
      parts.append(date.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))
    }
    return parts.joined(separator: " · ")
  }
}

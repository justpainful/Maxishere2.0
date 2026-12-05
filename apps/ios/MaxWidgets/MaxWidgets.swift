import SwiftUI
import WidgetKit

// MARK: - Bundle

@main
struct MaxWidgetsBundle: WidgetBundle {
  var body: some Widget {
    MaxDuoWidget()
    MaxContinueWidget()
    MaxSavesWidget()
  }
}

// MARK: - Timeline

struct MaxWidgetEntry: TimelineEntry, Sendable {
  let date: Date
  let snapshot: MaxWidgetSnapshot
}

struct MaxWidgetProvider: TimelineProvider {
  func placeholder(in context: Context) -> MaxWidgetEntry {
    MaxWidgetEntry(date: Date(), snapshot: .placeholder)
  }

  func getSnapshot(in context: Context, completion: @escaping (MaxWidgetEntry) -> Void) {
    completion(MaxWidgetEntry(date: Date(), snapshot: MaxWidgetSnapshot.read() ?? .placeholder))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<MaxWidgetEntry>) -> Void) {
    let entry = MaxWidgetEntry(date: Date(), snapshot: MaxWidgetSnapshot.read() ?? .placeholder)
    // The app reloads the timelines whenever it writes; this is the fallback.
    completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(30 * 60))))
  }
}

// MARK: - Tokens (mirrors MaxTokens in the app)

enum MaxWidgetColor {
  static let me = Color(red: 0.04, green: 0.52, blue: 1.0)
  static let partner = Color(red: 1.0, green: 0.22, blue: 0.37)
  static let both = Color(red: 1.0, green: 0.76, blue: 0.02)
  static let ink = Color(red: 0.07, green: 0.06, blue: 0.06)
}

/// The app's generated poster art, simplified: a calm gradient and a sun,
/// seeded so the same item always looks the same.
struct MaxWidgetArt: View {
  let seed: String

  var body: some View {
    let hash = Self.hash(seed)
    let hue = Double(hash % 360) / 360
    GeometryReader { proxy in
      ZStack {
        LinearGradient(
          colors: [
            Color(hue: hue, saturation: 0.55, brightness: 0.55),
            Color(hue: (hue + 0.1).truncatingRemainder(dividingBy: 1), saturation: 0.45, brightness: 0.9),
          ],
          startPoint: .top,
          endPoint: .bottom
        )
        Circle()
          .fill(RadialGradient(
            colors: [Color(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.35, brightness: 1), .clear],
            center: .center, startRadius: 0, endRadius: proxy.size.width * 0.4
          ))
          .frame(width: proxy.size.width * 0.8, height: proxy.size.width * 0.8)
          .position(x: proxy.size.width * 0.6, y: proxy.size.height * 0.4)
        LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
      }
    }
  }

  static func hash(_ string: String) -> Int {
    var value: UInt64 = 5381
    for byte in string.utf8 { value = (value &* 33) &+ UInt64(byte) }
    value = value &* 0x9E37_79B9_7F4A_7C15
    value ^= value >> 29
    return Int(truncatingIfNeeded: value & 0x7FFF_FFFF)
  }
}

// MARK: - Duo

struct MaxDuoWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "MaxDuo", provider: MaxWidgetProvider()) { entry in
      MaxDuoWidgetView(snapshot: entry.snapshot)
    }
    .configurationDisplayName(Text("widget.duo.name"))
    .description(Text("widget.duo.description"))
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct MaxAgreementRing: View {
  let agreement: Int?
  var lineWidth: CGFloat = 9

  var body: some View {
    ZStack {
      Circle()
        .stroke(Color.primary.opacity(0.12), lineWidth: lineWidth)
      Circle()
        .trim(from: 0, to: CGFloat(agreement ?? 0) / 100)
        .stroke(
          AngularGradient(colors: [MaxWidgetColor.me, MaxWidgetColor.partner, MaxWidgetColor.both, MaxWidgetColor.me], center: .center),
          style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
        )
        .rotationEffect(.degrees(-90))
        .widgetAccentable()
      VStack(spacing: 0) {
        Text(verbatim: agreement.map { "\($0)%" } ?? "-")
          .font(.system(.title3, design: .rounded).weight(.bold))
          .minimumScaleFactor(0.6)
        Text("widget.duo.agree")
          .font(.system(size: 9, weight: .semibold))
          .foregroundStyle(.secondary)
          .textCase(.uppercase)
      }
    }
  }
}

struct MaxDuoWidgetView: View {
  let snapshot: MaxWidgetSnapshot
  @Environment(\.widgetFamily) private var family

  var body: some View {
    Group {
      if family == .systemSmall {
        VStack(alignment: .leading, spacing: 6) {
          MaxAgreementRing(agreement: snapshot.agreement)
            .frame(width: 74, height: 74)
            .frame(maxWidth: .infinity)
          Spacer(minLength: 0)
          toRate
        }
      } else {
        HStack(spacing: 16) {
          MaxAgreementRing(agreement: snapshot.agreement, lineWidth: 11)
            .frame(width: 104, height: 104)
          VStack(alignment: .leading, spacing: 6) {
            pairLine
            Spacer(minLength: 0)
            toRate
            HStack(spacing: 5) {
              Image(systemName: "heart.circle.fill")
                .foregroundStyle(MaxWidgetColor.both)
                .widgetAccentable()
              Text("widget.duo.bothLoved \(snapshot.bothLoved)")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }
          }
          Spacer(minLength: 0)
        }
      }
    }
    .containerBackground(for: .widget) {
      LinearGradient(
        colors: [MaxWidgetColor.me.opacity(0.16), MaxWidgetColor.partner.opacity(0.16)],
        startPoint: .topLeading, endPoint: .bottomTrailing
      )
    }
    .widgetURL(URL(string: "max3://duo"))
  }

  private var pairLine: some View {
    HStack(spacing: 6) {
      Image(systemName: "person.2.fill")
        .foregroundStyle(MaxWidgetColor.partner)
        .widgetAccentable()
      if let name = snapshot.partnerName {
        Text("widget.duo.youAnd \(name)")
          .lineLimit(1)
      } else {
        Text("widget.duo.name")
      }
    }
    .font(.subheadline.weight(.semibold))
  }

  private var toRate: some View {
    HStack(alignment: .firstTextBaseline, spacing: 5) {
      Text(verbatim: "\(snapshot.toRate)")
        .font(.system(.title, design: .rounded).weight(.bold))
        .contentTransition(.numericText())
      Text("widget.duo.toRate")
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.secondary)
    }
  }
}

// MARK: - Continue Watching

struct MaxContinueWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "MaxContinue", provider: MaxWidgetProvider()) { entry in
      MaxContinueWidgetView(snapshot: entry.snapshot)
    }
    .configurationDisplayName(Text("widget.continue.name"))
    .description(Text("widget.continue.description"))
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct MaxContinueWidgetView: View {
  let snapshot: MaxWidgetSnapshot
  @Environment(\.widgetFamily) private var family
  @Environment(\.widgetRenderingMode) private var renderingMode

  var body: some View {
    Group {
      if let item = snapshot.continueWatching {
        if family == .systemSmall {
          VStack(alignment: .leading, spacing: 5) {
            label
            Spacer(minLength: 0)
            Text(verbatim: item.title)
              .font(.headline)
              .lineLimit(2)
            progress(item.progress)
          }
          .foregroundStyle(renderingMode == .fullColor ? Color.white : Color.primary)
        } else {
          HStack(spacing: 14) {
            MaxWidgetArt(seed: item.seed)
              .frame(width: 112, height: 112)
              .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
              .overlay(alignment: .center) {
                Image(systemName: "play.fill")
                  .font(.system(size: 26, weight: .semibold))
                  .foregroundStyle(.white.opacity(0.9))
              }
            VStack(alignment: .leading, spacing: 6) {
              label
              Spacer(minLength: 0)
              Text(verbatim: item.title)
                .font(.headline)
                .lineLimit(2)
              if let minutes = item.remainingMinutes {
                Text("widget.continue.left \(minutes)")
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
              progress(item.progress)
            }
          }
        }
      } else {
        VStack(alignment: .leading, spacing: 6) {
          label
          Spacer(minLength: 0)
          Text("widget.continue.empty")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
      }
    }
    .containerBackground(for: .widget) {
      if family == .systemSmall, let item = snapshot.continueWatching {
        MaxWidgetArt(seed: item.seed)
      } else {
        Color(.systemBackground)
      }
    }
    .widgetURL(continueURL)
  }

  /// `max3://continue/<media id>` (the art seed is the media id); without an
  /// item the link just opens Home.
  private var continueURL: URL? {
    guard let seed = snapshot.continueWatching?.seed,
          let encoded = seed.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
      return URL(string: "max3://continue")
    }
    return URL(string: "max3://continue/\(encoded)")
  }

  private var label: some View {
    Label {
      Text("widget.continue.name")
    } icon: {
      Image(systemName: "play.circle.fill")
        .widgetAccentable()
    }
    .font(.caption.weight(.semibold))
    .lineLimit(1)
  }

  private func progress(_ value: Double) -> some View {
    ProgressView(value: min(max(value, 0), 1))
      .progressViewStyle(.linear)
      .tint(MaxWidgetColor.both)
      .widgetAccentable()
  }
}

// MARK: - Shared Saves

struct MaxSavesWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "MaxSaves", provider: MaxWidgetProvider()) { entry in
      MaxSavesWidgetView(snapshot: entry.snapshot)
    }
    .configurationDisplayName(Text("widget.saves.name"))
    .description(Text("widget.saves.description"))
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct MaxSavesWidgetView: View {
  let snapshot: MaxWidgetSnapshot
  @Environment(\.widgetFamily) private var family

  var body: some View {
    HStack(spacing: 14) {
      VStack(alignment: .leading, spacing: 4) {
        Image(systemName: "heart.fill")
          .font(.title3)
          .foregroundStyle(MaxWidgetColor.partner)
          .widgetAccentable()
        Spacer(minLength: 0)
        Text(verbatim: "\(snapshot.sharedSaves)")
          .font(.system(size: 40, weight: .bold, design: .rounded))
          .minimumScaleFactor(0.6)
          .contentTransition(.numericText())
        Text("widget.saves.forBoth")
          .font(.caption.weight(.medium))
          .foregroundStyle(.secondary)
          .lineLimit(2)
      }
      if family == .systemMedium {
        Spacer(minLength: 0)
        HStack(spacing: 8) {
          ForEach(Array(snapshot.recentSaveSeeds.prefix(3).enumerated()), id: \.offset) { _, seed in
            MaxWidgetArt(seed: seed)
              .frame(width: 64, height: 96)
              .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .containerBackground(for: .widget) {
      Color(.systemBackground)
    }
    .widgetURL(URL(string: "max3://saves"))
  }
}

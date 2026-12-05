import SwiftUI

/// A calm abstract picture generated from a seed. Used for media without a
/// poster (the synthetic demo world ships no real images) and as the loading
/// placeholder, so a tile is never an empty grey box.
struct M3Artwork: View {
  let seed: String

  var body: some View {
    let palette = M3ArtworkPalette(seed: seed)
    GeometryReader { proxy in
      let size = proxy.size
      ZStack {
        LinearGradient(colors: [palette.sky, palette.horizon], startPoint: .top, endPoint: .bottom)
        Circle()
          .fill(
            RadialGradient(colors: [palette.sun, palette.sun.opacity(0)], center: .center,
                           startRadius: 0, endRadius: size.width * 0.45)
          )
          .frame(width: size.width * 0.9, height: size.width * 0.9)
          .position(x: size.width * palette.sunX, y: size.height * palette.sunY)
        M3Ridge(phase: palette.phase, height: 0.34)
          .fill(palette.ridgeFar)
        M3Ridge(phase: palette.phase + 1.7, height: 0.22)
          .fill(palette.ridgeNear)
      }
      .frame(width: size.width, height: size.height)
    }
    .clipped()
    .accessibilityHidden(true)
  }
}

private struct M3ArtworkPalette {
  let sky: Color
  let horizon: Color
  let sun: Color
  let ridgeFar: Color
  let ridgeNear: Color
  let sunX: CGFloat
  let sunY: CGFloat
  let phase: Double

  init(seed: String) {
    // Avalanche the stable hash so similar ids (demo-media-…) spread across hues.
    var mixed = UInt64(seed.hashValueStable) &* 0x9E37_79B9_7F4A_7C15
    mixed ^= mixed >> 29
    mixed = mixed &* 0xBF58_476D_1CE4_E5B9
    mixed ^= mixed >> 32
    let hash = Int(mixed & 0x7FFF_FFFF)
    let hue = Double(hash % 360) / 360
    let shift = Double((hash / 360) % 60) / 360 + 0.06
    sky = Color(hue: hue, saturation: 0.55, brightness: 0.55)
    horizon = Color(hue: (hue + shift).truncatingRemainder(dividingBy: 1), saturation: 0.45, brightness: 0.92)
    sun = Color(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.35, brightness: 1)
    ridgeFar = Color(hue: (hue + 0.55).truncatingRemainder(dividingBy: 1), saturation: 0.35, brightness: 0.35).opacity(0.75)
    ridgeNear = Color(hue: (hue + 0.6).truncatingRemainder(dividingBy: 1), saturation: 0.45, brightness: 0.18)
    sunX = 0.25 + CGFloat((hash / 7) % 50) / 100
    sunY = 0.3 + CGFloat((hash / 11) % 25) / 100
    phase = Double(hash % 628) / 100
  }
}

private struct M3Ridge: Shape {
  let phase: Double
  let height: Double

  func path(in rect: CGRect) -> Path {
    var path = Path()
    let baseY = rect.height * (1 - height)
    path.move(to: CGPoint(x: 0, y: rect.height))
    let steps = 24
    for step in 0...steps {
      let x = rect.width * CGFloat(step) / CGFloat(steps)
      let t = Double(step) / Double(steps) * .pi * 2
      let wave = sin(t * 1.3 + phase) * 0.06 + sin(t * 3.1 + phase * 2) * 0.025
      path.addLine(to: CGPoint(x: x, y: baseY + rect.height * wave))
    }
    path.addLine(to: CGPoint(x: rect.width, y: rect.height))
    path.closeSubpath()
    return path
  }
}

/// A media poster: the real thumbnail when there is one, the generated artwork
/// otherwise (and while it loads).
struct M3Poster: View {
  let item: MaxMediaItem
  var contentMode: ContentMode = .fill
  @Environment(\.displayScale) private var displayScale

  var body: some View {
    if let engine = item.engine, !engine.thumbnails.isEmpty {
      // Max 3 media engine: the thumbnail sized to this frame, with the
      // blurhash painted at once while it loads.
      GeometryReader { proxy in
        let aspect = max(item.displayAspect, 0.1)
        let points = contentMode == .fill
          ? max(proxy.size.width, proxy.size.height * aspect)
          : min(proxy.size.width, proxy.size.height * aspect)
        MaxAsyncImage(url: engine.thumbnail(forPixelWidth: points * displayScale)) { image in
          image.resizable().aspectRatio(contentMode: contentMode)
        } placeholder: {
          placeholder(engine)
        }
        .frame(width: proxy.size.width, height: proxy.size.height)
      }
    } else if let url = item.posterURL, !(item.kind.lowercased() == "image" && url.scheme == "max-demo") {
      MaxAsyncImage(url: url) { image in
        image.resizable().aspectRatio(contentMode: contentMode)
      } placeholder: {
        M3Artwork(seed: item.id)
      }
    } else {
      M3Artwork(seed: item.id)
    }
  }

  @ViewBuilder
  private func placeholder(_ engine: MaxMediaEngine) -> some View {
    if let hash = engine.blurhash {
      MxBlurhashView(hash: hash)
    } else {
      M3Artwork(seed: item.id)
    }
  }
}

extension MaxMediaItem {
  var isVideo: Bool { kind.lowercased() == "video" }

  /// The item's frame shape, falling back to portrait phone video / 4:3 photos.
  var displayAspect: CGFloat {
    aspectRatio ?? (isVideo ? 9.0 / 16.0 : 4.0 / 3.0)
  }

  var uploadedDate: Date? { M3Dates.parse(uploadedAt) }
}

/// Picks one of two localized keys (a ternary of string literals would
/// otherwise resolve to an unlocalized String).
func m3Key(_ condition: Bool, _ whenTrue: LocalizedStringKey, _ whenFalse: LocalizedStringKey) -> LocalizedStringKey {
  condition ? whenTrue : whenFalse
}

enum M3Dates {
  static func parse(_ string: String?) -> Date? {
    guard let string, !string.isEmpty else { return nil }
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = fractional.date(from: string) { return date }
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return plain.date(from: string)
  }
}

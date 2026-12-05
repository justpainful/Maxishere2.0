import SwiftUI

/// Brand palettes for the integration widgets (each styled in its own identity).
enum M3Brand {
  enum GitHub {
    static let background = MaxTokens.dynamic(light: 0xFFFFFF, dark: 0x0D1117)
    static let text = MaxTokens.dynamic(light: 0x1F2328, dark: 0xE6EDF3)
    static let muted = MaxTokens.dynamic(light: 0x59636E, dark: 0x9198A1)
    static let border = MaxTokens.dynamic(light: 0xD0D7DE, dark: 0x30363D)
    static let levels: [Color] = [
      MaxTokens.dynamic(light: 0xEBEDF0, dark: 0x161B22),
      MaxTokens.dynamic(light: 0x9BE9A8, dark: 0x0E4429),
      MaxTokens.dynamic(light: 0x40C463, dark: 0x006D32),
      MaxTokens.dynamic(light: 0x30A14E, dark: 0x26A641),
      MaxTokens.dynamic(light: 0x216E39, dark: 0x39D353),
    ]
  }

  enum Discord {
    static let blurple = Color(hex: 0x5865F2)
    static let dark = Color(hex: 0x313338)
    static func status(_ status: String) -> Color {
      switch status {
      case "online": Color(hex: 0x23A55A)
      case "idle": Color(hex: 0xF0B232)
      case "dnd": Color(hex: 0xF23F43)
      default: Color(hex: 0x80848E)
      }
    }
  }

  enum Spotify {
    static let green = Color(hex: 0x1DB954)
    static let black = Color(hex: 0x121212)
  }
}

/// Shown by an integration widget that has not been set up yet.
private struct M3SetupPrompt: View {
  let symbol: String
  let titleKey: LocalizedStringKey
  var foreground: Color = MaxTokens.Role.text
  @Environment(MaxRouter.self) private var router

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Image(systemName: symbol)
        .font(.system(size: 20, weight: .semibold))
      Spacer(minLength: 0)
      Text(titleKey)
        .font(.subheadline.weight(.semibold))
        .lineLimit(2)
      Text("max3.widget.setUp")
        .font(.caption.weight(.medium))
        .opacity(0.7)
    }
    .foregroundStyle(foreground)
    .contentShape(Rectangle())
    .onTapGesture { router.isProfilePresented = true }
  }
}

// MARK: - GitHub

struct M3GitHubWidget: View {
  let size: MaxWidgetSize
  @Environment(IntegrationsStore.self) private var integrations

  var body: some View {
    M3WidgetFace(size: size) {
      M3Brand.GitHub.background
    } content: {
      if let github = integrations.github {
        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 6) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
              .font(.system(size: 13, weight: .bold))
            Text(verbatim: github.login)
              .font(.footnote.weight(.semibold))
              .lineLimit(1)
            Spacer(minLength: 0)
            if size != .small {
              Label {
                Text(verbatim: "\(github.stars)")
              } icon: {
                Image(systemName: "star")
              }
              .font(.caption.weight(.semibold))
              .foregroundStyle(M3Brand.GitHub.muted)
            }
          }
          .foregroundStyle(M3Brand.GitHub.text)
          contributionGraph(github.activity, weeks: size == .small ? 8 : 16)
          if size != .small {
            HStack(spacing: 14) {
              stat(value: github.publicRepos, key: "max3.widget.github.repos")
              stat(value: github.followers, key: "max3.widget.github.followers")
              if let top = github.topRepo, size == .large {
                Spacer(minLength: 0)
                Label {
                  Text(verbatim: top)
                } icon: {
                  Image(systemName: "book.closed")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(M3Brand.GitHub.muted)
                .lineLimit(1)
              }
            }
          } else {
            Text("max3.widget.github.contributions \(github.activity.reduce(0, +))")
              .font(.caption2)
              .foregroundStyle(M3Brand.GitHub.muted)
          }
        }
      } else {
        M3SetupPrompt(symbol: "chevron.left.forwardslash.chevron.right", titleKey: "max3.widget.github",
                      foreground: M3Brand.GitHub.text)
      }
    }
  }

  private func stat(value: Int, key: LocalizedStringKey) -> some View {
    HStack(spacing: 4) {
      Text(verbatim: "\(value)")
        .font(.caption.weight(.bold))
        .foregroundStyle(M3Brand.GitHub.text)
      Text(key)
        .font(.caption)
        .foregroundStyle(M3Brand.GitHub.muted)
    }
  }

  private func contributionGraph(_ activity: [Int], weeks: Int) -> some View {
    let days = Array(activity.suffix(weeks * 7))
    let peak = max(days.max() ?? 1, 1)
    return GeometryReader { proxy in
      let gap: CGFloat = 2.5
      let cell = min((proxy.size.width - gap * CGFloat(weeks - 1)) / CGFloat(weeks),
                     (proxy.size.height - gap * 6) / 7)
      HStack(alignment: .top, spacing: gap) {
        ForEach(0..<weeks, id: \.self) { week in
          VStack(spacing: gap) {
            ForEach(0..<7, id: \.self) { day in
              let index = week * 7 + day
              let count = index < days.count ? days[index] : 0
              RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(level(count, peak: peak))
                .frame(width: cell, height: cell)
            }
          }
        }
      }
    }
    .frame(maxWidth: .infinity, minHeight: 40, maxHeight: .infinity, alignment: .bottomLeading)
    .environment(\.layoutDirection, .leftToRight)
  }

  private func level(_ count: Int, peak: Int) -> Color {
    guard count > 0 else { return M3Brand.GitHub.levels[0] }
    let ratio = Double(count) / Double(peak)
    let index = ratio > 0.75 ? 4 : ratio > 0.5 ? 3 : ratio > 0.25 ? 2 : 1
    return M3Brand.GitHub.levels[index]
  }
}

// MARK: - Discord (Lanyard presence)

struct M3DiscordWidget: View {
  let size: MaxWidgetSize
  @Environment(IntegrationsStore.self) private var integrations

  var body: some View {
    M3WidgetFace(size: size) {
      LinearGradient(colors: [M3Brand.Discord.blurple, Color(hex: 0x4752C4)], startPoint: .topLeading, endPoint: .bottomTrailing)
    } content: {
      if let discord = integrations.discord {
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 5) {
            Image(systemName: "gamecontroller.fill")
              .font(.system(size: 13, weight: .semibold))
            Text("max3.widget.discord")
              .font(.caption.weight(.semibold))
          }
          .foregroundStyle(.white.opacity(0.85))
          Spacer(minLength: 0)
          HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
              M3Avatar(url: nil, name: discord.username, size: size == .small ? 38 : 44)
              Circle()
                .fill(M3Brand.Discord.status(discord.status))
                .frame(width: 13, height: 13)
                .overlay(Circle().strokeBorder(M3Brand.Discord.blurple, lineWidth: 2.5))
            }
            if size != .small {
              VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: discord.username)
                  .font(.subheadline.weight(.semibold))
                  .lineLimit(1)
                Text(statusKey(discord.status))
                  .font(.caption)
                  .opacity(0.8)
              }
            }
          }
          .foregroundStyle(.white)
          if let activity = discord.activity {
            Text(verbatim: activity)
              .font(.caption.weight(.medium))
              .foregroundStyle(.white.opacity(0.9))
              .lineLimit(size == .small ? 1 : 2)
          } else if size == .small {
            Text(statusKey(discord.status))
              .font(.caption.weight(.medium))
              .foregroundStyle(.white.opacity(0.9))
          }
        }
      } else {
        M3SetupPrompt(symbol: "gamecontroller", titleKey: "max3.widget.discord", foreground: .white)
      }
    }
  }

  private func statusKey(_ status: String) -> LocalizedStringKey {
    switch status {
    case "online": "max3.widget.discord.online"
    case "idle": "max3.widget.discord.idle"
    case "dnd": "max3.widget.discord.dnd"
    default: "max3.widget.discord.offline"
    }
  }
}

// MARK: - Spotify (now playing, from the Lanyard payload)

struct M3SpotifyWidget: View {
  let size: MaxWidgetSize
  @Environment(IntegrationsStore.self) private var integrations

  var body: some View {
    M3WidgetFace(size: size) {
      ZStack {
        M3Brand.Spotify.black
        // The album art, blurred, fills the face so a wide widget never
        // reads as an empty black slab.
        if let track = integrations.discord?.spotify, size != .small {
          artwork(track)
            .blur(radius: 40)
            .opacity(0.55)
          LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
        }
      }
    } content: {
      if let track = integrations.discord?.spotify {
        content(track)
      } else if integrations.hasDiscord {
        VStack(alignment: .leading, spacing: 6) {
          header
          Spacer(minLength: 0)
          Text("max3.widget.spotify.idle")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.8))
        }
      } else {
        M3SetupPrompt(symbol: "music.note", titleKey: "max3.widget.spotify", foreground: .white)
      }
    }
  }

  private var header: some View {
    HStack(spacing: 5) {
      Image(systemName: "waveform")
        .font(.system(size: 13, weight: .bold))
        .foregroundStyle(M3Brand.Spotify.green)
        .symbolEffect(.variableColor.iterative, options: .repeating)
      Text("max3.widget.spotify.nowPlaying")
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white.opacity(0.8))
    }
  }

  @ViewBuilder
  private func artwork(_ track: SpotifySnapshot) -> some View {
    if let url = track.artURL {
      MaxAsyncImage(url: url) { image in
        image.resizable().scaledToFill()
      } placeholder: {
        M3Artwork(seed: track.album)
      }
    } else {
      M3Artwork(seed: track.album)
    }
  }

  @ViewBuilder
  private func content(_ track: SpotifySnapshot) -> some View {
    let art = artwork(track)
    if size == .small {
      VStack(alignment: .leading, spacing: 6) {
        art
          .frame(width: 54, height: 54)
          .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        Spacer(minLength: 0)
        Text(verbatim: track.song)
          .font(.footnote.weight(.bold))
          .foregroundStyle(.white)
          .lineLimit(1)
        Text(verbatim: track.artist)
          .font(.caption2)
          .foregroundStyle(.white.opacity(0.7))
          .lineLimit(1)
        progress(track)
      }
    } else {
      // The art grows with the face (a medium widget on iPad is much taller
      // than on iPhone), so the face is always filled.
      GeometryReader { proxy in
        let side = min(max(proxy.size.height - 64, 64), size == .large ? 220 : 170)
        let big = side >= 110
        VStack(alignment: .leading, spacing: 10) {
          header
          HStack(alignment: .center, spacing: big ? 18 : 12) {
            art
              .frame(width: side, height: side)
              .clipShape(RoundedRectangle(cornerRadius: big ? 12 : 8, style: .continuous))
              .shadow(color: .black.opacity(0.4), radius: 10, y: 5)
            VStack(alignment: .leading, spacing: big ? 5 : 3) {
              Text(verbatim: track.song)
                .font(big ? .title2.weight(.bold) : .headline)
                .foregroundStyle(.white)
                .lineLimit(2)
              Text(verbatim: track.artist)
                .font(big ? .body : .subheadline)
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
              if big || size == .large {
                Text(verbatim: track.album)
                  .font(.caption)
                  .foregroundStyle(.white.opacity(0.55))
                  .lineLimit(1)
              }
            }
            Spacer(minLength: 0)
          }
          .frame(maxHeight: .infinity)
          progress(track)
        }
      }
    }
  }

  private func progress(_ track: SpotifySnapshot) -> some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      let fraction: Double = {
        guard let start = track.start, let end = track.end, end > start else { return 0 }
        return min(max(context.date.timeIntervalSince(start) / end.timeIntervalSince(start), 0), 1)
      }()
      GeometryReader { proxy in
        ZStack(alignment: .leading) {
          Capsule().fill(.white.opacity(0.25))
          Capsule().fill(M3Brand.Spotify.green).frame(width: proxy.size.width * fraction)
        }
      }
      .frame(height: 4)
    }
  }
}

// MARK: - Weather (Open-Meteo)

struct M3WeatherWidget: View {
  let size: MaxWidgetSize
  @Environment(IntegrationsStore.self) private var integrations

  var body: some View {
    let weather = integrations.weather
    M3WidgetFace(size: size) {
      LinearGradient(colors: sky(weather), startPoint: .top, endPoint: .bottom)
    } content: {
      if let weather {
        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 4) {
            Text(verbatim: weather.city)
              .font(.footnote.weight(.semibold))
              .lineLimit(1)
            Image(systemName: "location.fill")
              .font(.system(size: 9, weight: .bold))
          }
          Text(verbatim: temperature(weather.temperature))
            .font(.system(size: size == .small ? 40 : 46, weight: .light, design: .rounded))
            .monospacedDigit()
          Spacer(minLength: 0)
          Image(systemName: symbol(code: weather.code, isDay: weather.isDay))
            .symbolRenderingMode(.multicolor)
            .font(.system(size: 18))
          Text(conditionKey(weather.code))
            .font(.caption.weight(.semibold))
            .lineLimit(1)
          Text("max3.widget.weather.highLow \(temperature(weather.high)) \(temperature(weather.low))")
            .font(.caption)
            .opacity(0.85)
            .lineLimit(1)
        }
        .foregroundStyle(.white)
      } else {
        M3SetupPrompt(symbol: "cloud.sun", titleKey: "max3.widget.weather", foreground: .white)
      }
    }
  }

  private func temperature(_ value: Double) -> String {
    "\(Int(value.rounded()))°"
  }

  private func sky(_ weather: WeatherSnapshot?) -> [Color] {
    guard let weather else { return [Color(hex: 0x4A90D9), Color(hex: 0x2B6CB0)] }
    if !weather.isDay { return [Color(hex: 0x1B2A4A), Color(hex: 0x0B1426)] }
    switch weather.code {
    case 0, 1: return [Color(hex: 0x4FA3F7), Color(hex: 0x2F7DD8)]
    case 2, 3, 45, 48: return [Color(hex: 0x7C93AE), Color(hex: 0x56708F)]
    default: return [Color(hex: 0x5D6F86), Color(hex: 0x3B4A5E)]
    }
  }

  private func symbol(code: Int, isDay: Bool) -> String {
    switch code {
    case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
    case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
    case 3: "cloud.fill"
    case 45, 48: "cloud.fog.fill"
    case 51...57: "cloud.drizzle.fill"
    case 61...67, 80...82: "cloud.rain.fill"
    case 71...77, 85, 86: "cloud.snow.fill"
    case 95...99: "cloud.bolt.rain.fill"
    default: "cloud.fill"
    }
  }

  private func conditionKey(_ code: Int) -> LocalizedStringKey {
    switch code {
    case 0: "max3.weather.clear"
    case 1, 2: "max3.weather.partlyCloudy"
    case 3: "max3.weather.cloudy"
    case 45, 48: "max3.weather.fog"
    case 51...57: "max3.weather.drizzle"
    case 61...67, 80...82: "max3.weather.rain"
    case 71...77, 85, 86: "max3.weather.snow"
    case 95...99: "max3.weather.storm"
    default: "max3.weather.cloudy"
    }
  }
}

// MARK: - Clock

struct M3ClockWidget: View {
  let size: MaxWidgetSize

  var body: some View {
    M3WidgetFace(size: size) {
      MaxTokens.dynamic(light: 0xFFFFFF, dark: 0x1C1C1E)
    } content: {
      TimelineView(.periodic(from: .now, by: 1)) { context in
        if size == .small {
          face(context.date)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          HStack(spacing: 16) {
            face(context.date)
              .frame(width: size == .large ? 150 : 110, height: size == .large ? 150 : 110)
            VStack(alignment: .leading, spacing: 2) {
              Text(context.date, format: .dateTime.hour().minute())
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .monospacedDigit()
              Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.subheadline)
                .foregroundStyle(MaxTokens.Role.text2)
            }
            Spacer(minLength: 0)
          }
          .frame(maxHeight: .infinity)
        }
      }
    }
  }

  private func face(_ date: Date) -> some View {
    let calendar = Calendar.current
    let hour = Double(calendar.component(.hour, from: date) % 12)
    let minute = Double(calendar.component(.minute, from: date))
    let second = Double(calendar.component(.second, from: date))
    return GeometryReader { proxy in
      let side = min(proxy.size.width, proxy.size.height)
      ZStack {
        Circle().fill(MaxTokens.Role.surface2)
        ForEach(0..<12, id: \.self) { tick in
          Capsule()
            .fill(MaxTokens.Role.text2)
            .frame(width: tick % 3 == 0 ? 2.5 : 1.5, height: side * (tick % 3 == 0 ? 0.08 : 0.05))
            .offset(y: -side * 0.4)
            .rotationEffect(.degrees(Double(tick) * 30))
        }
        hand(length: side * 0.26, width: 4, angle: (hour + minute / 60) * 30, color: MaxTokens.Role.text)
        hand(length: side * 0.38, width: 3, angle: (minute + second / 60) * 6, color: MaxTokens.Role.text)
        hand(length: side * 0.4, width: 1.2, angle: second * 6, color: .orange)
        Circle().fill(.orange).frame(width: 7, height: 7)
      }
      .frame(width: side, height: side)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .environment(\.layoutDirection, .leftToRight)
  }

  private func hand(length: CGFloat, width: CGFloat, angle: Double, color: Color) -> some View {
    Capsule()
      .fill(color)
      .frame(width: width, height: length)
      .offset(y: -length / 2)
      .rotationEffect(.degrees(angle))
  }
}

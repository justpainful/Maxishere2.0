import Foundation
import Observation

// MARK: - Snapshots

struct GitHubSnapshot: Sendable, Equatable {
  var login: String
  var name: String?
  var publicRepos: Int
  var followers: Int
  var stars: Int
  var topRepo: String?
  /// Public events per day for the last 16 weeks (oldest first, 112 values).
  var activity: [Int]
}

struct DiscordSnapshot: Sendable, Equatable {
  var username: String
  var status: String
  var activity: String?
  var spotify: SpotifySnapshot?
}

struct SpotifySnapshot: Sendable, Equatable {
  var song: String
  var artist: String
  var album: String
  var artURL: URL?
  var start: Date?
  var end: Date?
}

struct WeatherSnapshot: Sendable, Equatable {
  var city: String
  var temperature: Double
  var high: Double
  var low: Double
  var code: Int
  var isDay: Bool
}

/// Integration widgets' data. Usernames, ids and the weather place stay on the
/// device (UserDefaults). Public endpoints only: api.github.com,
/// api.lanyard.rest, api.open-meteo.com. In demo mode every widget shows
/// invented data and no request is ever made.
@MainActor
@Observable
final class IntegrationsStore {
  private enum Key {
    static let github = "max3.integrations.githubUsername"
    static let discord = "max3.integrations.discordUserID"
    static let city = "max3.integrations.weatherCity"
    static let latitude = "max3.integrations.weatherLatitude"
    static let longitude = "max3.integrations.weatherLongitude"
  }

  var githubUsername: String { didSet { defaults.set(githubUsername, forKey: Key.github) } }
  var discordUserID: String { didSet { defaults.set(discordUserID, forKey: Key.discord) } }
  private(set) var weatherCity: String
  private(set) var weatherLatitude: Double?
  private(set) var weatherLongitude: Double?

  private(set) var github: GitHubSnapshot?
  private(set) var discord: DiscordSnapshot?
  private(set) var weather: WeatherSnapshot?
  private(set) var lastError: String?

  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private(set) var isDemo = false
  @ObservationIgnored private var lastRefresh: Date?

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    githubUsername = defaults.string(forKey: Key.github) ?? ""
    discordUserID = defaults.string(forKey: Key.discord) ?? ""
    weatherCity = defaults.string(forKey: Key.city) ?? ""
    weatherLatitude = defaults.object(forKey: Key.latitude) as? Double
    weatherLongitude = defaults.object(forKey: Key.longitude) as? Double
  }

  var hasGitHub: Bool { isDemo || !githubUsername.trimmingCharacters(in: .whitespaces).isEmpty }
  var hasDiscord: Bool { isDemo || !discordUserID.trimmingCharacters(in: .whitespaces).isEmpty }
  var hasWeather: Bool { isDemo || (weatherLatitude != nil && weatherLongitude != nil) }

  /// Called once the app knows whether it runs the synthetic world.
  func configure(demo: Bool) {
    isDemo = demo
    if demo { loadDemoData() }
  }

  func refreshIfStale() async {
    if let lastRefresh, Date().timeIntervalSince(lastRefresh) < 300 { return }
    await refreshAll()
  }

  func refreshAll() async {
    guard !isDemo else {
      loadDemoData()
      return
    }
    lastRefresh = Date()
    async let gh: Void = refreshGitHub()
    async let dc: Void = refreshDiscord()
    async let wx: Void = refreshWeather()
    _ = await (gh, dc, wx)
  }

  // MARK: GitHub (public REST API, no token)

  func refreshGitHub() async {
    let login = githubUsername.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !isDemo, !login.isEmpty,
          let encoded = login.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return }
    do {
      struct User: Decodable { let login: String; let name: String?; let publicRepos: Int; let followers: Int }
      struct Repo: Decodable { let name: String; let stargazersCount: Int; let fork: Bool }
      struct Event: Decodable { let createdAt: String }
      let user: User = try await fetch("https://api.github.com/users/\(encoded)", github: true)
      let repos: [Repo] = (try? await fetch("https://api.github.com/users/\(encoded)/repos?per_page=100&sort=updated", github: true)) ?? []
      let events: [Event] = (try? await fetch("https://api.github.com/users/\(encoded)/events/public?per_page=100", github: true)) ?? []
      let own = repos.filter { !$0.fork }
      let top = own.max { $0.stargazersCount < $1.stargazersCount }
      github = GitHubSnapshot(
        login: user.login,
        name: user.name,
        publicRepos: user.publicRepos,
        followers: user.followers,
        stars: own.reduce(0) { $0 + $1.stargazersCount },
        topRepo: top?.name,
        activity: Self.activityGrid(dates: events.compactMap { M3Dates.parse($0.createdAt) })
      )
      lastError = nil
    } catch {
      lastError = error.localizedDescription
    }
  }

  // MARK: Discord + Spotify (Lanyard)

  func refreshDiscord() async {
    let id = discordUserID.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !isDemo, !id.isEmpty, id.allSatisfy(\.isNumber) else { return }
    do {
      struct Stamps: Decodable { let start: Double?; let end: Double? }
      struct Spotify: Decodable {
        let song: String; let artist: String; let album: String; let albumArtUrl: String?
        let timestamps: Stamps?
      }
      struct DiscordUser: Decodable { let username: String; let globalName: String? }
      struct Activity: Decodable { let name: String; let type: Int; let state: String?; let details: String? }
      struct Presence: Decodable {
        let discordUser: DiscordUser
        let discordStatus: String
        let activities: [Activity]
        let listeningToSpotify: Bool
        let spotify: Spotify?
      }
      struct Envelope: Decodable { let success: Bool; let data: Presence }
      let envelope: Envelope = try await fetch("https://api.lanyard.rest/v1/users/\(id)", github: false)
      let presence = envelope.data
      let game = presence.activities.first { $0.type != 2 && $0.type != 4 }
      var spotify: SpotifySnapshot?
      if presence.listeningToSpotify, let s = presence.spotify {
        spotify = SpotifySnapshot(
          song: s.song,
          artist: s.artist,
          album: s.album,
          artURL: s.albumArtUrl.flatMap(URL.init(string:)),
          start: s.timestamps?.start.map { Date(timeIntervalSince1970: $0 / 1000) },
          end: s.timestamps?.end.map { Date(timeIntervalSince1970: $0 / 1000) }
        )
      }
      discord = DiscordSnapshot(
        username: presence.discordUser.globalName ?? presence.discordUser.username,
        status: presence.discordStatus,
        activity: game.map { [$0.name, $0.details].compactMap { $0 }.joined(separator: " · ") },
        spotify: spotify
      )
      lastError = nil
    } catch {
      lastError = error.localizedDescription
    }
  }

  // MARK: Weather (Open-Meteo, no key)

  func setWeatherPlace(city: String) async -> Bool {
    let trimmed = city.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !isDemo, !trimmed.isEmpty,
          let query = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return false }
    struct Place: Decodable { let name: String; let latitude: Double; let longitude: Double }
    struct Results: Decodable { let results: [Place]? }
    guard let results: Results = try? await fetch(
      "https://geocoding-api.open-meteo.com/v1/search?name=\(query)&count=1&format=json", github: false
    ), let place = results.results?.first else { return false }
    weatherCity = place.name
    weatherLatitude = place.latitude
    weatherLongitude = place.longitude
    defaults.set(place.name, forKey: Key.city)
    defaults.set(place.latitude, forKey: Key.latitude)
    defaults.set(place.longitude, forKey: Key.longitude)
    await refreshWeather()
    return true
  }

  func clearWeatherPlace() {
    weatherCity = ""
    weatherLatitude = nil
    weatherLongitude = nil
    weather = nil
    defaults.removeObject(forKey: Key.city)
    defaults.removeObject(forKey: Key.latitude)
    defaults.removeObject(forKey: Key.longitude)
  }

  func refreshWeather() async {
    guard !isDemo, let latitude = weatherLatitude, let longitude = weatherLongitude else { return }
    struct Current: Decodable { let temperature2m: Double; let weatherCode: Int; let isDay: Int }
    struct Daily: Decodable { let temperature2mMax: [Double]; let temperature2mMin: [Double] }
    struct Forecast: Decodable { let current: Current; let daily: Daily }
    let url = "https://api.open-meteo.com/v1/forecast?latitude=\(latitude)&longitude=\(longitude)"
      + "&current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min"
      + "&forecast_days=1&timezone=auto"
    do {
      let forecast: Forecast = try await fetch(url, github: false)
      weather = WeatherSnapshot(
        city: weatherCity,
        temperature: forecast.current.temperature2m,
        high: forecast.daily.temperature2mMax.first ?? forecast.current.temperature2m,
        low: forecast.daily.temperature2mMin.first ?? forecast.current.temperature2m,
        code: forecast.current.weatherCode,
        isDay: forecast.current.isDay == 1
      )
      lastError = nil
    } catch {
      lastError = error.localizedDescription
    }
  }

  // MARK: Demo

  private func loadDemoData() {
    var activity: [Int] = []
    for day in 0..<112 {
      let wave = (sin(Double(day) * 0.45) + 1) * 2 + Double((day * 7) % 5)
      activity.append(day % 7 == 5 ? 0 : max(0, Int(wave) - 1))
    }
    github = GitHubSnapshot(
      login: "max-demo", name: "Max Demo", publicRepos: 24, followers: 312,
      stars: 1_284, topRepo: "quiet-orbit", activity: activity
    )
    let now = Date()
    let spotify = SpotifySnapshot(
      song: "Northern Lights", artist: "The Demo Ensemble", album: "Blue Hour",
      artURL: nil, start: now.addingTimeInterval(-74), end: now.addingTimeInterval(141)
    )
    discord = DiscordSnapshot(username: "Max Demo", status: "online", activity: "Watching together", spotify: spotify)
    weather = WeatherSnapshot(city: "Demo City", temperature: 21, high: 24, low: 15, code: 2, isDay: true)
  }

  // MARK: Networking

  private func fetch<T: Decodable>(_ string: String, github: Bool) async throws -> T {
    guard let url = URL(string: string) else { throw URLError(.badURL) }
    var request = URLRequest(url: url, timeoutInterval: 15)
    request.setValue("Max-iOS", forHTTPHeaderField: "User-Agent")
    if github { request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept") }
    let (data, response) = try await URLSession.shared.data(for: request)
    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
      throw URLError(.badServerResponse)
    }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: data)
  }

  private static func activityGrid(dates: [Date]) -> [Int] {
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: Date())
    var counts = Array(repeating: 0, count: 112)
    for date in dates {
      let day = calendar.startOfDay(for: date)
      guard let diff = calendar.dateComponents([.day], from: day, to: today).day, diff >= 0, diff < 112 else { continue }
      counts[111 - diff] += 1
    }
    return counts
  }
}

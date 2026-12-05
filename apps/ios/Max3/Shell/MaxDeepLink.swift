import Foundation

/// `max3://` links from the Home Screen widgets (and anything else that wants
/// to open a place): `max3://duo`, `max3://continue/<media id>`,
/// `max3://saves`, plus the five places, `max3://search?q=` and
/// `max3://settings`.
enum MaxDeepLink: Equatable, Sendable {
  case place(MaxPlace)
  case continueWatching(mediaID: String?)
  case saves
  case search(query: String?)
  case settings

  static let scheme = "max3"

  init?(url: URL) {
    guard url.scheme?.lowercased() == Self.scheme else { return nil }
    // `max3://continue/abc` has host "continue"; `max3:continue/abc` has none.
    var parts = url.pathComponents.filter { $0 != "/" }
    if let host = url.host(percentEncoded: false), !host.isEmpty {
      parts.insert(host, at: 0)
    }
    guard let head = parts.first?.lowercased() else { return nil }
    let tail = parts.dropFirst().first?.removingPercentEncoding
    switch head {
    case "duo": self = .place(.duo)
    case "home": self = .place(.home)
    case "library": self = .place(.library)
    case "watch": self = .place(.watch)
    case "chats": self = .place(.chats)
    case "continue": self = .continueWatching(mediaID: tail.flatMap { $0.isEmpty ? nil : $0 })
    case "saves", "saved": self = .saves
    case "search":
      let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?
        .queryItems?.first { $0.name == "q" }?.value
      self = .search(query: query)
    case "settings": self = .settings
    default: return nil
    }
  }
}

import Foundation

/// What the app hands the Home Screen widgets: small numbers and titles,
/// written to the shared app group by the app, read by the widget extension.
/// No media bytes, no URLs, no ids.
struct MaxWidgetSnapshot: Codable, Sendable, Equatable {
  struct Continue: Codable, Sendable, Equatable {
    let title: String
    /// 0...1
    let progress: Double
    /// Seeds the generated poster art (the same art the app uses without a poster).
    let seed: String
    let remainingMinutes: Int?
  }

  var generatedAt: Date
  var partnerName: String?
  /// 0...100, nil until something is rated by both.
  var agreement: Int?
  var toRate: Int
  var bothLoved: Int
  var continueWatching: Continue?
  var sharedSaves: Int
  var recentSaveSeeds: [String]

  static let appGroup = "group.app.max.iphone"
  static let fileName = "max-widgets.json"

  static let placeholder = MaxWidgetSnapshot(
    generatedAt: Date(),
    partnerName: "Nora",
    agreement: 83,
    toRate: 4,
    bothLoved: 6,
    continueWatching: Continue(title: "Late Train", progress: 0.45, seed: "demo-media-late-train", remainingMinutes: 2),
    sharedSaves: 9,
    recentSaveSeeds: ["demo-media-paper-moon", "demo-media-night-market", "demo-media-old-cinema"]
  )

  static var fileURL: URL? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
      .appendingPathComponent(fileName)
  }

  static func read() -> MaxWidgetSnapshot? {
    guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try? decoder.decode(MaxWidgetSnapshot.self, from: data)
  }

  /// Returns false when the app group is not available (unsigned builds).
  @discardableResult
  func write() -> Bool {
    guard let url = Self.fileURL else { return false }
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    guard let data = try? encoder.encode(self) else { return false }
    do {
      try data.write(to: url, options: [.atomic])
      return true
    } catch {
      return false
    }
  }
}

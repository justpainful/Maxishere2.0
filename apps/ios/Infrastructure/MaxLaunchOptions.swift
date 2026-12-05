import Foundation

/// Launch switches read from the process arguments, used by CI screenshots and
/// by people trying the demo world.
///
/// - `-MaxDemoMode YES` forces the in-process `DemoMaxService`, signs in to the
///   synthetic world and skips the lock gates and release announcements.
/// - `-MaxScreen home|library|watch|duo|chats|customize|player|search|settings|
///   duo-reveal|island-expanded|settings-media-health|settings-all|whats-new|transfers`
///   opens that place directly.
enum MaxLaunchOptions {
  static var demoModeForced: Bool {
    guard let value = argument(after: "-MaxDemoMode")?.lowercased() else { return false }
    return value == "yes" || value == "1" || value == "true"
  }

  static var initialScreen: String? {
    argument(after: "-MaxScreen")?.lowercased()
  }

  private static func argument(after flag: String) -> String? {
    let arguments = ProcessInfo.processInfo.arguments
    guard let index = arguments.firstIndex(of: flag),
          arguments.indices.contains(index + 1) else { return nil }
    let value = arguments[index + 1].trimmingCharacters(in: .whitespacesAndNewlines)
    return value.isEmpty ? nil : value
  }
}

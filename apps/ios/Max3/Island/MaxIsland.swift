import Observation
import SwiftUI

/// One live activity shown by the Max Island.
struct MaxIslandActivity: Identifiable, Equatable {
  enum Kind: Equatable { case upload, download, partner, request, nowPlaying }

  let id: String
  let kind: Kind
  let symbol: String
  let tint: Color
  /// Short text for the compact pill.
  let compactTitle: String
  /// Trailing value in the compact pill ("42%", "9").
  let compactValue: String?
  let title: String
  let detail: String
  var progress: Double? = nil
  var mediaID: String? = nil
}

/// Posts transient activities (partner ratings, rating requests) to the island.
/// Uploads and now-playing are read live from their stores.
@MainActor
@Observable
final class MaxIslandCenter {
  private(set) var posted: MaxIslandActivity?
  /// The next activity opens straight into the card (screenshots, a tap on
  /// a notification).
  var expandNext = false
  @ObservationIgnored private var expiry: Task<Void, Never>?
  @ObservationIgnored private var announcedPartnerActivity = false

  func post(_ activity: MaxIslandActivity, for seconds: Double = 12) {
    posted = activity
    expiry?.cancel()
    expiry = Task { [weak self] in
      try? await Task.sleep(for: .seconds(seconds))
      guard !Task.isCancelled else { return }
      if self?.posted?.id == activity.id { self?.posted = nil }
    }
  }

  func dismissPosted() {
    expiry?.cancel()
    posted = nil
  }

  /// Once per launch: the partner's latest rating, if it is recent.
  func announcePartnerActivity(model: MaxAppModel) {
    guard !announcedPartnerActivity else { return }
    let duo = M3DuoSnapshot(model: model)
    guard let latest = duo.partnerLatest, let score = latest.partnerScore else { return }
    if let date = latest.partnerRatedAt, Date().timeIntervalSince(date) > 3 * 86_400 { return }
    announcedPartnerActivity = true
    let name = duo.partnerFirstName
    // Blind rating: the partner's score stays hidden until you have rated.
    let revealed = latest.myScore != nil
    post(
      MaxIslandActivity(
        id: "partner-\(latest.id)",
        kind: .partner,
        symbol: revealed ? "star.fill" : "star.leadinghalf.filled",
        tint: revealed ? MaxTokens.Rating.color(for: score) : MaxTokens.Duo.partner,
        compactTitle: name,
        compactValue: revealed ? "\(score)" : nil,
        title: revealed
          ? String(localized: "max3.island.partnerRated \(name) \(score)")
          : String(localized: "max3.island.partnerRatedBlind \(name)"),
        detail: latest.item.displayTitle,
        mediaID: latest.id
      )
    )
  }
}


import Foundation
import Observation
import SwiftUI

/// One item seen through both judges' eyes.
struct M3DuoEntry: Identifiable, Hashable {
  let item: MaxMediaItem
  let myScore: Int?
  let partnerScore: Int?
  let myRatedAt: Date?
  let partnerRatedAt: Date?

  var id: String { item.id }

  var difference: Int? {
    guard let myScore, let partnerScore else { return nil }
    return abs(myScore - partnerScore)
  }

  var bothRated: Bool { myScore != nil && partnerScore != nil }
}

/// Duo, computed from the stores on demand (no extra state, no extra calls):
/// RatingStore's rated media + per-file subjects, and the Library catalog for
/// partner uploads nobody has rated yet.
@MainActor
struct M3DuoSnapshot {
  let meID: String?
  let partner: RatingSubject.User?
  let entries: [M3DuoEntry]

  init(model: MaxAppModel) {
    let meID = model.sessionStore.user?.id
    self.meID = meID
    let ratings = model.ratingStore
    var partner: RatingSubject.User?
    var byID: [String: M3DuoEntry] = [:]
    var order: [String] = []

    func add(item: MaxMediaItem, subjects: [RatingSubject]) {
      let mine = subjects.first { $0.user.id == meID }
      let theirs = subjects.first { $0.user.id != meID }
      if partner == nil, let theirs { partner = theirs.user }
      if byID[item.id] == nil { order.append(item.id) }
      byID[item.id] = M3DuoEntry(
        item: item,
        myScore: mine?.score,
        partnerScore: theirs?.score,
        myRatedAt: M3Dates.parse(mine?.updatedAt),
        partnerRatedAt: M3Dates.parse(theirs?.updatedAt)
      )
    }

    for entry in ratings.ratedEntries {
      let subjects = ratings.subjectsByFileID[entry.media.id] ?? entry.subjects
      add(item: entry.media, subjects: subjects)
    }
    // Partner uploads that neither judge has rated yet still belong in the queue.
    for item in model.libraryStore.catalogItems where byID[item.id] == nil {
      let subjects = ratings.subjectsByFileID[item.id] ?? []
      let uploadedByOther = item.uploader.id != nil && item.uploader.id != meID
      guard uploadedByOther || !subjects.isEmpty else { continue }
      add(item: item, subjects: subjects)
    }
    self.partner = partner
    self.entries = order.compactMap { byID[$0] }
  }

  var partnerFirstName: String {
    let name = partner?.displayName ?? String(localized: "max3.duo.partnerFallback")
    return name.split(separator: " ").first.map(String.init) ?? name
  }

  /// Your turn: things the partner rated or added that you haven't rated.
  var queue: [M3DuoEntry] {
    entries
      .filter { $0.myScore == nil && ($0.partnerScore != nil || $0.item.uploader.id != meID) }
      .sorted { ($0.partnerRatedAt ?? $0.item.uploadedDate ?? .distantPast) > ($1.partnerRatedAt ?? $1.item.uploadedDate ?? .distantPast) }
  }

  /// Waiting for the partner: you rated, they haven't.
  var waitingForPartner: [M3DuoEntry] {
    entries
      .filter { $0.myScore != nil && $0.partnerScore == nil }
      .sorted { ($0.myRatedAt ?? .distantPast) > ($1.myRatedAt ?? .distantPast) }
  }

  var bothRated: [M3DuoEntry] {
    entries
      .filter(\.bothRated)
      .sorted { max($0.myRatedAt ?? .distantPast, $0.partnerRatedAt ?? .distantPast)
        > max($1.myRatedAt ?? .distantPast, $1.partnerRatedAt ?? .distantPast) }
  }

  var bothLoved: [M3DuoEntry] {
    bothRated.filter { ($0.myScore ?? 0) >= 8 && ($0.partnerScore ?? 0) >= 8 }
  }

  var disagreements: [M3DuoEntry] {
    bothRated
      .filter { ($0.difference ?? 0) >= 3 }
      .sorted { ($0.difference ?? 0) > ($1.difference ?? 0) }
  }

  /// 100 = identical scores on everything rated together.
  var agreement: Int? {
    let pairs = bothRated
    guard !pairs.isEmpty else { return nil }
    let total = pairs.reduce(0.0) { $0 + (1 - Double($1.difference ?? 0) / 9) }
    return Int((total / Double(pairs.count) * 100).rounded())
  }

  /// Consecutive days (ending today or yesterday) on which you rated something.
  var streak: Int {
    let calendar = Calendar.current
    let days = Set(entries.compactMap { $0.myRatedAt }.map { calendar.startOfDay(for: $0) })
    guard !days.isEmpty else { return 0 }
    var day = calendar.startOfDay(for: Date())
    if !days.contains(day) {
      guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day), days.contains(yesterday) else { return 0 }
      day = yesterday
    }
    var count = 0
    while days.contains(day) {
      count += 1
      guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
      day = previous
    }
    return count
  }

  var partnerLatest: M3DuoEntry? {
    entries
      .filter { $0.partnerScore != nil && $0.partnerRatedAt != nil }
      .max { ($0.partnerRatedAt ?? .distantPast) < ($1.partnerRatedAt ?? .distantPast) }
  }

  func entry(for id: String) -> M3DuoEntry? {
    entries.first { $0.id == id }
  }
}

enum M3Duo {
  @MainActor
  static func partnerName(model: MaxAppModel) -> String? {
    let snapshot = M3DuoSnapshot(model: model)
    return snapshot.partner == nil ? nil : snapshot.partnerFirstName
  }
}

/// "Ask {partner} to rate". Uses POST /media/{id}/rating-requests and
/// GET /duo/requests when the server offers them; until then (404 / 501, the
/// demo world, an older server) requests are kept on this device.
@MainActor
@Observable
final class DuoRequestStore {
  private static let key = "max3.duo.requests"

  private(set) var requestedIDs: [String: Date]
  /// Media id -> server request id, for withdrawing.
  private(set) var remoteRequestIDs: [String: String] = [:]
  /// Media ids the partner asked *you* to rate.
  private(set) var incomingMediaIDs: Set<String> = []
  /// True once the server answered a request call.
  private(set) var serverAvailable = false
  @ObservationIgnored private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    let stored = defaults.dictionary(forKey: Self.key) as? [String: Double] ?? [:]
    requestedIDs = stored.mapValues { Date(timeIntervalSince1970: $0) }
  }

  func hasAsked(_ id: String) -> Bool { requestedIDs[id] != nil }

  func refresh(api: any MaxService) async {
    do {
      let list = try await api.ratingRequests()
      serverAvailable = true
      var asked: [String: Date] = [:]
      var remote: [String: String] = [:]
      for request in list.outgoing {
        asked[request.mediaId] = M3Dates.parse(request.createdAt) ?? Date()
        remote[request.mediaId] = request.id
      }
      requestedIDs = asked
      remoteRequestIDs = remote
      incomingMediaIDs = Set(list.incoming.map(\.mediaId))
      persist()
    } catch {
      serverAvailable = false
    }
  }

  func ask(_ id: String, api: any MaxService) async {
    requestedIDs[id] = Date()
    persist()
    do {
      let result = try await api.createRatingRequest(mediaID: id, note: nil)
      serverAvailable = true
      remoteRequestIDs[id] = result.request.id
    } catch {
      // Kept locally: the server does not offer requests yet.
    }
  }

  func withdraw(_ id: String, api: any MaxService) async {
    requestedIDs[id] = nil
    persist()
    if let remote = remoteRequestIDs[id] {
      remoteRequestIDs[id] = nil
      try? await api.cancelRatingRequest(id: remote)
    }
  }

  private func persist() {
    defaults.set(requestedIDs.mapValues { $0.timeIntervalSince1970 }, forKey: Self.key)
  }
}


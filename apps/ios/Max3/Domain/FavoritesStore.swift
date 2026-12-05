import Foundation
import Observation

/// One shared heart for the pair (docs/audits/PLAYER_AND_FAVORITES.md §2 F2-F5, §4).
///
/// - The heart reflects this store, never a view snapshot.
/// - Every write is an explicit target value (never a "toggle" on the wire),
///   serialised per item: the latest intent wins, stale intents are skipped.
/// - A failure rolls back the heart only and raises a toast; list load phases
///   are never touched.
/// - Un-hearting announces an undo ("Removed from Saved for both of you").
@MainActor
@Observable
final class FavoritesStore {
  struct Change: Identifiable, Equatable {
    let id = UUID()
    let itemID: String
    let title: String
    let value: Bool
    let failed: Bool
  }

  private(set) var overrides: [String: Bool] = [:]
  /// Who hearted it, when known better than the list snapshot (a local change
  /// or a realtime event).
  private(set) var favoritedByOverrides: [String: [String]] = [:]
  /// The last change, for the undo / failure toast.
  var lastChange: Change?

  @ObservationIgnored private var chains: [String: Task<Void, Never>] = [:]
  @ObservationIgnored private var tokens: [String: UUID] = [:]
  @ObservationIgnored private let api: any MaxService
  /// Patches lists in place (Library catalog, saved shelf) so no reload is needed.
  @ObservationIgnored var onApplied: (@MainActor (String, Bool) -> Void)?

  init(api: any MaxService) {
    self.api = api
  }

  func reset() {
    overrides = [:]
    favoritedByOverrides = [:]
    lastChange = nil
    for task in chains.values { task.cancel() }
    chains = [:]
    tokens = [:]
  }

  func isFavorite(_ item: MaxMediaItem) -> Bool {
    overrides[item.id] ?? item.isFavorite
  }

  /// The people who hearted it, oldest first ("saved by" avatars). Older
  /// servers send no list: then a heart is shown as the viewer's own.
  func favoritedBy(_ item: MaxMediaItem, meID: String?) -> [String] {
    guard isFavorite(item) else { return [] }
    if let known = favoritedByOverrides[item.id] { return known }
    if let list = item.favoritedBy, !list.isEmpty { return list }
    return meID.map { [$0] } ?? []
  }

  func toggle(_ item: MaxMediaItem, meID: String? = nil) {
    set(item, to: !isFavorite(item), meID: meID)
  }

  func set(_ item: MaxMediaItem, to value: Bool, announce: Bool = true, meID: String? = nil) {
    let id = item.id
    let previous = isFavorite(item)
    guard previous != value else { return }
    let previousBy = favoritedByOverrides[id]
    if value {
      var by = item.favoritedBy ?? []
      if let meID, !by.contains(meID) { by.append(meID) }
      favoritedByOverrides[id] = by
    } else {
      favoritedByOverrides[id] = []
    }
    overrides[id] = value
    onApplied?(id, value)
    if announce, !value {
      lastChange = Change(itemID: id, title: item.displayTitle, value: false, failed: false)
    }
    let prior = chains[id]
    let token = UUID()
    tokens[id] = token
    let api = self.api
    let title = item.displayTitle
    chains[id] = Task { [weak self] in
      await prior?.value
      guard let self, self.overrides[id] == value else { return }
      do {
        _ = try await api.setFavorite(fileID: id, favorite: value)
      } catch {
        if self.overrides[id] == value {
          self.overrides[id] = previous
          self.favoritedByOverrides[id] = previousBy
          self.onApplied?(id, previous)
          self.lastChange = Change(itemID: id, title: title, value: value, failed: true)
        }
      }
      if self.tokens[id] == token {
        self.chains[id] = nil
        self.tokens[id] = nil
      }
    }
  }

  /// Undo the last un-heart: re-hearts the item for both.
  func undo(_ change: Change, item: MaxMediaItem) {
    lastChange = nil
    set(item, to: !change.value, announce: false)
  }

  /// After any list load: server truth wins for items with no pending intent.
  func reconcile(with items: [MaxMediaItem]) {
    for item in items where chains[item.id] == nil || overrides[item.id] == item.isFavorite {
      overrides[item.id] = nil
      favoritedByOverrides[item.id] = nil
    }
  }

  /// `media.favorite.updated` from the partner's (or another of my) devices.
  /// A local intent still in flight wins; otherwise the server state applies.
  func applyRemote(mediaID: String, favorite: Bool, favoritedBy: [String]?) {
    guard chains[mediaID] == nil else { return }
    overrides[mediaID] = favorite
    favoritedByOverrides[mediaID] = favorite ? (favoritedBy ?? []) : []
    onApplied?(mediaID, favorite)
  }
}

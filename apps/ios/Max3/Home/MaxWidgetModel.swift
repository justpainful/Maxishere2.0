import Observation
import SwiftUI

enum MaxWidgetSize: String, Codable, CaseIterable, Identifiable, Sendable {
  case small, medium, large

  var id: String { rawValue }

  /// Grid span (columns, rows) — tokens.json `max.widget.sizes`.
  var span: M3Span {
    switch self {
    case .small: M3Span(columns: 1, rows: 1)
    case .medium: M3Span(columns: 2, rows: 1)
    case .large: M3Span(columns: 2, rows: 2)
    }
  }

  var titleKey: LocalizedStringKey {
    switch self {
    case .small: "max3.widget.size.small"
    case .medium: "max3.widget.size.medium"
    case .large: "max3.widget.size.large"
    }
  }

  var letter: String {
    switch self {
    case .small: "S"
    case .medium: "M"
    case .large: "L"
    }
  }
}

enum MaxWidgetKind: String, Codable, CaseIterable, Identifiable, Sendable {
  case continueWatching, duo, recentlyAdded, onThisDay, sharedSaves, storage
  case github, discord, spotify, weather, clock

  var id: String { rawValue }

  var isIntegration: Bool {
    switch self {
    case .github, .discord, .spotify, .weather, .clock: true
    default: false
    }
  }

  var titleKey: LocalizedStringKey {
    switch self {
    case .continueWatching: "max3.widget.continueWatching"
    case .duo: "max3.widget.duo"
    case .recentlyAdded: "max3.widget.recentlyAdded"
    case .onThisDay: "max3.widget.onThisDay"
    case .sharedSaves: "max3.widget.sharedSaves"
    case .storage: "max3.widget.storage"
    case .github: "max3.widget.github"
    case .discord: "max3.widget.discord"
    case .spotify: "max3.widget.spotify"
    case .weather: "max3.widget.weather"
    case .clock: "max3.widget.clock"
    }
  }

  var subtitleKey: LocalizedStringKey {
    switch self {
    case .continueWatching: "max3.widget.continueWatching.about"
    case .duo: "max3.widget.duo.about"
    case .recentlyAdded: "max3.widget.recentlyAdded.about"
    case .onThisDay: "max3.widget.onThisDay.about"
    case .sharedSaves: "max3.widget.sharedSaves.about"
    case .storage: "max3.widget.storage.about"
    case .github: "max3.widget.github.about"
    case .discord: "max3.widget.discord.about"
    case .spotify: "max3.widget.spotify.about"
    case .weather: "max3.widget.weather.about"
    case .clock: "max3.widget.clock.about"
    }
  }

  var symbol: String {
    switch self {
    case .continueWatching: "play.circle"
    case .duo: "person.2"
    case .recentlyAdded: "clock.arrow.circlepath"
    case .onThisDay: "calendar"
    case .sharedSaves: "heart"
    case .storage: "internaldrive"
    case .github: "chevron.left.forwardslash.chevron.right"
    case .discord: "gamecontroller"
    case .spotify: "music.note"
    case .weather: "cloud.sun"
    case .clock: "clock"
    }
  }

  var sizes: [MaxWidgetSize] {
    switch self {
    case .storage, .onThisDay, .sharedSaves: [.small, .medium]
    case .discord: [.small, .medium]
    default: [.small, .medium, .large]
    }
  }
}

struct MaxWidgetInstance: Identifiable, Codable, Hashable, Sendable {
  var id: UUID = UUID()
  var kind: MaxWidgetKind
  var size: MaxWidgetSize
}

struct M3Span: Equatable, Sendable {
  var columns: Int
  var rows: Int
}

/// The owner's Home canvas: which widgets, in which order, at which size.
@MainActor
@Observable
final class MaxHomeLayoutStore {
  private static let key = "max3.home.widgets"

  var widgets: [MaxWidgetInstance] { didSet { persist() } }
  @ObservationIgnored private let defaults: UserDefaults

  static let defaultLayout: [MaxWidgetInstance] = [
    MaxWidgetInstance(kind: .duo, size: .medium),
    MaxWidgetInstance(kind: .continueWatching, size: .medium),
    MaxWidgetInstance(kind: .clock, size: .small),
    MaxWidgetInstance(kind: .weather, size: .small),
    MaxWidgetInstance(kind: .recentlyAdded, size: .large),
    MaxWidgetInstance(kind: .onThisDay, size: .small),
    MaxWidgetInstance(kind: .sharedSaves, size: .small),
    MaxWidgetInstance(kind: .spotify, size: .medium),
    MaxWidgetInstance(kind: .github, size: .medium),
    MaxWidgetInstance(kind: .discord, size: .small),
    MaxWidgetInstance(kind: .storage, size: .small),
  ]

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    if let data = defaults.data(forKey: Self.key),
       let stored = try? JSONDecoder().decode([MaxWidgetInstance].self, from: data),
       !stored.isEmpty {
      widgets = stored
    } else {
      widgets = Self.defaultLayout
    }
  }

  func add(_ kind: MaxWidgetKind, size: MaxWidgetSize) {
    widgets.append(MaxWidgetInstance(kind: kind, size: size))
  }

  func remove(_ id: UUID) {
    widgets.removeAll { $0.id == id }
  }

  func resize(_ id: UUID, to size: MaxWidgetSize) {
    guard let index = widgets.firstIndex(where: { $0.id == id }) else { return }
    widgets[index].size = size
  }

  /// Moves `id` to where `target` is.
  func move(_ id: UUID, before target: UUID) {
    guard id != target,
          let from = widgets.firstIndex(where: { $0.id == id }),
          let to = widgets.firstIndex(where: { $0.id == target }) else { return }
    let item = widgets.remove(at: from)
    widgets.insert(item, at: to)
  }

  func reset() {
    widgets = Self.defaultLayout.map { MaxWidgetInstance(kind: $0.kind, size: $0.size) }
  }

  private func persist() {
    if let data = try? JSONEncoder().encode(widgets) {
      defaults.set(data, forKey: Self.key)
    }
  }
}

// MARK: - Grid layout

struct M3SpanKey: LayoutValueKey {
  static let defaultValue = M3Span(columns: 1, rows: 1)
}

/// Packs S/M/L widgets onto a square-cell grid, first fit, in order.
struct M3WidgetGrid: Layout {
  var columns: Int
  var spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? 360
    let placements = pack(subviews: subviews)
    let cell = cellSize(width: width)
    let rows = placements.map { $0.row + $0.span.rows }.max() ?? 0
    let height = rows == 0 ? 0 : CGFloat(rows) * cell + CGFloat(rows - 1) * spacing
    return CGSize(width: width, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let cell = cellSize(width: bounds.width)
    let placements = pack(subviews: subviews)
    for (index, placement) in placements.enumerated() {
      let x = bounds.minX + CGFloat(placement.column) * (cell + spacing)
      let y = bounds.minY + CGFloat(placement.row) * (cell + spacing)
      let width = CGFloat(placement.span.columns) * cell + CGFloat(placement.span.columns - 1) * spacing
      let height = CGFloat(placement.span.rows) * cell + CGFloat(placement.span.rows - 1) * spacing
      subviews[index].place(
        at: CGPoint(x: x, y: y),
        anchor: .topLeading,
        proposal: ProposedViewSize(width: width, height: height)
      )
    }
  }

  private func cellSize(width: CGFloat) -> CGFloat {
    let columns = CGFloat(max(columns, 1))
    return max((width - spacing * (columns - 1)) / columns, 40)
  }

  private struct Placement {
    let row: Int
    let column: Int
    let span: M3Span
  }

  private func pack(subviews: Subviews) -> [Placement] {
    var occupied: [[Bool]] = []
    var result: [Placement] = []
    let columns = max(self.columns, 1)
    for subview in subviews {
      var span = subview[M3SpanKey.self]
      span.columns = min(span.columns, columns)
      var row = 0
      var placed = false
      while !placed {
        for column in 0...(columns - span.columns) where fits(span, row: row, column: column, occupied: occupied, columns: columns) {
          mark(span, row: row, column: column, occupied: &occupied, columns: columns)
          result.append(Placement(row: row, column: column, span: span))
          placed = true
          break
        }
        row += 1
        if row > 400 { break }
      }
    }
    return result
  }

  private func fits(_ span: M3Span, row: Int, column: Int, occupied: [[Bool]], columns: Int) -> Bool {
    for r in row..<(row + span.rows) {
      for c in column..<(column + span.columns) {
        if r < occupied.count, occupied[r][c] { return false }
      }
    }
    return true
  }

  private func mark(_ span: M3Span, row: Int, column: Int, occupied: inout [[Bool]], columns: Int) {
    while occupied.count < row + span.rows {
      occupied.append(Array(repeating: false, count: columns))
    }
    for r in row..<(row + span.rows) {
      for c in column..<(column + span.columns) {
        occupied[r][c] = true
      }
    }
  }
}

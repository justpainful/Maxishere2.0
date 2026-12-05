import SwiftUI

/// The five places of Max 3, in the plan's order (docs/MAX3_PLAN.md §2).
enum MaxPlace: String, CaseIterable, Identifiable, Hashable, Sendable {
  case home, library, watch, duo, chats

  static let defaultOrder: [MaxPlace] = [.home, .library, .watch, .duo, .chats]

  var id: String { rawValue }

  var titleKey: LocalizedStringKey {
    switch self {
    case .home: "max3.place.home"
    case .library: "max3.place.library"
    case .watch: "max3.place.watch"
    case .duo: "max3.place.duo"
    case .chats: "max3.place.chats"
    }
  }

  var symbol: String {
    switch self {
    case .home: "house"
    case .library: "photo.on.rectangle.angled"
    case .watch: "play.rectangle.on.rectangle"
    case .duo: "person.2"
    case .chats: "bubble.left.and.bubble.right"
    }
  }
}

/// Every selectable tab of the Max 3 shell: the five places, the search role
/// tab, and (in the iPad sidebar) the Library sections.
enum MaxTabID: Hashable, Sendable {
  case place(MaxPlace)
  case search
  case librarySection(MaxLibrarySection)
}

/// Library scopes. On iPad they are rows of the sidebar's Library section;
/// on iPhone they are the Library title menu.
enum MaxLibrarySection: String, CaseIterable, Identifiable, Hashable, Sendable {
  case all, saved, videos, photos, collections, spaces, recentlyDeleted

  var id: String { rawValue }

  var titleKey: LocalizedStringKey {
    switch self {
    case .all: "max3.library.section.all"
    case .saved: "max3.library.section.saved"
    case .videos: "max3.library.section.videos"
    case .photos: "max3.library.section.photos"
    case .collections: "max3.library.section.collections"
    case .spaces: "max3.library.section.spaces"
    case .recentlyDeleted: "max3.library.section.recentlyDeleted"
    }
  }

  var symbol: String {
    switch self {
    case .all: "photo.on.rectangle"
    case .saved: "heart"
    case .videos: "video"
    case .photos: "photo"
    case .collections: "rectangle.stack"
    case .spaces: "square.grid.2x2"
    case .recentlyDeleted: "trash"
    }
  }

  /// Sections that are a filtered media grid (the others open dedicated screens).
  var isMediaGrid: Bool {
    switch self {
    case .all, .saved, .videos, .photos: true
    case .collections, .spaces, .recentlyDeleted: false
    }
  }
}

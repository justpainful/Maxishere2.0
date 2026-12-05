import Observation
import SwiftUI

/// Where the Max 3 shell is: the selected tab and the shell-level sheets.
@MainActor
@Observable
final class MaxRouter {
  var selection: MaxTabID = .place(.home)
  var isProfilePresented = false
  /// Opens Settings > Appearance (Customize) inside the profile sheet.
  var isCustomizePresented = false
  var librarySection: MaxLibrarySection = .all
  var isHomeEditing = false
  /// Search as a sheet, for iPhones whose tab bar is full (five places).
  var isSearchPresented = false
  /// `-MaxScreen player`: open the player once the library has loaded.
  var wantsPlayerOnLaunch = false
  /// `-MaxScreen duo-reveal`: Duo opens the dial on an item both rated.
  var wantsDuoRevealOnLaunch = false
  /// `-MaxScreen island-expanded`: post a partner activity, expanded.
  var wantsIslandExpandedOnLaunch = false
  /// `-MaxScreen collections`: Library pushes Collections once.
  var wantsCollectionsOnLaunch = false
  /// `-MaxScreen player-menu`: the player opens with its actions sheet up.
  var wantsPlayerMenuOnLaunch = false
  /// `-MaxScreen rate|rate-partner|rate-ten`: Home opens the rate sheet.
  var mxRateLaunch: String?
  /// `-MaxScreen player-fail`: the player shows a playback failure.
  var mxFailLaunch = false
  /// `-MaxScreen library-months`: Library opens on Months.
  var mxLibraryZoomLaunch: String?
  /// `-MaxScreen double-lock`: a preview of the lock screen (demo only).
  var isDoubleLockPreviewPresented = false
  /// A Settings screen pushed inside the profile sheet.
  var settingsPath: [M3SettingsRoute] = []
  /// A `max3://` link waiting for the shell (it arrives before sign-in or
  /// while a lock is up, and is consumed once the shell is on screen).
  var pendingDeepLink: MaxDeepLink?
  /// The search field's text, for links and commands that open search.
  var searchQuery = ""

  init() {
    applyLaunchScreen(MaxLaunchOptions.initialScreen)
  }

  var selectedPlace: MaxPlace? {
    switch selection {
    case .place(let place): place
    case .librarySection: .library
    case .search: nil
    }
  }

  func open(_ place: MaxPlace) {
    selection = .place(place)
  }

  func openLibrary(_ section: MaxLibrarySection, regularWidth: Bool) {
    librarySection = section
    selection = regularWidth && section != .all ? .librarySection(section) : .place(.library)
  }

  func openCustomize() {
    settingsPath = [.appearance]
    isProfilePresented = true
  }

  /// Bridges the Max 2 tab requests (release announcements, plugins) onto the
  /// Max 3 places.
  func follow(_ tab: AppTab) {
    switch tab {
    case .vault: open(.home)
    case .library: open(.library)
    case .shared: open(.duo)
    case .chats, .channels: open(.chats)
    case .profile: isProfilePresented = true
    }
  }

  private func applyLaunchScreen(_ screen: String?) {
    guard let screen else { return }
    switch screen {
    case "home": selection = .place(.home)
    case "library": selection = .place(.library)
    case "watch": selection = .place(.home)
    case "rate", "rate-partner", "rate-ten":
      selection = .place(.home)
      mxRateLaunch = screen
    case "player-fail":
      selection = .place(.home)
      wantsPlayerOnLaunch = true
      mxFailLaunch = true
    case "library-months":
      selection = .place(.library)
      mxLibraryZoomLaunch = "months"
    case "duo": selection = .place(.duo)
    case "chats": selection = .place(.chats)
    case "search": selection = .search
    case "settings", "profile": isProfilePresented = true
    case "customize", "appearance": openCustomize()
    case "player":
      selection = .place(.watch)
      wantsPlayerOnLaunch = true
    case "player-menu":
      selection = .place(.watch)
      wantsPlayerOnLaunch = true
      wantsPlayerMenuOnLaunch = true
    case "collections":
      selection = .place(.library)
      wantsCollectionsOnLaunch = true
    case "search-chips":
      selection = .search
      searchQuery = "type:video score:>=8 "
    case "double-lock":
      isDoubleLockPreviewPresented = true
    case "double-lock-setup":
      isProfilePresented = true
      settingsPath = [.settings, .doubleLock]
    case "storage":
      isProfilePresented = true
      settingsPath = [.settings, .storage]
    case "duo-reveal":
      selection = .place(.duo)
      wantsDuoRevealOnLaunch = true
    case "island-expanded", "island":
      selection = .place(.home)
      wantsIslandExpandedOnLaunch = true
    case "settings-media-health", "media-health":
      isProfilePresented = true
      settingsPath = [.settings, .mediaHealth]
    case "settings-all":
      isProfilePresented = true
      settingsPath = [.settings]
    case "whats-new":
      isProfilePresented = true
      settingsPath = [.whatsNew]
    case "transfers":
      isProfilePresented = true
      settingsPath = [.transfers]
    case "profile-page":
      isProfilePresented = true
      settingsPath = [.profile]
    case "edit", "home-edit":
      selection = .place(.home)
      isHomeEditing = true
    default: break
    }
  }
}

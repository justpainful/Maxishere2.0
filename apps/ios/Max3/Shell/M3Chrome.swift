import SwiftUI

/// The avatar at the top trailing edge of every place. Opens Profile & Settings.
struct M3AvatarButton: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxRouter.self) private var router

  var body: some View {
    Button {
      router.isProfilePresented = true
    } label: {
      M3Avatar(
        url: model.sessionStore.user?.avatarUrl,
        name: model.sessionStore.user?.displayName ?? "Max",
        size: 28
      )
    }
    .accessibilityLabel(Text("max3.profile.open"))
    .accessibilityIdentifier("ui_max3_avatar")
  }
}

/// The tab bar holds at most five items on iPhone. With all five places shown
/// the search role tab would spill everything into a "More" tab, so search
/// moves into the trailing capsule instead (and opens as a sheet).
@MainActor
enum M3SearchPlacement {
  static func searchTabVisible(sizeClass: UserInterfaceSizeClass?, customize: MaxCustomizeStore) -> Bool {
    sizeClass == .regular || customize.visiblePlaces.count < 5
  }
}

struct M3SearchButton: View {
  @Environment(MaxRouter.self) private var router
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  var body: some View {
    if !M3SearchPlacement.searchTabVisible(sizeClass: horizontalSizeClass, customize: customize) {
      Button {
        router.isSearchPresented = true
      } label: {
        Label("max3.search.title", systemImage: "magnifyingglass")
      }
      .accessibilityIdentifier("ui_max3_search")
    }
  }
}

extension View {
  /// The one trailing capsule of a place's bar: search (when the tab bar has
  /// no room for it), an optional "…" menu holding the secondary tools, then
  /// the avatar. Nothing else goes into the bar.
  func m3PlaceChrome<MenuItems: View>(@ViewBuilder menu: @escaping () -> MenuItems) -> some View {
    toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        M3SearchButton()
        Menu {
          menu()
        } label: {
          Label("max3.more", systemImage: "ellipsis")
        }
        .accessibilityIdentifier("ui_max3_more")
        M3AvatarButton()
      }
    }
  }

  func m3PlaceChrome() -> some View {
    toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        M3SearchButton()
        M3AvatarButton()
      }
    }
  }

  /// Page background for Max 3 places.
  func m3Background() -> some View {
    background(MaxTokens.Role.background.ignoresSafeArea())
  }
}

/// "Removed from Saved for both of you — Undo" (and heart failures).
struct M3FavoriteToast: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var dismissTask: Task<Void, Never>?

  var body: some View {
    ZStack {
      if let change = model.favorites.lastChange {
        HStack(spacing: 12) {
          Image(systemName: change.failed ? "exclamationmark.triangle" : "heart.slash")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(change.failed ? MaxTokens.Role.warning : MaxTokens.Duo.partner)
          VStack(alignment: .leading, spacing: 1) {
            Text(toastKey(change))
              .font(.subheadline.weight(.semibold))
            Text(verbatim: change.title)
              .font(.caption)
              .foregroundStyle(MaxTokens.Role.text2)
              .lineLimit(1)
          }
          Spacer(minLength: 8)
          if !change.failed {
            Button("max3.undo") { undo(change) }
              .font(.subheadline.weight(.semibold))
              .buttonStyle(.borderless)
          }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: 420)
        .m3Glass(in: Capsule(style: .continuous))
        .padding(.horizontal, 16)
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        .id(change.id)
        .onAppear { scheduleDismiss(change) }
      }
    }
    .animation(reduceMotion ? .easeInOut(duration: 0.2) : MaxTokens.Motion.island, value: model.favorites.lastChange)
  }

  private func toastKey(_ change: FavoritesStore.Change) -> LocalizedStringKey {
    change.failed ? "max3.saves.failed" : "max3.saves.removedBoth"
  }

  private func undo(_ change: FavoritesStore.Change) {
    Task {
      if let item = await model.resolveMediaItem(id: change.itemID) {
        model.favorites.undo(change, item: item)
      } else {
        model.favorites.lastChange = nil
      }
    }
  }

  private func scheduleDismiss(_ change: FavoritesStore.Change) {
    dismissTask?.cancel()
    dismissTask = Task {
      try? await Task.sleep(for: .seconds(5))
      guard !Task.isCancelled else { return }
      if model.favorites.lastChange?.id == change.id {
        model.favorites.lastChange = nil
      }
    }
  }
}

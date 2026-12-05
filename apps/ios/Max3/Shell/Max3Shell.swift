import SwiftUI

/// The Max 3 shell: one TabView with the iOS 26 `Tab` API. iPhone gets the
/// floating glass tab bar (five places + the search role tab); iPad gets the
/// adaptable sidebar, which also lists the Library sections.
struct Max3Shell: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(MaxRouter.self) private var router
  @Environment(MaxIslandCenter.self) private var island
  @Environment(MaxHomeLayoutStore.self) private var homeLayout
  @Environment(DuoRequestStore.self) private var duoRequests
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.scenePhase) private var scenePhase
  @State private var preferencesSync = MaxPreferencesSync()

  var body: some View {
    @Bindable var router = router
    TabView(selection: $router.selection) {
      ForEach(customize.visiblePlaces.filter { $0 != .watch }) { place in
        Tab(place.titleKey, systemImage: place.symbol, value: MaxTabID.place(place)) {
          placeRoot(place)
            .accessibilityIdentifier("ui_max3_place_\(place.rawValue)")
        }
      }

      // iPad only: on iPhone the tab bar must hold exactly the five places
      // plus search (anything more spills into a "More" tab).
      if horizontalSizeClass == .regular {
        TabSection("max3.sidebar.librarySections") {
          ForEach(MaxLibrarySection.allCases.filter { $0 != .all }) { section in
            Tab(section.titleKey, systemImage: section.symbol, value: MaxTabID.librarySection(section)) {
              NavigationStack {
                M3LibrarySectionRoot(section: section)
              }
            }
          }
        }
        .defaultVisibility(.hidden, for: .tabBar)
      }

      if M3SearchPlacement.searchTabVisible(sizeClass: horizontalSizeClass, customize: customize) {
        Tab(value: MaxTabID.search, role: .search) {
          NavigationStack {
            M3SearchView()
          }
        }
      }
    }
    .tabViewStyle(.sidebarAdaptable)
    .tabBarMinimizeBehavior(.onScrollDown)
    .tabViewSidebarHeader {
      M3SidebarHeader()
    }
    .overlay(alignment: .top) {
      MaxIslandHost()
    }
    .overlay(alignment: .bottom) {
      M3FavoriteToast()
        .padding(.bottom, horizontalSizeClass == .compact ? 96 : 28)
    }
    .sheet(isPresented: $router.isSearchPresented) {
      NavigationStack {
        M3SearchView(isSheet: true)
      }
    }
    .onAppear {
      if router.selection == .search,
         !M3SearchPlacement.searchTabVisible(sizeClass: horizontalSizeClass, customize: customize) {
        router.selection = .place(.home)
        router.isSearchPresented = true
      }
    }
    .fullScreenCover(isPresented: $router.isDoubleLockPreviewPresented) {
      M3DoubleLockGate(preview: true)
    }
    .sheet(isPresented: $router.isProfilePresented, onDismiss: {
      router.settingsPath = []
    }) {
      MxProfileSheet()
    }
    .task {
      if model.ratingStore.ratedEntries.isEmpty { await model.ratingStore.loadLibrary() }
      if model.libraryStore.catalogItems.isEmpty {
        await model.libraryStore.load(currentUserID: model.sessionStore.user?.id)
      }
      model.realtime.start(model: model, island: island, requests: duoRequests)
      await preferencesSync.pull(api: model.apiClient, customize: customize, layout: homeLayout)
      if router.wantsIslandExpandedOnLaunch {
        router.wantsIslandExpandedOnLaunch = false
        island.expandNext = true
      }
      try? await Task.sleep(for: .seconds(1))
      island.announcePartnerActivity(model: model)
      M3WidgetBridge.write(model: model)
    }
    .onChange(of: scenePhase) { _, phase in
      // Home Screen widgets: refresh the snapshot as the app leaves.
      if phase != .active { M3WidgetBridge.write(model: model) }
    }
    .onChange(of: MaxPreferencesSync.signature(customize: customize, layout: homeLayout)) { _, _ in
      preferencesSync.schedulePush(api: model.apiClient, customize: customize, layout: homeLayout)
    }
    .onChange(of: model.selectedTab) { _, tab in
      router.follow(tab)
    }
    .onChange(of: router.pendingDeepLink, initial: true) { _, link in
      guard let link else { return }
      router.pendingDeepLink = nil
      open(link)
    }
    .onChange(of: horizontalSizeClass) { _, size in
      // Library sections live in the sidebar only; collapse back to Library.
      if size == .compact, case .librarySection(let section) = router.selection {
        router.librarySection = section
        router.selection = .place(.library)
      }
    }
    .onChange(of: customize.hiddenTabs) { _, hidden in
      if let place = router.selectedPlace, hidden.contains(place), place != .home {
        router.selection = .place(.home)
      }
    }
  }

  /// Follows a `max3://` link: close whatever covers the shell, then go.
  private func open(_ link: MaxDeepLink) {
    let regular = horizontalSizeClass == .regular
    model.activePlayer = nil
    router.isProfilePresented = false
    if case .search = link {} else { router.isSearchPresented = false }
    switch link {
    case .place(let place):
      router.open(place)
    case .saves:
      router.openLibrary(.saved, regularWidth: regular)
    case .continueWatching(let mediaID):
      router.open(.home)
      guard let mediaID else { return }
      Task {
        guard let item = await model.resolveMediaItem(id: mediaID) else { return }
        // Let the cover that was just dismissed finish leaving first.
        try? await Task.sleep(for: .milliseconds(350))
        model.openPlayer(for: item)
      }
    case .search(let query):
      router.searchQuery = query ?? ""
      if M3SearchPlacement.searchTabVisible(sizeClass: horizontalSizeClass, customize: customize) {
        router.selection = .search
      } else {
        router.isSearchPresented = true
      }
    case .settings:
      router.settingsPath = [.settings]
      router.isProfilePresented = true
    }
  }

  @ViewBuilder
  private func placeRoot(_ place: MaxPlace) -> some View {
    switch place {
    case .home, .watch:
      NavigationStack { MxHomeView() }
    case .library:
      NavigationStack { MxLibraryView() }
    case .duo:
      NavigationStack { MxDuoView() }
    case .chats:
      M3ChatsRoot()
    }
  }
}

/// Library sections opened from the iPad sidebar.
struct M3LibrarySectionRoot: View {
  let section: MaxLibrarySection

  var body: some View {
    switch section {
    case .all:
      MxLibraryView()
    case .saved:
      MxFilteredGrid(filter: .hearted)
    case .videos:
      MxFilteredGrid(filter: .videos)
    case .photos:
      MxFilteredGrid(filter: .photos)
    case .collections:
      MxCollectionsView()
    case .spaces:
      MxSpacesView()
    case .recentlyDeleted:
      MxRecentlyDeletedView()
    }
  }
}

/// Chats: the existing ChatKit engine and screens, inside the Max 3 chrome.
/// iPhone: a stack. iPad: a split view, the inbox beside the open thread.
struct M3ChatsRoot: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @State private var path: [ChatThread] = []
  @State private var selected: ChatThread?

  var body: some View {
    if horizontalSizeClass == .regular {
      NavigationSplitView {
        ChatKitInboxView(onOpen: { selected = $0 }, onClose: nil, showsMax3Avatar: true)
          .toolbar(.hidden, for: .navigationBar)
          .navigationSplitViewColumnWidth(min: 320, ideal: 370, max: 440)
      } detail: {
        if let selected {
          NavigationStack {
            ChatKitThreadView(thread: selected)
          }
          .id(selected.id)
        } else {
          ContentUnavailableView {
            Label("max3.chats.pick", systemImage: "bubble.left.and.bubble.right")
          } description: {
            Text("max3.chats.pickDetail")
          }
          .background(MaxTokens.Role.background.ignoresSafeArea())
        }
      }
      .navigationSplitViewStyle(.balanced)
      .task {
        // Screenshots show the split with a conversation open.
        if selected == nil, model.isScreenshotMode {
          if model.chatStore.threads.value == nil { await model.chatStore.loadThreads() }
          selected = model.chatStore.threads.value?.first
        }
      }
    } else {
      NavigationStack(path: $path) {
        ChatKitInboxView(onOpen: { path.append($0) }, onClose: nil, showsMax3Avatar: true)
          .navigationDestination(for: ChatThread.self) { thread in
            ChatKitThreadView(thread: thread)
          }
          .toolbar(.hidden, for: .navigationBar)
      }
    }
  }
}

/// The sidebar's header on iPad: the Max mark and the pair.
struct M3SidebarHeader: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize

  var body: some View {
    HStack(spacing: 10) {
      RoundedRectangle(cornerRadius: 9, style: .continuous)
        .fill(customize.accentColor)
        .frame(width: 30, height: 30)
        .overlay(
          Text(verbatim: "M")
            .font(.system(size: 17, weight: .heavy, design: .rounded))
            .foregroundStyle(customize.accent.onAccent)
        )
      VStack(alignment: .leading, spacing: 1) {
        Text(verbatim: "Max")
          .font(.headline)
        Text("max3.sidebar.subtitle")
          .font(.caption)
          .foregroundStyle(MaxTokens.Role.text2)
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, 6)
  }
}

import SwiftUI

@main
struct MaxApp: App {
  @State private var appModel = MaxAppModel()
  // Max 3 presentation state (the engine above stays as it was).
  @State private var customize = MaxCustomizeStore()
  @State private var router = MaxRouter()
  @State private var homeLayout = MaxHomeLayoutStore()
  @State private var integrations = IntegrationsStore()
  @State private var island = MaxIslandCenter()
  @State private var duoRequests = DuoRequestStore()
  @State private var collections = M3CollectionsStore()
  @Environment(\.scenePhase) private var scenePhase

  init() {
    // Configure a generous disk cache so AsyncImage thumbnails survive
    // across scrolls and app re-launches without hitting the network again.
    URLCache.shared = URLCache(
      memoryCapacity: 30 * 1024 * 1024,   // 30 MB in-memory
      diskCapacity: 200 * 1024 * 1024,    // 200 MB on-disk
      diskPath: "MaxThumbnailCache"
    )
  }

  var body: some Scene {
    WindowGroup {
      MaxThemeHost(theme: appModel.preferencesStore.theme) {
        MaxRootView()
          .environment(appModel)
          .environment(customize)
          .environment(router)
          .environment(homeLayout)
          .environment(integrations)
          .environment(island)
          .environment(duoRequests)
          .environment(collections)
          .environment(\.locale, appModel.preferencesStore.locale)
          .environment(\.layoutDirection, appModel.preferencesStore.layoutDirection)
          .tint(customize.accentColor)
          .modifier(M3TextSizeModifier(size: customize.textSize))
      }
      .preferredColorScheme(customize.appearance.colorScheme ?? appModel.preferencesStore.theme.forcedColorScheme)
      .task {
        integrations.configure(demo: appModel.isDemoMode)
        await appModel.bootstrapIfNeeded()
      }
      .onChange(of: scenePhase) { _, phase in
        appModel.handleScenePhase(phase)
      }
    }
  }
}

@MainActor
@Observable
final class MaxAppModel {
  let apiClient: any MaxService
  /// The active session's token storage — also what the account switcher
  /// installs a stored account's tokens into.
  let tokenStore: any SessionTokenStore
  /// Every signed-in account's identity + tokens, kept in the keychain.
  let accountStore: MultiAccountStore
  /// The whole-app Face ID gate (armed by the Settings preference).
  let appLockStore = AppLockStore()
  let sessionStore: SessionStore
  let homeStore: HomeStore
  let libraryStore: LibraryStore
  let chatStore: ChatStore
  let chatsV3Store: ChatsV3Store
  let transferStore: TransferStore
  let profileStore: ProfileStore
  let ratingStore: RatingStore
  let clipsStore: ClipsStore
  let networkMonitor: NetworkMonitor
  let preferencesStore: AppPreferencesStore
  let doubleLockStore: DoubleLockStore
  let chatLockStore: ChatLockStore
  let memoriesStore: MemoriesStore
  let memoriesPhotoClient: any DevicePhotoLibraryClient
  let releaseStore: ReleaseAnnouncementStore
  let watchRoomStore: WatchRoomStore
  let channelStore: ChannelStore
  /// The floating mini card's hand-off state — no dependencies, so it is
  /// simply constructed in place.
  let miniPlayerStore = MiniPlayerStore()
  /// Max 3 shared hearts (one heart for the pair, with undo).
  let favorites: FavoritesStore
  /// Max 3 server views (Duo scoreboard and queue, Home bundle), optional.
  let server = M3ServerData()
  /// Max 3 app-wide realtime: shared hearts and Duo requests.
  let realtime = M3RealtimeHub()

  let isDemoMode: Bool
  /// Launched by CI / screenshots with `-MaxDemoMode YES`: the synthetic demo
  /// world, signed in automatically, with every lock and announcement skipped.
  let isScreenshotMode: Bool
  let isUITestMode: Bool
  let uiTestStartsAuthenticated: Bool
  private let demoService: DemoMaxService?

  var previousTab: AppTab? = nil
  var selectedTab: AppTab {
    willSet {
      if selectedTab != newValue {
        previousTab = selectedTab
      }
    }
    didSet { preferencesStore.lastRootTab = selectedTab.rawValue }
  }
  var isMemoriesEnabled: Bool {
    MemoriesFeatureAccess.isEnabled(for: sessionStore.user)
  }
  var activeSheet: MaxSheet?
  var activePlayer: MaxMediaItem?
  /// The tile the Max 3 player zoomed out of: set on a fresh open only, so
  /// paging inside the player keeps the same source for the way back.
  private(set) var playerZoomSourceID = ""
  /// Items promised to play right after the current video ends — ahead of
  /// Flow Mode's own pick. Small by design; a queue screen would be overkill.
  private(set) var playNextQueue: [MaxMediaItem] = []
  private var activePlayerQueue: [MaxMediaItem] = []
  private var activePlayerCatalogKind: MaxLibraryKindFilter?
  private var activePlayerCatalogSearch = ""
  private var activePlayerCatalogSort: MaxLibrarySort = .recent
  /// A clip armed by the Clips shelf, consumed by the next player open of its media.
  private var pendingClip: PendingClipRange?
  var isMemoriesPresented = false
  var didBootstrap = false
  var configurationError: String?

  init(configuration: MaxConfiguration = .fromBundle()) {
    let process = ProcessInfo.processInfo
    #if DEBUG
    let isUITestMode = process.arguments.contains("-MaxUITestMode")
      && process.environment["MAX_UI_TEST_DOUBLE_LOCK_BYPASS"] == "1"
    let uiTestStartsAuthenticated = process.environment["MAX_UI_TEST_AUTHENTICATED"] != "0"
    #else
    let isUITestMode = false
    let uiTestStartsAuthenticated = false
    #endif
    let isScreenshotMode = MaxLaunchOptions.demoModeForced
    let isDemoMode = Self.demoModeRequested(process: process) || isUITestMode || isScreenshotMode

    let tokenStore: any SessionTokenStore
    let service: any MaxService
    let demoService: DemoMaxService?
    let defaults: UserDefaults
    if isDemoMode {
      let localService = DemoMaxService()
      service = localService
      demoService = localService
      tokenStore = EphemeralSessionTokenStore()
      defaults = Self.demoDefaults()
    } else {
      demoService = nil
      let keychain = KeychainSessionStore(service: "app.max.iphone")
      tokenStore = keychain
      service = MaxAPIClient(configuration: configuration, tokenStore: keychain)
      defaults = .standard
    }

    let preferences = AppPreferencesStore(defaults: defaults)
    #if DEBUG
    if isUITestMode, let themeName = process.environment["MAX_UI_TEST_THEME"] {
      preferences.theme = AppTheme.persistedValue(themeName)
    }
    if isUITestMode,
       let languageName = process.environment["MAX_UI_TEST_LANGUAGE"],
       let language = AppLanguage(rawValue: languageName) {
      preferences.language = language
    }
    #endif

    self.apiClient = service
    self.tokenStore = tokenStore
    // Demo Mode gets its own vault namespace so the switcher never mingles
    // demo rows with real saved accounts.
    self.accountStore = MultiAccountStore(
      service: isDemoMode ? "app.max.iphone.demo" : "app.max.iphone"
    )
    self.sessionStore = SessionStore(api: service, tokenStore: tokenStore)
    self.homeStore = HomeStore(api: service)
    self.libraryStore = LibraryStore(api: service)
    self.chatStore = ChatStore(
      api: service,
      tokenStore: tokenStore,
      realtimeEnabled: !isDemoMode
    )
    self.chatsV3Store = ChatsV3Store(api: service)
    self.transferStore = TransferStore(
      api: service,
      storageNamespace: isDemoMode ? "MaxDemoTransfers" : "MaxTransfers",
      allowsLocalFixtureURLs: isDemoMode
    )
    self.profileStore = ProfileStore(api: service)
    self.ratingStore = RatingStore(api: service)
    self.favorites = FavoritesStore(api: service)
    self.clipsStore = ClipsStore(api: service)
    self.watchRoomStore = WatchRoomStore(api: service)
    self.channelStore = ChannelStore(api: service)
    self.networkMonitor = NetworkMonitor()
    self.preferencesStore = preferences
    self.doubleLockStore = DoubleLockStore()
    self.chatLockStore = ChatLockStore(defaults: defaults)
    self.releaseStore = ReleaseAnnouncementStore()

    let memoryFiles = LocalMemoriesFileStore(
      namespace: isDemoMode ? "MaxDemoLocalMemories" : "MaxLocalMemories"
    )
    let photoClient: any DevicePhotoLibraryClient
    if isDemoMode {
      photoClient = DemoLocalMemoriesClient(files: memoryFiles)
    } else {
      photoClient = PhotoKitDevicePhotoLibraryClient(files: memoryFiles)
    }
    self.memoriesPhotoClient = photoClient
    self.memoriesStore = MemoriesStore(
      deviceClient: photoClient,
      stateStore: AppMemoryCycleStore(files: memoryFiles)
    )
    self.isDemoMode = isDemoMode
    self.isScreenshotMode = isScreenshotMode
    self.isUITestMode = isUITestMode
    self.uiTestStartsAuthenticated = uiTestStartsAuthenticated
    self.demoService = demoService
    if isUITestMode,
       let initialTabEnv = ProcessInfo.processInfo.environment["MAX_UI_TEST_INITIAL_TAB"],
       let tab = AppTab(rawValue: initialTabEnv) {
      self.selectedTab = tab
    } else {
      self.selectedTab = AppTab(rawValue: preferences.lastRootTab) ?? .vault
    }

    // Wires the download-network policy signal. Without this the monitor stays
    // nil and the guard in TransferStore.download(_:) can never fire, which
    // makes the Wi-Fi-only download preference a no-op.
    transferStore.configure(networkMonitor: networkMonitor)
    let library = libraryStore
    favorites.onApplied = { itemID, isFavorite in
      library.applyFavoriteChange(itemID: itemID, isFavorite: isFavorite)
    }
  }

  var presentsAuthenticatedShell: Bool { sessionStore.isAuthenticated }

  var serverURLString: String {
    isDemoMode ? "" : MaxConfiguration.fromBundle().baseURL.absoluteString
  }

  func bootstrapIfNeeded() async {
    guard !didBootstrap else { return }
    didBootstrap = true
    
    // Bootstrap dynamic plugin system and registries
    PluginStore.shared.bootstrap()
    
    // Bind proxies using the app model
    PluginStore.shared.bindProxies(
      navigation: DefaultPluginNavigationProxy(model: self),
      library: DefaultPluginLibraryProxy(model: self)
    )
    PluginSafeMode.shared.markBootstrapSuccessful()

    if !isDemoMode { networkMonitor.start() }

    #if DEBUG
    if isUITestMode,
       ProcessInfo.processInfo.environment["MAX_UI_TEST_RESET_DEMO"] == "1" {
      await resetDemoState(signInAfterReset: false)
    }
    #endif

    if isUITestMode, uiTestStartsAuthenticated {
      await signIn(email: "demo@max.local", password: "demo")
      return
    }
    if isScreenshotMode {
      await signIn(email: "demo@max.local", password: "demo")
      releaseStore.dismissActiveAnnouncement(markSeen: true)
      return
    }
    guard !isDemoMode else { return }

    await sessionStore.restore()
    releaseStore.evaluateLaunch(
      isAuthenticated: sessionStore.isAuthenticated,
      userDisplayName: sessionStore.user?.displayName
    )
    suppressDisabledMemoriesAnnouncement()
    guard sessionStore.isAuthenticated else { return }
    recordCurrentAccount()
    await refreshAll()
  }

  func handleScenePhase(_ phase: ScenePhase) {
    switch phase {
    case .active:
      if !isDemoMode { networkMonitor.start() }
      doubleLockStore.sceneDidBecomeActive()
    case .inactive:
      doubleLockStore.sceneWillResignActive()
    case .background:
      doubleLockStore.sceneDidEnterBackground()
      if preferencesStore.appLockEnabled { appLockStore.lockForBackground() }
      PluginTakeoverCoordinator.shared.handleAppLifecycleInterrupt()
    @unknown default:
      break
    }
  }

  func signIn(email: String, password: String) async {
    await sessionStore.signIn(email: email, password: password)
    guard sessionStore.isAuthenticated else { return }
    recordCurrentAccount()
    releaseStore.evaluateAfterAuthentication(userDisplayName: sessionStore.user?.displayName)
    suppressDisabledMemoriesAnnouncement()
    await refreshAll()
  }

  private func suppressDisabledMemoriesAnnouncement() {
    guard !isMemoriesEnabled, releaseStore.activeAnnouncement?.destination == .memories else { return }
    releaseStore.dismissActiveAnnouncement()
  }

  func signInToDemo() async {
    guard isDemoMode else { return }
    await signIn(email: "demo@max.local", password: "demo")
  }

  func signOut() async {
    // Signing out forgets the account entirely, so its saved tokens leave the
    // switcher's vault too.
    if let userID = sessionStore.user?.id {
      accountStore.remove(accountID: userID)
    }
    await sessionStore.signOut()
    await clearSessionScopedState()
  }

  /// Resets every session-scoped store and cache — shared by sign-out and the
  /// account-switching paths, which differ only in what happens to the tokens.
  private func clearSessionScopedState() async {
    MaxImageLoader.purgeSharedCache()
    // Poster frames are keyed by media id alone, so they must be dropped too or
    // the previous account's private first frames survive the sign-out.
    await MaxVideoPosterCache.shared.purge()
    homeStore.reset()
    libraryStore.reset()
    chatStore.reset()
    chatsV3Store.reset()
    transferStore.reset()
    profileStore.reset()
    ratingStore.reset()
    favorites.reset()
    server.reset()
    realtime.stop()
    clipsStore.reset()
    watchRoomStore.reset()
    miniPlayerStore.close()
    playNextQueue = []
    selectedTab = .vault
    activePlayer = nil
    activePlayerQueue = []
    activePlayerCatalogKind = nil
    activeSheet = nil
    isMemoriesPresented = false
  }

  // MARK: - Account switching

  /// Snapshots the signed-in account (identity + current tokens) into the
  /// switcher's keychain vault. Called after every confirmed session, so the
  /// vault copy tracks token rotation.
  private func recordCurrentAccount() {
    guard !isDemoMode, let user = sessionStore.user,
          let accessToken = try? tokenStore.loadToken(), !accessToken.isEmpty,
          let refreshToken = try? tokenStore.loadRefreshToken(), !refreshToken.isEmpty else {
      return
    }
    accountStore.upsert(
      user: user,
      credentials: SessionCredentials(accessToken: accessToken, refreshToken: refreshToken)
    )
  }

  /// Installs a stored account's tokens and restarts the app state on them.
  /// The outgoing account keeps its session server-side — nothing is revoked,
  /// its latest tokens are simply snapshotted back into the vault.
  func switchAccount(to account: StoredAccount) async {
    guard !isDemoMode, account.id != sessionStore.user?.id else { return }
    recordCurrentAccount()
    await clearSessionScopedState()
    try? tokenStore.saveCredentials(
      SessionCredentials(accessToken: account.accessToken, refreshToken: account.refreshToken)
    )
    await sessionStore.restore()
    // Stale stored tokens clear themselves in restore(); the login screen
    // takes over and the vault row waits for a fresh sign-in.
    guard sessionStore.isAuthenticated else { return }
    recordCurrentAccount()
    await refreshAll()
  }

  /// Stashes the current account and drops the active session locally — no
  /// server-side revoke — landing on the login screen for the new sign-in.
  func beginAddAccount() async {
    guard !isDemoMode, sessionStore.isAuthenticated else { return }
    recordCurrentAccount()
    sessionStore.reset()
    await clearSessionScopedState()
  }

  // MARK: - Play Next

  /// Queues an item to play right after the current video finishes, ahead of
  /// Flow Mode's own pick. Deduped; a repeated request moves to the back.
  func queuePlayNext(_ item: MaxMediaItem) {
    playNextQueue.removeAll { $0.id == item.id }
    playNextQueue.append(item)
  }

  /// Plays the queue head, if any. Returns true when it consumed one — the
  /// finished player then skips its Flow Mode hand-off.
  @discardableResult
  func playQueuedNextIfAny() -> Bool {
    guard !playNextQueue.isEmpty else { return false }
    let next = playNextQueue.removeFirst()
    // Same no-animation swap as openAdjacentPlayer: replacing the cover's item
    // must not play the whole modal out and back in.
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction) {
      openPlayer(for: next)
    }
    return true
  }

  func resetDemo() async {
    await resetDemoState(signInAfterReset: true)
  }

  private func resetDemoState(signInAfterReset: Bool) async {
    guard let demoService else { return }
    await demoService.reset()
    MaxImageLoader.purgeSharedCache()
    sessionStore.reset()
    transferStore.resetDemoStorage()
    preferencesStore.reset()
    await memoriesStore.resetLocalMemories()
    homeStore.reset()
    libraryStore.reset()
    chatStore.reset()
    chatsV3Store.reset()
    profileStore.reset()
    ratingStore.reset()
    favorites.reset()
    server.reset()
    realtime.stop()
    clipsStore.reset()
    watchRoomStore.reset()
    miniPlayerStore.close()
    playNextQueue = []
    selectedTab = .vault
    activePlayer = nil
    activePlayerQueue = []
    activePlayerCatalogKind = nil
    activeSheet = nil
    isMemoriesPresented = false
    if signInAfterReset { await signInToDemo() }
  }

  func refreshAll() async {
    guard sessionStore.isAuthenticated else { return }
    let userID = sessionStore.user?.id
    async let home: Void = homeStore.loadOverview()
    async let library: Void = libraryStore.load(currentUserID: userID)
    async let chats: Void = chatStore.loadThreads()
    // The Chats tab renders ChatsView, which reads chatStore. Warming
    // chatsV3Store here refetched the same conversation list a second time and
    // left the store the Mentions scope actually reads cold.
    async let chatActivity: Void = chatStore.loadActivity()
    async let access: Void = chatStore.loadAccessRequests()
    async let profile: Void = profileStore.load()
    _ = await (home, library, chats, chatActivity, access, profile)
  }

  @discardableResult
  func updateBaseURL(_ candidate: String) async -> Bool {
    guard !isDemoMode else {
      configurationError = String(localized: "server.demo_locked")
      return false
    }
    guard let url = MaxConfiguration.validHTTPURL(from: candidate) else {
      configurationError = String(localized: "server.invalid")
      return false
    }

    let oldConfiguration = MaxConfiguration.fromBundle()
    if oldConfiguration.baseURL == url {
      configurationError = nil
      return true
    }
    let previousSavedBaseURL = UserDefaults.standard.string(forKey: "vault_baseURL")
    if sessionStore.isAuthenticated { await signOut() }
    UserDefaults.standard.set(url.absoluteString, forKey: "vault_baseURL")

    // Read the saved value back before reporting success. The app previously
    // filtered the user's own address back out and kept calling the old server
    // while telling them the change had been applied. Compare normalized
    // origins, because `url` is already the normalized form of what they typed.
    let newConfiguration = MaxConfiguration.fromBundle()
    guard newConfiguration.baseURL == url else {
      if let previousSavedBaseURL {
        UserDefaults.standard.set(previousSavedBaseURL, forKey: "vault_baseURL")
      } else {
        UserDefaults.standard.removeObject(forKey: "vault_baseURL")
      }
      configurationError = String(localized: "server.invalid")
      return false
    }

    await apiClient.updateConfiguration(newConfiguration)
    configurationError = nil
    return true
  }

  func openPlayer(for item: MaxMediaItem) {
    if activePlayer == nil { playerZoomSourceID = item.id }
    activePlayerQueue = [item]
    activePlayerCatalogKind = nil
    activePlayer = item
  }

  func openPlayer(for item: MaxMediaItem, in items: [MaxMediaItem]) {
    var seen = Set<String>()
    let queue = items.filter { seen.insert($0.id).inserted }
    if activePlayer == nil { playerZoomSourceID = item.id }
    activePlayerQueue = queue.contains(where: { $0.id == item.id }) ? queue : [item]
    activePlayerCatalogKind = nil
    activePlayer = item
  }

  func openCatalogPlayer(
    for item: MaxMediaItem,
    kind: MaxLibraryKindFilter,
    search: String,
    sort: MaxLibrarySort
  ) {
    if activePlayer == nil { playerZoomSourceID = item.id }
    activePlayerCatalogKind = kind
    activePlayerCatalogSearch = search
    activePlayerCatalogSort = sort
    activePlayerQueue = catalogPlayerQueue()
    activePlayer = item
  }

  /// Arms a saved clip and opens the player on its media. The range applies to
  /// the next player open of that media and only that one, so a stale range can
  /// never attach to a later, plain open (desktop's `openClipNext` pattern).
  func openClip(_ clip: MediaClip) async {
    guard let item = await resolveMediaItem(id: clip.mediaId) else { return }
    pendingClip = PendingClipRange(
      clipID: clip.id,
      mediaID: clip.mediaId,
      title: clip.title,
      startSeconds: clip.startSeconds,
      endSeconds: clip.endSeconds
    )
    openPlayer(for: item)
  }

  /// The armed clip for this media. Cleared on every call — matching or not —
  /// so it applies to exactly one playback preparation.
  func consumePendingClip(for mediaID: String) -> PendingClipRange? {
    let armed = pendingClip
    pendingClip = nil
    guard let armed, armed.mediaID == mediaID else { return nil }
    return armed
  }

  /// A media item by id: the loaded catalogs first, then a single-item fetch.
  func resolveMediaItem(id: String) async -> MaxMediaItem? {
    if let hit = libraryStore.catalogItems.first(where: { $0.id == id }) {
      return hit
    }
    if let hit = libraryStore.phase.value?.saved.first(where: { $0.id == id }) {
      return hit
    }
    if let hit = homeStore.overview.value?.browse.first(where: { $0.id == id }) {
      return hit
    }
    return try? await apiClient.mediaItem(id: id)
  }

  var canOpenPreviousPlayer: Bool {
    guard let activePlayer,
          let index = currentPlayerQueue.firstIndex(where: { $0.id == activePlayer.id }) else {
      return false
    }
    return index > 0
  }

  var canOpenNextPlayer: Bool {
    guard let activePlayer,
          let index = currentPlayerQueue.firstIndex(where: { $0.id == activePlayer.id }) else {
      return false
    }
    return index + 1 < currentPlayerQueue.count
      || (activePlayerCatalogKind != nil && libraryStore.hasMoreCatalog)
  }

  func openAdjacentPlayer(offset: Int) async {
    guard offset == -1 || offset == 1, let activePlayer else { return }
    var queue = currentPlayerQueue
    guard let currentIndex = queue.firstIndex(where: { $0.id == activePlayer.id }) else { return }

    if offset > 0,
       currentIndex + 1 >= queue.count,
       activePlayerCatalogKind != nil,
       libraryStore.hasMoreCatalog {
      await libraryStore.loadMoreCatalog()
      queue = currentPlayerQueue
      activePlayerQueue = queue
    }

    guard let refreshedIndex = queue.firstIndex(where: { $0.id == activePlayer.id }) else { return }
    let destination = refreshedIndex + offset

    // Deliberately not animated.
    //
    // `activePlayer` is the item of a fullScreenCover. Animating the swap made
    // SwiftUI dismiss the cover and present it again, so moving to the next video
    // played the whole modal out and back in — the viewer was thrown out of the
    // player and dropped into it again. Replacing the item without a transaction
    // keeps the cover on screen and swaps only its contents, which the player
    // itself cross-fades.
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction) {
      self.activePlayer = queue[destination]
    }
  }

  /// Drops an item from the open player's queue (it was moved to Recently
  /// Deleted from inside the player).
  func removeFromPlayerQueue(id: String) {
    activePlayerQueue.removeAll { $0.id == id }
    playNextQueue.removeAll { $0.id == id }
  }

  var currentPlayerQueue: [MaxMediaItem] {
    activePlayerCatalogKind == nil ? activePlayerQueue : catalogPlayerQueue()
  }

  private func catalogPlayerQueue() -> [MaxMediaItem] {
    guard let kind = activePlayerCatalogKind else { return activePlayerQueue }
    let query = activePlayerCatalogSearch.trimmingCharacters(in: .whitespacesAndNewlines)
    let filtered = libraryStore.catalogItems.filter { item in
      let matchesSearch = query.isEmpty
        || item.title.localizedCaseInsensitiveContains(query)
        || (item.uploader.name?.localizedCaseInsensitiveContains(query) ?? false)
        || (item.workspace?.name?.localizedCaseInsensitiveContains(query) ?? false)
      return matchesSearch && kind.includes(item)
    }
    return activePlayerCatalogSort.apply(to: filtered)
  }

  func openUpload(destination: UploadDestination) {
    activeSheet = .upload(destination)
  }

  func openTransfers() {
    activeSheet = .transfers
  }

  func openMemories(candidate: MemoryCandidate? = nil, fromHome: Bool = false) {
    guard isMemoriesEnabled else { return }
    releaseStore.markDestinationVisited(.memories)
    memoriesStore.prepareOpen(candidate: candidate, fromHome: fromHome)
    isMemoriesPresented = true
  }

  func openWhatsNew() {
    releaseStore.markDestinationVisited(.settings)
    activeSheet = .whatsNew
  }

  func openReleaseDestination(_ destination: ReleaseDestination) {
    releaseStore.markDestinationVisited(destination)
    activeSheet = nil
    switch destination {
    case .home:
      selectedTab = .vault
    case .library:
      selectedTab = .library
    case .create:
      selectedTab = .vault
      openUpload(destination: .personal)
    case .chats:
      selectedTab = .chats
    case .profile, .settings:
      selectedTab = .profile
    case .memories:
      guard isMemoriesEnabled else { return }
      openMemories()
    }
  }

  func openRating(for item: MaxMediaItem) {
    activeSheet = .rating(item)
  }

  func openAccessRequests() {
    activeSheet = .accessRequests
  }

  func toggleFavorite(_ item: MaxMediaItem) async {
    // Update in place instead of reloading the whole catalog: a full reload
    // briefly empties libraryStore.catalogItems, and the player's queue is
    // derived from it, so the active video reset to a black frame on every like.
    // Max 3: one shared heart, explicit target values serialised per item
    // (FavoritesStore). It patches the catalog through `onApplied`.
    favorites.toggle(item, meID: sessionStore.user?.id)
  }

  func persistPlayback(for item: MaxMediaItem, position: Double) async {
    await homeStore.saveHistory(item, position: position)
  }

  private static func demoModeRequested(process: ProcessInfo) -> Bool {
    if process.environment["MAX_DEMO_MODE"] == "1" { return true }
    guard let index = process.arguments.firstIndex(of: "-MAX_DEMO_MODE") else { return false }
    return process.arguments.indices.contains(index + 1)
      && process.arguments[index + 1] == "1"
  }

  private static func demoDefaults() -> UserDefaults {
    UserDefaults(suiteName: "app.max.iphone.demo") ?? UserDefaults()
  }
}

enum AppTab: String, CaseIterable, Identifiable, Hashable {
  case vault
  case library
  case shared
  case chats
  case channels
  case profile

  var id: String { rawValue }

  var titleKey: LocalizedStringKey {
    switch self {
    case .vault: "tab.vault"
    case .library: "tab.library"
    case .shared: "tab.shared"
    case .chats: "tab.chats"
    case .channels: "channels.title"
    case .profile: "tab.profile"
    }
  }

  var symbolName: String {
    switch self {
    case .vault: "archivebox"
    case .library: "rectangle.grid.2x2"
    case .shared: "person.2"
    case .chats: "bubble.left.and.bubble.right"
    case .channels: "antenna.radiowaves.left.and.right"
    case .profile: "person.crop.circle"
    }
  }
}

enum UploadDestination: Identifiable, Hashable {
  case personal
  case workspace(id: String, name: String)
  case chat(id: String, title: String)

  var id: String {
    switch self {
    case .personal: "personal"
    case .workspace(let id, _): "workspace-\(id)"
    case .chat(let id, _): "chat-\(id)"
    }
  }

  var spaceID: String? {
    guard case .workspace(let id, _) = self else { return nil }
    return id
  }
}

enum MaxSheet: Identifiable, Hashable {
  case rating(MaxMediaItem)
  case accessRequests
  case upload(UploadDestination)
  case transfers
  case whatsNew
  case serverSettings

  var id: String {
    switch self {
    case .rating(let item): "rating-\(item.id)"
    case .accessRequests: "access-requests"
    case .upload(let destination): "upload-\(destination.id)"
    case .transfers: "transfers"
    case .whatsNew: "whats-new"
    case .serverSettings: "server-settings"
    }
  }
}

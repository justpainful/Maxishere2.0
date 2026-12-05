import SwiftUI

/// Library, in the spirit of Photos: an edge-to-edge grid that starts at the
/// newest item (bottom), with Years / Months / All floating above the tab bar.
struct MxLibraryView: View {
  enum Zoom: String, CaseIterable, Identifiable {
    case years, months, all
    var id: String { rawValue }
    var titleKey: LocalizedStringKey {
      switch self {
      case .years: "mx.library.years"
      case .months: "mx.library.months"
      case .all: "mx.library.all"
      }
    }
  }

  @Environment(MaxAppModel.self) private var model
  @Environment(MaxRouter.self) private var router
  @Environment(\.horizontalSizeClass) private var sizeClass
  @State private var zoom: Zoom = .all
  @State private var filter: MxFilter = .all
  @State private var rating: MxRateTarget?
  @State private var jumpTo: String?
  @State private var showsCollections = false

  var body: some View {
    let items = filter.apply(model.libraryStore.catalogItems, favorites: model.favorites)
      .sorted { ($0.uploadedDate ?? .distantPast) < ($1.uploadedDate ?? .distantPast) }

    ScrollViewReader { proxy in
      ScrollView {
        if items.isEmpty {
          emptyState
            .containerRelativeFrame(.vertical)
        } else {
          switch zoom {
          case .all:
            MxGrid(items: items, columns: sizeClass == .compact ? 3 : 6, onRate: { rating = MxRateTarget(item: $0) })
          case .months:
            groups(items, by: [.year, .month], style: .month, proxy: proxy)
          case .years:
            groups(items, by: [.year], style: .year, proxy: proxy)
          }
        }
      }
      .defaultScrollAnchor(.top, for: .alignment)
    .defaultScrollAnchor(.bottom, for: .initialOffset)
      .onChange(of: jumpTo) { _, id in
        guard let id else { return }
        Task { @MainActor in
          try? await Task.sleep(for: .milliseconds(80))
          proxy.scrollTo(id, anchor: .top)
          jumpTo = nil
        }
      }
    }
    .safeAreaInset(edge: .bottom) {
      Picker("mx.library.zoom", selection: $zoom.animation(.smooth(duration: 0.3))) {
        ForEach(Zoom.allCases) { zoom in
          Text(zoom.titleKey).tag(zoom)
        }
      }
      .pickerStyle(.segmented)
      .frame(maxWidth: 300)
      .padding(5)
      .glassEffect(.regular, in: Capsule())
      .padding(.bottom, 8)
    }
    .navigationTitle(Text(filter.titleKey))
    .navigationSubtitle(Text("mx.count.items \(items.count)"))
    .toolbarTitleDisplayMode(.inlineLarge)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Picker("mx.library.show", selection: $filter) {
            ForEach(MxFilter.allCases) { filter in
              Label(filter.titleKey, systemImage: filter.symbol).tag(filter)
            }
          }
        } label: {
          Label("mx.library.show", systemImage: filter == .all ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
        }
      }
      ToolbarItem(placement: .topBarTrailing) {
        NavigationLink {
          MxCollectionsView()
        } label: {
          Label("mx.collections.title", systemImage: "rectangle.stack")
        }
        .accessibilityIdentifier("ui_mx_collections")
      }
      ToolbarSpacer(.fixed, placement: .topBarTrailing)
      ToolbarItem(placement: .topBarTrailing) { MxAccountButton() }
    }
    .refreshable { await model.libraryStore.load(currentUserID: model.sessionStore.user?.id) }
    .task {
      if model.libraryStore.catalogItems.isEmpty {
        await model.libraryStore.load(currentUserID: model.sessionStore.user?.id)
      }
      if router.mxLibraryZoomLaunch == "months" {
        router.mxLibraryZoomLaunch = nil
        zoom = .months
      }
      if router.wantsCollectionsOnLaunch {
        router.wantsCollectionsOnLaunch = false
        showsCollections = true
      }
    }
    .sheet(item: $rating) { target in
      MxRateSheet(item: target.item, startsWithPartner: target.forPartner, demoScore: target.demoScore)
    }
    .navigationDestination(isPresented: $showsCollections) { MxCollectionsView() }
    .accessibilityIdentifier("ui_mx_library")
  }

  private enum GroupStyle { case month, year }

  private func groups(_ items: [MaxMediaItem], by components: Set<Calendar.Component>, style: GroupStyle, proxy: ScrollViewProxy) -> some View {
    let calendar = Calendar.current
    var order: [DateComponents] = []
    var buckets: [DateComponents: [MaxMediaItem]] = [:]
    for item in items {
      let key = calendar.dateComponents(components, from: item.uploadedDate ?? .distantPast)
      if buckets[key] == nil { order.append(key) }
      buckets[key, default: []].append(item)
    }
    let columns = sizeClass == .compact ? 1 : (style == .month ? 2 : 3)
    return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: columns), spacing: 14) {
      ForEach(order, id: \.self) { key in
        let members = buckets[key] ?? []
        Button {
          zoom = .all
          jumpTo = members.first?.id
        } label: {
          MxPeriodCard(
            title: title(for: key, style: style),
            count: members.count,
            cover: members.max { ($0.rating ?? 0) < ($1.rating ?? 0) } ?? members[0],
            large: style == .year
          )
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
  }

  private func title(for key: DateComponents, style: GroupStyle) -> String {
    guard let date = Calendar.current.date(from: key) else { return "—" }
    switch style {
    case .month: return date.formatted(.dateTime.month(.wide).year())
    case .year: return date.formatted(.dateTime.year())
    }
  }

  private var emptyState: some View {
    Group {
      if model.libraryStore.catalogPhase.isLoading {
        ProgressView()
      } else {
        MxEmpty(symbol: filter.symbol, titleKey: "mx.library.emptyTitle", messageKey: "mx.library.emptyDetail")
      }
    }
  }
}

/// Library filters (Photos' "Show" menu).
enum MxFilter: String, CaseIterable, Identifiable {
  case all, videos, photos, hearted

  var id: String { rawValue }

  var titleKey: LocalizedStringKey {
    switch self {
    case .all: "mx.library.title"
    case .videos: "mx.filter.videos"
    case .photos: "mx.filter.photos"
    case .hearted: "mx.filter.hearted"
    }
  }

  var symbol: String {
    switch self {
    case .all: "photo.on.rectangle"
    case .videos: "video"
    case .photos: "photo"
    case .hearted: "heart"
    }
  }

  @MainActor
  func apply(_ items: [MaxMediaItem], favorites: FavoritesStore) -> [MaxMediaItem] {
    switch self {
    case .all: items
    case .videos: items.filter(\.isVideo)
    case .photos: items.filter { !$0.isVideo }
    case .hearted: items.filter { favorites.isFavorite($0) }
    }
  }
}

/// The Photos grid: square tiles, 2 pt apart, duration and heart in the corners.
struct MxGrid: View {
  @Environment(MaxAppModel.self) private var model
  let items: [MaxMediaItem]
  var columns: Int = 3
  var onRate: (MaxMediaItem) -> Void = { _ in }

  var body: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: columns), spacing: 2) {
      ForEach(items) { item in
        Button {
          model.openPlayer(for: item, in: items)
        } label: {
          MxTile(item: item, hearted: model.favorites.isFavorite(item), score: myScore(item))
        }
        .buttonStyle(.plain)
        .id(item.id)
        .contextMenu {
          MxItemMenu(item: item, queue: items, onRate: onRate)
        } preview: {
          MxPoster(item: item, aspect: item.displayAspect, cornerRadius: 0)
            .frame(width: 300)
        }
      }
    }
  }

  private func myScore(_ item: MaxMediaItem) -> Int? {
    let meID = model.sessionStore.user?.id
    return model.ratingStore.subjects(for: item.id).first { $0.user.id == meID }?.score
  }
}

struct MxTile: View {
  let item: MaxMediaItem
  var hearted = false
  var score: Int? = nil

  var body: some View {
    Color.clear
      .aspectRatio(1, contentMode: .fit)
      .overlay { M3Poster(item: item) }
      .clipped()
      .overlay(alignment: .bottom) {
        HStack(spacing: 4) {
          if hearted {
            Image(systemName: "heart.fill").font(.caption2.weight(.semibold))
          }
          Spacer(minLength: 0)
          if item.isVideo, let length = Mx.duration(item.duration) {
            Text(verbatim: length).font(.caption2.weight(.semibold).monospacedDigit())
          }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.5), radius: 2)
        .padding(.horizontal, 5)
        .padding(.bottom, 4)
      }
      .overlay(alignment: .topTrailing) {
        if let score {
          Text(verbatim: "\(score)")
            .font(.caption2.weight(.heavy).monospacedDigit())
            .foregroundStyle(score == 10 ? Mx.ink : .white)
            .frame(minWidth: 18, minHeight: 18)
            .background(MxScore.style(score), in: Circle())
            .padding(4)
        }
      }
      .contentShape(Rectangle())
      .m3ZoomSource(id: item.id)
  }
}

/// Photos' Months / Years card: a key picture with the period over it.
struct MxPeriodCard: View {
  let title: String
  let count: Int
  let cover: MaxMediaItem
  var large = false

  var body: some View {
    Color.clear
      .aspectRatio(large ? 4.0 / 3.0 : 16.0 / 10.0, contentMode: .fit)
      .overlay { M3Poster(item: cover) }
      .overlay {
        LinearGradient(colors: [.black.opacity(0.5), .clear, .clear], startPoint: .top, endPoint: .bottom)
      }
      .overlay(alignment: .topLeading) {
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: title)
            .font(large ? .largeTitle.weight(.bold) : .title2.weight(.bold))
          Text("mx.count.items \(count)")
            .font(.subheadline.weight(.medium))
            .opacity(0.85)
        }
        .foregroundStyle(.white)
        .padding(16)
      }
      .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
      .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
  }
}

/// Collections, like Photos' albums: pinned smart albums, then the spaces.
struct MxCollectionsView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    let catalog = model.libraryStore.catalogItems
    let spaces = model.libraryStore.phase.value?.workspaces ?? []
    let columns = Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: sizeClass == .compact ? 2 : 4)

    ScrollView {
      VStack(alignment: .leading, spacing: 28) {
        section("mx.collections.pinned") {
          LazyVGrid(columns: columns, spacing: 18) {
            ForEach([MxFilter.hearted, .videos, .photos]) { filter in
              let members = filter.apply(catalog, favorites: model.favorites)
              NavigationLink {
                MxFilteredGrid(filter: filter)
              } label: {
                MxAlbumTile(titleKey: filter.titleKey, count: members.count, cover: members.last, symbol: filter.symbol)
              }
              .buttonStyle(.plain)
            }
            NavigationLink {
              MxRecentlyDeletedView()
            } label: {
              MxAlbumTile(titleKey: "mx.collections.deleted", count: nil, cover: nil, symbol: "trash")
            }
            .buttonStyle(.plain)
          }
        }

        if !spaces.isEmpty {
          section("mx.collections.spaces") {
            LazyVGrid(columns: columns, spacing: 18) {
              ForEach(spaces) { space in
                NavigationLink {
                  MxSpaceView(space: space)
                } label: {
                  MxAlbumTile(title: space.name ?? "—", count: space.itemCount, seed: space.id, symbol: "square.stack.3d.up")
                }
                .buttonStyle(.plain)
              }
            }
          }
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
    }
    .navigationTitle(Text("mx.collections.title"))
    .toolbarTitleDisplayMode(.inlineLarge)
  }

  private func section<Content: View>(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(titleKey)
        .font(.title3.weight(.bold))
        .accessibilityAddTraits(.isHeader)
      content()
    }
  }
}

/// An album tile: a square cover, then the name and the count under it.
struct MxAlbumTile: View {
  private let title: Text
  private let count: Int?
  private let cover: MaxMediaItem?
  private let seed: String
  private let symbol: String
  private var usesArtwork = false

  init(titleKey: LocalizedStringKey, count: Int?, cover: MaxMediaItem?, symbol: String) {
    title = Text(titleKey)
    self.count = count
    self.cover = cover
    seed = symbol
    self.symbol = symbol
  }

  init(title: String, count: Int?, seed: String, symbol: String) {
    self.title = Text(verbatim: title)
    self.count = count
    cover = nil
    self.seed = seed
    usesArtwork = true
    self.symbol = symbol
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Color.clear
        .aspectRatio(1, contentMode: .fit)
        .overlay {
          if let cover {
            M3Poster(item: cover)
          } else if usesArtwork {
            ZStack(alignment: .bottomLeading) {
              M3Artwork(seed: seed)
              Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.4), radius: 3)
                .padding(10)
            }
          } else {
            ZStack {
              Rectangle().fill(.quaternary)
              Image(systemName: symbol)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(.secondary)
            }
          }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      VStack(alignment: .leading, spacing: 1) {
        title
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.primary)
          .lineLimit(1)
        if let count {
          Text(verbatim: count.formatted())
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
      }
    }
  }
}

/// A smart album pushed from Collections.
struct MxFilteredGrid: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var sizeClass
  let filter: MxFilter
  @State private var rating: MxRateTarget?

  var body: some View {
    let items = filter.apply(model.libraryStore.catalogItems, favorites: model.favorites)
      .sorted { ($0.uploadedDate ?? .distantPast) < ($1.uploadedDate ?? .distantPast) }
    ScrollView {
      if items.isEmpty {
        MxEmpty(symbol: filter.symbol, titleKey: "mx.library.emptyTitle", messageKey: "mx.library.emptyDetail")
          .containerRelativeFrame(.vertical)
      } else {
        MxGrid(items: items, columns: sizeClass == .compact ? 3 : 6, onRate: { rating = MxRateTarget(item: $0) })
      }
    }
    .defaultScrollAnchor(.top, for: .alignment)
    .defaultScrollAnchor(.bottom, for: .initialOffset)
    .navigationTitle(Text(filter.titleKey))
    .navigationSubtitle(Text("mx.count.items \(items.count)"))
    .toolbarTitleDisplayMode(.inlineLarge)
    .sheet(item: $rating) { target in
      MxRateSheet(item: target.item, startsWithPartner: target.forPartner, demoScore: target.demoScore)
    }
  }
}

/// One space: its media as a Photos grid.
struct MxSpaceView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var sizeClass
  let space: WorkspaceSummary
  @State private var rating: MxRateTarget?

  var body: some View {
    let state = model.libraryStore.workspaceMediaByID[space.id] ?? .idle
    let items = (state.value ?? []).sorted { ($0.uploadedDate ?? .distantPast) < ($1.uploadedDate ?? .distantPast) }
    ScrollView {
      if items.isEmpty {
        Group {
          if state.isLoading || state.value == nil && state.errorMessage == nil {
            ProgressView()
          } else if let message = state.errorMessage {
            ContentUnavailableView {
              Label("mx.space.failed", systemImage: "exclamationmark.triangle")
            } description: {
              Text(verbatim: message)
            } actions: {
              Button("mx.action.retry") {
                Task { await model.libraryStore.loadWorkspaceMedia(workspaceID: space.id) }
              }
              .buttonStyle(.glass)
            }
          } else {
            MxEmpty(symbol: "square.stack.3d.up", titleKey: "mx.space.emptyTitle", messageKey: "mx.space.emptyDetail")
          }
        }
        .containerRelativeFrame(.vertical)
      } else {
        MxGrid(items: items, columns: sizeClass == .compact ? 3 : 6, onRate: { rating = MxRateTarget(item: $0) })
      }
    }
    .defaultScrollAnchor(.top, for: .alignment)
    .defaultScrollAnchor(.bottom, for: .initialOffset)
    .navigationTitle(Text(verbatim: space.name ?? "—"))
    .navigationSubtitle(Text("mx.count.items \(items.count)"))
    .toolbarTitleDisplayMode(.inlineLarge)
    .refreshable { await model.libraryStore.loadWorkspaceMedia(workspaceID: space.id) }
    .task {
      if state.value == nil { await model.libraryStore.loadWorkspaceMedia(workspaceID: space.id) }
    }
    .sheet(item: $rating) { target in
      MxRateSheet(item: target.item, startsWithPartner: target.forPartner, demoScore: target.demoScore)
    }
  }
}

/// All spaces, as albums (the sidebar's Spaces and Settings > Shared Spaces).
struct MxSpacesView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    let spaces = model.libraryStore.phase.value?.workspaces ?? []
    ScrollView {
      if spaces.isEmpty {
        MxEmpty(symbol: "square.stack.3d.up", titleKey: "mx.spaces.emptyTitle", messageKey: "mx.spaces.emptyDetail")
          .containerRelativeFrame(.vertical)
      } else {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: sizeClass == .compact ? 2 : 4), spacing: 18) {
          ForEach(spaces) { space in
            NavigationLink {
              MxSpaceView(space: space)
            } label: {
              MxAlbumTile(title: space.name ?? "—", count: space.itemCount, seed: space.id, symbol: "square.stack.3d.up")
            }
            .buttonStyle(.plain)
          }
        }
        .padding(16)
      }
    }
    .navigationTitle(Text("mx.collections.spaces"))
    .toolbarTitleDisplayMode(.inlineLarge)
    .task {
      if model.libraryStore.phase.value == nil {
        await model.libraryStore.load(currentUserID: model.sessionStore.user?.id)
      }
    }
  }
}

/// Recently Deleted, as a plain system list with restore.
struct MxRecentlyDeletedView: View {
  @Environment(MaxAppModel.self) private var model

  var body: some View {
    let items = model.libraryStore.trashedItems
    List {
      if items.isEmpty {
        if model.libraryStore.trashPhase.isLoading {
          ProgressView().frame(maxWidth: .infinity)
        } else {
          MxEmpty(symbol: "trash", titleKey: "mx.deleted.emptyTitle", messageKey: "mx.deleted.emptyDetail")
        }
      } else {
        Section {
          ForEach(items) { trashed in
            HStack(spacing: 12) {
              MxPoster(item: trashed.media, aspect: 1, cornerRadius: 8)
                .frame(width: 54)
              VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: trashed.media.displayTitle).lineLimit(1)
                if let days = trashed.daysUntilPurge {
                  Text("mx.deleted.daysLeft \(days)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
              }
              Spacer(minLength: 0)
            }
            .swipeActions(edge: .trailing) {
              Button {
                Task { _ = await model.libraryStore.restore(trashed) }
              } label: {
                Label("mx.deleted.restore", systemImage: "arrow.uturn.backward")
              }
              .tint(Mx.accent)
            }
          }
        } footer: {
          Text("mx.deleted.footer")
        }
      }
    }
    .navigationTitle(Text("mx.collections.deleted"))
    .task { await model.libraryStore.loadTrash() }
  }
}

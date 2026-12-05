import SwiftUI

enum M3LibraryGrouping: String, CaseIterable, Identifiable, Hashable {
  case years, months, all

  var id: String { rawValue }

  var titleKey: LocalizedStringKey {
    switch self {
    case .years: "max3.library.years"
    case .months: "max3.library.months"
    case .all: "max3.library.all"
    }
  }
}

enum M3LibrarySort: String, CaseIterable, Identifiable, Hashable {
  case newest, oldest, topRated, title

  var id: String { rawValue }

  var titleKey: LocalizedStringKey {
    switch self {
    case .newest: "max3.library.sort.newest"
    case .oldest: "max3.library.sort.oldest"
    case .topRated: "max3.library.sort.topRated"
    case .title: "max3.library.sort.title"
    }
  }

  var symbol: String {
    switch self {
    case .newest: "arrow.down"
    case .oldest: "arrow.up"
    case .topRated: "star"
    case .title: "textformat"
    }
  }
}

/// Library: a Photos-like browser. Years / Months / All, pinch to zoom the
/// grid, select mode, filter & sort. On iPad the sidebar holds the sections
/// and an inspector shows the selected item (three columns).
struct M3LibraryView: View {
  var fixedSection: MaxLibrarySection? = nil

  @Environment(MaxAppModel.self) private var model
  @Environment(MaxRouter.self) private var router
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  @State private var grouping: M3LibraryGrouping = .all
  @State private var sort: M3LibrarySort = .newest
  @State private var columns: Int = 3
  @State private var pinchBase: Int?
  @State private var isSelecting = false
  @State private var selection = Set<String>()
  @State private var inspected: MaxMediaItem?
  @State private var yearFilter: Int?
  @State private var confirmsTrash = false
  @State private var rating: MaxMediaItem?
  @State private var pushedSection: MaxLibrarySection?

  private var section: MaxLibrarySection { fixedSection ?? router.librarySection }
  private var isRegular: Bool { horizontalSizeClass == .regular }
  private var columnRange: ClosedRange<Int> { isRegular ? 3...10 : 2...7 }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        M3SegmentedLens(options: M3LibraryGrouping.allCases, selection: $grouping, title: { $0.titleKey })
          .frame(maxWidth: 360)
          .frame(maxWidth: .infinity)
          .padding(.horizontal, 16)
          .onChange(of: grouping) { _, value in
            if value != .months { yearFilter = nil }
          }

        if let yearFilter {
          HStack {
            Label {
              Text(verbatim: String(yearFilter))
            } icon: {
              Image(systemName: "calendar")
            }
            .font(.subheadline.weight(.semibold))
            Spacer()
            Button("max3.library.showAllYears") { self.yearFilter = nil }
              .font(.subheadline)
          }
          .padding(.horizontal, 16)
        }

        content
      }
      .padding(.bottom, isSelecting ? 90 : 24)
    }
    .m3Background()
    .scrollDismissesKeyboard(.immediately)
    .simultaneousGesture(pinchGesture)
    .navigationTitle(Text(section.titleKey))
    .toolbarTitleMenu {
      if fixedSection == nil {
        ForEach(MaxLibrarySection.allCases) { option in
          Button {
            if option.isMediaGrid {
              router.librarySection = option
            } else {
              pushedSection = option
            }
          } label: {
            Label(option.titleKey, systemImage: option.symbol)
          }
        }
      }
    }
    .toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        if isSelecting {
          Button {
            withAnimation(MaxTokens.Motion.snappy) {
              isSelecting = false
              selection = []
            }
          } label: {
            Text("max3.done").fontWeight(.semibold)
          }
        } else {
          M3SearchButton()
          Menu {
            Button {
              withAnimation(MaxTokens.Motion.snappy) { isSelecting = true }
            } label: {
              Label("max3.library.select", systemImage: "checkmark.circle")
            }
            Section {
              Button {
                zoom(by: -1)
              } label: {
                Label("max3.library.zoomIn", systemImage: "plus.magnifyingglass")
              }
              .disabled(columns <= columnRange.lowerBound)
              Button {
                zoom(by: 1)
              } label: {
                Label("max3.library.zoomOut", systemImage: "minus.magnifyingglass")
              }
              .disabled(columns >= columnRange.upperBound)
            }
            Section {
              Picker(selection: $sort) {
                ForEach(M3LibrarySort.allCases) { option in
                  Label(option.titleKey, systemImage: option.symbol).tag(option)
                }
              } label: {
                Label("max3.library.sortBy", systemImage: "arrow.up.arrow.down")
              }
              .pickerStyle(.menu)
            }
            Section {
              Button {
                model.openUpload(destination: .personal)
              } label: {
                Label("max3.home.upload", systemImage: "arrow.up.circle")
              }
            }
          } label: {
            Label("max3.more", systemImage: "ellipsis")
          }
          .accessibilityIdentifier("ui_max3_more")
          M3AvatarButton()
        }
      }
    }
    .safeAreaInset(edge: .bottom) {
      if isSelecting {
        selectionBar
          .transition(.move(edge: .bottom).combined(with: .opacity))
      }
    }
    .inspector(isPresented: inspectorBinding) {
      if let inspected {
        M3MediaInspector(item: inspected) { rating = inspected }
          .inspectorColumnWidth(min: 300, ideal: 340, max: 420)
      }
    }
    .navigationDestination(item: $pushedSection) { pushed in
      switch pushed {
      case .recentlyDeleted: TrashView()
      case .collections: M3CollectionsView()
      default: SharedView()
      }
    }
    .sheet(item: $rating) { item in
      M3RateSheet(item: item)
    }
    .confirmationDialog("max3.library.trashConfirm", isPresented: $confirmsTrash, titleVisibility: .visible) {
      Button("max3.library.moveToTrash", role: .destructive) {
        let items = selectedItems
        Task {
          for item in items { _ = await model.libraryStore.trash(item) }
          selection = []
          isSelecting = false
        }
      }
      Button("max3.cancel", role: .cancel) {}
    }
    .refreshable { await model.libraryStore.load(currentUserID: model.sessionStore.user?.id) }
    .task {
      if router.wantsCollectionsOnLaunch {
        router.wantsCollectionsOnLaunch = false
        pushedSection = .collections
      }
      columns = isRegular ? 5 : 3
      if model.libraryStore.catalogItems.isEmpty {
        await model.libraryStore.load(currentUserID: model.sessionStore.user?.id)
      }
      // iPad screenshots show the inspector column with an item.
      if isRegular, model.isScreenshotMode, inspected == nil {
        inspected = items.first
      }
    }
  }

  private var inspectorBinding: Binding<Bool> {
    Binding(
      get: { isRegular && inspected != nil },
      set: { if !$0 { inspected = nil } }
    )
  }

  // MARK: Data

  private var items: [MaxMediaItem] {
    var result = model.libraryStore.catalogItems
    switch section {
    case .saved: result = result.filter { model.favorites.isFavorite($0) }
    case .videos: result = result.filter(\.isVideo)
    case .photos: result = result.filter { !$0.isVideo }
    default: break
    }
    if let yearFilter {
      result = result.filter { item in
        item.uploadedDate.map { Calendar.current.component(.year, from: $0) } == yearFilter
      }
    }
    switch sort {
    case .newest: result.sort { ($0.uploadedDate ?? .distantPast) > ($1.uploadedDate ?? .distantPast) }
    case .oldest: result.sort { ($0.uploadedDate ?? .distantPast) < ($1.uploadedDate ?? .distantPast) }
    case .topRated: result.sort { ($0.rating ?? 0) > ($1.rating ?? 0) }
    case .title: result.sort { $0.displayTitle.localizedCompare($1.displayTitle) == .orderedAscending }
    }
    return result
  }

  private var selectedItems: [MaxMediaItem] {
    items.filter { selection.contains($0.id) }
  }

  private struct Bucket: Identifiable {
    let id: String
    let date: Date
    let items: [MaxMediaItem]
  }

  private func buckets(_ items: [MaxMediaItem], byMonth: Bool) -> [Bucket] {
    let calendar = Calendar.current
    var order: [String] = []
    var dates: [String: Date] = [:]
    var grouped: [String: [MaxMediaItem]] = [:]
    for item in items {
      let date = item.uploadedDate ?? .distantPast
      let year = calendar.component(.year, from: date)
      let month = byMonth ? calendar.component(.month, from: date) : 1
      let key = "\(year)-\(month)"
      if grouped[key] == nil {
        order.append(key)
        dates[key] = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? date
        grouped[key] = []
      }
      grouped[key]?.append(item)
    }
    return order.map { key in
      Bucket(id: key, date: dates[key] ?? .distantPast, items: grouped[key] ?? [])
    }
  }

  // MARK: Content

  @ViewBuilder
  private var content: some View {
    let items = self.items
    if model.libraryStore.catalogPhase.isLoading && items.isEmpty {
      ProgressView()
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    } else if items.isEmpty {
      VStack(spacing: 10) {
        Image(systemName: section.symbol)
          .font(.system(size: 34, weight: .light))
          .foregroundStyle(MaxTokens.Role.text3)
        Text("max3.library.empty")
          .font(.headline)
        Text("max3.library.empty.subtitle")
          .font(.subheadline)
          .foregroundStyle(MaxTokens.Role.text2)
          .multilineTextAlignment(.center)
      }
      .frame(maxWidth: .infinity)
      .padding(.top, 80)
      .padding(.horizontal, 32)
    } else {
      switch grouping {
      case .years:
        yearsGrid(items)
      case .months:
        LazyVStack(alignment: .leading, spacing: 18, pinnedViews: [.sectionHeaders]) {
          ForEach(buckets(items, byMonth: true)) { bucket in
            Section {
              grid(bucket.items, all: items)
            } header: {
              Text(bucket.date, format: .dateTime.month(.wide).year())
                .font(.headline)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(MaxTokens.Role.background.opacity(0.92))
            }
          }
        }
      case .all:
        grid(items, all: items)
      }
    }
  }

  private func yearsGrid(_ items: [MaxMediaItem]) -> some View {
    let years = buckets(items, byMonth: false)
    return LazyVGrid(
      columns: [GridItem(.adaptive(minimum: isRegular ? 260 : 300), spacing: 14)],
      spacing: 14
    ) {
      ForEach(years) { bucket in
        Button {
          withAnimation(MaxTokens.Motion.smooth) {
            yearFilter = Calendar.current.component(.year, from: bucket.date)
            grouping = .months
          }
        } label: {
          ZStack(alignment: .bottomLeading) {
            if let cover = bucket.items.first {
              M3Poster(item: cover)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 2) {
              Text(bucket.date, format: .dateTime.year())
                .font(.system(size: 30, weight: .bold, design: .rounded))
              Text("max3.library.itemsCount \(bucket.items.count)")
                .font(.subheadline.weight(.medium))
                .opacity(0.85)
            }
            .foregroundStyle(.white)
            .padding(16)
          }
          .frame(height: 200)
          .clipShape(RoundedRectangle(cornerRadius: MaxTokens.Radius.panel, style: .continuous))
          .contentShape(RoundedRectangle(cornerRadius: MaxTokens.Radius.panel, style: .continuous))
        }
        .buttonStyle(M3PressStyle())
      }
    }
    .padding(.horizontal, 16)
  }

  private func grid(_ items: [MaxMediaItem], all: [MaxMediaItem]) -> some View {
    LazyVGrid(
      columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: columns),
      spacing: 2
    ) {
      ForEach(items) { item in
        tile(item, queue: all)
          .onAppear {
            if item.id == all.last?.id, model.libraryStore.hasMoreCatalog {
              Task { await model.libraryStore.loadMoreCatalog() }
            }
          }
      }
    }
    .animation(MaxTokens.Motion.morph, value: columns)
  }

  private func tile(_ item: MaxMediaItem, queue: [MaxMediaItem]) -> some View {
    let isSelected = selection.contains(item.id)
    return Color.clear
      .aspectRatio(1, contentMode: .fit)
      .overlay { M3Poster(item: item) }
      .clipped()
      .overlay(alignment: .bottomTrailing) {
        if item.isVideo, let duration = item.duration, columns <= 5 {
          Text(Duration.seconds(duration), format: .time(pattern: .minuteSecond))
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.5), radius: 2)
            .padding(5)
        }
      }
      .overlay(alignment: .bottomLeading) {
        if model.favorites.isFavorite(item) {
          if columns <= 4 {
            // Saved for both: who hearted it.
            M3SavedByAvatars(item: item, size: 16)
              .padding(4)
          } else {
            Image(systemName: "heart.fill")
              .font(.system(size: 11, weight: .bold))
              .foregroundStyle(.white)
              .shadow(color: .black.opacity(0.5), radius: 2)
              .padding(5)
          }
        }
      }
      .overlay {
        if isSelecting {
          ZStack(alignment: .bottomTrailing) {
            if isSelected { Color.white.opacity(0.25) }
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
              .font(.system(size: 22, weight: .semibold))
              .symbolRenderingMode(.palette)
              .foregroundStyle(.white, isSelected ? customize.accentColor : Color.black.opacity(0.2))
              .padding(6)
          }
        }
      }
      .overlay {
        if inspected?.id == item.id, isRegular {
          Rectangle().strokeBorder(customize.accentColor, lineWidth: 3)
        }
      }
      .m3ZoomSource(id: item.id)
      .contentShape(Rectangle())
      .onTapGesture { tap(item, queue: queue) }
      .contextMenu {
        Button {
          model.openPlayer(for: item, in: queue)
        } label: {
          Label("max3.library.open", systemImage: "play")
        }
        Button {
          model.favorites.toggle(item, meID: model.sessionStore.user?.id)
        } label: {
          if model.favorites.isFavorite(item) {
            Label("max3.saves.unsave", systemImage: "heart.slash")
          } else {
            Label("max3.saves.save", systemImage: "heart")
          }
        }
        Button {
          rating = item
        } label: {
          Label("max3.duo.rate", systemImage: "star")
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: item.displayTitle))
      .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
      .accessibilityIdentifier("ui_max3_library_item_\(item.id)")
  }

  private func tap(_ item: MaxMediaItem, queue: [MaxMediaItem]) {
    if isSelecting {
      if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
    } else if isRegular {
      withAnimation(MaxTokens.Motion.smooth) { inspected = item }
    } else {
      model.openPlayer(for: item, in: queue)
    }
  }

  // MARK: Selection bar

  private var selectionBar: some View {
    let items = selectedItems
    return HStack(spacing: 12) {
      Text("max3.library.selectedCount \(items.count)")
        .font(.subheadline.weight(.semibold))
        .padding(.leading, 6)
      Spacer(minLength: 8)
      M3CapsuleGroup(buttons: [
        M3CapsuleButton(id: "heart", symbol: "heart", labelKey: "max3.saves.save") {
          for item in items { model.favorites.set(item, to: true, announce: false, meID: model.sessionStore.user?.id) }
        },
        M3CapsuleButton(id: "rate", symbol: "star", labelKey: "max3.duo.rate") {
          rating = items.first
        },
        M3CapsuleButton(id: "trash", symbol: "trash", labelKey: "max3.library.moveToTrash", tint: MaxTokens.Role.danger) {
          confirmsTrash = true
        },
      ])
      .disabled(items.isEmpty)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }

  // MARK: Zoom

  private var pinchGesture: some Gesture {
    MagnifyGesture()
      .onChanged { value in
        let base = pinchBase ?? columns
        if pinchBase == nil { pinchBase = columns }
        let target = Int((Double(base) / value.magnification).rounded())
        let clamped = min(max(target, columnRange.lowerBound), columnRange.upperBound)
        if clamped != columns {
          withAnimation(MaxTokens.Motion.morph) { columns = clamped }
        }
      }
      .onEnded { _ in pinchBase = nil }
  }

  private func zoom(by delta: Int) {
    let next = min(max(columns + delta, columnRange.lowerBound), columnRange.upperBound)
    withAnimation(MaxTokens.Motion.morph) { columns = next }
  }
}

/// The iPad inspector column: the selected item, with its actions.
struct M3MediaInspector: View {
  let item: MaxMediaItem
  let onRate: () -> Void
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        M3Poster(item: item, contentMode: .fit)
          .aspectRatio(item.displayAspect, contentMode: .fit)
          .clipShape(RoundedRectangle(cornerRadius: MaxTokens.Radius.card, style: .continuous))
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 8) {
            Text(verbatim: item.displayTitle)
              .font(.title3.weight(.semibold))
            M3SavedByAvatars(item: item, size: 20, onMedia: false)
          }
          if let date = item.uploadedDate {
            Text(date, format: .dateTime.day().month(.wide).year())
              .font(.subheadline)
              .foregroundStyle(MaxTokens.Role.text2)
          }
        }
        Button {
          model.openPlayer(for: item)
        } label: {
          Label(playKey, systemImage: "play.fill")
            .font(.headline)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(customize.accentColor)
        .foregroundStyle(customize.accent.onAccent)

        M3CapsuleGroup(buttons: [
          M3CapsuleButton(id: "heart", symbol: "heart", labelKey: "max3.saves.save",
                          isOn: model.favorites.isFavorite(item), tint: MaxTokens.Duo.partner) {
            model.favorites.toggle(item, meID: model.sessionStore.user?.id)
          },
          M3CapsuleButton(id: "rate", symbol: "star", labelKey: "max3.duo.rate", action: onRate),
        ])

        duoScores

        VStack(spacing: 0) {
          infoRow("max3.library.info.kind", value: kindKey)
          Divider()
          infoRow("max3.library.info.size", text: ByteCountFormatter.string(fromByteCount: Int64(item.sizeBytes), countStyle: .file))
          if let width = item.width, let height = item.height {
            Divider()
            infoRow("max3.library.info.dimensions", text: "\(width) x \(height)")
          }
          if let name = item.uploader.name {
            Divider()
            infoRow("max3.library.info.addedBy", text: name)
          }
        }
        .background(MaxTokens.Role.group, in: RoundedRectangle(cornerRadius: MaxTokens.Radius.group, style: .continuous))
      }
      .padding(16)
    }
  }

  /// Both judges' scores; the partner's stays hidden until you have rated.
  @ViewBuilder
  private var duoScores: some View {
    let meID = model.sessionStore.user?.id
    let subjects = model.ratingStore.subjects(for: item.id)
    let mine = subjects.first { $0.user.id == meID }
    let theirs = subjects.first { $0.user.id != meID }
    if mine != nil || theirs != nil {
      HStack(spacing: 12) {
        HStack(spacing: 6) {
          M3ScoreBadge(score: mine?.score, tint: MaxTokens.Duo.me, size: 28)
          Text("max3.duo.you")
            .font(.subheadline)
        }
        if let theirs {
          HStack(spacing: 6) {
            if mine?.score == nil, theirs.score != nil {
              Image(systemName: "eye.slash")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(MaxTokens.Role.text3)
                .frame(width: 28, height: 28)
                .background(MaxTokens.Role.surface2, in: Circle())
            } else {
              M3ScoreBadge(score: theirs.score, tint: MaxTokens.Duo.partner, size: 28)
            }
            Text(verbatim: theirs.user.displayName.split(separator: " ").first.map(String.init) ?? theirs.user.displayName)
              .font(.subheadline)
          }
        }
        Spacer(minLength: 0)
      }
      .padding(12)
      .background(MaxTokens.Role.group, in: RoundedRectangle(cornerRadius: MaxTokens.Radius.group, style: .continuous))
    }
  }

  private var playKey: LocalizedStringKey {
    item.isVideo ? "max3.library.play" : "max3.library.open"
  }

  private var kindKey: LocalizedStringKey {
    item.isVideo ? "max3.library.info.video" : "max3.library.info.photo"
  }

  private func infoRow(_ key: LocalizedStringKey, value: LocalizedStringKey) -> some View {
    HStack {
      Text(key).foregroundStyle(MaxTokens.Role.text2)
      Spacer()
      Text(value)
    }
    .font(.subheadline)
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
  }

  private func infoRow(_ key: LocalizedStringKey, text: String) -> some View {
    HStack {
      Text(key).foregroundStyle(MaxTokens.Role.text2)
      Spacer()
      Text(verbatim: text)
    }
    .font(.subheadline)
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
  }
}

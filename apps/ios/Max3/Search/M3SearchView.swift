import SwiftUI

/// Search, like the web's Spotlight: one field over media, collections,
/// people, chats, settings rows (each opens its page) and commands (Upload,
/// Shuffle, Toggle appearance, Open Duo...). Filter chips (`type:video`,
/// `score:>=8`, `by:nora`, `hearted`, `unrated`, a year, and their Arabic
/// forms) narrow the media; text is folded for Arabic. Recent searches stay
/// on the device.
struct M3SearchView: View {
  /// Presented as a sheet (iPhone with a full tab bar) rather than as a tab.
  var isSheet = false

  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(M3CollectionsStore.self) private var collectionsStore
  @Environment(\.dismiss) private var dismiss
  @Environment(MaxRouter.self) private var router
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.locale) private var locale
  @AppStorage("max3.search.recent") private var recentStore = ""

  private var query: M3SearchQuery { M3SearchQuery.parse(router.searchQuery) }
  private var needle: String { query.text }
  private var isArabic: Bool { locale.language.languageCode == .arabic }

  var body: some View {
    @Bindable var router = router
    ScrollView {
      VStack(alignment: .leading, spacing: 22) {
        chipRail
        if query.isEmpty {
          idle
        } else if results.isEmpty {
          ContentUnavailableView.search(text: router.searchQuery.trimmingCharacters(in: .whitespaces))
            .padding(.top, 40)
        } else {
          resultsView
        }
      }
      .padding(16)
      .frame(maxWidth: 900)
      .frame(maxWidth: .infinity)
    }
    .scrollDismissesKeyboard(.interactively)
    .m3Background()
    .navigationTitle(Text("max3.search.title"))
    .searchable(text: $router.searchQuery, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("max3.search.spotlightPrompt"))
    .autocorrectionDisabled()
    .textInputAutocapitalization(.never)
    .onSubmit(of: .search) { remember(router.searchQuery) }
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        if isSheet {
          Button {
            dismiss()
          } label: {
            Label("max3.done", systemImage: "checkmark")
          }
        } else {
          M3AvatarButton()
        }
      }
    }
    .task {
      if collectionsStore.collections(model).isEmpty, model.libraryStore.phase.value == nil {
        await model.libraryStore.load(currentUserID: model.sessionStore.user?.id)
      }
      if model.chatStore.threads.value == nil {
        await model.chatStore.loadThreads(loadSelectedMessages: false)
      }
    }
    .onChange(of: router.selection) { _, _ in
      if isSheet { dismiss() }
    }
    .accessibilityIdentifier("ui_max3_search")
  }

  // MARK: Chips

  /// Active filters first (tap to remove), then suggestions to add.
  private var chipRail: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(query.tokens) { token in
          Button {
            withAnimation(MaxTokens.Motion.snappy) {
              router.searchQuery = M3SearchQuery.removing(token, from: router.searchQuery) + " "
            }
          } label: {
            HStack(spacing: 6) {
              Image(systemName: symbol(for: token.filter))
                .font(.system(size: 13, weight: .semibold))
              Text(verbatim: label(for: token.filter))
                .font(.subheadline.weight(.semibold))
              Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .opacity(0.8)
            }
            .foregroundStyle(customize.accent.onAccent)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(customize.accentColor, in: Capsule())
          }
          .buttonStyle(M3PressStyle())
          .transition(.scale.combined(with: .opacity))
          .accessibilityLabel(Text("max3.search.removeFilter \(label(for: token.filter))"))
        }
        ForEach(suggestions, id: \.token) { suggestion in
          Button {
            add(suggestion.token)
          } label: {
            HStack(spacing: 6) {
              Image(systemName: suggestion.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(suggestion.tint)
              Text(verbatim: suggestion.label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MaxTokens.Role.text)
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(MaxTokens.Role.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(MaxTokens.Role.cardBorder, lineWidth: 0.5))
          }
          .buttonStyle(M3PressStyle())
        }
      }
      .padding(.horizontal, 16)
      .animation(MaxTokens.Motion.snappy, value: query.tokens)
    }
    .padding(.horizontal, -16)
    .scrollClipDisabled()
    .accessibilityIdentifier("ui_max3_search_chips")
  }

  private struct Suggestion {
    let token: String
    let label: String
    let symbol: String
    let tint: Color
  }

  /// Chips for filters not in the query yet, written in the UI's language.
  private var suggestions: [Suggestion] {
    var list: [Suggestion] = []
    if query.kind == nil {
      list.append(Suggestion(token: isArabic ? "نوع:فيديو" : "type:video",
                             label: String(localized: "max3.search.chip.videos"), symbol: "video", tint: .blue))
      list.append(Suggestion(token: isArabic ? "نوع:صورة" : "type:photo",
                             label: String(localized: "max3.search.chip.photos"), symbol: "photo", tint: .orange))
    }
    if query.score == nil {
      list.append(Suggestion(token: isArabic ? "تقييم:>=8" : "score:>=8",
                             label: String(localized: "max3.search.chip.score8"), symbol: "star.fill", tint: MaxTokens.Duo.both))
    }
    if !query.hearted {
      list.append(Suggestion(token: isArabic ? "مفضلة" : "hearted",
                             label: String(localized: "max3.search.chip.hearted"), symbol: "heart.fill", tint: MaxTokens.Duo.partner))
    }
    if !query.unrated {
      list.append(Suggestion(token: isArabic ? "غير_مقيم" : "unrated",
                             label: String(localized: "max3.search.chip.unrated"), symbol: "star.slash", tint: .gray))
    }
    if query.by == nil, let partner = M3Pair.partner(model) {
      let first = partner.firstName.split(separator: " ").first.map(String.init) ?? partner.firstName
      list.append(Suggestion(token: (isArabic ? "من:" : "by:") + first,
                             label: String(localized: "max3.search.chip.by \(first)"), symbol: "person.fill", tint: MaxTokens.Duo.partner))
    }
    if query.year == nil {
      for year in recentYears.prefix(3) {
        list.append(Suggestion(token: String(year), label: String(year), symbol: "calendar", tint: .teal))
      }
    }
    return list
  }

  private func add(_ token: String) {
    let trimmed = router.searchQuery.trimmingCharacters(in: .whitespaces)
    withAnimation(MaxTokens.Motion.snappy) {
      router.searchQuery = (trimmed.isEmpty ? "" : trimmed + " ") + token + " "
    }
  }

  private func symbol(for filter: M3SearchQuery.Token.Filter) -> String {
    switch filter {
    case .kind(let kind): kind == .video ? "video" : "photo"
    case .score: "star.fill"
    case .by: "person.fill"
    case .hearted: "heart.fill"
    case .unrated: "star.slash"
    case .year: "calendar"
    }
  }

  private func label(for filter: M3SearchQuery.Token.Filter) -> String {
    switch filter {
    case .kind(let kind):
      return String(localized: kind == .video ? "max3.search.chip.videos" : "max3.search.chip.photos")
    case .score(let score):
      // Isolated left to right so "≥ 8" never mirrors in Arabic.
      let symbol: String
      switch score.op {
      case .atLeast: symbol = "\u{2265}"
      case .above: symbol = ">"
      case .atMost: symbol = "\u{2264}"
      case .below: symbol = "<"
      case .equal: symbol = "="
      }
      let value = "\u{2066}\(symbol)\u{2009}\(score.value.formatted())\u{2069}"
      return String(localized: "max3.search.chip.scoreValue \(value)")
    case .by(let name):
      return String(localized: "max3.search.chip.by \(name)")
    case .hearted:
      return String(localized: "max3.search.chip.hearted")
    case .unrated:
      return String(localized: "max3.search.chip.unrated")
    case .year(let year):
      return String(year)
    }
  }

  private var recentYears: [Int] {
    let years = Set(M3HomeData.allItems(model).compactMap { $0.uploadedDate.map { Calendar.current.component(.year, from: $0) } })
    return years.sorted(by: >)
  }

  // MARK: Idle (no query)

  private var recents: [String] {
    recentStore.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
  }

  private func remember(_ raw: String) {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    let list = [text] + recents.filter { $0 != text }
    recentStore = list.prefix(8).joined(separator: "\n")
  }

  private var idle: some View {
    VStack(alignment: .leading, spacing: 22) {
      if !recents.isEmpty {
        VStack(alignment: .leading, spacing: 8) {
          M3SectionHeader(titleKey: "max3.search.recent", trailing: "max3.search.clear") {
            withAnimation(MaxTokens.Motion.snappy) { recentStore = "" }
          }
          group {
            ForEach(Array(recents.enumerated()), id: \.element) { index, recent in
              if index > 0 { divider }
              Button {
                router.searchQuery = recent + " "
              } label: {
                rowLabel(symbol: "clock.arrow.circlepath", tint: MaxTokens.Role.text3, title: recent, plainIcon: true)
              }
              .buttonStyle(.plain)
            }
          }
        }
      }

      VStack(alignment: .leading, spacing: 8) {
        M3SectionHeader(titleKey: "max3.search.commands")
        group {
          ForEach(Array(commands.prefix(5).enumerated()), id: \.element.id) { index, command in
            if index > 0 { divider }
            commandRow(command)
          }
        }
      }

      let recent = Array(M3HomeData.recentlyAdded(model).prefix(8))
      if !recent.isEmpty {
        VStack(alignment: .leading, spacing: 8) {
          M3SectionHeader(titleKey: "max3.widget.recentlyAdded")
          ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 10) {
              ForEach(recent) { item in
                Button {
                  play(item, in: recent)
                } label: {
                  VStack(alignment: .leading, spacing: 6) {
                    M3Poster(item: item)
                      .frame(width: 120, height: 120)
                      .clipShape(RoundedRectangle(cornerRadius: MaxTokens.Radius.card, style: .continuous))
                    Text(verbatim: item.displayTitle)
                      .font(.caption.weight(.medium))
                      .lineLimit(1)
                      .frame(width: 120, alignment: .leading)
                  }
                }
                .buttonStyle(M3PressStyle())
              }
            }
          }
          .scrollClipDisabled()
        }
      }
    }
  }

  // MARK: Results

  private struct Results {
    var commands: [M3SearchCommand] = []
    var media: [MaxMediaItem] = []
    var collections: [CollectionSummary] = []
    var people: [M3SearchPerson] = []
    var chats: [ChatThread] = []
    var settings: [M3SearchSetting] = []

    var isEmpty: Bool {
      commands.isEmpty && media.isEmpty && collections.isEmpty && people.isEmpty && chats.isEmpty && settings.isEmpty
    }
  }

  private var results: Results {
    var out = Results()
    let words = query.words
    func matches(_ fields: [String?]) -> Bool {
      guard !words.isEmpty else { return false }
      let folded = fields.compactMap { $0 }.map(M3SearchFold.fold).joined(separator: " ")
      return words.allSatisfy { folded.contains($0) }
    }
    out.media = mediaResults
    // Only words (no filters) search the other groups.
    if !query.hasFilters {
      out.commands = commands.filter { matches([$0.title] + $0.keywords) }
      out.collections = collectionsStore.collections(model).filter { matches([$0.name]) }
      out.people = people.filter { matches([$0.name]) }
      out.chats = (model.chatStore.threads.value ?? []).filter { matches([$0.displayTitle]) }
      out.settings = M3SearchSetting.all.filter { matches([$0.title] + $0.keywords) }
    }
    return out
  }

  private var mediaResults: [MaxMediaItem] {
    let meID = model.sessionStore.user?.id
    let words = query.words
    let by = query.by
    return M3HomeData.allItems(model).filter { item in
      if let kind = query.kind {
        if kind == .video, !item.isVideo { return false }
        if kind == .photo, item.isVideo { return false }
      }
      if query.hearted, !model.favorites.isFavorite(item) { return false }
      let subjects = model.ratingStore.subjects(for: item.id)
      let mine = subjects.first { $0.user.id == meID }?.score ?? item.rating
      if query.unrated, mine != nil { return false }
      if let score = query.score {
        // Your score once you have rated (the badge shows it); before that
        // your partner's.
        let theirs = subjects.first { $0.user.id != meID }?.score
        if !score.accepts(mine ?? theirs) { return false }
      }
      if let year = query.year {
        guard let date = item.uploadedDate, Calendar.current.component(.year, from: date) == year else { return false }
      }
      if let by {
        guard M3SearchFold.matches(item.uploader.name, by) else { return false }
      }
      guard !words.isEmpty else { return true }
      let folded = [item.displayTitle, item.uploader.name, item.workspace?.name]
        .compactMap { $0 }.map(M3SearchFold.fold).joined(separator: " ")
      return words.allSatisfy { folded.contains($0) }
    }
    .sorted { ($0.uploadedDate ?? .distantPast) > ($1.uploadedDate ?? .distantPast) }
  }

  private var people: [M3SearchPerson] {
    var seen = Set<String>()
    var list: [M3SearchPerson] = []
    if let partner = M3Pair.partner(model) {
      seen.insert(partner.id)
      list.append(M3SearchPerson(id: partner.id, name: partner.name, avatarURL: partner.avatarURL, isPartner: true))
    }
    for item in M3HomeData.allItems(model) {
      guard let name = item.uploader.name, let uploaderID = item.uploader.id,
            seen.insert(uploaderID).inserted else { continue }
      list.append(M3SearchPerson(id: uploaderID, name: name, avatarURL: item.uploader.avatarUrl, isPartner: false))
    }
    return list
  }

  @ViewBuilder
  private var resultsView: some View {
    let found = results
    if !found.commands.isEmpty {
      section("max3.search.commands") {
        ForEach(Array(found.commands.prefix(4).enumerated()), id: \.element.id) { index, command in
          if index > 0 { divider }
          commandRow(command)
        }
      }
    }
    if !found.media.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          M3SectionHeader(titleKey: "max3.search.media")
          Spacer()
          Text("max3.collections.count \(found.media.count)")
            .font(.caption)
            .foregroundStyle(MaxTokens.Role.text3)
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: horizontalSizeClass == .regular ? 130 : 104), spacing: 4)], spacing: 4) {
          ForEach(found.media.prefix(60)) { item in
            Button {
              remember(router.searchQuery)
              play(item, in: found.media)
            } label: {
              Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { M3Poster(item: item) }
                .overlay(alignment: .bottomLeading) { mediaBadge(item) }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(M3PressStyle())
            .accessibilityLabel(Text(verbatim: item.displayTitle))
          }
        }
      }
    }
    if !found.collections.isEmpty {
      section("max3.library.section.collections") {
        ForEach(Array(found.collections.prefix(5).enumerated()), id: \.element.id) { index, collection in
          if index > 0 { divider }
          Button {
            remember(router.searchQuery)
            openCollections()
          } label: {
            HStack(spacing: 12) {
              M3CollectionMosaic(items: collectionsStore.previews[collection.id] ?? [], cornerRadius: 8, gap: 1)
                .frame(width: 34, height: 34)
              Text(verbatim: collection.name ?? String(localized: "max3.collections.untitled"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MaxTokens.Role.text)
              Spacer(minLength: 0)
              chevron
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
    }
    if !found.people.isEmpty {
      section("max3.search.people") {
        ForEach(Array(found.people.prefix(5).enumerated()), id: \.element.id) { index, person in
          if index > 0 { divider }
          Button {
            let first = person.name.split(separator: " ").first.map(String.init) ?? person.name
            router.searchQuery = (isArabic ? "من:" : "by:") + first + " "
          } label: {
            HStack(spacing: 12) {
              M3Avatar(url: person.avatarURL, name: person.name, size: 34,
                       ring: person.isPartner ? MaxTokens.Duo.partner : nil)
              VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: person.name)
                  .font(.subheadline.weight(.medium))
                  .foregroundStyle(MaxTokens.Role.text)
                if person.isPartner {
                  Text("max3.search.partner")
                    .font(.caption)
                    .foregroundStyle(MaxTokens.Duo.partner)
                }
              }
              Spacer(minLength: 0)
              Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 17))
                .foregroundStyle(MaxTokens.Role.text3)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
    }
    if !found.chats.isEmpty {
      section("max3.search.chats") {
        ForEach(Array(found.chats.prefix(5).enumerated()), id: \.element.id) { index, thread in
          if index > 0 { divider }
          Button {
            remember(router.searchQuery)
            router.open(.chats)
          } label: {
            HStack(spacing: 12) {
              M3Avatar(url: thread.avatarUrl, name: thread.displayTitle, size: 34)
              Text(verbatim: thread.displayTitle)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MaxTokens.Role.text)
              Spacer(minLength: 0)
              chevron
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
    }
    if !found.settings.isEmpty {
      section("max3.search.settings") {
        ForEach(Array(found.settings.prefix(6).enumerated()), id: \.element.id) { index, setting in
          if index > 0 { divider }
          Button {
            remember(router.searchQuery)
            openSettings(setting.path)
          } label: {
            rowLabel(symbol: setting.symbol, tint: setting.tint, title: setting.title)
          }
          .buttonStyle(.plain)
        }
      }
    }
  }

  @ViewBuilder
  private func mediaBadge(_ item: MaxMediaItem) -> some View {
    HStack(spacing: 4) {
      if model.favorites.isFavorite(item) {
        Image(systemName: "heart.fill")
          .font(.system(size: 10, weight: .bold))
          .foregroundStyle(MaxTokens.Duo.partner)
      }
      if let score = model.ratingStore.subjects(for: item.id).first(where: { $0.user.id == model.sessionStore.user?.id })?.score ?? item.rating {
        Text(verbatim: "\(score)")
          .font(.caption2.weight(.bold).monospacedDigit())
          .foregroundStyle(MaxTokens.Rating.color(for: score))
      }
    }
    .padding(.horizontal, 6)
    .padding(.vertical, 3)
    .background(.black.opacity(0.45), in: Capsule())
    .padding(5)
    .opacity(model.favorites.isFavorite(item) || item.rating != nil ? 1 : 0)
  }

  // MARK: Rows and groups

  private func section<Content: View>(_ key: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      M3SectionHeader(titleKey: key)
      group(content: content)
    }
  }

  private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    VStack(spacing: 0) { content() }
      .background(MaxTokens.Role.surface, in: RoundedRectangle(cornerRadius: MaxTokens.Radius.group, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: MaxTokens.Radius.group, style: .continuous)
          .strokeBorder(MaxTokens.Role.cardBorder.opacity(0.6), lineWidth: 0.5)
      )
  }

  private var divider: some View {
    Rectangle()
      .fill(MaxTokens.Role.hairline)
      .frame(height: 0.5)
      .padding(.leading, 54)
  }

  private var chevron: some View {
    Image(systemName: "chevron.forward")
      .font(.caption.weight(.semibold))
      .foregroundStyle(MaxTokens.Role.text3)
  }

  private func rowLabel(symbol: String, tint: Color, title: String, plainIcon: Bool = false) -> some View {
    HStack(spacing: 12) {
      if plainIcon {
        Image(systemName: symbol)
          .font(.system(size: 15, weight: .medium))
          .foregroundStyle(tint)
          .frame(width: 30, height: 30)
      } else {
        Image(systemName: symbol)
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(.white)
          .frame(width: 30, height: 30)
          .background(tint.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
      }
      Text(verbatim: title)
        .font(.subheadline.weight(.medium))
        .foregroundStyle(MaxTokens.Role.text)
        .lineLimit(1)
      Spacer(minLength: 0)
      chevron
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 9)
    .contentShape(Rectangle())
  }

  private func commandRow(_ command: M3SearchCommand) -> some View {
    Button {
      remember(router.searchQuery)
      run(command)
    } label: {
      rowLabel(symbol: command.symbol, tint: command.tint, title: command.title)
    }
    .buttonStyle(.plain)
  }

  // MARK: Commands

  private var commands: [M3SearchCommand] {
    var list: [M3SearchCommand] = [
      M3SearchCommand(id: "upload", key: "max3.command.upload", symbol: "arrow.up.circle", tint: .blue,
                      keywords: ["upload", "add", "import", "رفع", "اضافه", "تحميل"]),
      M3SearchCommand(id: "shuffle", key: "max3.command.shuffle", symbol: "shuffle", tint: .purple,
                      keywords: ["shuffle", "random", "play", "عشوائي", "تشغيل"]),
      M3SearchCommand(id: "appearance", key: "max3.command.appearance", symbol: "circle.lefthalf.filled", tint: .gray,
                      keywords: ["dark", "light", "appearance", "theme", "mode", "داكن", "فاتح", "مظهر", "الوضع"]),
      M3SearchCommand(id: "duo", key: "max3.command.duo", symbol: "person.2.fill", tint: MaxTokens.Duo.partner,
                      keywords: ["duo", "rate", "partner", "ثنائي", "تقييم", "شريك"]),
      M3SearchCommand(id: "collections", key: "max3.command.collections", symbol: "rectangle.stack", tint: .indigo,
                      keywords: ["collections", "albums", "مجموعات", "مجموعه", "البومات"]),
      M3SearchCommand(id: "library", key: "max3.command.library", symbol: "photo.on.rectangle.angled", tint: .orange,
                      keywords: ["library", "photos", "videos", "مكتبه", "صور"]),
      M3SearchCommand(id: "watch", key: "max3.command.watch", symbol: "play.rectangle.on.rectangle", tint: .red,
                      keywords: ["watch", "feed", "مشاهده", "شاهد"]),
      M3SearchCommand(id: "chats", key: "max3.command.chats", symbol: "bubble.left.and.bubble.right.fill", tint: .green,
                      keywords: ["chats", "messages", "محادثات", "رسائل"]),
      M3SearchCommand(id: "customize", key: "max3.command.customize", symbol: "paintpalette", tint: customize.accentColor,
                      keywords: ["customize", "accent", "color", "icon", "تخصيص", "لون", "ايقونه"]),
      M3SearchCommand(id: "settings", key: "max3.command.settings", symbol: "gearshape", tint: .gray,
                      keywords: ["settings", "preferences", "اعدادات", "الاعدادات"]),
    ]
    if model.doubleLockStore.isEnabled {
      list.append(M3SearchCommand(id: "lock", key: "max3.command.lock", symbol: "lock.fill", tint: .blue,
                                  keywords: ["lock", "double", "قفل"]))
    }
    return list
  }

  private func run(_ command: M3SearchCommand) {
    let regular = horizontalSizeClass == .regular
    switch command.id {
    case "upload":
      closeThen { model.openUpload(destination: .personal) }
    case "shuffle":
      let videos = M3HomeData.allItems(model).filter(\.isVideo).shuffled()
      if let first = videos.first { play(first, in: videos) }
    case "appearance":
      withAnimation(MaxTokens.Motion.selection) {
        customize.appearance = colorScheme == .dark ? .light : .dark
      }
    case "duo": router.open(.duo)
    case "collections": openCollections()
    case "library": router.openLibrary(.all, regularWidth: regular)
    case "watch": router.open(.watch)
    case "chats": router.open(.chats)
    case "customize": closeThen { router.openCustomize() }
    case "settings": openSettings([.settings])
    case "lock": model.doubleLockStore.lock()
    default: break
    }
  }

  private func openCollections() {
    if horizontalSizeClass == .regular {
      router.selection = .librarySection(.collections)
    } else {
      router.wantsCollectionsOnLaunch = true
      router.open(.library)
    }
  }

  private func openSettings(_ path: [M3SettingsRoute]) {
    closeThen {
      router.settingsPath = path
      router.isProfilePresented = true
    }
  }

  /// From the sheet, close it first: other sheets and the player are
  /// presented by the shell.
  private func closeThen(_ action: @escaping @MainActor () -> Void) {
    guard isSheet else {
      action()
      return
    }
    dismiss()
    Task {
      try? await Task.sleep(for: .milliseconds(400))
      action()
    }
  }

  private func play(_ item: MaxMediaItem, in queue: [MaxMediaItem]) {
    closeThen { model.openPlayer(for: item, in: queue) }
  }
}

// MARK: - Search catalog

struct M3SearchCommand: Identifiable {
  let id: String
  let key: String
  let symbol: String
  let tint: Color
  let keywords: [String]

  var title: String { String(localized: String.LocalizationValue(key)) }
}

struct M3SearchPerson: Identifiable {
  let id: String
  let name: String
  let avatarURL: URL?
  let isPartner: Bool
}

/// Settings rows that search can open (each deep-links to its page).
struct M3SearchSetting: Identifiable {
  let id: String
  let key: String
  let symbol: String
  let tint: Color
  let keywords: [String]
  let path: [M3SettingsRoute]

  var title: String { String(localized: String.LocalizationValue(key)) }

  static let all: [M3SearchSetting] = [
    M3SearchSetting(id: "appearance", key: "max3.settings.appearance", symbol: "paintpalette", tint: .pink,
                    keywords: ["accent", "dark", "light", "glass", "wallpaper", "icon", "text size", "density",
                               "مظهر", "لون", "زجاج", "خلفيه", "ايقونه", "خط"], path: [.appearance]),
    M3SearchSetting(id: "integrations", key: "max3.settings.integrations", symbol: "square.grid.3x3.square", tint: .indigo,
                    keywords: ["github", "discord", "spotify", "weather", "widgets", "تكامل", "طقس", "ودجت"], path: [.integrations]),
    M3SearchSetting(id: "playback", key: "max3.settings.section.playback", symbol: "play.circle", tint: .orange,
                    keywords: ["speed", "flow", "controls", "autoplay", "سرعه", "تشغيل", "تلقائي"], path: [.settings]),
    M3SearchSetting(id: "storage", key: "max3.settings.storage", symbol: "internaldrive", tint: .blue,
                    keywords: ["offline", "downloads", "cache", "space", "تنزيلات", "تخزين", "ذاكره", "مساحه"], path: [.settings, .storage]),
    M3SearchSetting(id: "lock", key: "double_lock.title", symbol: "lock.shield", tint: .blue,
                    keywords: ["pin", "passcode", "face id", "lock", "privacy", "رمز", "قفل", "خصوصيه"], path: [.settings, .doubleLock]),
    M3SearchSetting(id: "accounts", key: "max3.settings.accounts", symbol: "person.2.crop.square.stack", tint: .indigo,
                    keywords: ["account", "switch", "sign in", "حساب", "حسابات", "تبديل"], path: [.settings, .accounts]),
    M3SearchSetting(id: "health", key: "max3.settings.mediaHealth", symbol: "stethoscope", tint: .pink,
                    keywords: ["repair", "broken", "poster", "health", "اصلاح", "صحه", "معطل"], path: [.settings, .mediaHealth]),
    M3SearchSetting(id: "transfers", key: "max3.settings.transfers", symbol: "arrow.up.arrow.down", tint: .teal,
                    keywords: ["upload", "download", "progress", "رفع", "تنزيل", "نقل"], path: [.transfers]),
    M3SearchSetting(id: "profile", key: "max3.settings.profile", symbol: "person.crop.circle", tint: .blue,
                    keywords: ["name", "avatar", "bio", "stats", "اسم", "صوره", "ملف"], path: [.profile]),
    M3SearchSetting(id: "trash", key: "max3.settings.recentlyDeleted", symbol: "trash", tint: .red,
                    keywords: ["deleted", "trash", "restore", "محذوف", "سله", "استعاده"], path: [.recentlyDeleted]),
    M3SearchSetting(id: "channels", key: "max3.settings.channels", symbol: "antenna.radiowaves.left.and.right", tint: .orange,
                    keywords: ["radio", "live", "قناه", "قنوات", "بث"], path: [.channels]),
    M3SearchSetting(id: "plugins", key: "max3.settings.plugins", symbol: "puzzlepiece.extension", tint: .purple,
                    keywords: ["plugin", "extension", "اضافات", "اضافه"], path: [.plugins]),
    M3SearchSetting(id: "whatsnew", key: "max3.settings.whatsNew", symbol: "sparkles", tint: .yellow,
                    keywords: ["new", "release", "version", "جديد", "اصدار"], path: [.whatsNew]),
    M3SearchSetting(id: "language", key: "settings.language", symbol: "globe", tint: .blue,
                    keywords: ["arabic", "english", "language", "لغه", "عربي", "انجليزي"], path: [.settings]),
  ]
}

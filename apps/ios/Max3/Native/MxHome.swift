import SwiftUI

/// Home, in the spirit of the TV app: one big picture to start with, then
/// calm shelves. Everything comes from the stores already loaded by the shell.
struct MxHomeView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var sizeClass
  @State private var heroID: String?
  @State private var rating: MxRateTarget?
  @Environment(MaxRouter.self) private var router

  var body: some View {
    let duo = M3DuoSnapshot(model: model)
    let catalog = model.libraryStore.catalogItems
    let heroes = heroItems(duo: duo, catalog: catalog)
    let partner = duo.partnerFirstName

    ScrollView {
      VStack(alignment: .leading, spacing: 30) {
        if heroes.isEmpty {
          placeholderHero
        } else {
          hero(heroes, duo: duo)
        }

        let yourTurn = duo.queue.prefix(12)
        if !yourTurn.isEmpty {
          MxShelf(titleKey: "mx.home.yourTurn", subtitle: String(localized: "mx.home.yourTurn.detail \(partner)")) {
            ForEach(Array(yourTurn)) { entry in
              Button { rating = MxRateTarget(item: entry.item) } label: {
                MxCard(item: entry.item, width: cardWidth(portrait: true), aspect: 3.0 / 4.0, detail: entry.item.mxDetail) {
                  if entry.partnerScore != nil {
                    Label("mx.home.partnerRated \(partner)", systemImage: "checkmark.circle.fill")
                      .font(.caption2.weight(.semibold))
                      .padding(.horizontal, 8)
                      .padding(.vertical, 4)
                      .glassEffect(.regular, in: Capsule())
                  }
                }
              }
              .buttonStyle(.plain)
              .contextMenu { menu(entry.item, in: yourTurn.map(\.item)) }
            }
          }
        }

        let continuing = continueWatching(catalog)
        if !continuing.isEmpty {
          MxShelf(titleKey: "mx.home.continue") {
            ForEach(continuing) { item in
              Button { model.openPlayer(for: item, in: continuing) } label: {
                MxCard(item: item, width: cardWidth(), progress: item.mxProgress, detail: remaining(item))
              }
              .buttonStyle(.plain)
              .contextMenu { menu(item, in: continuing) }
            }
          }
        }

        let loved = duo.bothLoved.prefix(12)
        if !loved.isEmpty {
          MxShelf(titleKey: "mx.home.bothLoved") {
            ForEach(Array(loved)) { entry in
              Button { model.openPlayer(for: entry.item, in: loved.map(\.item)) } label: {
                MxCard(item: entry.item, width: cardWidth(), detail: entry.item.mxDetail) {
                  HStack(spacing: 4) {
                    if let mine = entry.myScore { MxScorePill(score: mine, who: model.sessionStore.user?.displayName) }
                    if let theirs = entry.partnerScore { MxScorePill(score: theirs, who: partner) }
                  }
                }
              }
              .buttonStyle(.plain)
              .contextMenu { menu(entry.item, in: loved.map(\.item)) }
            }
          }
        }

        let recent = Array(catalog.sorted { ($0.uploadedDate ?? .distantPast) > ($1.uploadedDate ?? .distantPast) }.prefix(16))
        if !recent.isEmpty {
          MxShelf(titleKey: "mx.home.recent", spacing: 10) {
            ForEach(recent) { item in
              Button { model.openPlayer(for: item, in: recent) } label: {
                MxCard(item: item, width: cardWidth(portrait: true) * 0.82, aspect: 1, detail: item.mxDetail)
              }
              .buttonStyle(.plain)
              .contextMenu { menu(item, in: recent) }
            }
          }
        }

        let spaces = model.libraryStore.phase.value?.workspaces ?? []
        if !spaces.isEmpty {
          MxShelf(titleKey: "mx.home.spaces") {
            ForEach(spaces) { space in
              NavigationLink {
                MxSpaceView(space: space)
              } label: {
                MxSpaceTile(space: space, width: cardWidth())
              }
              .buttonStyle(.plain)
            }
          }
        }
      }
      .padding(.bottom, 40)
    }
    .scrollIndicators(.hidden)
    .ignoresSafeArea(edges: .top)
    .background(Color(uiColor: .systemBackground))
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) { MxAccountButton() }
    }
    .refreshable {
      await model.refreshAll()
      await model.ratingStore.loadLibrary()
    }
    .task {
      if model.libraryStore.catalogItems.isEmpty {
        await model.libraryStore.load(currentUserID: model.sessionStore.user?.id)
      }
      if model.ratingStore.ratedEntries.isEmpty { await model.ratingStore.loadLibrary() }
      handleLaunch()
    }
    .sheet(item: $rating) { target in
      MxRateSheet(item: target.item, startsWithPartner: target.forPartner, demoScore: target.demoScore)
    }
    .accessibilityIdentifier("ui_mx_home")
  }

  // MARK: Hero

  private var heroHeight: CGFloat { sizeClass == .compact ? 540 : 620 }

  private func hero(_ items: [MaxMediaItem], duo: M3DuoSnapshot) -> some View {
    ZStack(alignment: .bottom) {
      ScrollView(.horizontal) {
        LazyHStack(spacing: 0) {
          ForEach(items) { item in
            heroPage(item, duo: duo, queue: items)
              .containerRelativeFrame(.horizontal)
              .id(item.id)
          }
        }
        .scrollTargetLayout()
      }
      .scrollTargetBehavior(.paging)
      .scrollIndicators(.hidden)
      .scrollPosition(id: $heroID)

      if items.count > 1 {
        HStack(spacing: 7) {
          ForEach(items) { item in
            Circle()
              .fill(.white.opacity((heroID ?? items.first?.id) == item.id ? 1 : 0.4))
              .frame(width: 7, height: 7)
          }
        }
        .padding(.bottom, 14)
        .animation(.snappy, value: heroID)
      }
    }
    .frame(height: heroHeight)
  }

  private func heroPage(_ item: MaxMediaItem, duo: M3DuoSnapshot, queue: [MaxMediaItem]) -> some View {
    let entry = duo.entry(for: item.id)
    return ZStack(alignment: .bottom) {
      M3Poster(item: item)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .m3ZoomSource(id: item.id)
      LinearGradient(
        stops: [
          .init(color: .black.opacity(0.35), location: 0),
          .init(color: .clear, location: 0.22),
          .init(color: .clear, location: 0.45),
          .init(color: .black.opacity(0.82), location: 1),
        ],
        startPoint: .top, endPoint: .bottom
      )
      VStack(spacing: 10) {
        Text(heroReason(entry: entry, duo: duo))
          .font(.caption.weight(.bold))
          .textCase(.uppercase)
          .tracking(0.6)
          .foregroundStyle(Mx.lavender)
        Text(verbatim: item.displayTitle)
          .font(.system(size: sizeClass == .compact ? 34 : 44, weight: .bold))
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.7)
        Text(verbatim: item.mxDetail)
          .font(.subheadline)
          .opacity(0.8)
        HStack(spacing: 12) {
          Button {
            model.openPlayer(for: item, in: queue)
          } label: {
            Label("mx.action.play", systemImage: "play.fill")
              .font(.headline)
              .frame(minWidth: 110)
              .foregroundStyle(Mx.ink)
          }
          .buttonStyle(.glassProminent)
          .tint(.white)
          Button {
            rating = MxRateTarget(item: item)
          } label: {
            Label(m3Key(entry?.myScore == nil, "mx.action.rate", "mx.action.rerate"), systemImage: entry?.myScore == nil ? "star" : "star.fill")
              .font(.headline)
              .frame(minWidth: 90)
          }
          .buttonStyle(.glass)
        }
        .controlSize(.large)
        .padding(.top, 6)
      }
      .foregroundStyle(.white)
      .padding(.horizontal, 24)
      .padding(.bottom, 40)
    }
    .frame(height: heroHeight)
  }

  private func heroReason(entry: M3DuoEntry?, duo: M3DuoSnapshot) -> LocalizedStringKey {
    let partner = duo.partnerFirstName
    if let entry, entry.myScore == nil, entry.partnerScore != nil { return "mx.hero.partnerRated \(partner)" }
    if let entry, entry.myScore == nil, entry.item.uploader.id != duo.meID { return "mx.hero.partnerAdded \(partner)" }
    if entry?.item.mxProgress != nil { return "mx.hero.continue" }
    if let entry, entry.bothRated, (entry.myScore ?? 0) >= 8, (entry.partnerScore ?? 0) >= 8 { return "mx.hero.bothLoved" }
    return "mx.hero.new"
  }

  private var placeholderHero: some View {
    ZStack(alignment: .bottom) {
      M3Artwork(seed: "max-home")
      LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
      VStack(spacing: 8) {
        if model.libraryStore.catalogPhase.isLoading {
          ProgressView().tint(.white)
        } else {
          Text("mx.home.emptyTitle").font(.title.bold())
          Text("mx.home.emptyDetail").font(.subheadline).opacity(0.8)
        }
      }
      .foregroundStyle(.white)
      .padding(.bottom, 48)
    }
    .frame(height: heroHeight)
  }

  // MARK: Launch (screenshots)

  private func handleLaunch() {
    let duo = M3DuoSnapshot(model: model)
    if let screen = router.mxRateLaunch {
      router.mxRateLaunch = nil
      switch screen {
      case "rate-partner":
        if let entry = duo.waitingForPartner.first ?? duo.entries.first {
          rating = MxRateTarget(item: entry.item, forPartner: true, demoScore: 8)
        }
      case "rate-ten":
        if let entry = duo.queue.first ?? duo.entries.first {
          rating = MxRateTarget(item: entry.item, demoScore: 10)
        }
      default:
        if let entry = duo.queue.first ?? duo.entries.first {
          rating = MxRateTarget(item: entry.item, demoScore: 7)
        }
      }
    }
    if router.wantsPlayerOnLaunch {
      router.wantsPlayerOnLaunch = false
      let videos = model.libraryStore.catalogItems.filter(\.isVideo)
      if let first = videos.first { model.openPlayer(for: first, in: videos) }
    }
  }

  // MARK: Data

  private func heroItems(duo: M3DuoSnapshot, catalog: [MaxMediaItem]) -> [MaxMediaItem] {
    var picked: [MaxMediaItem] = []
    var seen = Set<String>()
    func take(_ items: [MaxMediaItem], _ count: Int) {
      for item in items where picked.count < 5 && seen.insert(item.id).inserted {
        picked.append(item)
        if picked.count >= count { break }
      }
    }
    take(duo.queue.map(\.item), 2)
    take(continueWatching(catalog), 3)
    take(duo.bothLoved.map(\.item), 4)
    take(catalog.sorted { ($0.uploadedDate ?? .distantPast) > ($1.uploadedDate ?? .distantPast) }, 5)
    return picked
  }

  private func continueWatching(_ catalog: [MaxMediaItem]) -> [MaxMediaItem] {
    catalog
      .filter { $0.isVideo && $0.mxProgress != nil }
      .sorted { (M3Dates.parse($0.lastViewedAt) ?? .distantPast) > (M3Dates.parse($1.lastViewedAt) ?? .distantPast) }
      .prefix(12)
      .map { $0 }
  }

  private func remaining(_ item: MaxMediaItem) -> String {
    guard let duration = item.duration else { return item.mxDetail }
    let left = max(duration - item.lastPosition, 0)
    let minutes = Int((left / 60).rounded(.up))
    return String(localized: "mx.home.minutesLeft \(minutes)")
  }

  private func cardWidth(portrait: Bool = false) -> CGFloat {
    let compact = sizeClass == .compact
    if portrait { return compact ? 150 : 190 }
    return compact ? 270 : 340
  }

  @ViewBuilder
  private func menu(_ item: MaxMediaItem, in queue: [MaxMediaItem]) -> some View {
    MxItemMenu(item: item, queue: queue, onRate: { rating = MxRateTarget(item: $0) })
  }
}

/// What the rate sheet opens on.
struct MxRateTarget: Identifiable {
  let item: MaxMediaItem
  var forPartner = false
  /// Screenshots only: preselect a score (10 shows the celebration).
  var demoScore: Int? = nil
  var id: String { item.id + (forPartner ? "-p" : "") }
}

/// The shared long-press menu for media: play, rate (for me / for partner), heart.
struct MxItemMenu: View {
  @Environment(MaxAppModel.self) private var model
  let item: MaxMediaItem
  let queue: [MaxMediaItem]
  let onRate: (MaxMediaItem) -> Void

  var body: some View {
    Button {
      model.openPlayer(for: item, in: queue)
    } label: {
      Label(m3Key(item.isVideo, "mx.action.play", "mx.action.view"), systemImage: item.isVideo ? "play" : "photo")
    }
    Button {
      onRate(item)
    } label: {
      Label("mx.action.rate", systemImage: "star")
    }
    let hearted = model.favorites.isFavorite(item)
    Button {
      model.favorites.toggle(item, meID: model.sessionStore.user?.id)
    } label: {
      Label(m3Key(hearted, "mx.action.unheart", "mx.action.heart"), systemImage: hearted ? "heart.slash" : "heart")
    }
  }
}

/// A space, drawn like a TV channel card.
struct MxSpaceTile: View {
  let space: WorkspaceSummary
  let width: CGFloat

  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      ZStack(alignment: .bottomLeading) {
        M3Artwork(seed: space.id)
        LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
        Image(systemName: "square.stack.3d.up.fill")
          .font(.title2)
          .foregroundStyle(.white)
          .padding(12)
      }
      .frame(width: width, height: width * 9 / 16)
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      VStack(alignment: .leading, spacing: 1) {
        Text(verbatim: space.name ?? "—")
          .font(.subheadline.weight(.medium))
          .lineLimit(1)
        if let count = space.itemCount {
          Text("mx.count.items \(count)")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
      }
    }
    .frame(width: width, alignment: .leading)
  }
}

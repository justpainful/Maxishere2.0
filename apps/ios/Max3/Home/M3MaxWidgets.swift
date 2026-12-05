import SwiftUI

/// The face every widget sits on: radius 22, solid content (glass is chrome only).
struct M3WidgetFace<Background: View, Content: View>: View {
  let size: MaxWidgetSize
  @ViewBuilder var background: Background
  @ViewBuilder var content: Content

  var body: some View {
    content
      .padding(14)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background { background }
      .clipShape(RoundedRectangle(cornerRadius: MaxTokens.Radius.widget, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: MaxTokens.Radius.widget, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
      )
  }
}

/// Small title row used at the top of Max widgets.
struct M3WidgetTitle: View {
  let symbol: String
  let titleKey: LocalizedStringKey
  var tint: Color = .accentColor

  var body: some View {
    HStack(spacing: 5) {
      Image(systemName: symbol)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(tint)
      Text(titleKey)
        .font(.caption.weight(.semibold))
        .foregroundStyle(MaxTokens.Role.text2)
        .lineLimit(1)
    }
  }
}

/// Dispatches a widget instance to its view.
struct M3WidgetView: View {
  let widget: MaxWidgetInstance

  var body: some View {
    switch widget.kind {
    case .continueWatching: M3ContinueWatchingWidget(size: widget.size)
    case .duo: M3DuoWidget(size: widget.size)
    case .recentlyAdded: M3RecentlyAddedWidget(size: widget.size)
    case .onThisDay: M3OnThisDayWidget(size: widget.size)
    case .sharedSaves: M3SharedSavesWidget(size: widget.size)
    case .storage: M3StorageWidget(size: widget.size)
    case .github: M3GitHubWidget(size: widget.size)
    case .discord: M3DiscordWidget(size: widget.size)
    case .spotify: M3SpotifyWidget(size: widget.size)
    case .weather: M3WeatherWidget(size: widget.size)
    case .clock: M3ClockWidget(size: widget.size)
    }
  }
}

// MARK: - Shared data helpers

@MainActor
enum M3HomeData {
  /// GET /home's first page of recently added, when the server offers it.
  static func bundleItems(_ model: MaxAppModel) -> [MaxMediaItem] {
    model.server.homeBundle?.recentlyAdded?.items.map(\.domainModel) ?? []
  }

  static func allItems(_ model: MaxAppModel) -> [MaxMediaItem] {
    var seen = Set<String>()
    let pools = model.libraryStore.catalogItems + bundleItems(model) + (model.homeStore.overview.value?.browse ?? [])
    return pools.filter { seen.insert($0.id).inserted }
  }

  static func continueWatching(_ model: MaxAppModel) -> [MaxMediaItem] {
    if let bundle = model.server.homeBundle, model.server.homeAvailable, !bundle.continueWatching.isEmpty {
      let known = Dictionary(allItems(model).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
      return bundle.continueWatching.map { entry in
        let base = known[entry.mediaId] ?? MaxMediaItem(
          id: entry.mediaId, title: entry.name, kind: entry.kind, sizeBytes: 0,
          duration: entry.durationSeconds, mediaUrl: nil, thumbnailUrl: entry.posterUrl,
          videoThumbnailUrl: nil, uploader: .init(id: nil, name: nil, avatarUrl: nil),
          workspace: nil, uploadedAt: nil, rating: nil, isFavorite: false, isSaved: false,
          lastPosition: entry.positionSeconds, lastViewedAt: entry.viewedAt,
          isPrivate: false, downloadable: true
        )
        return base.withLastPosition(entry.positionSeconds)
      }
    }
    return allItems(model)
      .filter { $0.hasProgress && $0.isVideo }
      .sorted { (M3Dates.parse($0.lastViewedAt) ?? .distantPast) > (M3Dates.parse($1.lastViewedAt) ?? .distantPast) }
  }

  static func recentlyAdded(_ model: MaxAppModel) -> [MaxMediaItem] {
    allItems(model).sorted { ($0.uploadedDate ?? .distantPast) > ($1.uploadedDate ?? .distantPast) }
  }

  static func sharedSaves(_ model: MaxAppModel) -> [MaxMediaItem] {
    allItems(model).filter { model.favorites.isFavorite($0) }
  }

  /// Items from this day in earlier years; the nearest earlier-year day within
  /// a week when the exact day has nothing.
  static func onThisDay(_ model: MaxAppModel) -> (items: [MaxMediaItem], years: Int)? {
    let calendar = Calendar.current
    let now = Date()
    let thisYear = calendar.component(.year, from: now)
    var best: (items: [MaxMediaItem], years: Int, distance: Int)?
    for item in allItems(model) {
      guard let date = item.uploadedDate else { continue }
      let year = calendar.component(.year, from: date)
      guard year < thisYear else { continue }
      var components = calendar.dateComponents([.month, .day], from: date)
      components.year = thisYear
      guard let shifted = calendar.date(from: components) else { continue }
      let distance = abs(calendar.dateComponents([.day], from: calendar.startOfDay(for: shifted),
                                                 to: calendar.startOfDay(for: now)).day ?? 99)
      guard distance <= 7 else { continue }
      let years = thisYear - year
      if let current = best, current.distance < distance { continue }
      if let current = best, current.distance == distance {
        best = (items: current.items + [item], years: current.years, distance: distance)
      } else {
        best = (items: [item], years: years, distance: distance)
      }
    }
    guard let best else { return nil }
    return (items: best.items, years: best.years)
  }
}

// MARK: - Continue Watching

struct M3ContinueWatchingWidget: View {
  let size: MaxWidgetSize
  @Environment(MaxAppModel.self) private var model

  var body: some View {
    let items = M3HomeData.continueWatching(model)
    M3WidgetFace(size: size) {
      ZStack {
        if let first = items.first {
          M3Poster(item: first)
          LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
        } else {
          MaxTokens.Role.surface
        }
      }
    } content: {
      if let first = items.first {
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 5) {
            Image(systemName: "play.circle.fill")
              .font(.system(size: 13, weight: .semibold))
            Text("max3.widget.continueWatching")
              .font(.caption.weight(.semibold))
              .lineLimit(1)
          }
          .foregroundStyle(.white.opacity(0.85))
          Spacer(minLength: 0)
          if size == .large {
            ForEach(items.dropFirst().prefix(2)) { item in
              row(item)
            }
          }
          Text(verbatim: first.displayTitle)
            .font(size == .small ? Font.subheadline.weight(.semibold) : Font.headline)
            .foregroundStyle(.white)
            .lineLimit(2)
          progress(first)
        }
        .contentShape(Rectangle())
        .onTapGesture { model.openPlayer(for: first, in: items) }
        .m3ZoomSource(id: first.id)
      } else {
        VStack(alignment: .leading, spacing: 6) {
          M3WidgetTitle(symbol: "play.circle", titleKey: "max3.widget.continueWatching")
          Spacer(minLength: 0)
          Text("max3.widget.continueWatching.empty")
            .font(.footnote)
            .foregroundStyle(MaxTokens.Role.text2)
        }
      }
    }
  }

  private func row(_ item: MaxMediaItem) -> some View {
    HStack(spacing: 8) {
      M3Poster(item: item)
        .frame(width: 44, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      Text(verbatim: item.displayTitle)
        .font(.footnote.weight(.medium))
        .foregroundStyle(.white)
        .lineLimit(1)
    }
    .onTapGesture { model.openPlayer(for: item) }
  }

  private func progress(_ item: MaxMediaItem) -> some View {
    let fraction = item.duration.map { $0 > 0 ? min(item.lastPosition / $0, 1) : 0 } ?? 0
    return GeometryReader { proxy in
      ZStack(alignment: .leading) {
        Capsule().fill(.white.opacity(0.3))
        Capsule().fill(.white).frame(width: proxy.size.width * fraction)
      }
    }
    .frame(height: 4)
  }
}

// MARK: - Duo

struct M3DuoWidget: View {
  let size: MaxWidgetSize
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxRouter.self) private var router

  var body: some View {
    let duo = M3DuoSnapshot(model: model)
    M3WidgetFace(size: size) {
      ZStack {
        MaxTokens.Role.surface
        LinearGradient(
          colors: [MaxTokens.Duo.me.opacity(0.16), MaxTokens.Duo.partner.opacity(0.16)],
          startPoint: .topLeading, endPoint: .bottomTrailing
        )
      }
    } content: {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: -8) {
          M3Avatar(url: model.sessionStore.user?.avatarUrl, name: model.sessionStore.user?.displayName ?? "Max",
                   size: 26, ring: MaxTokens.Duo.me)
          M3Avatar(url: duo.partner?.avatarUrl, name: duo.partner?.displayName ?? "?", size: 26, ring: MaxTokens.Duo.partner)
          Spacer(minLength: 0)
          if let agreement = duo.agreement, size != .small {
            Label {
              Text(verbatim: "\(agreement)%")
            } icon: {
              Image(systemName: "heart.circle.fill")
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(MaxTokens.Duo.both)
          }
        }
        Spacer(minLength: 0)
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(verbatim: "\(duo.queue.count)")
            .font(.system(size: size == .small ? 34 : 40, weight: .bold, design: .rounded))
            .monospacedDigit()
          Text("max3.widget.duo.toRate")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(MaxTokens.Role.text2)
            .lineLimit(1)
        }
        if size != .small, let latest = duo.partnerLatest {
          HStack(spacing: 8) {
            M3Poster(item: latest.item)
              .frame(width: 30, height: 30)
              .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text("max3.widget.duo.partnerLatest \(duo.partnerFirstName) \(latest.item.displayTitle)")
              .font(.caption)
              .foregroundStyle(MaxTokens.Role.text2)
              .lineLimit(2)
            Spacer(minLength: 0)
            if latest.myScore != nil {
              M3ScoreBadge(score: latest.partnerScore, tint: MaxTokens.Duo.partner, size: 24)
            } else {
              Image(systemName: "eye.slash")
                .font(.caption.weight(.semibold))
                .foregroundStyle(MaxTokens.Role.text3)
            }
          }
        }
        if size == .large {
          ForEach(duo.queue.dropFirst().prefix(3)) { entry in
            HStack(spacing: 8) {
              M3Poster(item: entry.item)
                .frame(width: 30, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
              Text(verbatim: entry.item.displayTitle)
                .font(.caption.weight(.medium))
                .lineLimit(1)
              Spacer(minLength: 0)
            }
          }
        }
      }
      .contentShape(Rectangle())
      .onTapGesture { router.open(.duo) }
    }
  }
}

// MARK: - Recently Added

struct M3RecentlyAddedWidget: View {
  let size: MaxWidgetSize
  @Environment(MaxAppModel.self) private var model

  var body: some View {
    let items = M3HomeData.recentlyAdded(model)
    M3WidgetFace(size: size) {
      MaxTokens.Role.surface
    } content: {
      VStack(alignment: .leading, spacing: 10) {
        M3WidgetTitle(symbol: "clock.arrow.circlepath", titleKey: "max3.widget.recentlyAdded")
        switch size {
        case .small:
          tile(items.first, items: items)
        case .medium:
          HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
              tile(items.indices.contains(index) ? items[index] : nil, items: items)
            }
          }
        case .large:
          Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
              tile(items.indices.contains(0) ? items[0] : nil, items: items)
              tile(items.indices.contains(1) ? items[1] : nil, items: items)
            }
            GridRow {
              tile(items.indices.contains(2) ? items[2] : nil, items: items)
              tile(items.indices.contains(3) ? items[3] : nil, items: items)
            }
          }
        }
      }
    }
  }

  @ViewBuilder
  private func tile(_ item: MaxMediaItem?, items: [MaxMediaItem]) -> some View {
    if let item {
      M3Poster(item: item)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .bottomLeading) {
          if item.isVideo {
            Image(systemName: "play.fill")
              .font(.system(size: 10, weight: .bold))
              .foregroundStyle(.white)
              .padding(6)
              .shadow(radius: 2)
          }
        }
        .overlay(alignment: .topTrailing) {
          M3SavedByAvatars(item: item, size: 16)
            .padding(5)
        }
        .contentShape(Rectangle())
        .onTapGesture { model.openPlayer(for: item, in: items) }
        .m3ZoomSource(id: item.id)
    } else {
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(MaxTokens.Role.surface2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
}

// MARK: - On This Day

struct M3OnThisDayWidget: View {
  let size: MaxWidgetSize
  @Environment(MaxAppModel.self) private var model

  private func yearsAgoKey(_ years: Int) -> LocalizedStringKey {
    years == 1 ? "max3.widget.onThisDay.oneYearAgo" : "max3.widget.onThisDay.yearsAgo \(years)"
  }

  var body: some View {
    let memory = M3HomeData.onThisDay(model)
    M3WidgetFace(size: size) {
      ZStack {
        if let item = memory?.items.first {
          M3Poster(item: item)
          LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
        } else {
          MaxTokens.Role.surface
        }
      }
    } content: {
      VStack(alignment: .leading, spacing: 4) {
        if let memory {
          HStack(spacing: 5) {
            Image(systemName: "calendar")
              .font(.system(size: 13, weight: .semibold))
            Text("max3.widget.onThisDay")
              .font(.caption.weight(.semibold))
          }
          .foregroundStyle(.white.opacity(0.9))
          Spacer(minLength: 0)
          Text(yearsAgoKey(memory.years))
            .font(.headline)
            .foregroundStyle(.white)
          if size == .medium, let item = memory.items.first {
            Text(verbatim: item.displayTitle)
              .font(.caption)
              .foregroundStyle(.white.opacity(0.8))
              .lineLimit(1)
          }
        } else {
          M3WidgetTitle(symbol: "calendar", titleKey: "max3.widget.onThisDay", tint: .orange)
          Spacer(minLength: 0)
          Text("max3.widget.onThisDay.empty")
            .font(.footnote)
            .foregroundStyle(MaxTokens.Role.text2)
        }
      }
      .contentShape(Rectangle())
      .onTapGesture {
        if let items = memory?.items, let first = items.first { model.openPlayer(for: first, in: items) }
      }
    }
  }
}

// MARK: - Shared Saves

struct M3SharedSavesWidget: View {
  let size: MaxWidgetSize
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxRouter.self) private var router
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  var body: some View {
    let saves = M3HomeData.sharedSaves(model)
    M3WidgetFace(size: size) {
      MaxTokens.Role.surface
    } content: {
      VStack(alignment: .leading, spacing: 8) {
        M3WidgetTitle(symbol: "heart.fill", titleKey: "max3.widget.sharedSaves", tint: MaxTokens.Duo.partner)
        Spacer(minLength: 0)
        ZStack(alignment: .leading) {
          ForEach(Array(saves.prefix(size == .small ? 3 : 5).enumerated()), id: \.element.id) { index, item in
            M3Poster(item: item)
              .frame(width: 40, height: 40)
              .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
              .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(MaxTokens.Role.surface, lineWidth: 2))
              .offset(x: CGFloat(index) * 26)
          }
        }
        .frame(height: 40)
        HStack(alignment: .firstTextBaseline, spacing: 5) {
          Text(verbatim: "\(saves.count)")
            .font(.title2.weight(.bold))
            .monospacedDigit()
          Text("max3.widget.sharedSaves.forBoth")
            .font(.caption)
            .foregroundStyle(MaxTokens.Role.text2)
            .lineLimit(1)
        }
      }
      .contentShape(Rectangle())
      .onTapGesture { router.openLibrary(.saved, regularWidth: horizontalSizeClass == .regular) }
    }
  }
}

// MARK: - Storage

struct M3StorageWidget: View {
  let size: MaxWidgetSize
  @Environment(MaxAppModel.self) private var model

  var body: some View {
    let storage = model.libraryStore.phase.value?.personalStorage
    let used = storage?.usedBytes ?? 0
    let count = storage?.itemCount ?? 0
    // A soft reference ring: fills a quarter turn per 25 GB.
    let fraction = min(Double(used) / 100_000_000_000, 1)
    M3WidgetFace(size: size) {
      MaxTokens.Role.surface
    } content: {
      HStack(spacing: 14) {
        VStack(alignment: .leading, spacing: 6) {
          M3WidgetTitle(symbol: "internaldrive", titleKey: "max3.widget.storage", tint: .teal)
          Spacer(minLength: 0)
          Text(verbatim: ByteCountFormatter.string(fromByteCount: Int64(used), countStyle: .file))
            .font(.title3.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
          Text("max3.widget.storage.items \(count)")
            .font(.caption)
            .foregroundStyle(MaxTokens.Role.text2)
        }
        if size == .medium {
          Spacer(minLength: 0)
          ZStack {
            Circle().stroke(MaxTokens.Role.surface2, lineWidth: 10)
            Circle()
              .trim(from: 0, to: max(fraction, 0.02))
              .stroke(Color.teal.gradient, style: StrokeStyle(lineWidth: 10, lineCap: .round))
              .rotationEffect(.degrees(-90))
          }
          .frame(width: 76, height: 76)
        }
      }
    }
  }
}

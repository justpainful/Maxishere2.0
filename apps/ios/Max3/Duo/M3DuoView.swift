import SwiftUI

/// Duo: the two judges. Your queue, side-by-side scores, agreement, both loved,
/// disagreements, requests and your streak.
struct M3DuoView: View {
  @Environment(MaxAppModel.self) private var model
  @Environment(MaxCustomizeStore.self) private var customize
  @Environment(DuoRequestStore.self) private var requests
  @Environment(MaxIslandCenter.self) private var island
  @Environment(MaxRouter.self) private var router
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @State private var rating: MaxMediaItem?
  @State private var showsShared = false

  var body: some View {
    let duo = M3DuoSnapshot(model: model)
    let queue = serverQueue ?? duo.queue
    ScrollView {
      VStack(alignment: .leading, spacing: 26 * customize.density.scale) {
        if horizontalSizeClass == .regular {
          Text("max3.place.duo")
            .font(.largeTitle.weight(.bold))
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 8)
            .padding(.bottom, -10)
        }
        pairCard(duo, queueCount: serverCounts?.owedRatings ?? queue.count)
        queueSection(duo, queue: queue)
        if !duo.waitingForPartner.isEmpty {
          waitingSection(duo)
        }
        if !duo.bothLoved.isEmpty {
          posterShelf(titleKey: "max3.duo.bothLoved", entries: duo.bothLoved, duo: duo)
        }
        if !duo.disagreements.isEmpty {
          disagreementSection(duo)
        }
        if !duo.bothRated.isEmpty {
          recentSection(duo)
        }
      }
      .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
      .padding(.top, 4)
      .padding(.bottom, 32)
      .frame(maxWidth: 880)
      .frame(maxWidth: .infinity)
    }
    .m3Background()
    .navigationTitle(horizontalSizeClass == .regular ? Text(verbatim: "") : Text("max3.place.duo"))
    .navigationBarTitleDisplayMode(horizontalSizeClass == .regular ? .inline : .large)
    .m3PlaceChrome {
      Button {
        Task { await model.ratingStore.loadLibrary() }
      } label: {
        Label("max3.refresh", systemImage: "arrow.clockwise")
      }
      Button {
        showsShared = true
      } label: {
        Label("max3.duo.sharedSpaces", systemImage: "rectangle.stack.badge.person.crop")
      }
    }
    .navigationDestination(isPresented: $showsShared) {
      SharedView()
    }
    .refreshable {
      await model.ratingStore.loadLibrary()
      await requests.refresh(api: model.apiClient)
      await model.server.refreshDuo(api: model.apiClient)
    }
    .task {
      if model.ratingStore.ratedEntries.isEmpty { await model.ratingStore.loadLibrary() }
      await requests.refresh(api: model.apiClient)
      await model.server.refreshDuo(api: model.apiClient, force: false)
      openRevealOnLaunch(duo: M3DuoSnapshot(model: model))
    }
    .sheet(item: $rating) { item in
      M3RateSheet(item: item)
        .presentationDetents([.large])
    }
  }

  // MARK: Server (GET /duo, /duo/queue) with the on-device fallback

  /// The server's counts, when GET /duo answered for a pair.
  private var serverCounts: MaxDuoCounts? {
    model.server.duoAvailable ? model.server.duoSummary?.counts : nil
  }

  /// The server's queue, when it answered; nil means "compute it here".
  private var serverQueue: [M3DuoEntry]? {
    guard model.server.duoAvailable else { return nil }
    let partner = model.server.duoSummary?.partner
    return model.server.duoQueue.map { queued in
      M3DuoEntry(
        item: queued.mediaItem(partner: partner),
        myScore: nil,
        partnerScore: queued.partnerScore,
        myRatedAt: nil,
        partnerRatedAt: M3Dates.parse(queued.partnerRatedAt)
      )
    }
  }

  /// `-MaxScreen duo-reveal`: open the dial on an item both have rated, so
  /// the partner's revealed score shows.
  private func openRevealOnLaunch(duo: M3DuoSnapshot) {
    guard router.wantsDuoRevealOnLaunch else { return }
    router.wantsDuoRevealOnLaunch = false
    if let entry = duo.bothRated.first { rating = entry.item }
  }

  // MARK: Pair card

  private func pairCard(_ duo: M3DuoSnapshot, queueCount: Int) -> some View {
    let me = model.sessionStore.user
    return VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: -10) {
        M3Avatar(url: me?.avatarUrl, name: me?.displayName ?? "Max", size: 46, ring: MaxTokens.Duo.me)
        M3Avatar(url: duo.partner?.avatarUrl, name: duo.partner?.displayName ?? "?", size: 46, ring: MaxTokens.Duo.partner)
        VStack(alignment: .leading, spacing: 2) {
          Text("max3.duo.youAnd \(duo.partnerFirstName)")
            .font(.headline)
          Text("max3.duo.subtitle")
            .font(.subheadline)
            .foregroundStyle(MaxTokens.Role.text2)
        }
        .padding(.leading, 22)
        Spacer(minLength: 0)
      }

      HStack(spacing: 10) {
        statTile(
          value: (serverCounts?.agreementPercent ?? duo.agreement).map { "\($0)%" } ?? "–",
          labelKey: "max3.duo.agreement",
          symbol: "heart.circle",
          tint: MaxTokens.Duo.both
        )
        statTile(
          value: "\(duo.streak)",
          labelKey: "max3.duo.streak",
          symbol: "flame",
          tint: MaxTokens.Rating.mid
        )
        statTile(
          value: "\(queueCount)",
          labelKey: "max3.duo.toRate",
          symbol: "star.leadinghalf.filled",
          tint: MaxTokens.Duo.me
        )
      }
    }
    .padding(16)
    .background {
      RoundedRectangle(cornerRadius: MaxTokens.Radius.widget, style: .continuous)
        .fill(MaxTokens.Role.surface)
        .overlay(
          LinearGradient(
            colors: [MaxTokens.Duo.me.opacity(0.10), MaxTokens.Duo.partner.opacity(0.10)],
            startPoint: .topLeading, endPoint: .bottomTrailing
          )
          .clipShape(RoundedRectangle(cornerRadius: MaxTokens.Radius.widget, style: .continuous))
        )
    }
    .overlay(
      RoundedRectangle(cornerRadius: MaxTokens.Radius.widget, style: .continuous)
        .strokeBorder(MaxTokens.Role.cardBorder.opacity(0.6), lineWidth: 0.5)
    )
  }

  private func statTile(value: String, labelKey: LocalizedStringKey, symbol: String, tint: Color) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Image(systemName: symbol)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(tint)
      Text(verbatim: value)
        .font(.title2.weight(.bold))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
      Text(labelKey)
        .font(.caption)
        .foregroundStyle(MaxTokens.Role.text2)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(MaxTokens.Role.group, in: RoundedRectangle(cornerRadius: MaxTokens.Radius.group, style: .continuous))
  }

  // MARK: Queue

  private func queueSection(_ duo: M3DuoSnapshot, queue: [M3DuoEntry]) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      M3SectionHeader(titleKey: "max3.duo.yourTurn")
      if queue.isEmpty {
        HStack(spacing: 12) {
          Image(systemName: "checkmark.seal")
            .font(.system(size: 22, weight: .medium))
            .foregroundStyle(MaxTokens.Role.success)
          Text("max3.duo.queueEmpty")
            .font(.subheadline)
            .foregroundStyle(MaxTokens.Role.text2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MaxTokens.Role.group, in: RoundedRectangle(cornerRadius: MaxTokens.Radius.group, style: .continuous))
      } else {
        ScrollView(.horizontal, showsIndicators: false) {
          LazyHStack(spacing: 12) {
            ForEach(queue.prefix(12)) { entry in
              queueCard(entry, duo: duo)
            }
          }
          .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled(horizontalSizeClass == .compact)
      }
    }
  }

  private func queueCard(_ entry: M3DuoEntry, duo: M3DuoSnapshot) -> some View {
    Button {
      rating = entry.item
    } label: {
      VStack(alignment: .leading, spacing: 8) {
        M3Poster(item: entry.item)
          .frame(width: 150, height: 200)
          .clipShape(RoundedRectangle(cornerRadius: MaxTokens.Radius.card, style: .continuous))
          .overlay(alignment: .topLeading) {
            if entry.partnerScore != nil {
              HStack(spacing: 4) {
                Image(systemName: "eye.slash")
                  .font(.system(size: 11, weight: .bold))
                Text("max3.duo.partnerRatedShort \(duo.partnerFirstName)")
                  .font(.caption2.weight(.semibold))
                  .lineLimit(1)
              }
              .foregroundStyle(.white)
              .padding(.horizontal, 8)
              .padding(.vertical, 5)
              .background(.black.opacity(0.45), in: Capsule())
              .padding(8)
            }
          }
          .overlay(alignment: .bottomTrailing) {
            Image(systemName: "star.circle.fill")
              .font(.system(size: 30, weight: .semibold))
              .symbolRenderingMode(.palette)
              .foregroundStyle(.white, customize.accentColor)
              .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
              .padding(8)
          }
        Text(verbatim: entry.item.displayTitle)
          .font(.subheadline.weight(.semibold))
          .lineLimit(1)
          .frame(width: 150, alignment: .leading)
        Text(addedByKey(entry, duo: duo))
          .font(.caption)
          .foregroundStyle(MaxTokens.Role.text2)
          .lineLimit(1)
          .frame(width: 150, alignment: .leading)
      }
    }
    .buttonStyle(M3PressStyle())
    .accessibilityIdentifier("ui_max3_duo_queue_\(entry.id)")
  }

  private func addedByKey(_ entry: M3DuoEntry, duo: M3DuoSnapshot) -> LocalizedStringKey {
    entry.item.uploader.id == duo.meID ? "max3.duo.addedByYou" : "max3.duo.addedByPartner \(duo.partnerFirstName)"
  }

  // MARK: Waiting for partner

  private func waitingSection(_ duo: M3DuoSnapshot) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      M3SectionHeader(titleKey: "max3.duo.waitingFor \(duo.partnerFirstName)")
      VStack(spacing: 0) {
        ForEach(Array(duo.waitingForPartner.prefix(5).enumerated()), id: \.element.id) { index, entry in
          if index > 0 {
            Divider().padding(.leading, 70)
          }
          HStack(spacing: 12) {
            M3Poster(item: entry.item)
              .frame(width: 46, height: 46)
              .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
              Text(verbatim: entry.item.displayTitle)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
              HStack(spacing: 4) {
                Text("max3.duo.you")
                M3ScoreBadge(score: entry.myScore, tint: MaxTokens.Duo.me, size: 20)
              }
              .font(.caption)
              .foregroundStyle(MaxTokens.Role.text2)
            }
            Spacer(minLength: 8)
            askButton(entry, duo: duo)
          }
          .padding(.horizontal, 12)
          .padding(.vertical, 10)
        }
      }
      .background(MaxTokens.Role.group, in: RoundedRectangle(cornerRadius: MaxTokens.Radius.group, style: .continuous))
      if !requests.serverAvailable {
        Text("max3.duo.requestsLocal")
          .font(.caption)
          .foregroundStyle(MaxTokens.Role.text3)
          .padding(.horizontal, 4)
      }
    }
  }

  private func askButton(_ entry: M3DuoEntry, duo: M3DuoSnapshot) -> some View {
    let asked = requests.hasAsked(entry.id)
    let titleKey: LocalizedStringKey = asked ? "max3.duo.asked" : "max3.duo.ask"
    return Button {
      if asked {
        Task { await requests.withdraw(entry.id, api: model.apiClient) }
      } else {
        Task { await requests.ask(entry.id, api: model.apiClient) }
        island.post(
          MaxIslandActivity(
            id: "ask-\(entry.id)",
            kind: .request,
            symbol: "paperplane.fill",
            tint: MaxTokens.Duo.partner,
            compactTitle: String(localized: "max3.island.asked"),
            compactValue: nil,
            title: String(localized: "max3.island.askedDetail \(duo.partnerFirstName)"),
            detail: entry.item.displayTitle,
            mediaID: entry.id
          ),
          for: 4
        )
      }
    } label: {
      Label(titleKey, systemImage: asked ? "checkmark" : "paperplane")
      .font(.footnote.weight(.semibold))
      .padding(.horizontal, 12)
      .padding(.vertical, 7)
      .background(
        asked ? AnyShapeStyle(MaxTokens.Role.surface2) : AnyShapeStyle(MaxTokens.Duo.partner.opacity(0.14)),
        in: Capsule()
      )
      .foregroundStyle(asked ? MaxTokens.Role.text2 : MaxTokens.Duo.partner)
    }
    .buttonStyle(M3PressStyle())
    .contentTransition(.symbolEffect(.replace))
  }

  // MARK: Shelves

  private func posterShelf(titleKey: LocalizedStringKey, entries: [M3DuoEntry], duo: M3DuoSnapshot) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      M3SectionHeader(titleKey: titleKey)
      ScrollView(.horizontal, showsIndicators: false) {
        LazyHStack(spacing: 10) {
          ForEach(entries.prefix(12)) { entry in
            Button {
              model.openPlayer(for: entry.item, in: entries.map(\.item))
            } label: {
              M3Poster(item: entry.item)
                .frame(width: 112, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: MaxTokens.Radius.card, style: .continuous))
                .m3ZoomSource(id: entry.item.id)
                .overlay(alignment: .bottom) {
                  HStack(spacing: 4) {
                    M3ScoreBadge(score: entry.myScore, tint: MaxTokens.Duo.me, size: 24)
                    M3ScoreBadge(score: entry.partnerScore, tint: MaxTokens.Duo.partner, size: 24)
                  }
                  .padding(6)
                }
            }
            .buttonStyle(M3PressStyle())
          }
        }
      }
      .scrollClipDisabled(horizontalSizeClass == .compact)
    }
  }

  private func disagreementSection(_ duo: M3DuoSnapshot) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      M3SectionHeader(titleKey: "max3.duo.disagreements")
      VStack(spacing: 0) {
        ForEach(Array(duo.disagreements.prefix(4).enumerated()), id: \.element.id) { index, entry in
          if index > 0 {
            Divider().padding(.leading, 12)
          }
          M3SideBySideRow(entry: entry, partnerName: duo.partnerFirstName) {
            rating = entry.item
          }
        }
      }
      .background(MaxTokens.Role.group, in: RoundedRectangle(cornerRadius: MaxTokens.Radius.group, style: .continuous))
    }
  }

  private func recentSection(_ duo: M3DuoSnapshot) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      M3SectionHeader(titleKey: "max3.duo.sideBySide")
      VStack(spacing: 0) {
        ForEach(Array(duo.bothRated.prefix(6).enumerated()), id: \.element.id) { index, entry in
          if index > 0 {
            Divider().padding(.leading, 12)
          }
          M3SideBySideRow(entry: entry, partnerName: duo.partnerFirstName) {
            rating = entry.item
          }
        }
      }
      .background(MaxTokens.Role.group, in: RoundedRectangle(cornerRadius: MaxTokens.Radius.group, style: .continuous))
    }
  }
}

/// Two horizontal bars, you (blue) over your partner (pink), on the same scale.
struct M3SideBySideRow: View {
  let entry: M3DuoEntry
  let partnerName: String
  let onTap: () -> Void

  var body: some View {
    Button(action: onTap) {
      HStack(spacing: 12) {
        M3Poster(item: entry.item)
          .frame(width: 44, height: 44)
          .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        VStack(alignment: .leading, spacing: 6) {
          Text(verbatim: entry.item.displayTitle)
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
          bar(score: entry.myScore, tint: MaxTokens.Duo.me)
          bar(score: entry.partnerScore, tint: MaxTokens.Duo.partner)
        }
        HStack(spacing: 4) {
          M3ScoreBadge(score: entry.myScore, tint: MaxTokens.Duo.me, size: 26)
          M3ScoreBadge(score: entry.partnerScore, tint: MaxTokens.Duo.partner, size: 26)
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 10)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
  }

  private func bar(score: Int?, tint: Color) -> some View {
    GeometryReader { proxy in
      ZStack(alignment: .leading) {
        Capsule().fill(MaxTokens.Role.hairline)
        Capsule()
          .fill(tint)
          .frame(width: proxy.size.width * CGFloat(score ?? 0) / 10)
      }
    }
    .frame(height: 5)
  }
}

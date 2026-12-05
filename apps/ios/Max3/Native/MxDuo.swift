import SwiftUI

/// Duo: the two of you. How in sync you are, what is waiting on you, what is
/// waiting on your partner (rate it for them, or ask), and what you both rated.
struct MxDuoView: View {
  enum Scope: String, CaseIterable, Identifiable {
    case yourTurn, waiting, together
    var id: String { rawValue }
  }

  @Environment(MaxAppModel.self) private var model
  @Environment(MaxRouter.self) private var router
  @Environment(DuoRequestStore.self) private var requests
  @State private var scope: Scope = .yourTurn
  @State private var rating: MxRateTarget?

  var body: some View {
    let duo = M3DuoSnapshot(model: model)
    let partner = duo.partnerFirstName

    List {
      Section {
        header(duo)
      }
      .listRowBackground(Color.clear)
      .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))

      Section {
        Picker("mx.duo.scope", selection: $scope.animation(.snappy)) {
          Text("mx.duo.yourTurn \(duo.queue.count)").tag(Scope.yourTurn)
          Text("mx.duo.waiting \(duo.waitingForPartner.count)").tag(Scope.waiting)
          Text("mx.duo.together").tag(Scope.together)
        }
        .pickerStyle(.segmented)
      }
      .listRowBackground(Color.clear)
      .listRowInsets(EdgeInsets())

      Section {
        switch scope {
        case .yourTurn:
          if duo.queue.isEmpty {
            MxEmpty(symbol: "checkmark.circle", titleKey: "mx.duo.yourTurn.emptyTitle", messageKey: "mx.duo.yourTurn.emptyDetail")
          }
          ForEach(duo.queue) { entry in
            row(entry) {
              Button("mx.action.rate") { rating = MxRateTarget(item: entry.item) }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(Mx.accent)
            }
            .contentShape(Rectangle())
            .onTapGesture { rating = MxRateTarget(item: entry.item) }
          }
        case .waiting:
          if duo.waitingForPartner.isEmpty {
            MxEmpty(symbol: "hourglass", titleKey: "mx.duo.waiting.emptyTitle", messageKey: "mx.duo.waiting.emptyDetail")
          }
          ForEach(duo.waitingForPartner) { entry in
            row(entry) {
              Menu {
                Button {
                  rating = MxRateTarget(item: entry.item, forPartner: true)
                } label: {
                  Label("mx.duo.rateFor \(partner)", systemImage: "star.leadinghalf.filled")
                }
                if requests.hasAsked(entry.id) {
                  Button(role: .destructive) {
                    Task { await requests.withdraw(entry.id, api: model.apiClient) }
                  } label: {
                    Label("mx.duo.unask", systemImage: "bell.slash")
                  }
                } else {
                  Button {
                    Task { await requests.ask(entry.id, api: model.apiClient) }
                  } label: {
                    Label("mx.duo.ask \(partner)", systemImage: "bell")
                  }
                }
              } label: {
                Image(systemName: requests.hasAsked(entry.id) ? "bell.badge.fill" : "ellipsis.circle")
                  .font(.title3)
                  .foregroundStyle(Mx.accent)
                  .frame(width: 36, height: 36)
              }
            }
            .swipeActions(edge: .trailing) {
              Button {
                rating = MxRateTarget(item: entry.item, forPartner: true)
              } label: {
                Label("mx.duo.rateFor \(partner)", systemImage: "star.leadinghalf.filled")
              }
              .tint(Mx.partner)
            }
          }
        case .together:
          if duo.bothRated.isEmpty {
            MxEmpty(symbol: "person.2", titleKey: "mx.duo.together.emptyTitle", messageKey: "mx.duo.together.emptyDetail")
          }
          ForEach(duo.bothRated) { entry in
            row(entry) {
              HStack(spacing: 4) {
                if let mine = entry.myScore { MxScorePill(score: mine, who: model.sessionStore.user?.displayName) }
                if let theirs = entry.partnerScore { MxScorePill(score: theirs, who: partner) }
              }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.openPlayer(for: entry.item, in: duo.bothRated.map(\.item)) }
            .swipeActions(edge: .trailing) {
              Button {
                rating = MxRateTarget(item: entry.item)
              } label: {
                Label("mx.action.rerate", systemImage: "star")
              }
              .tint(Mx.accent)
            }
          }
        }
      }
    }
    .listStyle(.insetGrouped)
    .navigationTitle(Text("mx.duo.title"))
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) { MxAccountButton() }
    }
    .refreshable {
      await model.ratingStore.loadLibrary()
      await requests.refresh(api: model.apiClient)
    }
    .task {
      if model.ratingStore.ratedEntries.isEmpty { await model.ratingStore.loadLibrary() }
      await requests.refresh(api: model.apiClient)
      if router.wantsDuoRevealOnLaunch, let entry = duo.bothRated.first ?? M3DuoSnapshot(model: model).bothRated.first {
        router.wantsDuoRevealOnLaunch = false
        rating = MxRateTarget(item: entry.item)
      }
    }
    .sheet(item: $rating) { target in
      MxRateSheet(item: target.item, startsWithPartner: target.forPartner, demoScore: target.demoScore)
    }
    .accessibilityIdentifier("ui_mx_duo")
  }

  private func header(_ duo: M3DuoSnapshot) -> some View {
    let me = model.sessionStore.user
    return VStack(spacing: 14) {
      MxPairAvatars(
        me: (name: me?.displayName ?? "Max", url: me?.avatarUrl),
        partner: duo.partner.map { (name: $0.displayName, url: $0.avatarUrl) },
        size: 64
      )
      Text("mx.duo.pair \(Mx.firstName(me?.displayName)) \(duo.partnerFirstName)")
        .font(.title2.weight(.bold))
      HStack(spacing: 10) {
        stat(value: duo.agreement.map { "\($0)%" } ?? "–", labelKey: "mx.duo.inSync", symbol: "heart.circle.fill", tint: Mx.partner)
        stat(value: "\(duo.streak)", labelKey: "mx.duo.streak", symbol: "flame.fill", tint: .orange)
        stat(value: "\(duo.bothRated.count)", labelKey: "mx.duo.ratedTogether", symbol: "star.circle.fill", tint: Mx.accent)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.top, 8)
  }

  private func stat(value: String, labelKey: LocalizedStringKey, symbol: String, tint: Color) -> some View {
    VStack(spacing: 4) {
      Image(systemName: symbol)
        .font(.title3)
        .foregroundStyle(tint)
      Text(verbatim: value)
        .font(.title2.weight(.bold).monospacedDigit())
        .contentTransition(.numericText())
      Text(labelKey)
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 14)
    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }

  private func row<Trailing: View>(_ entry: M3DuoEntry, @ViewBuilder trailing: () -> Trailing) -> some View {
    HStack(spacing: 12) {
      MxPoster(item: entry.item, aspect: 16.0 / 10.0, cornerRadius: 8)
        .frame(width: 92)
        .m3ZoomSource(id: entry.item.id)
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: entry.item.displayTitle)
          .font(.body.weight(.medium))
          .lineLimit(1)
        Text(verbatim: entry.item.mxDetail)
          .font(.footnote)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
      Spacer(minLength: 8)
      trailing()
    }
    .padding(.vertical, 2)
  }
}

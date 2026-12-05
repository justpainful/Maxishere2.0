import Foundation
import Observation
import SwiftUI

/// The Max 3 server views (contracts/openapi.yaml 2.1.0): the Duo scoreboard and
/// queue, and the Home bundle. Every call is optional: on any failure (404 / 501
/// from a server that predates them, the demo world, offline) the screens keep
/// computing the same things on the device, so nothing depends on these.
@MainActor
@Observable
final class M3ServerData {
  private(set) var duoSummary: MaxDuoSummary?
  private(set) var duoQueue: [MaxDuoQueueItem] = []
  /// True once GET /duo and GET /duo/queue answered.
  private(set) var duoAvailable = false
  private(set) var homeBundle: MaxHomeBundle?
  private(set) var homeAvailable = false
  @ObservationIgnored private var lastDuoRefresh: Date?
  @ObservationIgnored private var lastHomeRefresh: Date?

  func reset() {
    duoSummary = nil
    duoQueue = []
    duoAvailable = false
    homeBundle = nil
    homeAvailable = false
    lastDuoRefresh = nil
    lastHomeRefresh = nil
  }

  func refreshDuo(api: any MaxService, force: Bool = true) async {
    if !force, let last = lastDuoRefresh, Date().timeIntervalSince(last) < 20 { return }
    lastDuoRefresh = Date()
    do {
      let summary = try await api.duoSummary()
      let page = try await api.duoQueue(cursor: nil)
      duoSummary = summary
      duoQueue = page.items
      duoAvailable = summary.paired
    } catch {
      duoAvailable = false
    }
  }

  func refreshHome(api: any MaxService, force: Bool = true) async {
    if !force, let last = lastHomeRefresh, Date().timeIntervalSince(last) < 20 { return }
    lastHomeRefresh = Date()
    do {
      let bundle = try await api.homeBundle()
      homeBundle = bundle
      homeAvailable = true
      if let duo = bundle.duo, duo.paired { duoSummary = duo }
    } catch {
      homeAvailable = false
    }
  }

  /// A rating changed locally or on the partner's side: drop the item from the
  /// server queue until the next refresh says otherwise.
  func removeFromQueue(_ mediaID: String) {
    duoQueue.removeAll { $0.id == mediaID }
  }
}

/// The other judge, as cheaply as possible: the server summary when there is
/// one, otherwise the first rating subject that is not the viewer.
struct M3PartnerInfo: Hashable {
  let id: String
  let name: String
  let avatarURL: URL?

  var firstName: String {
    name.split(separator: " ").first.map(String.init) ?? name
  }
}

@MainActor
enum M3Pair {
  static func partner(_ model: MaxAppModel) -> M3PartnerInfo? {
    if let person = model.server.duoSummary?.partner {
      return M3PartnerInfo(id: person.id, name: person.displayName, avatarURL: person.avatarUrl)
    }
    let meID = model.sessionStore.user?.id
    for entry in model.ratingStore.ratedEntries {
      let subjects = model.ratingStore.subjectsByFileID[entry.media.id] ?? entry.subjects
      if let other = subjects.first(where: { $0.user.id != meID }) {
        return M3PartnerInfo(id: other.user.id, name: other.user.displayName, avatarURL: other.user.avatarUrl)
      }
    }
    return nil
  }
}

/// "Saved by": the small pair avatars on a hearted tile, feed page or player.
/// You carry the blue ring, your partner the pink one.
struct M3SavedByAvatars: View {
  let item: MaxMediaItem
  var size: CGFloat = 18
  /// A dark backing for use over media.
  var onMedia = true

  @Environment(MaxAppModel.self) private var model

  var body: some View {
    let meID = model.sessionStore.user?.id
    let ids = Array(model.favorites.favoritedBy(item, meID: meID).prefix(2))
    if !ids.isEmpty {
      let partner = M3Pair.partner(model)
      let me = model.sessionStore.user
      HStack(spacing: -size * 0.32) {
        ForEach(ids, id: \.self) { id in
          if id == meID {
            M3Avatar(url: me?.avatarUrl, name: me?.displayName ?? "Max", size: size, ring: MaxTokens.Duo.me)
          } else {
            M3Avatar(url: partner?.avatarURL, name: partner?.name ?? "?", size: size, ring: MaxTokens.Duo.partner)
          }
        }
      }
      .padding(2)
      .background {
        if onMedia { Capsule(style: .continuous).fill(.black.opacity(0.28)) }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(label(ids: ids, meID: meID, partner: partner)))
    }
  }

  private func label(ids: [String], meID: String?, partner: M3PartnerInfo?) -> LocalizedStringKey {
    if ids.count > 1 { return "max3.saves.savedByBoth" }
    if ids.first == meID { return "max3.saves.savedByYou" }
    return "max3.saves.savedBy \(partner?.firstName ?? "")"
  }
}

// MARK: - Zoom transition from the tapped tile

extension EnvironmentValues {
  /// The namespace the player's zoom transition uses (MaxRootView owns it).
  @Entry var m3ZoomNamespace: Namespace.ID? = nil
}

struct M3ZoomSourceModifier: ViewModifier {
  let id: String
  @Environment(\.m3ZoomNamespace) private var namespace

  func body(content: Content) -> some View {
    if let namespace {
      content.matchedTransitionSource(id: id, in: namespace)
    } else {
      content
    }
  }
}

extension View {
  /// Marks a tile as the place the player zooms out of (and back into).
  func m3ZoomSource(id: String) -> some View {
    modifier(M3ZoomSourceModifier(id: id))
  }
}

// MARK: - Realtime (app-wide)

/// One app-wide realtime socket for the Max 3 events that are not about one
/// conversation: shared hearts and Duo rating requests. Off in the demo world.
@MainActor
final class M3RealtimeHub {
  private var task: Task<Void, Never>?
  private var socket: URLSessionWebSocketTask?
  private weak var model: MaxAppModel?
  private weak var island: MaxIslandCenter?
  private weak var requests: DuoRequestStore?

  func start(model: MaxAppModel, island: MaxIslandCenter, requests: DuoRequestStore) {
    guard !model.isDemoMode, task == nil else { return }
    self.model = model
    self.island = island
    self.requests = requests
    task = Task { [weak self] in await self?.run() }
  }

  func stop() {
    task?.cancel()
    task = nil
    socket?.cancel(with: .goingAway, reason: nil)
    socket = nil
  }

  private func run() async {
    var retry = 2.0
    while !Task.isCancelled {
      guard let model, model.sessionStore.isAuthenticated else {
        try? await Task.sleep(for: .seconds(5))
        continue
      }
      do {
        let ticket = try await model.apiClient.realtimeTicket()
        let base = MaxConfiguration.fromBundle().baseURL
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return }
        components.scheme = base.scheme?.lowercased() == "https" ? "wss" : "ws"
        components.path = "/api/v2/realtime/connect"
        components.queryItems = [URLQueryItem(name: "ticket", value: ticket.ticket)]
        guard let url = components.url else { return }
        let socket = URLSession.shared.webSocketTask(with: url)
        self.socket = socket
        socket.resume()
        while !Task.isCancelled {
          let message = try await socket.receive()
          let data: Data
          switch message {
          case .data(let value): data = value
          case .string(let value): data = Data(value.utf8)
          @unknown default: continue
          }
          guard let envelope = try? JSONDecoder().decode(MaxRealtimeEnvelope.self, from: data) else { continue }
          retry = 2
          await handle(envelope)
        }
      } catch is CancellationError {
        break
      } catch {
        // Fall through to the back-off below.
      }
      socket?.cancel(with: .goingAway, reason: nil)
      socket = nil
      guard !Task.isCancelled else { break }
      try? await Task.sleep(for: .seconds(retry))
      retry = min(retry * 2, 30)
    }
  }

  private func handle(_ envelope: MaxRealtimeEnvelope) async {
    guard let model else { return }
    let data = envelope.data
    switch envelope.type {
    case "media.favorite.updated":
      guard let id = data?.mediaId, let favorite = data?.favorite else { return }
      model.favorites.applyRemote(mediaID: id, favorite: favorite, favoritedBy: data?.favoritedBy)

    case "duo.rating_request.created":
      await requests?.refresh(api: model.apiClient)
      guard data?.requesterId != model.sessionStore.user?.id else { return }
      let name = M3Pair.partner(model)?.firstName ?? String(localized: "max3.duo.partnerFallback")
      let title = await titleFor(mediaID: data?.mediaId, model: model)
      island?.post(
        MaxIslandActivity(
          id: "request-\(data?.requestId ?? UUID().uuidString)",
          kind: .request,
          symbol: "star.bubble",
          tint: MaxTokens.Duo.partner,
          compactTitle: name,
          compactValue: nil,
          title: String(localized: "max3.island.requestIncoming \(name)"),
          detail: title,
          mediaID: data?.mediaId
        )
      )

    case "duo.rating_request.resolved":
      await requests?.refresh(api: model.apiClient)
      if let mediaID = data?.mediaId {
        await model.ratingStore.load(fileID: mediaID)
        model.server.removeFromQueue(mediaID)
      }
      // My request was answered: the partner rated it. Their score stays
      // hidden here unless I have rated too (blind rating).
      guard data?.recipientId != model.sessionStore.user?.id else { return }
      let name = M3Pair.partner(model)?.firstName ?? String(localized: "max3.duo.partnerFallback")
      let title = await titleFor(mediaID: data?.mediaId, model: model)
      let meID = model.sessionStore.user?.id
      let mine = data?.mediaId.flatMap { id in
        model.ratingStore.subjects(for: id).first { $0.user.id == meID }?.score
      }
      let score = data?.score
      let revealed = mine != nil && score != nil
      island?.post(
        MaxIslandActivity(
          id: "resolved-\(data?.requestId ?? UUID().uuidString)",
          kind: .partner,
          symbol: revealed ? "star.fill" : "star.leadinghalf.filled",
          tint: revealed ? MaxTokens.Rating.color(for: score) : MaxTokens.Duo.partner,
          compactTitle: name,
          compactValue: revealed ? score.map(String.init) : nil,
          title: revealed
            ? String(localized: "max3.island.partnerRated \(name) \(score ?? 0)")
            : String(localized: "max3.island.partnerRatedBlind \(name)"),
          detail: title,
          mediaID: data?.mediaId
        )
      )

    case "media.rating.updated":
      // Either judge rated something. Refresh that item's scores; when it was
      // the partner, update the Duo queue live and tell the Island, keeping
      // their score sealed until I have rated the item too (blind rating).
      guard let mediaID = data?.mediaId else { return }
      await model.ratingStore.load(fileID: mediaID)
      let meID = model.sessionStore.user?.id
      if data?.actorId == meID {
        model.server.removeFromQueue(mediaID)
        return
      }
      await model.server.refreshDuo(api: model.apiClient)
      let name = M3Pair.partner(model)?.firstName ?? String(localized: "max3.duo.partnerFallback")
      let title = await titleFor(mediaID: mediaID, model: model)
      let mine = model.ratingStore.subjects(for: mediaID).first { $0.user.id == meID }?.score
      let score = data?.score
      let revealed = mine != nil && score != nil
      island?.post(
        MaxIslandActivity(
          id: "rated-\(mediaID)-\(score ?? 0)",
          kind: .partner,
          symbol: revealed ? "star.fill" : "star.leadinghalf.filled",
          tint: revealed ? MaxTokens.Rating.color(for: score) : MaxTokens.Duo.partner,
          compactTitle: name,
          compactValue: revealed ? score.map(String.init) : nil,
          title: revealed
            ? String(localized: "max3.island.partnerRated \(name) \(score ?? 0)")
            : String(localized: "max3.island.partnerRatedBlind \(name)"),
          detail: title,
          mediaID: mediaID
        )
      )

    case "duo.rating_request.canceled":
      await requests?.refresh(api: model.apiClient)

    default:
      return
    }
  }

  private func titleFor(mediaID: String?, model: MaxAppModel) async -> String {
    guard let mediaID else { return "" }
    return await model.resolveMediaItem(id: mediaID)?.displayTitle ?? ""
  }
}

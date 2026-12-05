import Foundation

/// Thrown by MaxService defaults for Max 3 endpoints a conformer (or the
/// server) does not offer yet. Callers fall back to local behaviour.
enum MaxFeatureUnavailable: Error, Sendable {
  case notSupported
}

struct MaxRatingRequest: Codable, Hashable, Identifiable, Sendable {
  let id: String
  let mediaId: String
  let requesterId: String
  let recipientId: String
  let note: String?
  let createdAt: String?
}

struct MaxRatingRequestResult: Codable, Sendable {
  let request: MaxRatingRequest
  let created: Bool
}

struct MaxRatingRequestList: Codable, Sendable {
  let paired: Bool
  let incoming: [MaxRatingRequest]
  let outgoing: [MaxRatingRequest]
}

struct MaxRatingRequestInput: Codable, Sendable {
  let note: String?
}

struct MaxPreferencesDocument: Codable, Sendable {
  let revision: Int
  let preferences: [String: JSONValue]
}

struct MaxPreferencesInput: Codable, Sendable {
  let revision: Int
  let preferences: [String: JSONValue]
}

// MARK: - Duo (GET /duo, GET /duo/queue)

struct MaxDuoPerson: Codable, Hashable, Sendable {
  let id: String
  let username: String?
  let displayName: String
  let avatarUrl: URL?
}

struct MaxDuoCounts: Codable, Hashable, Sendable {
  let ratedByBoth: Int
  let agreements: Int
  let agreementPercent: Int?
  let bothLoved: Int
  let disagreements: Int
  let pendingRequests: Int
  let sentRequests: Int
  let owedRatings: Int
  let partnerOwedRatings: Int
}

struct MaxDuoSummary: Codable, Hashable, Sendable {
  let paired: Bool
  let me: MaxDuoPerson?
  let partner: MaxDuoPerson?
  let counts: MaxDuoCounts?
}

struct MaxDuoQueueItem: Codable, Hashable, Identifiable, Sendable {
  let id: String
  let name: String
  let mimeType: String
  let kind: String
  let thumbnailUrl: URL?
  let mediaUrl: URL?
  let durationSeconds: Double?
  let width: Int?
  let height: Int?
  let createdAt: String?
  let partnerScore: Int?
  let partnerRatedAt: String?
  let uploadedByPartner: Bool
  let requested: Bool
  let queuedAt: String?

  /// The queue entry as a media item; the uploader is the partner when they added it.
  func mediaItem(partner: MaxDuoPerson?) -> MaxMediaItem {
    MaxMediaItem(
      id: id,
      title: name,
      kind: kind,
      sizeBytes: 0,
      duration: durationSeconds,
      mediaUrl: mediaUrl,
      thumbnailUrl: thumbnailUrl,
      videoThumbnailUrl: nil,
      uploader: .init(
        id: uploadedByPartner ? partner?.id : nil,
        name: uploadedByPartner ? partner?.displayName : nil,
        avatarUrl: uploadedByPartner ? partner?.avatarUrl : nil
      ),
      workspace: nil,
      uploadedAt: createdAt,
      rating: nil,
      isFavorite: false,
      isSaved: false,
      lastPosition: 0,
      lastViewedAt: nil,
      isPrivate: false,
      downloadable: true,
      width: width,
      height: height
    )
  }
}

struct MaxDuoQueuePage: Codable, Sendable {
  let paired: Bool
  let items: [MaxDuoQueueItem]
  let nextCursor: String?
}

// MARK: - Home bundle (GET /home)

struct MaxHomeContinueItem: Codable, Hashable, Sendable {
  let mediaId: String
  let name: String
  let kind: String
  let posterUrl: URL?
  let positionSeconds: Double
  let durationSeconds: Double?
  let viewedAt: String?
}

struct MaxHomeUnread: Codable, Hashable, Sendable {
  let notifications: Int
  let conversations: Int
  let messages: Int
  let ratingRequests: Int
}

struct MaxHomeStats: Codable, Hashable, Sendable {
  let fileCount: Int
  let usedBytes: Int64
  let totalViewed: Int
  let totalWatchSeconds: Int
  let ratedFiles: Int
}

struct MaxHomeBundle: Codable, Sendable {
  let generatedAt: String?
  let continueWatching: [MaxHomeContinueItem]
  let recentlyAdded: MaxV2CursorPage<MaxV2Media>?
  let duo: MaxDuoSummary?
  let unread: MaxHomeUnread?
  let stats: MaxHomeStats?
  let degraded: [String]?
}

// MARK: - Media health (GET /admin/media-health, POST …/repair). Counts only.

struct MaxMediaHealthReport: Codable, Sendable {
  let checkedAt: String?
  let total: Int
  let affected: Int
  let counts: [String: Int]
  let repairable: [String]
}

struct MaxMediaHealthRepairInput: Codable, Sendable {
  let problems: [String]?
}

struct MaxMediaHealthRepairResult: Codable, Sendable {
  let queued: [String: Int]
  let totalQueued: Int
}

// MARK: - Realtime (app-wide events, contracts RealtimeEvent)

struct MaxRealtimeEnvelope: Decodable, Sendable {
  let type: String
  let data: MaxRealtimeData?
}

struct MaxRealtimeData: Decodable, Sendable {
  let mediaId: String?
  let favorite: Bool?
  let favoritedBy: [String]?
  let actorId: String?
  let requestId: String?
  let recipientId: String?
  let requesterId: String?
  let score: Int?
}

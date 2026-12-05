import Foundation

/// The Max 3 additions to the synthetic demo world: enough invented items,
/// spread over three years, for the Library's Years/Months views, the Watch
/// feed, Duo (queue, agreements, disagreements, streak) and On This Day.
/// Everything here is made up; nothing comes from a real library.
extension DemoSnapshot {
  private struct Seed {
    let slug: String
    let title: String
    let kind: String
    let width: Int
    let height: Int
    let daysAgo: Int
    let byPartner: Bool
    let favorite: Bool
    let mine: Int?
    let theirs: Int?
    let mineDaysAgo: Int
    let theirsDaysAgo: Int
    let duration: Double?
  }

  static func max3Extras(
    primary: MaxUser,
    second: MaxUser,
    studio: WorkspaceSummary,
    archive: WorkspaceSummary,
    videoURL: URL?
  ) -> (media: [MaxMediaItem], ratings: [String: [RatingSubject]]) {
    let seeds: [Seed] = [
      Seed(slug: "harbor-lights", title: "Harbor Lights", kind: "video", width: 1080, height: 1920,
           daysAgo: 0, byPartner: true, favorite: false, mine: nil, theirs: 9, mineDaysAgo: 0, theirsDaysAgo: 0, duration: 42),
      Seed(slug: "paper-moon", title: "Paper Moon", kind: "video", width: 1920, height: 1080,
           daysAgo: 1, byPartner: true, favorite: true, mine: nil, theirs: 8, mineDaysAgo: 0, theirsDaysAgo: 1, duration: 128),
      Seed(slug: "saltwater-morning", title: "Saltwater Morning", kind: "image", width: 3024, height: 4032,
           daysAgo: 2, byPartner: false, favorite: true, mine: 9, theirs: 10, mineDaysAgo: 0, theirsDaysAgo: 1, duration: nil),
      Seed(slug: "quiet-orbit", title: "Quiet Orbit", kind: "video", width: 1080, height: 1920,
           daysAgo: 3, byPartner: false, favorite: false, mine: 8, theirs: 4, mineDaysAgo: 1, theirsDaysAgo: 2, duration: 61),
      Seed(slug: "night-market", title: "Night Market", kind: "video", width: 1080, height: 1350,
           daysAgo: 5, byPartner: true, favorite: true, mine: 9, theirs: 9, mineDaysAgo: 2, theirsDaysAgo: 4, duration: 95),
      Seed(slug: "glass-garden", title: "Glass Garden", kind: "image", width: 4032, height: 3024,
           daysAgo: 9, byPartner: true, favorite: false, mine: 5, theirs: 9, mineDaysAgo: 3, theirsDaysAgo: 8, duration: nil),
      Seed(slug: "desert-bloom", title: "Desert Bloom", kind: "video", width: 1080, height: 1920,
           daysAgo: 14, byPartner: false, favorite: false, mine: 7, theirs: nil, mineDaysAgo: 6, theirsDaysAgo: 0, duration: 38),
      Seed(slug: "late-train", title: "Late Train", kind: "video", width: 1920, height: 1080,
           daysAgo: 33, byPartner: true, favorite: true, mine: 10, theirs: 9, mineDaysAgo: 20, theirsDaysAgo: 30, duration: 214),
      Seed(slug: "snowfield", title: "Snowfield", kind: "image", width: 3024, height: 4032,
           daysAgo: 64, byPartner: false, favorite: false, mine: 6, theirs: 7, mineDaysAgo: 50, theirsDaysAgo: 60, duration: nil),
      Seed(slug: "citrus-summer", title: "Citrus Summer", kind: "video", width: 1080, height: 1920,
           daysAgo: 140, byPartner: true, favorite: false, mine: nil, theirs: 7, mineDaysAgo: 0, theirsDaysAgo: 120, duration: 57),
      Seed(slug: "lantern-walk", title: "Lantern Walk", kind: "video", width: 1080, height: 1920,
           daysAgo: 230, byPartner: false, favorite: true, mine: 8, theirs: 8, mineDaysAgo: 200, theirsDaysAgo: 210, duration: 73),
      Seed(slug: "old-cinema", title: "Old Cinema", kind: "image", width: 4032, height: 3024,
           daysAgo: 365, byPartner: true, favorite: true, mine: 9, theirs: 8, mineDaysAgo: 360, theirsDaysAgo: 362, duration: nil),
      Seed(slug: "rain-on-tin", title: "Rain on Tin", kind: "video", width: 1080, height: 1920,
           daysAgo: 410, byPartner: false, favorite: false, mine: 3, theirs: 8, mineDaysAgo: 400, theirsDaysAgo: 401, duration: 49),
      Seed(slug: "northern-road", title: "Northern Road", kind: "video", width: 1920, height: 1080,
           daysAgo: 540, byPartner: true, favorite: false, mine: 7, theirs: 7, mineDaysAgo: 530, theirsDaysAgo: 531, duration: 302),
      Seed(slug: "first-snow", title: "First Snow", kind: "image", width: 3024, height: 4032,
           daysAgo: 730, byPartner: false, favorite: true, mine: 10, theirs: 10, mineDaysAgo: 720, theirsDaysAgo: 721, duration: nil),
      Seed(slug: "summer-roof", title: "Summer Roof", kind: "video", width: 1080, height: 1920,
           daysAgo: 800, byPartner: true, favorite: false, mine: 6, theirs: 9, mineDaysAgo: 790, theirsDaysAgo: 795, duration: 66),
    ]

    let now = Date()
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    func stamp(_ daysAgo: Int, hours: Int = 0) -> String {
      formatter.string(from: now.addingTimeInterval(TimeInterval(-daysAgo * 86_400 - hours * 3_600)))
    }

    let me = RatingSubject.User(id: primary.id, displayName: primary.displayName, avatarUrl: primary.avatarUrl)
    let partner = RatingSubject.User(id: second.id, displayName: second.displayName, avatarUrl: second.avatarUrl)

    var media: [MaxMediaItem] = []
    var ratings: [String: [RatingSubject]] = [:]
    for seed in seeds {
      let uploader = seed.byPartner ? second : primary
      let space = seed.byPartner ? archive : studio
      let id = "demo-media-\(seed.slug)"
      let item = MaxMediaItem(
        id: id,
        title: seed.title,
        kind: seed.kind,
        sizeBytes: seed.kind == "video" ? 24_000_000 + seed.width * 9_000 : 2_800_000,
        duration: seed.duration,
        mediaUrl: seed.kind == "video" ? videoURL : nil,
        thumbnailUrl: nil,
        videoThumbnailUrl: nil,
        uploader: .init(id: uploader.id, name: uploader.displayName, avatarUrl: uploader.avatarUrl),
        workspace: .init(id: space.id, name: space.name),
        uploadedAt: stamp(seed.daysAgo, hours: 2),
        rating: seed.mine,
        isFavorite: seed.favorite,
        isSaved: seed.favorite,
        lastPosition: seed.slug == "late-train" ? 96 : 0,
        lastViewedAt: seed.slug == "late-train" ? stamp(0, hours: 1) : nil,
        isPrivate: false,
        downloadable: true,
        width: seed.width,
        height: seed.height,
        // Shared hearts: who hearted it first (a few were hearted by both).
        favoritedBy: seed.favorite
          ? (seed.byPartner ? [second.id] : (seed.mine ?? 0) >= 9 ? [primary.id, second.id] : [primary.id])
          : []
      )
      media.append(item)
      ratings[id] = [
        RatingSubject(user: me, score: seed.mine,
                      updatedAt: seed.mine == nil ? nil : stamp(seed.mineDaysAgo, hours: 1), canEdit: true),
        RatingSubject(user: partner, score: seed.theirs,
                      updatedAt: seed.theirs == nil ? nil : stamp(seed.theirsDaysAgo, hours: 3), canEdit: true),
      ]
    }
    return (media, ratings)
  }
}

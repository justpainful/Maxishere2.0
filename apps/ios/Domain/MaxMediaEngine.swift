import Foundation

/// What the Max 3 media engine made for an item (docs/MEDIA_ENGINE_V3.md):
/// thumbnails at four widths, a blurhash, the file Apple players should play,
/// the H.264 copy for browsers, the storyboard, and where processing is.
/// Absent until the server has rendered the item.
struct MaxMediaEngine: Codable, Hashable, Sendable {
  var blurhash: String?
  /// Width slot ("160", "320", "640", "1280") to URL.
  var thumbnails: [String: URL] = [:]
  var playUrl: URL?
  var compatUrl: URL?
  var storyboardUrl: URL?
  var stage: String?
  var failureCode: String?

  var isEmpty: Bool {
    blurhash == nil && thumbnails.isEmpty && playUrl == nil && compatUrl == nil && stage == nil
  }

  /// The smallest thumbnail at least `pixels` wide, or the largest there is.
  func thumbnail(forPixelWidth pixels: CGFloat) -> URL? {
    let slots = thumbnails.compactMap { key, url in Int(key).map { ($0, url) } }.sorted { $0.0 < $1.0 }
    return (slots.first { CGFloat($0.0) >= pixels } ?? slots.last)?.1
  }

  /// The best stream for AVPlayer: the faststart file (or the original when it
  /// already was), else the H.264 copy made for everything else.
  var applePlaybackURL: URL? { playUrl ?? compatUrl }
}

extension MaxMediaItem {
  /// The poster for a frame of the given size in pixels: the engine's sized
  /// thumbnail when there is one, else the single legacy poster.
  func posterURL(forPixelWidth pixels: CGFloat) -> URL? {
    engine?.thumbnail(forPixelWidth: pixels) ?? posterURL
  }
}

import Foundation
import WidgetKit

/// Writes the small snapshot the Home Screen widgets read (MaxWidgets
/// extension, shared app group) and asks WidgetKit to reload. Titles and
/// counts only; without the app group (unsigned builds) it does nothing.
@MainActor
enum M3WidgetBridge {
  private static var lastWritten: MaxWidgetSnapshot?

  static func write(model: MaxAppModel) {
    let duo = M3DuoSnapshot(model: model)
    let serverCounts = model.server.duoAvailable ? model.server.duoSummary?.counts : nil
    let continueItem = M3HomeData.continueWatching(model).first
    let saves = M3HomeData.sharedSaves(model)
    var snapshot = MaxWidgetSnapshot(
      generatedAt: Date(),
      partnerName: duo.partner == nil ? nil : duo.partnerFirstName,
      agreement: serverCounts?.agreementPercent ?? duo.agreement,
      toRate: serverCounts?.owedRatings ?? duo.queue.count,
      bothLoved: serverCounts?.bothLoved ?? duo.bothLoved.count,
      continueWatching: continueItem.map { item in
        let duration = item.duration ?? 0
        let progress = duration > 0 ? min(item.lastPosition / duration, 1) : 0
        let remaining = duration > 0 ? Int(((duration - item.lastPosition) / 60).rounded(.up)) : nil
        return MaxWidgetSnapshot.Continue(
          title: item.displayTitle,
          progress: progress,
          seed: item.id,
          remainingMinutes: remaining.map { max($0, 1) }
        )
      },
      sharedSaves: saves.count,
      recentSaveSeeds: Array(saves.prefix(3).map(\.id))
    )
    // Only a change is worth a reload.
    var comparable = snapshot
    comparable.generatedAt = lastWritten?.generatedAt ?? snapshot.generatedAt
    guard comparable != lastWritten else { return }
    snapshot.generatedAt = Date()
    guard snapshot.write() else { return }
    lastWritten = snapshot
    WidgetCenter.shared.reloadAllTimelines()
  }
}

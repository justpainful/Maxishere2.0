import Foundation

/// Max 3 endpoints in the synthetic demo world. Duo and the Home bundle stay
/// unimplemented on purpose (the protocol defaults throw), so the demo keeps
/// exercising the client-side fallback. Media Health answers with invented
/// counts so the admin row can be seen; nothing here names any media.
extension DemoMaxService {
  func mediaHealth() async throws -> MaxMediaHealthReport {
    MaxMediaHealthReport(
      checkedAt: ISO8601DateFormatter().string(from: Date()),
      total: 1_284,
      affected: 7,
      counts: [
        "missingPoster": 3,
        "unknownDuration": 2,
        "stuckProcessing": 1,
        "failedJobs": 1,
      ],
      repairable: ["missingPoster", "unknownDuration", "failedProcessing", "probeFailed", "stuckProcessing", "unplayableFormat", "failedJobs"]
    )
  }

  func repairMediaHealth(problems: [String]?) async throws -> MaxMediaHealthRepairResult {
    MaxMediaHealthRepairResult(
      queued: ["missingPoster": 3, "unknownDuration": 2, "stuckProcessing": 1, "failedJobs": 1],
      totalQueued: 7
    )
  }
}

import XCTest
@testable import Max

final class M3SearchQueryTests: XCTestCase {
  func testEnglishFilters() {
    let query = M3SearchQuery.parse("type:video score:>=8 by:Nora hearted 2024 harbor")
    XCTAssertEqual(query.kind, .video)
    XCTAssertEqual(query.score, M3SearchQuery.Score(op: .atLeast, value: 8))
    XCTAssertEqual(query.by, "nora")
    XCTAssertTrue(query.hearted)
    XCTAssertEqual(query.year, 2024)
    XCTAssertEqual(query.words, ["harbor"])
  }

  func testArabicFiltersAndDigits() {
    let query = M3SearchQuery.parse("نوع:صورة تقييم:>=٨ مفضلة غير_مقيم ٢٠٢٣")
    XCTAssertEqual(query.kind, .photo)
    XCTAssertEqual(query.score, M3SearchQuery.Score(op: .atLeast, value: 8))
    XCTAssertTrue(query.hearted)
    XCTAssertTrue(query.unrated)
    XCTAssertEqual(query.year, 2023)
    XCTAssertTrue(query.words.isEmpty)
  }

  func testArabicFolding() {
    XCTAssertEqual(M3SearchFold.fold("أفلامٌ"), M3SearchFold.fold("افلام"))
    XCTAssertEqual(M3SearchFold.fold("مكتبة"), "مكتبه")
    XCTAssertEqual(M3SearchFold.fold("ليلى"), "ليلي")
    XCTAssertTrue(M3SearchFold.matches("Café Nights", "cafe"))
  }

  func testScoreForms() {
    XCTAssertEqual(M3SearchQuery.parse("score:9").score, M3SearchQuery.Score(op: .equal, value: 9))
    XCTAssertEqual(M3SearchQuery.parse("score:<5").score, M3SearchQuery.Score(op: .below, value: 5))
    XCTAssertEqual(M3SearchQuery.parse("rating:7+").score, M3SearchQuery.Score(op: .atLeast, value: 7))
    XCTAssertNil(M3SearchQuery.parse("score:42").score)
  }

  func testRemovingAChip() {
    let raw = "type:video harbor hearted"
    let query = M3SearchQuery.parse(raw)
    let token = try? XCTUnwrap(query.tokens.first { $0.filter == .hearted })
    XCTAssertEqual(M3SearchQuery.removing(token!, from: raw), "type:video harbor")
  }

  func testDeepLinks() {
    XCTAssertEqual(MaxDeepLink(url: URL(string: "max3://duo")!), .place(.duo))
    XCTAssertEqual(MaxDeepLink(url: URL(string: "max3://saves")!), .saves)
    XCTAssertEqual(MaxDeepLink(url: URL(string: "max3://continue/demo-media-late-train")!),
                   .continueWatching(mediaID: "demo-media-late-train"))
    XCTAssertEqual(MaxDeepLink(url: URL(string: "max3://continue")!), .continueWatching(mediaID: nil))
    XCTAssertNil(MaxDeepLink(url: URL(string: "max://duo")!))
  }
}

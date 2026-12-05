import Foundation

/// Folding for search: case, width and diacritics (Latin accents and Arabic
/// harakat), tatweel, alef / yeh / teh marbuta / hamza seats, and Arabic-Indic
/// and Persian digits to ASCII. "أفلام" finds "افلام", "٢٠٢٤" finds 2024.
enum M3SearchFold {
  static func fold(_ text: String) -> String {
    let base = text
      .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    var out = ""
    out.reserveCapacity(base.count)
    for scalar in base.unicodeScalars {
      switch scalar.value {
      case 0x0640: continue // tatweel
      case 0x064B...0x065F, 0x0670: continue // harakat, superscript alef
      case 0x0622, 0x0623, 0x0625, 0x0671: out.append("\u{0627}") // alef seats -> alef
      case 0x0649: out.append("\u{064A}") // alef maksura -> yeh
      case 0x0629: out.append("\u{0647}") // teh marbuta -> heh
      case 0x0624: out.append("\u{0648}") // waw hamza -> waw
      case 0x0626: out.append("\u{064A}") // yeh hamza -> yeh
      case 0x0660...0x0669: out.append(Character(UnicodeScalar(scalar.value - 0x0660 + 0x30)!))
      case 0x06F0...0x06F9: out.append(Character(UnicodeScalar(scalar.value - 0x06F0 + 0x30)!))
      case 0x2265: out.append(">=") // ≥
      case 0x2264: out.append("<=") // ≤
      default: out.unicodeScalars.append(scalar)
      }
    }
    return out
  }

  static func matches(_ haystack: String?, _ needle: String) -> Bool {
    guard let haystack, !needle.isEmpty else { return false }
    return fold(haystack).contains(needle)
  }
}

/// A parsed search: free words plus filter tokens, in English or Arabic.
///
/// - `type:video` / `type:photo` (`نوع:فيديو` / `نوع:صورة`)
/// - `score:>=8`, `score:9`, `score:<5` (`تقييم:>=8`)
/// - `by:nora` (`من:نورة`)
/// - `hearted` (`مفضلة`), `unrated` (`غير_مقيم`)
/// - a year: `2024` (`٢٠٢٤`)
struct M3SearchQuery: Equatable {
  enum Kind: String, Equatable { case video, photo }

  struct Score: Equatable {
    enum Op: String, Equatable { case atLeast = ">=", above = ">", atMost = "<=", below = "<", equal = "=" }
    let op: Op
    let value: Int

    func accepts(_ score: Int?) -> Bool {
      guard let score else { return false }
      switch op {
      case .atLeast: return score >= value
      case .above: return score > value
      case .atMost: return score <= value
      case .below: return score < value
      case .equal: return score == value
      }
    }
  }

  /// One recognised filter, with the raw text it came from (for chips).
  struct Token: Equatable, Identifiable {
    enum Filter: Equatable {
      case kind(Kind)
      case score(Score)
      case by(String)
      case hearted
      case unrated
      case year(Int)
    }
    let raw: String
    let filter: Filter
    var id: String { raw }
  }

  var words: [String] = []
  var tokens: [Token] = []

  var text: String { words.joined(separator: " ") }
  var isEmpty: Bool { words.isEmpty && tokens.isEmpty }
  var hasFilters: Bool { !tokens.isEmpty }

  var kind: Kind? {
    for token in tokens { if case .kind(let kind) = token.filter { return kind } }
    return nil
  }
  var score: Score? {
    for token in tokens { if case .score(let score) = token.filter { return score } }
    return nil
  }
  var by: String? {
    for token in tokens { if case .by(let name) = token.filter { return name } }
    return nil
  }
  var hearted: Bool { tokens.contains { $0.filter == .hearted } }
  var unrated: Bool { tokens.contains { $0.filter == .unrated } }
  var year: Int? {
    for token in tokens { if case .year(let year) = token.filter { return year } }
    return nil
  }

  private static let typeKeys: Set<String> = ["type", "kind", "is", "نوع", "النوع"]
  private static let scoreKeys: Set<String> = ["score", "rating", "rated", "تقييم", "التقييم", "درجه", "الدرجه"]
  private static let byKeys: Set<String> = ["by", "from", "من", "بواسطه"]
  private static let videoWords: Set<String> = ["video", "videos", "vid", "movie", "فيديو", "فيديوهات", "مقطع", "مقاطع", "فيلم"]
  private static let photoWords: Set<String> = ["photo", "photos", "image", "images", "picture", "pic", "صوره", "صور"]
  private static let heartedWords: Set<String> = [
    "hearted", "saved", "loved", "favorite", "favourite", "favorites", "\u{2665}", "\u{2764}",
    "مفضل", "مفضله", "المفضله", "محفوظ", "قلب",
  ]
  private static let unratedWords: Set<String> = [
    "unrated", "not-rated", "notrated", "غير_مقيم", "غيرمقيم", "بدون_تقييم", "بلا_تقييم", "غير-مقيم",
  ]

  static func parse(_ raw: String) -> M3SearchQuery {
    var query = M3SearchQuery()
    for piece in raw.split(whereSeparator: { $0.isWhitespace }) {
      let original = String(piece)
      let folded = M3SearchFold.fold(original)
      if let token = token(original: original, folded: folded) {
        query.tokens.removeAll { sameKind($0.filter, token.filter) }
        query.tokens.append(token)
      } else {
        query.words.append(folded)
      }
    }
    return query
  }

  private static func sameKind(_ a: Token.Filter, _ b: Token.Filter) -> Bool {
    switch (a, b) {
    case (.kind, .kind), (.score, .score), (.by, .by), (.hearted, .hearted), (.unrated, .unrated), (.year, .year):
      return true
    default:
      return false
    }
  }

  private static func token(original: String, folded: String) -> Token? {
    if heartedWords.contains(folded) { return Token(raw: original, filter: .hearted) }
    if unratedWords.contains(folded) { return Token(raw: original, filter: .unrated) }
    if folded.count == 4, let year = Int(folded), (1970...2100).contains(year) {
      return Token(raw: original, filter: .year(year))
    }
    guard let colon = folded.firstIndex(of: ":") else { return nil }
    let key = String(folded[..<colon])
    let value = String(folded[folded.index(after: colon)...])
    guard !value.isEmpty else { return nil }
    if typeKeys.contains(key) {
      if videoWords.contains(value) { return Token(raw: original, filter: .kind(.video)) }
      if photoWords.contains(value) { return Token(raw: original, filter: .kind(.photo)) }
      return nil
    }
    if scoreKeys.contains(key), let score = parseScore(value) {
      return Token(raw: original, filter: .score(score))
    }
    if byKeys.contains(key) {
      return Token(raw: original, filter: .by(value))
    }
    return nil
  }

  private static func parseScore(_ value: String) -> Score? {
    let ops: [(String, Score.Op)] = [(">=", .atLeast), ("=>", .atLeast), ("<=", .atMost), ("=<", .atMost),
                                     (">", .above), ("<", .below), ("=", .equal)]
    for (prefix, op) in ops where value.hasPrefix(prefix) {
      guard let number = Int(value.dropFirst(prefix.count)), (1...10).contains(number) else { return nil }
      return Score(op: op, value: number)
    }
    if value.hasSuffix("+"), let number = Int(value.dropLast()), (1...10).contains(number) {
      return Score(op: .atLeast, value: number)
    }
    guard let number = Int(value), (1...10).contains(number) else { return nil }
    return Score(op: .equal, value: number)
  }

  /// The query text without one token (a chip's close button).
  static func removing(_ token: Token, from raw: String) -> String {
    var removed = false
    return raw.split(whereSeparator: { $0.isWhitespace })
      .filter { piece in
        if !removed, String(piece) == token.raw {
          removed = true
          return false
        }
        return true
      }
      .joined(separator: " ")
  }
}

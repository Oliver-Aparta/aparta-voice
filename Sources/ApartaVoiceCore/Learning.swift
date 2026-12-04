import Foundation

// Learns from words the user fixes right after a dictation was inserted. The app reads the text
// field before and after; this finds the "heard → meant" pairs and turns repeats into dictionary entries.
public enum Learning {
  public struct Correction: Hashable, Sendable {
    public let from: String
    public let to: String
    public init(from: String, to: String) {
      self.from = from
      self.to = to
    }
  }

  /// How often the same correction has to happen before it is added to the dictionary.
  public static let threshold = 2

  static let wordRegex = try! NSRegularExpression(pattern: "[\\p{L}\\p{N}](?:[\\p{L}\\p{N}'’.\\-]*[\\p{L}\\p{N}])?")

  static func words(_ text: String) -> [String] {
    let ns = text as NSString
    return wordRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
  }

  /// Word replacements inside the inserted dictation, comparing the field right after the insert with its later state.
  /// Only short swaps of similar spelling count; rewritten sentences, added or deleted words are ignored.
  public static func corrections(inserted: String, before: String, after: String) -> [Correction] {
    guard let r = before.range(of: inserted, options: .backwards) else { return [] }
    let start = words(String(before[..<r.lowerBound])).count
    let dictated = start..<(start + words(inserted).count)
    let a = words(before)
    let b = words(after)
    var lo = 0
    while lo < a.count, lo < b.count, a[lo] == b[lo] { lo += 1 }
    var endA = a.count
    var endB = b.count
    while endA > lo, endB > lo, a[endA - 1] == b[endB - 1] {
      endA -= 1
      endB -= 1
    }
    guard endA - lo <= 400, endB - lo <= 400 else { return [] }
    var out: [Correction] = []
    for (old, new) in hunks(Array(a[lo..<endA]), Array(b[lo..<endB])) {
      let o = (old.lowerBound + lo)..<(old.upperBound + lo)
      let n = (new.lowerBound + lo)..<(new.upperBound + lo)
      guard (1...3).contains(o.count), (1...3).contains(n.count), dictated.contains(o.lowerBound), o.upperBound <= dictated.upperBound else { continue }
      let c = Correction(from: a[o].joined(separator: " "), to: b[n].joined(separator: " "))
      if plausible(c) { out.append(c) }
    }
    return out
  }

  /// A fix of a misheard word looks alike; a different word is an edit of the content, not a correction.
  static func plausible(_ c: Correction) -> Bool {
    let f = c.from.lowercased()
    let t = c.to.lowercased()
    guard c.from != c.to, max(f.count, t.count) >= 3 else { return false }
    // Case-only fixes count for spellings like APA or iPhone, not for a capitalized sentence start.
    if f == t { return c.to.dropFirst().contains(where: \.isUppercase) }
    return Double(distance(f, t)) <= Double(max(f.count, t.count)) * 0.5
  }

  static func distance(_ a: String, _ b: String) -> Int {
    let x = Array(a)
    let y = Array(b)
    guard !x.isEmpty, !y.isEmpty else { return max(x.count, y.count) }
    var row = Array(0...y.count)
    for i in 1...x.count {
      var prev = row[0]
      row[0] = i
      for j in 1...y.count {
        let cur = row[j]
        row[j] = min(row[j] + 1, row[j - 1] + 1, prev + (x[i - 1] == y[j - 1] ? 0 : 1))
        prev = cur
      }
    }
    return row[y.count]
  }

  /// Changed stretches between two word lists (LCS diff), as index ranges into each.
  static func hunks(_ a: [String], _ b: [String]) -> [(Range<Int>, Range<Int>)] {
    var lcs = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
    for i in stride(from: a.count - 1, through: 0, by: -1) {
      for j in stride(from: b.count - 1, through: 0, by: -1) {
        lcs[i][j] = a[i] == b[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
      }
    }
    var out: [(Range<Int>, Range<Int>)] = []
    var i = 0
    var j = 0
    while i < a.count || j < b.count {
      if i < a.count, j < b.count, a[i] == b[j] {
        i += 1
        j += 1
        continue
      }
      let si = i
      let sj = j
      while i < a.count || j < b.count {
        if i < a.count, j < b.count, a[i] == b[j] { break }
        if j < b.count, i == a.count || lcs[i][j + 1] >= lcs[i + 1][j] { j += 1 } else { i += 1 }
      }
      out.append((si..<i, sj..<j))
    }
    return out
  }

  /// Counts corrections; one that reaches the threshold becomes a dictionary entry and is returned.
  public static func record(_ found: [Correction], counts: inout [String: Int], dictionary: inout [DictionaryEntry]) -> [DictionaryEntry] {
    var learned: [DictionaryEntry] = []
    for c in Set(found) {
      if dictionary.contains(where: { $0.term == c.to && $0.from?.lowercased() == c.from.lowercased() }) { continue }
      let key = "\(c.from.lowercased())→\(c.to)"
      counts[key, default: 0] += 1
      guard counts[key, default: 0] >= threshold else { continue }
      counts[key] = nil
      var entry = DictionaryEntry(term: c.to, from: c.from)
      entry.learned = true
      dictionary.append(entry)
      learned.append(entry)
    }
    return learned
  }
}

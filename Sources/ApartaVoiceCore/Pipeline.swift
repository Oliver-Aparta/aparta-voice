import Foundation

extension AppCategory: CodingKeyRepresentable {}

// Pure text processing between transcription and insertion. No I/O, unit-tested.
public enum Pipeline {
  static let categoryBundles: [AppCategory: Set<String>] = [
    .personal: [
      "net.whatsapp.WhatsApp", "desktop.WhatsApp", "ru.keepcoder.Telegram", "org.telegram.desktop", "com.hnc.Discord",
      "com.apple.MobileSMS", "org.whispersystems.signal-desktop", "com.facebook.archon",
    ],
    .work: ["com.tinyspeck.slackmacgap", "com.microsoft.teams2", "com.microsoft.teams", "com.cisco.webexmeetingsapp", "us.zoom.xos"],
    .email: ["com.apple.mail", "com.microsoft.Outlook", "com.readdle.smartemail-Mac", "com.superhuman.electron", "com.mimestream.Mimestream"],
  ]

  public static func categorize(bundleID: String) -> AppCategory {
    for (category, ids) in categoryBundles where ids.contains(bundleID) { return category }
    return .other
  }

  public static func countWords(_ text: String) -> Int {
    text.split(whereSeparator: { $0.isWhitespace }).count
  }

  // MARK: Regex helpers

  /// Compiled patterns, kept between dictations: compiling costs far more than matching. NSCache is thread-safe.
  private nonisolated(unsafe) static let compiled: NSCache<NSString, NSRegularExpression> = {
    let cache = NSCache<NSString, NSRegularExpression>()
    cache.countLimit = 1000
    return cache
  }()

  static func regex(_ pattern: String, caseInsensitive: Bool = true) -> NSRegularExpression {
    let key = ((caseInsensitive ? "i" : "c") + pattern) as NSString
    if let re = compiled.object(forKey: key) { return re }
    let re = try! NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : [])
    compiled.setObject(re, forKey: key)
    return re
  }

  // Word boundaries that also work for umlauts and other non-ASCII letters; spaces and hyphens are interchangeable.
  static func phraseRegex(_ phrase: String) -> NSRegularExpression {
    let parts = phrase.trimmingCharacters(in: .whitespaces)
      .split(whereSeparator: { $0 == " " || $0 == "-" })
      .map { NSRegularExpression.escapedPattern(for: String($0)) }
    return regex("(?<![\\p{L}\\p{N}])\(parts.joined(separator: "[\\s-]+"))(?![\\p{L}\\p{N}])")
  }

  static func replace(_ text: String, _ re: NSRegularExpression, _ transform: (NSTextCheckingResult, String) -> String) -> String {
    let ns = text as NSString
    var out = ""
    var last = 0
    for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
      out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
      out += transform(m, ns.substring(with: m.range))
      last = m.range.location + m.range.length
    }
    return out + ns.substring(from: last)
  }

  static func sub(_ text: String, _ pattern: String, _ template: String, caseInsensitive: Bool = false) -> String {
    let re = regex(pattern, caseInsensitive: caseInsensitive)
    return re.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: template)
  }

  // MARK: Steps

  public static func applyDictionary(_ text: String, _ entries: [DictionaryEntry]) -> (text: String, count: Int, used: Set<UUID>) {
    var out = text
    var count = 0
    var used = Set<UUID>()
    // Longest first so "Aparta Voice" wins over "Voice".
    let sorted = entries.sorted { ($0.from ?? $0.term).count > ($1.from ?? $1.term).count }
    for entry in sorted {
      let source = (entry.from?.isEmpty == false ? entry.from! : entry.term).trimmingCharacters(in: .whitespaces)
      guard !source.isEmpty else { continue }
      out = replace(out, phraseRegex(source)) { _, match in
        if match == entry.term { return match }
        count += 1
        used.insert(entry.id)
        return entry.term
      }
    }
    return (out, count, used)
  }

  static func normalize(_ s: String) -> String {
    sub(s.lowercased(), "[^\\p{L}\\p{N}\\s]", " ").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
  }

  public static func applySnippets(_ text: String, _ snippets: [Snippet]) -> (text: String, used: Set<UUID>) {
    let whole = normalize(text)
    for s in snippets where !s.trigger.trimmingCharacters(in: .whitespaces).isEmpty && normalize(s.trigger) == whole {
      return (s.text, [s.id])
    }
    var out = text
    var used = Set<UUID>()
    for s in snippets.sorted(by: { $0.trigger.count > $1.trigger.count }) where !s.trigger.trimmingCharacters(in: .whitespaces).isEmpty {
      out = replace(out, phraseRegex(s.trigger)) { _, _ in
        used.insert(s.id)
        return s.text
      }
    }
    return (out, used)
  }

  static let fillers = ["ähm", "äh", "öhm", "öh", "ehm", "hmm", "hm", "uhm", "uh", "umm", "erm"]
  /// "um" is also a German preposition ("um 10 Uhr"), so it only counts as a filler when punctuation or the end follows.
  static let fillerRegex = regex(
    "(^|[\\s,;])(?:(?:\(fillers.joined(separator: "|")))(?![\\p{L}\\p{N}])|um(?=\\s*(?:[,.…]|$)))[,.…]*")
  static let leadingHum = regex("^\\s*(?:m|mh|mm|äm|em)[,.…]+\\s*")
  static let repetitionRegex = regex("(?<![\\p{L}\\p{N}])([\\p{L}\\p{N}']+)(?:[\\s,]+\\1)+(?![\\p{L}\\p{N}])")

  public static func cleanup(_ text: String, _ opts: CleanupOptions) -> (text: String, count: Int) {
    var out = text
    var count = 0
    if opts.fillers {
      // A lone "M," / "Mh," at the very start is a clipped "ähm".
      out = replace(out, leadingHum) { _, _ in
        count += 1
        return ""
      }
      out = replace(out, fillerRegex) { m, _ in
        count += 1
        let lead = (out as NSString).substring(with: m.range(at: 1))
        return lead == "," ? "," : lead
      }
    }
    if opts.repetitions {
      out = replace(out, repetitionRegex) { m, match in
        count += 1
        return String(match.prefix(m.range(at: 1).length))
      }
    }
    out = sub(out, "\\s+([,.!?;:])", "$1")
    out = sub(out, ",{2,}", ",")
    out = sub(out, "([,;]|:(?!//))(?=[^\\s\\d])", "$1 ")
    out = sub(out, "^[\\s,;:.]+", "")
    out = sub(out, ",\\s*([.!?])", "$1")
    out = sub(out, "\\s{2,}", " ")
    return (capitalizeSentences(out.trimmingCharacters(in: .whitespacesAndNewlines)), count)
  }

  static let sentenceStart = try! NSRegularExpression(pattern: "(^|[.!?]\\s+)(\\p{Ll})")
  static let upperSentenceStart = try! NSRegularExpression(pattern: "(^|[.!?]\\s+)(\\p{Lu})(?=\\p{Ll})")

  /// Words before a dot that do not end a sentence ("bzw. das"). Single letters cover "z. B.", "d. h." and "u. a.".
  static let abbreviations: Set<String> = ["bzw", "ca", "vgl", "evtl", "ggf", "inkl", "Nr", "Dr", "etc"]

  static func capitalizeSentences(_ text: String) -> String {
    let ns = text as NSString
    return replace(text, sentenceStart) { m, _ in
      let lead = ns.substring(with: m.range(at: 1))
      let letter = ns.substring(with: m.range(at: 2))
      if lead.hasPrefix(".") {
        let before = ns.substring(to: m.range.location)
        let word = String(before.reversed().prefix { $0.isLetter }.reversed())
        if word.count == 1 || abbreviations.contains(word) { return lead + letter }
      }
      return lead + letter.uppercased()
    }
  }

  public static func applyStyle(_ text: String, _ level: StyleLevel) -> String {
    var out = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !out.isEmpty else { return out }
    switch level {
    case .formal:
      out = capitalizeSentences(out)
      if let last = out.unicodeScalars.last, CharacterSet.alphanumerics.contains(last) || "\"')]".unicodeScalars.contains(last) {
        out += "."
      }
      return out
    case .casual:
      if out.hasSuffix(".") && !out.hasSuffix("..") { out.removeLast() }
      return capitalizeSentences(out)
    case .veryCasual:
      if out.hasSuffix(".") && !out.hasSuffix("..") { out.removeLast() }
      // Lowercase sentence starts but keep all-caps words such as APA or KI.
      let snapshot = out
      return replace(snapshot, upperSentenceStart) { m, _ in
        let ns = snapshot as NSString
        return ns.substring(with: m.range(at: 1)) + ns.substring(with: m.range(at: 2)).lowercased()
      }
    }
  }

  public struct Result: Sendable {
    public var text: String
    public var fixes: Fixes
    public var usedDictionary: Set<UUID>
    public var usedSnippets: Set<UUID>
  }

  public static func run(raw: String, dictionary: [DictionaryEntry], snippets: [Snippet], cleanup opts: CleanupOptions, style: StyleLevel) -> Result {
    let cleaned = cleanup(raw, opts)
    let dict = applyDictionary(cleaned.text, dictionary)
    let snip = applySnippets(dict.text, snippets)
    // Snippet bodies are inserted verbatim; style rules only apply to spoken text.
    let text = snip.used.isEmpty ? applyStyle(snip.text, style) : snip.text
    return Result(text: text, fixes: Fixes(dictionary: dict.count, cleanup: cleaned.count), usedDictionary: dict.used, usedSnippets: snip.used)
  }
}

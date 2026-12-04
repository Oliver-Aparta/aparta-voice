import Foundation
import NaturalLanguage

// The languages one can dictate in. With several selected, each dictation is written in the language
// that was spoken; nothing is translated.
public enum Languages {
  public struct Language: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    /// Locale for Apple's on-device engine; nil where Apple has no model.
    public let apple: String?
  }

  public static let all: [Language] = [
    Language(id: "de", name: "Deutsch", apple: "de-DE"),
    Language(id: "en", name: "Englisch", apple: "en-US"),
    Language(id: "pl", name: "Polnisch", apple: nil),
    Language(id: "fr", name: "Französisch", apple: "fr-FR"),
    Language(id: "es", name: "Spanisch", apple: "es-ES"),
    Language(id: "it", name: "Italienisch", apple: "it-IT"),
    Language(id: "pt", name: "Portugiesisch", apple: "pt-PT"),
    Language(id: "nl", name: "Niederländisch", apple: nil),
    Language(id: "tr", name: "Türkisch", apple: nil),
    Language(id: "uk", name: "Ukrainisch", apple: nil),
    Language(id: "ru", name: "Russisch", apple: nil),
    Language(id: "cs", name: "Tschechisch", apple: nil),
  ]

  public static func named(_ id: String) -> Language? { all.first { $0.id == id } }

  public static func summary(_ ids: [String]) -> String {
    ids.compactMap { named($0)?.name }.joined(separator: ", ")
  }

  /// Which of the selected languages a text is written in, or nil when it is unclear.
  public static func detect(_ text: String, among ids: [String]) -> String? {
    guard ids.count > 1, !text.isEmpty else { return ids.first }
    let r = NLLanguageRecognizer()
    r.languageConstraints = ids.map { NLLanguage($0) }
    r.processString(text)
    return r.dominantLanguage?.rawValue
  }

  /// Several transcripts of the same audio, one per language model: the one whose text most
  /// reads like its own language wins, weighted with the engine's own confidence when known.
  public static func pick(_ candidates: [(language: String, text: String, confidence: Double?)]) -> Int? {
    var best: (index: Int, score: Double)?
    for (i, c) in candidates.enumerated() where !c.text.trimmingCharacters(in: .whitespaces).isEmpty {
      let r = NLLanguageRecognizer()
      r.languageConstraints = candidates.map { NLLanguage($0.language) }
      r.processString(c.text)
      let fit = r.languageHypotheses(withMaximum: candidates.count)[NLLanguage(c.language)] ?? 0
      let score = c.confidence.map { 0.5 * fit + 0.5 * $0 } ?? fit
      if best == nil || score > best!.score { best = (i, score) }
    }
    return best?.index
  }
}

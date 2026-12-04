import Foundation

// First-run setup in five steps: welcome with languages, microphone, Accessibility, model, and a first dictation with the key choice.
// No account, no consent checkbox, nothing sent anywhere. The UI lives in OnboardingView; the decisions live here.
public enum OnboardingStep: Int, CaseIterable, Identifiable, Sendable {
  case welcome, microphone, accessibility, model, tryIt

  public var id: Int { rawValue }

  public var title: String {
    switch self {
    case .welcome: "Willkommen"
    case .microphone: "Mikrofon"
    case .accessibility: "Bedienungshilfen"
    case .model: "Spracherkennung"
    case .tryIt: "Ausprobieren"
    }
  }

  /// "Schritt 2 von 5"
  public var progress: String { "Schritt \(rawValue + 1) von \(Self.allCases.count)" }

  public var next: OnboardingStep? { Self(rawValue: rawValue + 1) }
  public var previous: OnboardingStep? { Self(rawValue: rawValue - 1) }

  /// The saved step, clamped, so a corrupt or old value never shows an empty page.
  public static func resume(_ saved: Int) -> OnboardingStep { Self(rawValue: min(max(saved, 0), allCases.count - 1)) ?? .welcome }
}

public enum Onboarding {
  /// Seconds without a granted Accessibility switch before the help for restarting or re-adding appears.
  /// macOS often reports the change only after a restart (Apple Developer Forums 735204).
  public static let accessibilityHelpAfter: Double = 10

  public static func showAccessibilityHelp(waited seconds: Double) -> Bool { seconds >= accessibilityHelpAfter }

  /// The language to preselect: the first of the Mac's preferred languages the app offers, else German.
  public static func defaultLanguage(preferred: [String] = Locale.preferredLanguages) -> String {
    for p in preferred {
      let code = String(p.prefix { $0 != "-" && $0 != "_" }).lowercased()
      if Languages.named(code) != nil { return code }
    }
    return "de"
  }

  public enum CardKind: String, Sendable {
    case recommended, faster, accurate
    public var title: String {
      switch self {
      case .recommended: "Empfohlen"
      case .faster: "Schneller"
      case .accurate: "Genauer"
      }
    }
  }

  public struct ModelCard: Sendable, Equatable, Identifiable {
    public let kind: CardKind
    public let model: CatalogModel
    public var id: String { kind.rawValue }
  }

  /// At most three choices for the setup: the recommendation, a smaller one and a more accurate one,
  /// each covering all chosen languages and fitting this Mac. Everything else is on the models page.
  public static func modelCards(languages: [String], memoryGB: Int) -> [ModelCard] {
    let fits = { (m: CatalogModel) in m.supportsAll(languages) && m.minMemoryGB <= max(memoryGB, 8) }
    guard let rec = ModelCatalog.recommended(for: languages, memoryGB: memoryGB) else { return [] }
    var cards = [ModelCard(kind: .recommended, model: rec)]
    let faster = ["canary-180m-flash", "whisper-small", "parakeet-tdt-0.6b-v3"].compactMap(ModelCatalog.named)
      .first { fits($0) && $0.bytes < rec.bytes }
    if let faster { cards.append(ModelCard(kind: .faster, model: faster)) }
    let accurate = ["canary-1b-v2", "qwen3-asr-1.7b", "cohere-transcribe-03-2026", "whisper-large-v3-turbo"].compactMap(ModelCatalog.named)
      .first { fits($0) && $0.bytes > rec.bytes }
    if let accurate { cards.append(ModelCard(kind: .accurate, model: accurate)) }
    return cards
  }

  /// What is still missing before dictation works, in the order it blocks. Nil when everything is ready.
  /// A missing model is no blocker: Apple takes over until it is there.
  public static func blocker(microphone: Bool, accessibility: Bool, engine: EngineStatus) -> String? {
    if !microphone { return "Mikrofon fehlt" }
    if !accessibility { return "Bedienungshilfen fehlen" }
    return engine.ok ? nil : engine.detail
  }

  /// The test dictation counts only when a dictation was recognized and its text reached the field.
  public static func tryItSucceeded(status: TranscriptStatus?, pasted: Bool) -> Bool { status == .ok && pasted }

  /// Help shown under the test field when the first dictation did not arrive.
  public static func tryItHelp(status: TranscriptStatus?, pasted: Bool) -> String? {
    switch status {
    case nil: return nil
    case .ok: return pasted ? nil : "Erkannt, aber nicht eingefügt: Prüfe die Bedienungshilfen."
    case .empty: return "Nichts gehört: Prüfe das Mikrofon in den Einstellungen und sprich etwas lauter."
    case .cancelled: return "Abgebrochen. Halte die Taste, solange du sprichst."
    case .error: return "Das hat nicht geklappt. Versuch es noch einmal; Apple übernimmt, falls das Modell noch lädt."
    }
  }

  // MARK: First win and tips

  /// Typing speed used for the time comparison. An estimate, not a measurement, and the UI says so.
  public static let typingWordsPerMinute = 40

  /// The moment after the first dictation: what was said, how fast, and the typing time it replaced.
  public struct FirstWin: Sendable, Equatable {
    public let words: Int
    public let spokenSeconds: Int
    public let typedSeconds: Int

    /// How many times longer typing would have taken, rounded down; 1 when speaking was not faster.
    public var factor: Int { max(1, typedSeconds / max(spokenSeconds, 1)) }

    public var headline: String {
      "Geschafft: \(words) \(words == 1 ? "Wort" : "Wörter") in \(Self.seconds(spokenSeconds))."
    }

    public var detail: String {
      let typed = "Getippt hätte das etwa \(Self.seconds(typedSeconds)) gedauert"
      return factor >= 2 ? "\(typed), also rund \(factor)-mal so lange." : "\(typed). Bei längeren Texten wächst der Vorsprung."
    }

    static func seconds(_ n: Int) -> String { n == 1 ? "1 Sekunde" : "\(n) Sekunden" }
  }

  /// Nil until a dictation with words arrived.
  public static func firstWin(words: Int, durationMs: Int) -> FirstWin? {
    guard words > 0 else { return nil }
    let spoken = max(1, Int((Double(durationMs) / 1000).rounded()))
    let typed = max(1, Int((Double(words) * 60 / Double(typingWordsPerMinute)).rounded()))
    return FirstWin(words: words, spokenSeconds: spoken, typedSeconds: typed)
  }

  /// One thing to learn next, in the order people need them. Shown after the first dictation and on the start page.
  public static let tips = [
    "Doppeltipp auf deine Taste startet Freihand: sprechen, ohne die Taste zu halten.",
    "Esc bricht ein laufendes Diktat ab, ohne etwas einzufügen.",
    "Namen und Fachbegriffe kommen ins Wörterbuch; danach erkennt Aparta Voice sie zuverlässiger.",
    "Text markieren, ⌃ zu deiner Taste halten und sagen, was sich ändern soll: Aparta Voice schreibt ihn um.",
    "⌥ A startet den Agent-Modus für Aufgaben statt Text.",
    "Über die Menüleiste fügst du dein letztes Diktat jederzeit noch einmal ein.",
  ]

  /// Tips are shown for the first dictations only, one per dictation, then they stop.
  public static func tip(afterDictations count: Int) -> String? {
    guard count >= 1, count <= tips.count else { return nil }
    return tips[count - 1]
  }
}


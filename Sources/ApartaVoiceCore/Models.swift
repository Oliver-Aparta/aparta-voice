import Foundation

public enum AppCategory: String, Codable, CaseIterable, Identifiable, Sendable {
  case personal, work, email, other
  public var id: String { rawValue }
  public var title: String {
    switch self {
    case .personal: "Private Nachrichten"
    case .work: "Arbeitschats"
    case .email: "E-Mail"
    case .other: "Alles andere"
    }
  }
}

public enum StyleLevel: String, Codable, CaseIterable, Identifiable, Sendable {
  case formal, casual, veryCasual
  public var id: String { rawValue }
  public var title: String {
    switch self {
    case .formal: "Formell"
    case .casual: "Locker"
    case .veryCasual: "Sehr locker"
    }
  }
  public var rule: String {
    switch self {
    case .formal: "Großschreibung und Satzzeichen"
    case .casual: "Großschreibung, weniger Satzzeichen"
    case .veryCasual: "Klein, weniger Satzzeichen"
    }
  }
}

/// The key that starts a dictation: a single modifier held on its own (fn, right ⌥ …) or a
/// combination such as ⌃⌥Space. Recorded in the settings by pressing it.
public struct Hotkey: Codable, Hashable, Sendable {
  public var keyCode: Int
  public var modifiers: UInt64 = 0
  /// The non-modifier key as printed on the keyboard, captured when it was recorded.
  public var key = ""

  public init(keyCode: Int, modifiers: UInt64 = 0, key: String = "") {
    self.keyCode = keyCode
    self.modifiers = modifiers
    self.key = key
  }

  public static let fn = Hotkey(keyCode: 63)
  /// ⌥A, "A" for agent: switches agent mode during a recording.
  public static let agent = Hotkey(keyCode: 0, modifiers: Mask.option, key: "A")

  /// Device-independent modifier flags, identical in CGEventFlags and NSEvent.ModifierFlags.
  public enum Mask {
    public static let shift: UInt64 = 0x20000
    public static let control: UInt64 = 0x40000
    public static let option: UInt64 = 0x80000
    public static let command: UInt64 = 0x100000
    public static let fn: UInt64 = 0x800000
    public static let combo = shift | control | option | command
  }

  /// Modifier keys that can be held on their own, with the flag they set.
  public static let modifierKeys: [Int: (mask: UInt64, name: String)] = [
    63: (Mask.fn, "fn"), 61: (Mask.option, "⌥ rechts"), 58: (Mask.option, "⌥ links"), 54: (Mask.command, "⌘ rechts"),
    55: (Mask.command, "⌘ links"), 62: (Mask.control, "⌃ rechts"), 59: (Mask.control, "⌃ links"), 60: (Mask.shift, "⇧ rechts"),
    56: (Mask.shift, "⇧ links"),
  ]

  public static let functionKeys: [Int: String] = [
    122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11",
    111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19",
  ]

  static let specialKeys: [Int: String] = [
    49: "Leertaste", 36: "↩", 76: "⌤", 48: "⇥", 51: "⌫", 117: "⌦", 123: "←", 124: "→", 125: "↓", 126: "↑", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
  ]

  /// Fixed label for keys whose character is invisible or layout-independent; nil for letters and digits.
  public static func keyName(_ code: Int) -> String? { functionKeys[code] ?? specialKeys[code] }

  public var isModifierOnly: Bool { Self.modifierKeys[keyCode] != nil }
  public var holdMask: UInt64? { Self.modifierKeys[keyCode]?.mask }

  /// A plain letter would fire while typing, so a combination needs a modifier unless it is an F-key.
  public var isValid: Bool { isModifierOnly || modifiers & Mask.combo != 0 || Self.functionKeys[keyCode] != nil }

  public var short: String {
    if let m = Self.modifierKeys[keyCode] { return m.name }
    var s = ""
    if modifiers & Mask.control != 0 { s += "⌃" }
    if modifiers & Mask.option != 0 { s += "⌥" }
    if modifiers & Mask.shift != 0 { s += "⇧" }
    if modifiers & Mask.command != 0 { s += "⌘" }
    let k = key.isEmpty ? (Self.keyName(keyCode) ?? "Taste \(keyCode)") : key
    return s.isEmpty ? k : "\(s) \(k)"
  }

  public var title: String { self == .fn ? "fn / Globus" : short }

  /// Compares only ⌃⌥⇧⌘: caps lock and the fn flag that arrow and F-keys carry are ignored.
  public func matches(keyCode: Int, flags: UInt64) -> Bool {
    !isModifierOnly && keyCode == self.keyCode && flags & Mask.combo == modifiers & Mask.combo
  }

  enum CodingKeys: String, CodingKey { case keyCode, modifiers, key }

  public init(from decoder: Decoder) throws {
    // Earlier versions stored one of four fixed keys as a string.
    if let legacy = try? decoder.singleValueContainer().decode(String.self) {
      self = ["rightOption": Hotkey(keyCode: 61), "rightCommand": Hotkey(keyCode: 54), "rightControl": Hotkey(keyCode: 62)][legacy] ?? .fn
      return
    }
    let c = try decoder.container(keyedBy: CodingKeys.self)
    keyCode = try c.decode(Int.self, forKey: .keyCode)
    modifiers = try c.decodeIfPresent(UInt64.self, forKey: .modifiers) ?? 0
    key = try c.decodeIfPresent(String.self, forKey: .key) ?? ""
  }
}

/// How the dictation key works: held while speaking, or tapped once to start and again to finish.
public enum ActivationMode: String, Codable, CaseIterable, Identifiable, Sendable {
  case hold, toggle
  public var id: String { rawValue }
  public var title: String {
    switch self {
    case .hold: "Gedrückt halten"
    case .toggle: "Antippen"
    }
  }
}

public enum EngineID: String, Codable, CaseIterable, Identifiable, Sendable {
  case apple, parakeet, voicestudio, whisper
  public var id: String { rawValue }
  public var title: String {
    switch self {
    case .apple: "Apple (auf dem Gerät)"
    case .parakeet: "Lokales Modell (auf dem Gerät)"
    case .voicestudio: "VoiceStudio (Parakeet)"
    case .whisper: "whisper.cpp"
    }
  }
}

public enum SmartCleanup: String, Codable, CaseIterable, Identifiable, Sendable {
  case off, light, concise
  public var id: String { rawValue }
  public var title: String {
    switch self {
    case .off: "Aus"
    case .light: "Leicht"
    case .concise: "Prägnant"
    }
  }
  public var detail: String {
    switch self {
    case .off: "Nur die schnellen Regeln: Füllwörter, Wiederholungen, Stil."
    case .light: "Satzzeichen, Fehlstarts und Selbstkorrekturen. Wortwahl bleibt."
    case .concise: "Zusätzlich kürzer und präziser, ohne Inhalt zu verlieren."
    }
  }
}

/// Where the floating pill rests. `free` keeps the exact dragged position; the others snap to a screen edge.
public enum BarDock: String, Codable, CaseIterable, Identifiable, Sendable {
  case free, bottom, top, left, right
  public var id: String { rawValue }
}

public enum ThemeMode: String, Codable, CaseIterable, Identifiable, Sendable {
  case system, light, dark
  public var id: String { rawValue }
  public var title: String {
    switch self {
    case .system: "System"
    case .light: "Hell"
    case .dark: "Dunkel"
    }
  }
}

public struct Fixes: Codable, Hashable, Sendable {
  public var dictionary = 0
  public var cleanup = 0
  public init(dictionary: Int = 0, cleanup: Int = 0) {
    self.dictionary = dictionary
    self.cleanup = cleanup
  }
}

public enum TranscriptStatus: String, Codable, Sendable { case ok, empty, cancelled, error }

public struct Transcript: Codable, Identifiable, Hashable, Sendable {
  public var id = UUID()
  public var createdAt = Date()
  public var rawText = ""
  public var finalText = ""
  public var words = 0
  public var durationMs = 0
  public var appName = ""
  public var appBundleID = ""
  public var category: AppCategory = .other
  public var engine: EngineID = .apple
  public var audioFile: String?
  public var flagged = false
  public var status: TranscriptStatus = .ok
  public var error: String?
  public var fixes = Fixes()
  public var transform: String?
  /// Spoken language, recorded when several are enabled.
  public var language: String?
  public init() {}
}

public struct DictionaryEntry: Codable, Identifiable, Hashable, Sendable {
  public var id = UUID()
  public var term: String
  public var from: String?
  public var createdAt = Date()
  public var uses = 0
  /// Added automatically after the user fixed the same word more than once.
  public var learned: Bool?
  public init(term: String, from: String? = nil) {
    self.term = term
    self.from = from
  }
}

public struct Snippet: Codable, Identifiable, Hashable, Sendable {
  public var id = UUID()
  public var trigger: String
  public var text: String
  public var createdAt = Date()
  public var uses = 0
  public init(trigger: String, text: String) {
    self.trigger = trigger
    self.text = text
  }
}

public struct Transform: Codable, Identifiable, Hashable, Sendable {
  public var id: String
  public var name: String
  public var summary: String
  public var prompt: String
  public var slot: Int
  public var builtin: Bool
  public init(id: String, name: String, summary: String, prompt: String, slot: Int, builtin: Bool) {
    self.id = id
    self.name = name
    self.summary = summary
    self.prompt = prompt
    self.slot = slot
    self.builtin = builtin
  }
}

public struct Note: Codable, Identifiable, Hashable, Sendable {
  public var id = UUID()
  public var body = ""
  public var updatedAt = Date()
  public init(body: String = "") { self.body = body }
  public var title: String {
    let first = body.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? ""
    return first.isEmpty ? "Neue Notiz" : String(first.prefix(60))
  }
}

public struct CleanupOptions: Codable, Hashable, Sendable {
  public var fillers = true
  public var repetitions = true
  public init(fillers: Bool = true, repetitions: Bool = true) {
    self.fillers = fillers
    self.repetitions = repetitions
  }
}

public struct Settings: Codable, Hashable, Sendable {
  public var name = ""
  public var trigger: Hotkey = .fn
  /// Legacy: dictation is always push-to-talk now; the hands-free key is separate.
  public var activation: ActivationMode = .hold
  /// Optional second key: press once to start hands-free dictation, press again to insert.
  public var handsFreeKey: Hotkey?
  /// Push-to-talk is optional: with it off, only the hands-free key (or the pill) starts a dictation.
  public var pushToTalkOff = false
  /// Pressed during a recording: agent mode on or off.
  public var agentKey: Hotkey = .agent
  public var pushKey: Hotkey? { pushToTalkOff ? nil : trigger }
  public var microphoneUID = ""
  /// Primary language from earlier versions; `languages` is what is used now.
  public var language = "de"
  public var languages = ["de"]
  public var engine: EngineID = .apple
  public var voicestudioURL = "http://localhost:3900"
  public var voicestudioModel = "sherpa-parakeet-tdt-v3"
  public var whisperBinary = ""
  public var whisperModel = ""
  /// GGUF file for the Parakeet engine; empty picks the best one found on this Mac.
  public var parakeetModel = ""
  public var styles: [AppCategory: StyleLevel] = [.personal: .casual, .work: .formal, .email: .formal, .other: .formal]
  public var cleanup = CleanupOptions()
  public var smartCleanup: SmartCleanup = .light
  public var transformsEnabled = false
  public var autoTransformID = "polish"
  public var autoTransform = false
  public var llmURL = "http://localhost:11434/v1"
  public var llmModel = ""
  public var llmKey = ""
  public var theme: ThemeMode = .system
  public var launchAtLogin = false
  public var showBarAlways = true
  public var showInDock = true
  public var sounds = true
  /// Privacy by default: recordings are only kept when the user asks for it.
  public var saveAudio = false
  /// Dictations and recordings older than this are deleted; 0 keeps them forever.
  public var retentionDays = 30
  public var barOrigin: [Double]?
  public var barDock: BarDock = .free
  public var dismissedBanners: [String] = []
  public var autoLearn = true
  /// After inserting, the dictation also stays on the clipboard instead of restoring what was there.
  public var keepOnClipboard = true
  /// Quick actions (Transform IDs) switched off for the pill after a dictation. New actions start out on.
  public var hiddenQuickActions: [String] = []
  /// First-run setup finished. New installs start with it; stores from before it existed skip it.
  public var onboardingDone = false
  /// Setup step to resume at, so a restart for Accessibility does not start over.
  public var onboardingStep = 0
  public init() {}

  // Tolerant decoding: new fields added later fall back to their defaults.
  public init(from decoder: Decoder) throws {
    self.init()
    let c = try decoder.container(keyedBy: CodingKeys.self)
    func v<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback }
    name = v(.name, name); trigger = v(.trigger, trigger); microphoneUID = v(.microphoneUID, microphoneUID)
    language = v(.language, language); languages = v(.languages, [language == "auto" ? "de" : language]); engine = v(.engine, engine); voicestudioURL = v(.voicestudioURL, voicestudioURL)
    voicestudioModel = v(.voicestudioModel, voicestudioModel); whisperBinary = v(.whisperBinary, whisperBinary)
    whisperModel = v(.whisperModel, whisperModel); parakeetModel = v(.parakeetModel, parakeetModel); styles = styles.merging(v(.styles, [:])) { $1 }
    cleanup = v(.cleanup, cleanup); smartCleanup = v(.smartCleanup, smartCleanup); transformsEnabled = v(.transformsEnabled, transformsEnabled)
    autoTransformID = v(.autoTransformID, autoTransformID); autoTransform = v(.autoTransform, autoTransform)
    llmURL = v(.llmURL, llmURL); llmModel = v(.llmModel, llmModel); llmKey = v(.llmKey, llmKey)
    theme = v(.theme, theme); launchAtLogin = v(.launchAtLogin, launchAtLogin); showBarAlways = v(.showBarAlways, showBarAlways)
    showInDock = v(.showInDock, showInDock); sounds = v(.sounds, sounds); saveAudio = v(.saveAudio, saveAudio)
    // Stores from before the retention setting keep everything until the user picks a period.
    retentionDays = v(.retentionDays, 0)
    barOrigin = v(.barOrigin, barOrigin); barDock = v(.barDock, barDock); dismissedBanners = v(.dismissedBanners, dismissedBanners)
    autoLearn = v(.autoLearn, autoLearn); activation = v(.activation, activation); handsFreeKey = v(.handsFreeKey, handsFreeKey); pushToTalkOff = v(.pushToTalkOff, pushToTalkOff); agentKey = v(.agentKey, agentKey); keepOnClipboard = v(.keepOnClipboard, keepOnClipboard)
    hiddenQuickActions = v(.hiddenQuickActions, hiddenQuickActions)
    // People who already use the app are not sent through the first-run setup after an update.
    onboardingDone = v(.onboardingDone, true); onboardingStep = v(.onboardingStep, onboardingStep)
  }
}

public struct StoreData: Codable, Sendable {
  public var version = 1
  public var settings = Settings()
  public var transcripts: [Transcript] = []
  public var dictionary: [DictionaryEntry] = []
  public var snippets: [Snippet] = []
  public var transforms: [Transform] = Transform.defaults
  public var notes: [Note] = []
  /// Corrections seen after inserts that have not reached the learning threshold yet.
  public var learnCounts: [String: Int]?
  public init() {}
}

extension Transform {
  public static let defaults: [Transform] = [
    Transform(
      id: "polish", name: "Polish", summary: "Klarer und knapper formulieren",
      prompt: "Überarbeite den folgenden Text: klarer, knapper, korrekte Grammatik und Zeichensetzung. Behalte Sprache, Bedeutung, Ton und Fakten bei. Löse Selbstkorrekturen des Sprechers auf (z. B. „nein, ich meine“). Antworte nur mit dem überarbeiteten Text.",
      slot: 1, builtin: true),
    Transform(
      id: "prompt", name: "Prompt-Engineer", summary: "Aus Gedanken einen präzisen Prompt bauen",
      prompt: "Forme den folgenden diktierten Gedanken in einen präzisen Prompt für einen KI-Coding-Agenten um: Ziel, Kontext, Anforderungen und Abnahmekriterien als kurze Liste. Erfinde keine Details. Behalte die Sprache des Originals. Antworte nur mit dem Prompt.",
      slot: 2, builtin: true),
    Transform(
      id: "correct", name: "Correct", summary: "Nur Rechtschreibung und Zeichensetzung",
      prompt: "Korrigiere ausschließlich Rechtschreibung, Grammatik und Zeichensetzung des folgenden Textes. Ändere weder Wortwahl noch Stil, Inhalt oder Sprache. Antworte nur mit dem korrigierten Text.",
      slot: 3, builtin: true),
  ]
}

import Foundation
import Testing
@testable import ApartaVoiceCore

@Suite struct EnumTests {
  /// Every case shows a distinct, non-empty German label and uses its raw value as id.
  static func check<E: CaseIterable & Identifiable & RawRepresentable>(_: E.Type, _ label: (E) -> String) where E.ID == String, E.RawValue == String {
    let labels = E.allCases.map(label)
    #expect(labels.allSatisfy { !$0.isEmpty })
    #expect(Set(labels).count == labels.count)
    #expect(E.allCases.allSatisfy { $0.id == $0.rawValue })
  }

  @Test func labelsAndIds() {
    Self.check(AppCategory.self, \.title)
    Self.check(StyleLevel.self, \.title)
    Self.check(StyleLevel.self, \.rule)
    Self.check(ActivationMode.self, \.title)
    Self.check(EngineID.self, \.title)
    Self.check(SmartCleanup.self, \.title)
    Self.check(SmartCleanup.self, \.detail)
    Self.check(ThemeMode.self, \.title)
    Self.check(BarDock.self, \.rawValue)
  }

  @Test(arguments: EngineID.allCases) func everyEngineIsRegisteredUnderItsId(_ id: EngineID) {
    #expect(Engines.engine(id).id == id)
    #expect(Engines.all[id]?.id == id)
  }

  @Test(arguments: [(EngineID.parakeet, 3.99, EngineID.apple), (.parakeet, 0, .apple), (.parakeet, 4, .parakeet), (.voicestudio, 0.5, .voicestudio), (.apple, 0.5, .apple)])
  func routing(_ id: EngineID, _ seconds: Double, _ expected: EngineID) {
    #expect(Engines.route(id, seconds: seconds) == expected)
  }
}

@Suite struct HotkeyVariantTests {
  typealias M = Hotkey.Mask

  @Test(arguments: Hotkey.modifierKeys.keys.sorted())
  func modifierKeysHoldOnTheirOwn(_ code: Int) {
    let k = Hotkey(keyCode: code)
    #expect(k.isModifierOnly && k.isValid)
    #expect(k.holdMask == Hotkey.modifierKeys[code]?.mask)
    #expect(k.short == Hotkey.modifierKeys[code]?.name)
    // A modifier held alone never matches as a key combination.
    #expect(!k.matches(keyCode: code, flags: k.holdMask ?? 0))
  }

  @Test(arguments: [
    (M.control, "⌃ A"), (M.option, "⌥ A"), (M.shift, "⇧ A"), (M.command, "⌘ A"), (M.combo, "⌃⌥⇧⌘ A"), (M.shift | M.command, "⇧⌘ A"),
  ])
  func modifierSymbolsInMacOrder(_ modifiers: UInt64, _ label: String) {
    #expect(Hotkey(keyCode: 0, modifiers: modifiers, key: "A").short == label)
  }

  @Test func keyNamesForInvisibleKeys() {
    #expect(Hotkey.keyName(122) == "F1" && Hotkey.keyName(80) == "F19")
    #expect(Hotkey.keyName(49) == "Leertaste" && Hotkey.keyName(36) == "↩")
    #expect(Hotkey.keyName(0) == nil)
    #expect(Hotkey(keyCode: 49, modifiers: M.option).short == "⌥ Leertaste")
    #expect(Hotkey(keyCode: 0, modifiers: M.option).short == "⌥ Taste 0")
    #expect(Hotkey(keyCode: 96).short == "F5")
  }

  @Test func validity() {
    #expect(!Hotkey(keyCode: 0, key: "A").isValid)
    #expect(!Hotkey(keyCode: 49).isValid, "Leertaste allein würde beim Tippen auslösen")
    #expect(!Hotkey(keyCode: 0, modifiers: M.fn).isValid, "fn zählt nicht als Kombinationstaste")
    #expect(Hotkey(keyCode: 0, modifiers: M.command).isValid)
    #expect(Hotkey(keyCode: 111).isValid)
    #expect(Hotkey(keyCode: 0).holdMask == nil)
  }

  @Test func titles() {
    #expect(Hotkey.fn.title == "fn / Globus")
    #expect(Hotkey(keyCode: 0, modifiers: M.control, key: "K").title == "⌃ K")
  }

  @Test(arguments: [("rightOption", 61), ("rightCommand", 54), ("rightControl", 62), ("fn", 63), ("unbekannt", 63)])
  func legacyStrings(_ legacy: String, _ code: Int) throws {
    #expect(try JSONDecoder().decode(Hotkey.self, from: Data("\"\(legacy)\"".utf8)).keyCode == code)
  }

  @Test func decodesMissingOptionalFields() throws {
    let k = try JSONDecoder().decode(Hotkey.self, from: Data(#"{"keyCode":96}"#.utf8))
    #expect(k == Hotkey(keyCode: 96))
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(Hotkey.self, from: Data(#"{"modifiers":1}"#.utf8)) }
  }
}

@Suite struct SettingsTests {
  /// Every field changed from its default. Adding a field to Settings without updating this list fails `fixtureChangesEveryField`.
  static let changed = Settings.with {
    $0.name = "Oliver"
    $0.trigger = Hotkey(keyCode: 49, modifiers: Hotkey.Mask.control, key: "Leertaste")
    $0.activation = .toggle
    $0.handsFreeKey = Hotkey(keyCode: 61)
    $0.pushToTalkOff = true
    $0.agentKey = Hotkey(keyCode: 61)
    $0.microphoneUID = "mic-1"
    $0.language = "en"
    $0.languages = ["en", "pl"]
    $0.engine = .parakeet
    $0.voicestudioURL = "http://127.0.0.1:9"
    $0.voicestudioModel = "other"
    $0.whisperBinary = "/bin/whisper"
    $0.whisperModel = "/m.bin"
    $0.parakeetModel = "/p.gguf"
    $0.styles = [.personal: .veryCasual, .work: .casual, .email: .casual, .other: .veryCasual]
    $0.cleanup = CleanupOptions(fillers: false, repetitions: false)
    $0.smartCleanup = .concise
    $0.transformsEnabled = true
    $0.autoTransformID = "correct"
    $0.autoTransform = true
    $0.llmURL = "http://localhost:1/v1"
    $0.llmModel = "llama"
    $0.llmKey = "sk"
    $0.theme = .dark
    $0.launchAtLogin = true
    $0.showBarAlways = false
    $0.showInDock = false
    $0.sounds = false
    $0.saveAudio = true
    $0.retentionDays = 90
    $0.barOrigin = [10, 20]
    $0.barDock = .top
    $0.dismissedBanners = ["a"]
    $0.autoLearn = false
    $0.keepOnClipboard = false
    $0.hiddenQuickActions = ["prompt"]
    $0.onboardingDone = true
    $0.onboardingStep = 3
  }

  @Test func fixtureChangesEveryField() {
    let defaults = Dictionary(uniqueKeysWithValues: Mirror(reflecting: Settings()).children.map { ($0.label!, String(describing: $0.value)) })
    for child in Mirror(reflecting: Self.changed).children {
      #expect(defaults[child.label!] != String(describing: child.value), "\(child.label!) ist im Testfixture noch auf dem Standardwert")
    }
  }

  @Test func everyFieldSurvivesARoundTrip() throws {
    let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(Self.changed))
    #expect(back == Self.changed)
  }

  @Test func wrongTypesFallBackPerField() throws {
    let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"name":42,"sounds":"ja","engine":"gibtsnicht","theme":"dark"}"#.utf8))
    #expect(s.name == "" && s.sounds && s.engine == .apple)
    #expect(s.theme == .dark)
  }

  @Test(arguments: [(#"{"language":"auto"}"#, ["de"]), (#"{"language":"pl"}"#, ["pl"]), (#"{"language":"en","languages":["fr","it"]}"#, ["fr", "it"])])
  func languageMigration(_ json: String, _ expected: [String]) throws {
    #expect(try JSONDecoder().decode(Settings.self, from: Data(json.utf8)).languages == expected)
  }

  @Test func notAnObjectThrows() {
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(Settings.self, from: Data("[]".utf8)) }
  }

  @Test func pushToTalkKey() {
    #expect(Settings().pushKey == .fn)
    #expect(Settings.with { $0.pushToTalkOff = true }.pushKey == nil)
  }
}

@Suite struct ValueTypeTests {
  @Test(arguments: [
    ("", "Neue Notiz"), ("\n\n", "Neue Notiz"), ("Einkauf\nMilch", "Einkauf"), ("\n\nZweite Zeile", "Zweite Zeile"),
    (String(repeating: "x", count: 80), String(repeating: "x", count: 60)),
  ])
  func noteTitles(_ body: String, _ title: String) {
    #expect(Note(body: body).title == title)
  }

  @Test func builtinTransforms() {
    let d = Transform.defaults
    #expect(d.map(\.id) == ["polish", "prompt", "correct"])
    #expect(d.map(\.slot) == [1, 2, 3])
    #expect(d.allSatisfy { $0.builtin && !$0.prompt.isEmpty && !$0.summary.isEmpty })
    #expect(StoreData().transforms == d)
    #expect(d.contains { $0.id == Settings().autoTransformID })
  }

  @Test func defaults() {
    let t = Transcript()
    #expect(t.status == .ok && t.engine == .apple && t.category == .other && t.fixes == Fixes() && t.audioFile == nil)
    let e = DictionaryEntry(term: "APA")
    #expect(e.from == nil && e.uses == 0 && e.learned == nil)
    let s = Snippet(trigger: "t", text: "x")
    #expect(s.uses == 0)
    #expect(Fixes(dictionary: 1, cleanup: 2).dictionary == 1)
    #expect(CleanupOptions() == CleanupOptions(fillers: true, repetitions: true))
    let store = StoreData()
    #expect(store.version == 1 && store.transcripts.isEmpty && store.learnCounts == nil)
  }

  @Test func engineErrorDescribesItself() {
    #expect(EngineError("kaputt").errorDescription == "kaputt")
    #expect((EngineError("kaputt") as Error).localizedDescription == "kaputt")
    #expect(EngineStatus(ok: true, detail: "x") == EngineStatus(ok: true, detail: "x"))
  }
}

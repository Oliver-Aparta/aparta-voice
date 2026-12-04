import Foundation
import Testing
@testable import ApartaVoiceCore

@Suite struct PipelineTests {
  @Test func removesFillersAndRepetitions() {
    let r = Pipeline.cleanup("Ähm, hallo zusammen, ich teste gerade die die neue App, um, okay", CleanupOptions())
    #expect(r.text == "Hallo zusammen, ich teste gerade die neue App, okay")
    #expect(r.count == 3)
  }

  @Test func removesClippedLeadingHum() {
    #expect(Pipeline.cleanup("M, das ist ein Test.", CleanupOptions()).text == "Das ist ein Test.")
    #expect(Pipeline.cleanup("Mama kommt.", CleanupOptions()).text == "Mama kommt.")
  }

  @Test func keepsWordsThatContainFillerLetters() {
    #expect(Pipeline.cleanup("Hummeln umarmen Ähren", CleanupOptions()).text == "Hummeln umarmen Ähren")
  }

  @Test func dictionaryReplacesAliasesAndFixesCasing() {
    let r = Pipeline.applyDictionary("btw ich nutze aparta voice", [DictionaryEntry(term: "by the way", from: "btw"), DictionaryEntry(term: "Aparta Voice")])
    #expect(r.text == "by the way ich nutze Aparta Voice")
    #expect(r.count == 2)
  }

  @Test func snippets() {
    let s = [Snippet(trigger: "meine E-Mail", text: "oliver@example.com")]
    #expect(Pipeline.applySnippets("Meine E-Mail.", s).text == "oliver@example.com")
    #expect(Pipeline.applySnippets("Schick es an meine E-Mail bitte", s).text == "Schick es an oliver@example.com bitte")
  }

  @Test func styles() {
    #expect(Pipeline.applyStyle("hast du morgen Zeit? lass uns um 12 essen", .formal) == "Hast du morgen Zeit? Lass uns um 12 essen.")
    #expect(Pipeline.applyStyle("Hast du morgen Zeit? Lass uns um 12 essen.", .casual) == "Hast du morgen Zeit? Lass uns um 12 essen")
    #expect(Pipeline.applyStyle("Hast du morgen Zeit? Lass uns um 12 essen.", .veryCasual) == "hast du morgen Zeit? lass uns um 12 essen")
    #expect(Pipeline.applyStyle("APA ist fertig.", .veryCasual) == "APA ist fertig")
  }

  @Test func categories() {
    #expect(Pipeline.categorize(bundleID: "net.whatsapp.WhatsApp") == .personal)
    #expect(Pipeline.categorize(bundleID: "com.tinyspeck.slackmacgap") == .work)
    #expect(Pipeline.categorize(bundleID: "com.apple.mail") == .email)
    #expect(Pipeline.categorize(bundleID: "com.microsoft.VSCode") == .other)
  }

  @Test func fullPipeline() {
    let r = Pipeline.run(raw: "äh schick das an an aparta voice", dictionary: [DictionaryEntry(term: "Aparta Voice")], snippets: [], cleanup: CleanupOptions(), style: .formal)
    #expect(r.text == "Schick das an Aparta Voice.")
  }

  @Test func settingsDecodeWithMissingFields() throws {
    let data = #"{"name":"Oliver","styles":{"email":"casual"}}"#.data(using: .utf8)!
    let s = try JSONDecoder().decode(Settings.self, from: data)
    #expect(s.name == "Oliver")
    #expect(s.styles[AppCategory.email] == StyleLevel.casual)
    #expect(s.styles[AppCategory.work] == StyleLevel.formal)
    #expect(s.trigger == Hotkey.fn)
  }
}

@Suite struct LearningTests {
  @Test func findsMisheardWordFixedAfterInsert() {
    let inserted = "Schick das an Herrn Kowalsky bis morgen."
    let before = "Hallo,\n" + inserted
    let after = "Hallo,\nSchick das an Herrn Kowalski bis morgen."
    #expect(Learning.corrections(inserted: inserted, before: before, after: after) == [.init(from: "Kowalsky", to: "Kowalski")])
  }

  @Test func ignoresContentEditsAndTextOutsideTheDictation() {
    let inserted = "Wir treffen uns am Montag."
    // A different word is a change of mind, not a misheard word.
    #expect(Learning.corrections(inserted: inserted, before: inserted, after: "Wir treffen uns am Freitag.").isEmpty)
    // Edits before the dictation are not ours.
    #expect(Learning.corrections(inserted: inserted, before: "Postgres. " + inserted, after: "PostgreSQL. " + inserted).isEmpty)
    // Capitalizing a sentence start is not a spelling to learn.
    #expect(Learning.corrections(inserted: "das passt", before: "das passt", after: "Das passt").isEmpty)
  }

  @Test func learnsSpecialSpellingAndSeparateFixes() {
    let found = Learning.corrections(inserted: "die apa app nutzt postgres", before: "die apa app nutzt postgres", after: "die APA app nutzt PostgreSQL")
    #expect(Set(found) == [.init(from: "apa", to: "APA"), .init(from: "postgres", to: "PostgreSQL")])
  }

  @Test func addsToDictionaryOnSecondCorrection() {
    var counts: [String: Int] = [:]
    var dict: [DictionaryEntry] = []
    let c = [Learning.Correction(from: "Kowalsky", to: "Kowalski")]
    #expect(Learning.record(c, counts: &counts, dictionary: &dict).isEmpty)
    let learned = Learning.record(c, counts: &counts, dictionary: &dict)
    #expect(learned.count == 1 && dict.first?.from == "Kowalsky" && dict.first?.term == "Kowalski" && dict.first?.learned == true)
    #expect(counts.isEmpty)
    #expect(Learning.record(c, counts: &counts, dictionary: &dict).isEmpty && dict.count == 1)
  }
}

@Suite struct HotkeyTests {
  @Test func readsLegacyTriggerStrings() throws {
    let d = JSONDecoder()
    #expect(try d.decode(Hotkey.self, from: Data(#""rightOption""#.utf8)) == Hotkey(keyCode: 61))
    #expect(try d.decode(Hotkey.self, from: Data(#""fn""#.utf8)) == .fn)
    let combo = Hotkey(keyCode: 49, modifiers: Hotkey.Mask.control | Hotkey.Mask.option, key: "Leertaste")
    #expect(try d.decode(Hotkey.self, from: JSONEncoder().encode(combo)) == combo)
  }

  @Test func labelsAndMatching() {
    let combo = Hotkey(keyCode: 49, modifiers: Hotkey.Mask.control | Hotkey.Mask.option, key: "Leertaste")
    #expect(combo.short == "⌃⌥ Leertaste")
    #expect(Hotkey.fn.title == "fn / Globus" && Hotkey(keyCode: 61).short == "⌥ rechts")
    // Caps lock and the fn flag do not matter, a missing or extra modifier does.
    #expect(combo.matches(keyCode: 49, flags: combo.modifiers | Hotkey.Mask.fn | 0x10000))
    #expect(!combo.matches(keyCode: 49, flags: Hotkey.Mask.control))
    #expect(!combo.matches(keyCode: 49, flags: combo.modifiers | Hotkey.Mask.command))
    #expect(!Hotkey(keyCode: 0, key: "A").isValid && Hotkey(keyCode: 96, key: "F5").isValid)
  }
}

@Suite struct LanguageTests {
  @Test func picksTheTranscriptThatReadsLikeItsLanguage() {
    // The German model hearing English, against the English model hearing English.
    let i = Languages.pick([
      (language: "de", text: "Hey mai Neim is Oliver und ei will sie tumorrow", confidence: 0.41),
      (language: "en", text: "Hey, my name is Oliver and I will see you tomorrow", confidence: 0.93),
    ])
    #expect(i == 1)
    #expect(Languages.detect("Dzień dobry, nazywam się Oliver i mieszkam w Niemczech.", among: ["de", "en", "pl"]) == "pl")
  }

  @Test func oldSingleLanguageBecomesTheList() throws {
    let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"language":"en"}"#.utf8))
    #expect(s.languages == ["en"])
    #expect(try JSONDecoder().decode(Settings.self, from: Data("{}".utf8)).languages == ["de"])
  }
}

@Suite struct PipelineGermanTextTests {
  @Test func keepsUmAsPreposition() {
    let r = Pipeline.cleanup("wir treffen uns um 10 Uhr, um zu essen", CleanupOptions())
    #expect(r.text == "Wir treffen uns um 10 Uhr, um zu essen")
    #expect(r.count == 0)
  }

  /// Followed by punctuation or the end, "um" is a hesitation and is removed exactly like "ähm".
  @Test(arguments: ["Um, also los", "das passt, um.", "ja um, genau", "und dann um"])
  func removesUmAsHesitation(_ input: String) {
    let asUm = Pipeline.cleanup(input, CleanupOptions())
    let asAehm = Pipeline.cleanup(input.replacingOccurrences(of: "um", with: "ähm").replacingOccurrences(of: "Um", with: "Ähm"), CleanupOptions())
    #expect(asUm.text == asAehm.text)
    #expect(asUm.count == 1)
  }

  @Test func keepsUrlsIntact() {
    #expect(Pipeline.cleanup("siehe https://example.com/a,b", CleanupOptions()).text == "Siehe https://example.com/a, b")
    #expect(Pipeline.cleanup("Zeit:jetzt", CleanupOptions()).text == "Zeit: jetzt")
  }

  @Test(arguments: [
    ("das ist z. B. dass es geht", "Das ist z. B. dass es geht"),
    ("das ist d. h. alles gut", "Das ist d. h. alles gut"),
    ("das ist bzw. war gut", "Das ist bzw. war gut"),
    ("das ist gut. dann weiter", "Das ist gut. Dann weiter"),
  ])
  func capitalizesOnlyRealSentenceStarts(_ input: String, _ expected: String) {
    #expect(Pipeline.capitalizeSentences(input) == expected)
  }
}

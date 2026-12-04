import Foundation
import Testing
@testable import ApartaVoiceCore

@Suite struct CleanupVariantTests {
  static let none = CleanupOptions(fillers: false, repetitions: false)

  @Test(arguments: [
    ("ähm ich äh weiß, hm, nicht", "Ich weiß, nicht", 3),
    ("Uh, okay. Um, so", "Okay. So", 2),
    ("Mh... gut", "Gut", 1),
    ("Mm, gut", "Gut", 1),
    ("Hmm.", "", 1),
    ("Umwelt und Ähnliches", "Umwelt und Ähnliches", 0),
  ])
  func fillers(_ raw: String, _ text: String, _ count: Int) {
    let r = Pipeline.cleanup(raw, CleanupOptions(fillers: true, repetitions: false))
    #expect(r.text == text)
    #expect(r.count == count)
  }

  @Test(arguments: [
    ("das das das ist gut", "Das ist gut", 1),
    ("ich, ich glaube", "Ich glaube", 1),
    ("Das Das ist gut", "Das ist gut", 1),
    ("das ist ist gut und und fertig", "Das ist gut und fertig", 2),
    ("Hallo Halloween", "Hallo Halloween", 0),
  ])
  func repetitions(_ raw: String, _ text: String, _ count: Int) {
    let r = Pipeline.cleanup(raw, CleanupOptions(fillers: false, repetitions: true))
    #expect(r.text == text)
    #expect(r.count == count)
  }

  @Test(arguments: [
    ("hallo , welt", "Hallo, welt"),
    ("a,,b", "A, b"),
    ("eins,zwei", "Eins, zwei"),
    ("Preis 3,50 Euro", "Preis 3,50 Euro"),
    (", , los geht's", "Los geht's"),
    ("fertig, .", "Fertig."),
    ("viel   zu    viel", "Viel zu viel"),
    ("ende. neuer satz! frage? ja", "Ende. Neuer satz! Frage? Ja"),
    ("  \n ", ""),
  ])
  func punctuationAndSentenceStartsAlwaysApply(_ raw: String, _ text: String) {
    let r = Pipeline.cleanup(raw, Self.none)
    #expect(r.text == text)
    #expect(r.count == 0)
  }
}

@Suite struct DictionaryVariantTests {
  @Test func spacesAndHyphensAreInterchangeable() {
    let e = [DictionaryEntry(term: "E-Mail-Adresse")]
    #expect(Pipeline.applyDictionary("meine e mail adresse", e).text == "meine E-Mail-Adresse")
    #expect(Pipeline.applyDictionary("meine e-mail adresse", e).text == "meine E-Mail-Adresse")
  }

  @Test func onlyWholeWordsMatchIncludingUmlauts() {
    let e = [DictionaryEntry(term: "Öl")]
    #expect(Pipeline.applyDictionary("öl und Bröl und Ölwechsel", e).text == "Öl und Bröl und Ölwechsel")
  }

  @Test func countsOnlyRealChangesAndRecordsUsedEntries() {
    let apa = DictionaryEntry(term: "APA")
    let r = Pipeline.applyDictionary("APA und apa und Apa", [apa])
    #expect(r.text == "APA und APA und APA")
    #expect(r.count == 2)
    #expect(r.used == [apa.id])
    let unchanged = Pipeline.applyDictionary("APA", [apa])
    #expect(unchanged.count == 0 && unchanged.used.isEmpty)
  }

  @Test func longestSourceWinsAndEmptyEntriesAreSkipped() {
    let r = Pipeline.applyDictionary("aparta voice", [DictionaryEntry(term: "Voice"), DictionaryEntry(term: "Aparta Voice"), DictionaryEntry(term: "  ")])
    #expect(r.text == "Aparta Voice")
    #expect(Pipeline.applyDictionary("btw", [DictionaryEntry(term: "by the way", from: "")]).text == "btw", "leeres from fällt auf term zurück")
  }

  @Test func regexCharactersInTermsAreLiteral() {
    #expect(Pipeline.applyDictionary("ich mag c++ und c", [DictionaryEntry(term: "C++", from: "c++")]).text == "ich mag C++ und c")
  }
}

@Suite struct SnippetVariantTests {
  @Test func wholeDictationMatchIgnoresCaseAndPunctuation() {
    let s = Snippet(trigger: "Meine Adresse", text: "Hauptstr. 1")
    let r = Pipeline.applySnippets("  meine ADRESSE!! ", [s])
    #expect(r.text == "Hauptstr. 1" && r.used == [s.id])
  }

  @Test func blankTriggersNeverMatch() {
    let r = Pipeline.applySnippets("hallo", [Snippet(trigger: " ", text: "X"), Snippet(trigger: "", text: "Y")])
    #expect(r.text == "hallo" && r.used.isEmpty)
  }

  @Test func longerTriggerWinsInsideText() {
    let short = Snippet(trigger: "mail", text: "SHORT")
    let long = Snippet(trigger: "meine mail", text: "LONG")
    let r = Pipeline.applySnippets("schick meine mail jetzt und mail", [short, long])
    #expect(r.text == "schick LONG jetzt und SHORT")
    #expect(r.used == [short.id, long.id])
  }
}

@Suite struct StyleVariantTests {
  @Test(arguments: [
    ("", StyleLevel.formal, ""),
    ("  ", .casual, ""),
    ("hallo", .formal, "Hallo."),
    ("hallo?", .formal, "Hallo?"),
    ("er sagte \"ja\"", .formal, "Er sagte \"ja\"."),
    ("siehe (oben)", .formal, "Siehe (oben)."),
    ("fertig…", .formal, "Fertig…"),
    ("ok.", .casual, "Ok"),
    ("na ja...", .casual, "Na ja..."),
    ("Na ja...", .veryCasual, "na ja..."),
    ("KI ist da.", .veryCasual, "KI ist da"),
    ("Ja. Nein! Vielleicht", .veryCasual, "ja. nein! vielleicht"),
  ])
  func styles(_ text: String, _ level: StyleLevel, _ expected: String) {
    #expect(Pipeline.applyStyle(text, level) == expected)
  }

  @Test func snippetBodiesSkipTheStyle() {
    let s = Snippet(trigger: "signatur", text: "viele grüße\noliver")
    let r = Pipeline.run(raw: "Signatur.", dictionary: [], snippets: [s], cleanup: CleanupOptions(), style: .formal)
    #expect(r.text == "viele grüße\noliver")
    #expect(r.usedSnippets == [s.id] && r.usedDictionary.isEmpty)
  }

  @Test func resultCountsEveryFix() {
    let e = DictionaryEntry(term: "APA")
    let r = Pipeline.run(raw: "ähm apa apa ist toll", dictionary: [e], snippets: [], cleanup: CleanupOptions(), style: .casual)
    #expect(r.text == "APA ist toll")
    #expect(r.fixes == Fixes(dictionary: 1, cleanup: 2))
    #expect(r.usedDictionary == [e.id])
  }
}

@Suite struct CategoryTests {
  @Test(arguments: Pipeline.categoryBundles.flatMap { category, ids in ids.map { ($0, category) } })
  func everyKnownBundle(_ bundle: String, _ category: AppCategory) {
    #expect(Pipeline.categorize(bundleID: bundle) == category)
  }

  @Test func bundlesBelongToOneCategoryOnly() {
    let all = Pipeline.categoryBundles.values.flatMap { $0 }
    #expect(Set(all).count == all.count)
    #expect(Pipeline.categorize(bundleID: "") == .other)
  }

  @Test(arguments: [("", 0), ("eins", 1), ("  eins  zwei\ndrei\tvier ", 4)])
  func wordCounts(_ text: String, _ n: Int) {
    #expect(Pipeline.countWords(text) == n)
  }
}

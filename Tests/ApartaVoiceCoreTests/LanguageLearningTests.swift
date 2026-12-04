import Foundation
import Testing
@testable import ApartaVoiceCore

@Suite struct LanguageVariantTests {
  @Test func catalog() {
    #expect(Set(Languages.all.map(\.id)).count == Languages.all.count)
    #expect(Languages.named("de")?.apple == "de-DE")
    #expect(Languages.named("pl")?.apple == nil)
    #expect(Languages.named("xx") == nil)
    #expect(Languages.summary(["de", "xx", "en"]) == "Deutsch, Englisch")
    #expect(Languages.summary([]) == "")
  }

  @Test func detectionNeedsAChoice() {
    #expect(Languages.detect("Hello there", among: ["de"]) == "de")
    #expect(Languages.detect("", among: ["de", "en"]) == "de")
    #expect(Languages.detect("Hello", among: []) == nil)
    #expect(Languages.detect("The weather is nice today and I am going for a walk.", among: ["de", "en"]) == "en")
  }

  @Test func pickSkipsEmptyTranscriptsAndWorksWithoutConfidence() {
    #expect(Languages.pick([]) == nil)
    #expect(Languages.pick([(language: "de", text: " ", confidence: 0.9), (language: "en", text: "", confidence: nil)]) == nil)
    #expect(Languages.pick([(language: "de", text: "", confidence: 0.9), (language: "en", text: "Good morning everyone", confidence: nil)]) == 1)
    let i = Languages.pick([
      (language: "de", text: "Guten Morgen, wie geht es dir heute?", confidence: nil),
      (language: "en", text: "Gooten Morgan, vee gate es deer hoyte?", confidence: nil),
    ])
    #expect(i == 0)
  }
}

@Suite struct LearningVariantTests {
  @Test func nothingWhenTheDictationIsNotInTheField() {
    #expect(Learning.corrections(inserted: "fehlt", before: "ganz anderes", after: "ganz anders").isEmpty)
  }

  @Test func ignoresHugeRewrites() {
    let inserted = (0..<450).map { "wort\($0)" }.joined(separator: " ")
    let after = (0..<450).map { "neu\($0)" }.joined(separator: " ")
    #expect(Learning.corrections(inserted: inserted, before: inserted, after: after).isEmpty)
  }

  @Test func ignoresAddedAndDeletedWords() {
    let t = "wir sehen uns morgen"
    #expect(Learning.corrections(inserted: t, before: t, after: "wir sehen uns morgen früh").isEmpty)
    #expect(Learning.corrections(inserted: t, before: t, after: "wir sehen morgen").isEmpty)
  }

  @Test func multiWordSwaps() {
    let t = "ich nutze Git Hub jeden Tag"
    #expect(Learning.corrections(inserted: t, before: t, after: "ich nutze GitHub jeden Tag") == [.init(from: "Git Hub", to: "GitHub")])
  }

  @Test(arguments: [
    ("Kowalsky", "Kowalski", true), ("ab", "AB", false), ("same", "same", false), ("iphone", "iPhone", true), ("hallo", "Hallo", false),
    ("Montag", "Freitag", false), ("Postgres", "PostgreSQL", true),
  ])
  func plausibility(_ from: String, _ to: String, _ ok: Bool) {
    #expect(Learning.plausible(.init(from: from, to: to)) == ok)
  }

  @Test(arguments: [("", "", 0), ("", "abc", 3), ("abc", "", 3), ("kitten", "sitting", 3), ("gleich", "gleich", 0), ("äöü", "aöu", 2)])
  func editDistance(_ a: String, _ b: String, _ d: Int) {
    #expect(Learning.distance(a, b) == d)
    #expect(Learning.distance(b, a) == d)
  }

  @Test func hunksDescribeEachChangedStretch() {
    let h = Learning.hunks(["a", "b", "c", "d"], ["a", "x", "c", "y", "z"])
    #expect(h.map(\.0) == [1..<2, 3..<4])
    #expect(h.map(\.1) == [1..<2, 3..<5])
    #expect(Learning.hunks([], []).isEmpty)
    #expect(Learning.hunks(["a"], []).map(\.0) == [0..<1])
    #expect(Learning.hunks([], ["a"]).map(\.1) == [0..<1])
  }

  @Test func wordsKeepApostrophesHyphensAndDotsInside() {
    #expect(Learning.words("geht's gut? E-Mail an v2.1, -x- ok.") == ["geht's", "gut", "E-Mail", "an", "v2.1", "x", "ok"])
  }

  @Test func recordSkipsKnownEntriesAndCountsDuplicatesOnce() {
    var counts: [String: Int] = [:]
    var dict = [DictionaryEntry(term: "Kowalski", from: "kowalsky")]
    #expect(Learning.record([.init(from: "Kowalsky", to: "Kowalski")], counts: &counts, dictionary: &dict).isEmpty)
    #expect(counts.isEmpty && dict.count == 1)
    let twice = [Learning.Correction(from: "apa", to: "APA"), .init(from: "apa", to: "APA")]
    #expect(Learning.record(twice, counts: &counts, dictionary: &dict).isEmpty)
    #expect(counts["apa→APA"] == 1)
    #expect(Learning.threshold == 2)
  }
}

@Suite struct WavVariantTests {
  @Test func headerIsCanonical16kMono() throws {
    let dir = TempDir()
    let url = dir.url.appendingPathComponent("h.wav")
    try Wav.write([0, 0.5, -0.5], to: url)
    let d = try Data(contentsOf: url)
    #expect(d.count == 44 + 6)
    #expect(d[0..<4].elementsEqual("RIFF".utf8) && d[8..<16].elementsEqual("WAVEfmt ".utf8) && d[36..<40].elementsEqual("data".utf8))
    func u32(_ at: Int) -> UInt32 { d[at..<at + 4].withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) } }
    func u16(_ at: Int) -> UInt16 { d[at..<at + 2].withUnsafeBytes { $0.loadUnaligned(as: UInt16.self) } }
    #expect(u32(4) == 42 && u32(16) == 16 && u16(20) == 1 && u16(22) == 1)
    #expect(u32(24) == 16_000 && u32(28) == 32_000 && u16(32) == 2 && u16(34) == 16 && u32(40) == 6)
  }

  @Test func outOfRangeSamplesAreClipped() throws {
    let dir = TempDir()
    let url = dir.url.appendingPathComponent("c.wav")
    try Wav.write([2, -2, .infinity, -.infinity, .nan], to: url)
    let back = try Wav.read(url)
    #expect(back.count == 5)
    #expect(back[0...3].map { abs($0) > 0.999 } == [true, true, true, true])
    #expect(back[4].isFinite)
  }

  @Test func readsPastOtherChunksIncludingOddPadding() throws {
    var d = Data("RIFF".utf8) + Data(count: 4) + Data("WAVE".utf8)
    func chunk(_ id: String, _ payload: Data) {
      d += Data(id.utf8)
      withUnsafeBytes(of: UInt32(payload.count).littleEndian) { d.append(contentsOf: $0) }
      d += payload
      if payload.count % 2 == 1 { d.append(0) }
    }
    chunk("LIST", Data([1, 2, 3]))
    chunk("data", Data([0xFF, 0x7F, 0x00, 0x80]))
    let dir = TempDir()
    let url = dir.url.appendingPathComponent("x.wav")
    try d.write(to: url)
    let s = try Wav.read(url)
    #expect(s.count == 2 && abs(s[0] - 1) < 0.001 && s[1] == -1)
  }

  @Test func truncatedDataChunkReadsWhatIsThere() throws {
    var d = Data("RIFF".utf8) + Data(count: 4) + Data("WAVE".utf8) + Data("data".utf8)
    withUnsafeBytes(of: UInt32(1000).littleEndian) { d.append(contentsOf: $0) }
    d += Data([0, 0, 0, 0x40])
    let dir = TempDir()
    let url = dir.url.appendingPathComponent("t.wav")
    try d.write(to: url)
    #expect(try Wav.read(url) == [0, 0.5])
  }

  @Test(arguments: [Data(), Data("RIFF".utf8), Data("RIFF\0\0\0\0WAVEfmt \u{10}\0\0\0".utf8) + Data(count: 16)])
  func missingDataChunkThrows(_ bytes: Data) throws {
    let dir = TempDir()
    let url = dir.url.appendingPathComponent("e.wav")
    try bytes.write(to: url)
    #expect(throws: EngineError.self) { try Wav.read(url) }
  }

  @Test func missingFileThrows() {
    #expect(throws: (any Error).self) { try Wav.read(URL(fileURLWithPath: "/nonexistent/\(UUID()).wav")) }
  }

  @Test func rms() {
    #expect(Wav.rms([]) == 0)
    #expect(Wav.rms([1, -1, 1, -1]) == 1)
    #expect(abs(Wav.rms([3, 4][...]) - (12.5 as Float).squareRoot()) < 0.0001)
  }
}

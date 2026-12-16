import ApartaVoiceCore
import Foundation
import Testing
@testable import ApartaVoice

@MainActor
@Suite struct AppModelTests {
  private func transcript(_ text: String, ageDays: Double = 0, audio: String? = nil) -> Transcript {
    var t = Transcript()
    t.finalText = text
    t.words = Pipeline.countWords(text)
    t.durationMs = 6000
    t.createdAt = Date().addingTimeInterval(-ageDays * 86_400)
    t.audioFile = audio
    return t
  }

  private func audio(_ f: Fixture, _ name: String) -> URL {
    let url = f.model.audioURL(name)
    FileManager.default.createFile(atPath: url.path, contents: Data([1]))
    return url
  }

  private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

  @Test func addPutsTheNewestFirstAndFlushWritesIt() {
    let f = Fixture()
    f.model.add(transcript("eins"))
    f.model.add(transcript("zwei"))
    #expect(f.model.data.transcripts.map(\.finalText) == ["zwei", "eins"])
    #expect(f.model.lastText == "zwei")
    f.model.flush()
    #expect(f.model.store.load().transcripts.map(\.finalText) == ["zwei", "eins"])
  }

  @Test func savesByItselfAfterAShortPause() async throws {
    let f = Fixture()
    f.model.add(transcript("automatisch"))
    for _ in 0..<100 where f.model.store.load().transcripts.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
    #expect(f.model.store.load().transcripts.map(\.finalText) == ["automatisch"])
  }

  @Test func updateChangesOnlyTheMatchingDictation() {
    let f = Fixture(transcripts: [transcript("a"), transcript("b")])
    var t = f.model.data.transcripts[1]
    t.flagged = true
    f.model.update(t)
    f.model.update(transcript("unbekannt"))
    #expect(f.model.data.transcripts.map(\.flagged) == [false, true])
  }

  @Test func deleteRemovesTheRecordingToo() {
    let f = Fixture(transcripts: [transcript("a", audio: "a.wav"), transcript("b", audio: "b.wav")])
    let a = audio(f, "a.wav"), b = audio(f, "b.wav")
    f.model.delete(f.model.data.transcripts[0])
    #expect(f.model.data.transcripts.map(\.finalText) == ["b"] && !exists(a) && exists(b))
    f.model.deleteAllHistory()
    #expect(f.model.data.transcripts.isEmpty && !exists(b))
    #expect(f.model.lastText == nil)
  }

  @Test func retentionDropsOldDictationsWithTheirRecordings() {
    let f = Fixture(transcripts: [transcript("neu", audio: "neu.wav"), transcript("alt", ageDays: 40, audio: "alt.wav")])
    let new = audio(f, "neu.wav"), old = audio(f, "alt.wav")
    f.model.data.settings.retentionDays = 30
    f.model.applyRetention()
    #expect(f.model.data.transcripts.map(\.finalText) == ["neu"] && exists(new) && !exists(old))
  }

  @Test func statsFollowEveryChangeOfTheHistory() {
    let f = Fixture(transcripts: [transcript("eins zwei drei")])
    #expect(f.model.stats.words == 3)
    f.model.settings.name = "Test"
    #expect(f.model.stats.words == 3)
    f.model.add(transcript("vier fünf"))
    #expect(f.model.stats.words == 5 && f.model.stats.count == 2)
    var t = f.model.data.transcripts[0]
    t.status = .error
    f.model.update(t)
    #expect(f.model.stats.words == 3)
  }

  @Test func missingBuiltinTransformsComeBackOnLaunch() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("aparta-app-tests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = FileStore(directory: dir)
    var data = StoreData()
    data.transforms.removeFirst()
    try store.save(data)
    let model = AppModel(store: store, llmKey: "schlüssel")
    #expect(Set(model.data.transforms.map(\.id)) == Set(Transform.defaults.map(\.id)))
    #expect(model.settings.llmKey == "schlüssel")
  }

  @Test func setupBlockerNamesWhatIsMissing() {
    let f = Fixture()
    f.model.microphoneAllowed = true
    f.model.accessibilityTrusted = true
    f.model.engineStatus = EngineStatus(ok: true, detail: "Bereit")
    #expect(f.model.setupBlocker == nil)
    f.model.microphoneAllowed = false
    #expect(f.model.setupBlocker != nil)
  }

  @Test func pagesAndSectionsHaveTitlesAndIcons() {
    #expect(Set(Page.allCases.map(\.title)).count == Page.allCases.count && Page.allCases.allSatisfy { !$0.icon.isEmpty && $0.id == $0.rawValue })
    #expect(Set(SettingsSection.allCases.map(\.title)).count == SettingsSection.allCases.count && SettingsSection.allCases.allSatisfy { !$0.icon.isEmpty && $0.id == $0.rawValue })
  }
}

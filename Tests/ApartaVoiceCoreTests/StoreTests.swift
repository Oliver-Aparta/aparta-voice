import Foundation
import Testing
@testable import ApartaVoiceCore

@Suite struct StoreTests {
  @Test func createsPrivateFolderWithAudioSubfolder() throws {
    let dir = TempDir()
    let store = FileStore(directory: dir.url.appendingPathComponent("Aparta Voice"))
    var isDir: ObjCBool = false
    #expect(FileManager.default.fileExists(atPath: store.audioDirectory.path, isDirectory: &isDir) && isDir.boolValue)
    #expect(store.audioDirectory.lastPathComponent == "Audio")
    #expect(try FileManager.default.attributesOfItem(atPath: store.directory.path)[.posixPermissions] as? Int == 0o700)
  }

  @Test func missingFileLoadsDefaults() {
    let dir = TempDir()
    let data = FileStore(directory: dir.url).load()
    #expect(data.transcripts.isEmpty && data.settings == Settings() && data.transforms == Transform.defaults)
  }

  @Test func removesOnlyRecordingsWithoutTranscript() throws {
    let dir = TempDir()
    let store = FileStore(directory: dir.url)
    for name in ["keep.wav", "orphan.wav"] { try Data("x".utf8).write(to: store.audioDirectory.appendingPathComponent(name)) }
    #expect(store.removeOrphanAudio(keeping: ["keep.wav"]) == 1)
    #expect(try FileManager.default.contentsOfDirectory(atPath: store.audioDirectory.path) == ["keep.wav"])
  }

  @Test func unreadableFileIsBackedUpBeforeDefaults() throws {
    let dir = TempDir()
    let store = FileStore(directory: dir.url)
    try Data("{broken".utf8).write(to: dir.url.appendingPathComponent("store.json"))
    #expect(store.load().transcripts.isEmpty)
    let names = try FileManager.default.contentsOfDirectory(atPath: dir.url.path)
    #expect(names.contains { $0.hasPrefix("store.json.broken-") })
  }

  @Test func saveThenLoadKeepsEverythingButTheKey() throws {
    let dir = TempDir()
    let store = FileStore(directory: dir.url)
    var data = StoreData()
    data.settings = SettingsTests.changed
    var t = Transcript()
    t.rawText = "äh hallo"
    t.finalText = "Hallo"
    t.status = .cancelled
    t.language = "de"
    data.transcripts = [t]
    data.dictionary = [DictionaryEntry(term: "APA", from: "apa")]
    data.snippets = [Snippet(trigger: "sig", text: "Grüße")]
    data.notes = [Note(body: "Notiz")]
    data.learnCounts = ["a→A": 1]
    try store.save(data)

    let back = store.load()
    var expected = data.settings
    expected.llmKey = ""
    #expect(back.settings == expected)
    #expect(back.transcripts.map(\.id) == [t.id] && back.transcripts[0].finalText == "Hallo" && back.transcripts[0].status == .cancelled)
    #expect(back.dictionary.map(\.term) == ["APA"] && back.snippets.map(\.text) == ["Grüße"] && back.notes.map(\.body) == ["Notiz"])
    #expect(back.learnCounts == ["a→A": 1])
    // Dates are stored to the second.
    #expect(abs(back.transcripts[0].createdAt.timeIntervalSince(t.createdAt)) < 1)
    #expect(data.settings.llmKey == "sk", "save darf den Wert im Speicher nicht verändern")
  }

  @Test func fileIsReadableJSONWithSortedKeys() throws {
    let dir = TempDir()
    let store = FileStore(directory: dir.url)
    try store.save(StoreData())
    let text = try String(contentsOf: dir.url.appendingPathComponent("store.json"), encoding: .utf8)
    #expect(text.contains("\n  \"dictionary\""))
    #expect(text.range(of: "\"dictionary\"")!.lowerBound < text.range(of: "\"settings\"")!.lowerBound)
  }

  @Test func recordingsSurviveAnUnreadableStore() throws {
    let dir = TempDir()
    let store = FileStore(directory: dir.url)
    _ = try dir.file("Audio/only-copy.wav", "x")
    _ = try dir.file("store.json", "{ broken")
    let exists = { FileManager.default.fileExists(atPath: store.audioDirectory.appendingPathComponent("only-copy.wav").path) }
    #expect(store.load().transcripts.isEmpty)
    #expect(store.removeOrphanAudio(keeping: []) == 0 && exists())
    // Still true at the next launch, when a new history has been started.
    #expect(store.removeOrphanAudio(keeping: ["new.wav"]) == 0 && exists())
  }

  @Test func brokenFileIsKeptAsBackupAndDefaultsLoad() throws {
    let dir = TempDir()
    let store = FileStore(directory: dir.url)
    try Data("{ kaputt".utf8).write(to: dir.url.appendingPathComponent("store.json"))
    #expect(store.load().transcripts.isEmpty)
    let backups = try FileManager.default.contentsOfDirectory(atPath: dir.url.path).filter { $0.hasPrefix("store.json.broken-") }
    #expect(backups.count == 1)
    #expect(try String(contentsOf: dir.url.appendingPathComponent(backups[0]), encoding: .utf8) == "{ kaputt")
  }

  @Test func exportWritesAnywhereWithoutTheKey() throws {
    let dir = TempDir()
    var data = StoreData()
    data.settings.llmKey = "sk-geheim"
    data.settings.name = "Export"
    let out = dir.url.appendingPathComponent("sub-export.json")
    try FileStore(directory: dir.url.appendingPathComponent("store")).export(data, to: out)
    let back = try FileStore.decoder.decode(StoreData.self, from: Data(contentsOf: out))
    #expect(back.settings.name == "Export" && back.settings.llmKey.isEmpty)
  }

  @Test func saveFailsLoudlyWhenTheFolderIsGone() throws {
    let dir = TempDir()
    let store = FileStore(directory: dir.url.appendingPathComponent("weg"))
    try FileManager.default.removeItem(at: store.directory)
    #expect(throws: (any Error).self) { try store.save(StoreData()) }
  }

  @Test func defaultFolderLivesInApplicationSupport() {
    #expect(FileStore.newDirectory.path.hasSuffix("/Library/Application Support/Aparta Voice"))
    #expect(FileStore.legacyDirectory.path.hasSuffix("/Library/Application Support/APA Voice"))
    #expect([FileStore.newDirectory, FileStore.legacyDirectory].contains(FileStore.defaultDirectory))
  }

  @Test func movesTheOldFolderOnceAndNeverOverwrites() throws {
    let dir = TempDir()
    let old = dir.url.appendingPathComponent("APA Voice")
    let new = dir.url.appendingPathComponent("Aparta Voice")
    try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
    try Data("alt".utf8).write(to: old.appendingPathComponent("store.json"))
    try FileStore.moveLegacy(old, to: new)
    #expect(!FileManager.default.fileExists(atPath: old.path))
    #expect(try String(contentsOf: new.appendingPathComponent("store.json"), encoding: .utf8) == "alt")
    // A second old folder does not replace the data that is already there.
    try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
    try FileStore.moveLegacy(old, to: new)
    #expect(FileManager.default.fileExists(atPath: old.path))
    #expect(try String(contentsOf: new.appendingPathComponent("store.json"), encoding: .utf8) == "alt")
    #expect(FileStore.currentDirectory(legacy: old, new: new) == new)
  }

  @Test func keepsUsingTheOldFolderWhenTheMoveFails() throws {
    let dir = TempDir()
    let old = dir.url.appendingPathComponent("APA Voice")
    let new = dir.url.appendingPathComponent("missing/Aparta Voice")  // no parent folder: the move fails
    #expect(FileStore.currentDirectory(legacy: old, new: new) == new)
    try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
    #expect(throws: (any Error).self) { try FileStore.moveLegacy(old, to: new) }
    #expect(FileStore.currentDirectory(legacy: old, new: new) == old)
  }

  @Test func pointsMovedModelsToTheNewFolder() throws {
    let dir = TempDir()
    let old = dir.url.appendingPathComponent("APA Voice")
    let new = dir.url.appendingPathComponent("Aparta Voice")
    try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
    let kept = old.appendingPathComponent("still-there.bin")
    try Data().write(to: kept)
    var s = Settings.with {
      $0.parakeetModel = old.path + "/Models/x.gguf"
      $0.whisperModel = kept.path
      $0.whisperBinary = old.path + " 2/whisper-cli"
    }
    FileStore.updateMovedPaths(&s, from: old, to: new)
    #expect(s.parakeetModel == new.path + "/Models/x.gguf")
    #expect(s.whisperModel == kept.path)  // still there, so still right
    #expect(s.whisperBinary == old.path + " 2/whisper-cli")  // only a similar name
    var empty = Settings()
    FileStore.updateMovedPaths(&empty, from: old, to: new)
    #expect(empty.parakeetModel.isEmpty)
  }
}

@Suite(.tags(.keychain), .serialized) struct KeychainTests {
  let service = "github.oliver-aparta.aparta-voice.tests.\(UUID().uuidString)"

  @Test func setGetOverwriteAndDelete() {
    #expect(Keychain.get("llm", service: service) == "")
    #expect(Keychain.set("llm", "sk-1", service: service))
    #expect(Keychain.get("llm", service: service) == "sk-1")
    #expect(Keychain.set("llm", "sk-ä2", service: service))
    #expect(Keychain.get("llm", service: service) == "sk-ä2")
    #expect(Keychain.get("other", service: service) == "")
    #expect(Keychain.set("llm", "", service: service))
    #expect(Keychain.get("llm", service: service) == "")
    #expect(Keychain.set("llm", "", service: service))  // deleting a missing key is fine
  }

  @Test func movesValueFromLegacyService() {
    let legacy = service + ".legacy"
    defer { Keychain.set("llm", "", service: service, legacy: [legacy]) }
    Keychain.set("llm", "sk-old", service: legacy)
    #expect(Keychain.get("llm", service: service, legacy: [legacy]) == "sk-old")
    #expect(Keychain.get("llm", service: service) == "sk-old")
    #expect(Keychain.get("llm", service: legacy) == "")
    // A value under the new service wins and leaves the legacy one alone.
    Keychain.set("llm", "sk-other", service: legacy)
    #expect(Keychain.get("llm", service: service, legacy: [legacy]) == "sk-old")
    #expect(Keychain.get("llm", service: legacy) == "sk-other")
  }

  @Test func findsTheOldestServiceAndNeverRevivesADeletedKey() {
    let legacy = [service + ".newer", service + ".oldest"]
    defer { Keychain.set("llm", "", service: service, legacy: legacy) }
    Keychain.set("llm", "sk-oldest", service: legacy[1])
    #expect(Keychain.get("llm", service: service, legacy: legacy) == "sk-oldest")
    // Both old services hold a key again, e.g. after an old build ran; deleting the key clears them too.
    for name in legacy { Keychain.set("llm", "sk-stale", service: name) }
    Keychain.set("llm", "", service: service, legacy: legacy)
    #expect(Keychain.get("llm", service: service, legacy: legacy) == "")
  }

  @Test func appUsesItsOwnService() {
    #expect(Keychain.service == "github.oliver-aparta.aparta-voice")
    #expect(Keychain.legacyServices == ["github.oliver-aparta.apa-voice", "de.apa.voice"])
    // Read-only against the app's real service: an account that never exists.
    let missing = "aparta-tests-\(UUID().uuidString)"
    #expect(Keychain.get(missing) == "")
    Keychain.set(missing, "")
    #expect(Keychain.get(missing) == "")
  }
}

@Suite struct TimeoutTests {
  @Test func doesNotWaitForWorkThatIgnoresCancellation() async {
    let start = ContinuousClock.now
    await #expect(throws: EngineError.self) {
      try await withTimeout(0.05, "zu langsam") { () async throws -> Int in
        await withUnsafeContinuation { (_: UnsafeContinuation<Int, Never>) in }  // never resumes, like a hung model
      }
    }
    #expect(ContinuousClock.now - start < .seconds(2))
  }

  @Test func returnsTheResultInTime() async throws {
    #expect(try await withTimeout(5, "zu langsam") { 42 } == 42)
  }

  @Test func passesErrorsThrough() async {
    await #expect(throws: CancellationError.self) { try await withTimeout(5, "zu langsam") { () async throws -> Int in throw CancellationError() } }
  }

  @Test func throwsTheMessageWhenSlow() async {
    let start = ContinuousClock.now
    do {
      _ = try await withTimeout(0.05, "zu langsam") { () async throws -> Int in
        try await Task.sleep(for: .seconds(10))
        return 1
      }
      Issue.record("hätte abbrechen müssen")
    } catch {
      #expect((error as? EngineError)?.message == "zu langsam")
    }
    #expect(ContinuousClock.now - start < .seconds(2))
  }
}

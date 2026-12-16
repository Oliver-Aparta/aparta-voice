import Foundation
import Testing
@testable import ApartaVoiceCore

@Suite struct SecurityTests {
  @Test func localAddressesAreAccepted() {
    for s in ["http://localhost:11434/v1", "http://127.0.0.1:3900", "https://LOCALHOST:8443", "http://[::1]:3900/"] {
      #expect(LocalHTTP.url(s) != nil, "\(s)")
    }
  }

  @Test func anythingThatCouldLeaveTheMacIsRejected() {
    for s in [
      "http://example.com", "http://localhost.example.com", "http://localhost@example.com", "http://user@localhost:3900",
      "http://127.0.0.1.nip.io", "http://10.0.0.5:11434", "file://localhost/etc/passwd", "ftp://localhost", "localhost:11434", "",
    ] {
      #expect(LocalHTTP.url(s) == nil, "\(s)")
    }
  }

  @Test func remoteLanguageModelIsRefused() async {
    var s = Settings()
    s.llmModel = "llama"
    s.llmURL = "https://api.example.com/v1"
    await #expect(throws: EngineError.self) { try await LLM.run(s, instruction: "x", text: "geheim") }
    #expect(await LLM.listModels(s).isEmpty)
  }

  @Test func apiKeyNeverReachesDisk() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("aparta-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = FileStore(directory: dir)
    var data = StoreData()
    data.settings.llmKey = "sk-geheim"
    try store.save(data)
    let export = dir.appendingPathComponent("export.json")
    try store.export(data, to: export)
    for url in [dir.appendingPathComponent("store.json"), export] {
      #expect(try !String(contentsOf: url, encoding: .utf8).contains("sk-geheim"))
    }
    let mode = try FileManager.default.attributesOfItem(atPath: dir.path)[.posixPermissions] as? Int
    #expect(mode == 0o700)
  }
}

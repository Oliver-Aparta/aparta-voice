import Foundation
import Testing
@testable import ApartaVoiceCore

@Suite struct EngineTests {
  @Test func shortClipsGoFromParakeetToApple() {
    #expect(Engines.route(.parakeet, seconds: 1.5) == .apple)
    #expect(Engines.route(.parakeet, seconds: 4) == .parakeet)
    #expect(Engines.route(.whisper, seconds: 1) == .whisper)
    #expect(Engines.route(.apple, seconds: 30) == .apple)
    #expect(Engines.route(.parakeet, seconds: 1.5, languages: ["pl"]) == .parakeet)
    #expect(Engines.route(.parakeet, seconds: 1.5, languages: ["de", "nl"]) == .parakeet)
    #expect(Engines.route(.parakeet, seconds: 1.5, languages: ["de", "en"]) == .apple)
  }

  @Test func wavRoundTrip() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("aparta-\(UUID().uuidString).wav")
    defer { try? FileManager.default.removeItem(at: url) }
    let samples: [Float] = [0, 0.5, -0.5, 0.25, -1]
    try Wav.write(samples, to: url)
    let back = try Wav.read(url)
    #expect(back.count == samples.count)
    for (a, b) in zip(samples, back) { #expect(abs(a - b) < 0.001) }
  }

  @Test func oldSettingsDecodeWithoutParakeetFields() throws {
    let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"engine":"apple"}"#.utf8))
    #expect(s.engine == .apple)
    #expect(s.parakeetModel.isEmpty)
  }
}

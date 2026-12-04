import Foundation
import Speech
import Testing
@testable import ApartaVoiceCore

// MARK: VoiceStudio (loopback HTTP)

@Suite(.tags(.http)) struct VoiceStudioTests {
  let engine = VoiceStudioEngine()

  static func settings(_ server: LoopbackServer, languages: [String] = ["de"]) -> Settings {
    Settings.with {
      $0.voicestudioURL = server.url
      $0.languages = languages
    }
  }

  static let models = #"{"models":[{"id":"sherpa-parakeet-tdt-v3","label":"Parakeet v3","installed":true},{"id":"klein","label":"Klein","installed":false}]}"#

  @Test func listsModels() async throws {
    let server = try await LoopbackServer { _ in .json(Self.models) }
    let list = await engine.models(Self.settings(server))
    #expect(list.map(\.id) == ["sherpa-parakeet-tdt-v3", "klein"])
    #expect(list.map(\.installed) == [true, false])
    #expect(server.requests.map(\.path) == ["/dictation/models"])
  }

  @Test func discoversOnAnotherAddressWhenTheSavedOneIsDown() async throws {
    let server = try await LoopbackServer { _ in .json(Self.models) }
    let s = Settings.with { $0.voicestudioURL = "http://127.0.0.1:9" }
    let found = await engine.discover(s, addresses: ["http://127.0.0.1:9", server.url])
    #expect(found?.url == server.url)
    #expect(found?.models.map(\.id) == ["sherpa-parakeet-tdt-v3", "klein"])
    #expect(server.requests.map(\.path) == ["/dictation/models"])
  }

  @Test func discoverPrefersTheSavedAddressAndFindsNothingWithoutAServer() async throws {
    let server = try await LoopbackServer { _ in .json(Self.models) }
    #expect(await engine.discover(Self.settings(server), addresses: ["http://127.0.0.1:9"])?.url == server.url)
    #expect(await engine.discover(Settings.with { $0.voicestudioURL = "http://127.0.0.1:9" }, addresses: []) == nil)
    #expect(await engine.discover(Settings.with { $0.voicestudioURL = "http://192.168.0.10:3900" }, addresses: []) == nil)
  }

  @Test func usualAddressesFollowVoiceStudiosPortSteps() {
    #expect(VoiceStudioEngine.usualAddresses == ["http://localhost:3900", "http://localhost:4900", "http://localhost:5900", "http://localhost:6900"])
  }

  @Test func installedModelKeepsTheChoiceOrFallsBackToAnInstalledOne() {
    let list = [(id: "a", label: "A", installed: false), (id: "b", label: "B", installed: true), (id: "c", label: "C", installed: true)]
    #expect(VoiceStudioEngine.installedModel(current: "c", in: list) == "c")
    #expect(VoiceStudioEngine.installedModel(current: "a", in: list) == "b")
    #expect(VoiceStudioEngine.installedModel(current: "x", in: [(id: "a", label: "A", installed: false)]) == nil)
  }

  @Test(arguments: [
    ("sherpa-parakeet-tdt-v3", Self.models, EngineStatus(ok: true, detail: "VoiceStudio · Parakeet v3")),
    ("klein", Self.models, EngineStatus(ok: false, detail: "Klein nicht installiert")),
    ("gibtsnicht", Self.models, EngineStatus(ok: false, detail: "Modell unbekannt")),
    ("sherpa-parakeet-tdt-v3", #"{"models":[]}"#, EngineStatus(ok: false, detail: "VoiceStudio läuft nicht")),
    ("sherpa-parakeet-tdt-v3", "<html>", EngineStatus(ok: false, detail: "VoiceStudio läuft nicht")),
  ])
  func status(_ model: String, _ body: String, _ expected: EngineStatus) async throws {
    let server = try await LoopbackServer { _ in .json(body) }
    var s = Self.settings(server)
    s.voicestudioModel = model
    #expect(await engine.status(s) == expected)
  }

  @Test func remoteAddressIsRefusedEverywhere() async throws {
    let s = Settings.with { $0.voicestudioURL = "http://192.168.0.10:3900" }
    #expect(throws: EngineError.self) { try VoiceStudioEngine.baseURL(s) }
    #expect(await engine.models(s).isEmpty)
    #expect(await engine.status(s) == EngineStatus(ok: false, detail: "Nur lokale Adressen erlaubt"))
    let dir = TempDir()
    await #expect(throws: EngineError("VoiceStudio-Adresse muss localhost oder 127.0.0.1 sein")) {
      try await engine.transcribe(wav: try dir.wav(), settings: s, vocabulary: [])
    }
  }

  @Test func multipartFields() throws {
    let dir = TempDir()
    let wav = try dir.wav()
    let one = try VoiceStudioEngine.multipart(wav: wav, settings: Settings(), vocabulary: ["APA", "Kowalski"])
    let text = String(decoding: one.body, as: UTF8.self)
    #expect(one.boundary.hasPrefix("aparta-"))
    #expect(text.hasPrefix("--\(one.boundary)\r\nContent-Disposition: form-data; name=\"model\"\r\n\r\nsherpa-parakeet-tdt-v3\r\n"))
    #expect(text.contains("name=\"response_format\"\r\n\r\njson\r\n"))
    #expect(text.contains("name=\"language\"\r\n\r\nde\r\n"))
    #expect(text.contains("name=\"prompt\"\r\n\r\nAPA, Kowalski\r\n"))
    #expect(text.contains("filename=\"audio.wav\"\r\nContent-Type: audio/wav\r\n\r\nRIFF"))
    #expect(one.body.suffix(one.boundary.count + 8) == Data("\r\n--\(one.boundary)--\r\n".utf8))
    #expect(one.body.range(of: try Data(contentsOf: wav)) != nil)

    let several = try VoiceStudioEngine.multipart(wav: wav, settings: Settings.with { $0.languages = ["de", "en"] }, vocabulary: [])
    let s = String(decoding: several.body, as: UTF8.self)
    #expect(!s.contains("name=\"language\"") && !s.contains("name=\"prompt\""))
    #expect(try VoiceStudioEngine.multipart(wav: wav, settings: Settings(), vocabulary: []).boundary != one.boundary)
  }

  @Test func multipartNeedsTheFile() {
    #expect(throws: (any Error).self) { try VoiceStudioEngine.multipart(wav: URL(fileURLWithPath: "/nonexistent.wav"), settings: Settings(), vocabulary: []) }
  }

  @Test func transcribeUploadsTheClip() async throws {
    let server = try await LoopbackServer { _ in .json(#"{"text":"  Hallo Welt \n"}"#) }
    let dir = TempDir()
    let wav = try dir.wav()
    #expect(try await engine.transcribe(wav: wav, settings: Self.settings(server), vocabulary: ["APA"]) == "Hallo Welt")
    let r = try #require(server.requests.first)
    #expect(r.method == "POST" && r.path == "/v1/audio/transcriptions")
    let type = try #require(r.header("Content-Type"))
    #expect(type.hasPrefix("multipart/form-data; boundary=aparta-"))
    let boundary = String(type.dropFirst("multipart/form-data; boundary=".count))
    #expect(r.text.hasPrefix("--\(boundary)\r\n") && r.text.contains("APA"))
    #expect(r.body.range(of: try Data(contentsOf: wav)) != nil)
  }

  @Test(arguments: [(#"{"text":null}"#, ""), ("{}", ""), (#"{"text":"ok","segments":[]}"#, "ok")])
  func missingTextIsEmpty(_ body: String, _ expected: String) async throws {
    let server = try await LoopbackServer { _ in .json(body) }
    let dir = TempDir()
    #expect(try await engine.transcribe(wav: try dir.wav(), settings: Self.settings(server), vocabulary: []) == expected)
  }

  @Test(arguments: [400, 404, 500, 503])
  func serverErrorsCarryTheCode(_ code: Int) async throws {
    let server = try await LoopbackServer { _ in .json("{}", status: code) }
    let dir = TempDir()
    await #expect(throws: EngineError("VoiceStudio-Fehler \(code)")) {
      try await engine.transcribe(wav: try dir.wav(), settings: Self.settings(server), vocabulary: [])
    }
  }

  @Test func redirectsAreNotFollowed() async throws {
    let target = try await LoopbackServer { _ in .json(#"{"text":"umgeleitet"}"#) }
    let server = try await LoopbackServer { _ in .redirect(to: target.url + "/v1/audio/transcriptions") }
    let dir = TempDir()
    await #expect(throws: EngineError("VoiceStudio-Fehler 302")) {
      try await engine.transcribe(wav: try dir.wav(), settings: Self.settings(server), vocabulary: [])
    }
    #expect(target.requests.isEmpty)
  }

  @Test func prepareDoesNothing() async {
    await engine.prepare(Settings())
    #expect(engine.id == .voicestudio)
  }
}

// MARK: whisper.cpp (child process)

@Suite(.tags(.process)) struct WhisperTests {
  let engine = WhisperEngine()

  /// A stand-in for whisper-cli that records its arguments and prints a timestamped transcript.
  static func fake(_ dir: TempDir, output: String = "[00:00:00.000 --> 00:00:02.000]   Hallo   Welt\n[00:00:02.000 --> 00:00:03.000]  [MUSIK] wie geht's", exit code: Int = 0) throws -> Settings {
    let args = dir.url.appendingPathComponent("args.txt").path
    let bin = try dir.executable("whisper-cli", "printf '%s\\n' \"$@\" > '\(args)'\ncat <<'EOF'\n\(output)\nEOF\nexit \(code)")
    let model = try dir.file("ggml-test.bin", "model")
    return Settings.with {
      $0.whisperBinary = bin.path
      $0.whisperModel = model.path
    }
  }

  static func args(_ dir: TempDir) throws -> [String] {
    try String(contentsOf: dir.url.appendingPathComponent("args.txt"), encoding: .utf8).split(separator: "\n").map(String.init)
  }

  @Test func settingsWinOverTheSearch() throws {
    let s = Settings.with {
      $0.whisperBinary = "~/bin/whisper"
      $0.whisperModel = "/m.bin"
    }
    let p = WhisperEngine.paths(s, binaries: [], models: [])
    #expect(p.binary == NSHomeDirectory() + "/bin/whisper" && p.model == "/m.bin")
  }

  @Test func searchTakesTheFirstUsableCandidate() throws {
    let dir = TempDir()
    let plain = try dir.file("plain", "not executable")
    let bin = try dir.executable("bin", "exit 0")
    let model = try dir.file("b.bin")
    let p = WhisperEngine.paths(Settings(), binaries: ["/nonexistent", plain.path, bin.path], models: ["/nonexistent.bin", model.path])
    #expect(p.binary == bin.path && p.model == model.path)
    let none = WhisperEngine.paths(Settings(), binaries: ["/nonexistent"], models: [])
    #expect(none.binary == nil && none.model == nil)
  }

  @Test func defaultCandidatesCoverHomebrewAndOwnModels() {
    #expect(WhisperEngine.binaries.contains("/opt/homebrew/bin/whisper-cli"))
    #expect(WhisperEngine.models.first?.hasSuffix("ggml-large-v3-turbo.bin") == true)
    #expect(WhisperEngine.expand("~/x") == NSHomeDirectory() + "/x")
  }

  @Test func status() async throws {
    let dir = TempDir()
    let s = try Self.fake(dir)
    #expect(await engine.status(s) == EngineStatus(ok: true, detail: "whisper.cpp · ggml-test.bin"))
    var noModel = s
    noModel.whisperModel = dir.url.appendingPathComponent("fehlt.bin").path
    #expect(await engine.status(noModel) == EngineStatus(ok: false, detail: "Kein ggml-Modell gefunden"))
    var noBinary = s
    noBinary.whisperBinary = noModel.whisperModel
    #expect(await engine.status(noBinary) == EngineStatus(ok: false, detail: "whisper-cli nicht gefunden"))
    await engine.prepare(s)
  }

  @Test func transcriptLosesTimestampsTagsAndExtraSpace() async throws {
    let dir = TempDir()
    let wav = try dir.wav()
    #expect(try await engine.transcribe(wav: wav, settings: try Self.fake(dir), vocabulary: []) == "Hallo Welt wie geht's")
    #expect(try Self.args(dir) == ["-m", dir.url.appendingPathComponent("ggml-test.bin").path, "-f", wav.path, "-nt", "-np", "-l", "de"])
  }

  @Test func severalLanguagesAutoDetectAndVocabularyBecomesThePrompt() async throws {
    let dir = TempDir()
    var s = try Self.fake(dir)
    s.languages = ["de", "en"]
    _ = try await engine.transcribe(wav: try dir.wav(), settings: s, vocabulary: ["APA", "Kowalski"])
    let a = try Self.args(dir)
    #expect(Array(a[6...]) == ["-l", "auto", "--prompt", "APA, Kowalski"])
  }

  @Test func failingProcessReportsItsExitCode() async throws {
    let dir = TempDir()
    await #expect(throws: EngineError("whisper.cpp beendet mit 3")) {
      try await engine.transcribe(wav: try dir.wav(), settings: try Self.fake(dir, exit: 3), vocabulary: [])
    }
  }

  @Test func missingBinaryThrows() async throws {
    let dir = TempDir()
    var s = try Self.fake(dir)
    s.whisperBinary = dir.url.appendingPathComponent("fehlt").path
    await #expect(throws: (any Error).self) { try await engine.transcribe(wav: try dir.wav(), settings: s, vocabulary: []) }
  }
}

// MARK: Parakeet (in-process model)

@Suite struct ParakeetTests {
  let engine = ParakeetEngine()

  @Test func explicitModelMustExist() throws {
    let dir = TempDir()
    let f = try dir.file("eigen.gguf")
    #expect(ParakeetEngine.modelPath(Settings.with { $0.parakeetModel = f.path }, home: dir.url, models: dir.url) == f.path)
    #expect(ParakeetEngine.modelPath(Settings.with { $0.parakeetModel = f.path + ".fehlt" }, home: dir.url, models: dir.url) == nil)
  }

  @Test func nothingFound() {
    let dir = TempDir()
    #expect(ParakeetEngine.modelPath(Settings(), home: dir.url, models: dir.url.appendingPathComponent("Models")) == nil)
  }

  @Test func ownFolderBeforeHandysCacheAndBestModelFirst() throws {
    let dir = TempDir()
    let models = dir.url.appendingPathComponent("Models")
    let hub = ".cache/huggingface/hub"
    let tdtOwn = try dir.file("Models/parakeet-tdt-0.6b-v3-Q8_0.gguf")
    #expect(ParakeetEngine.modelPath(Settings(), home: dir.url, models: models) == tdtOwn.path)
    // Ultra in Handy's cache beats the smaller model in our own folder.
    let ultraHub = try dir.file("\(hub)/models--handy-computer--parakeet-ultra-gguf/snapshots/abc/parakeet-ultra-Q8_0.gguf")
    #expect(ParakeetEngine.modelPath(Settings(), home: dir.url, models: models) == ultraHub.path)
    let ultraOwn = try dir.file("Models/parakeet-ultra-Q8_0.gguf")
    #expect(ParakeetEngine.modelPath(Settings(), home: dir.url, models: models) == ultraOwn.path)
  }

  @Test func snapshotWithoutTheFileIsSkipped() throws {
    let dir = TempDir()
    _ = try dir.file(".cache/huggingface/hub/models--handy-computer--parakeet-ultra-gguf/snapshots/leer/README.md")
    let tdt = try dir.file(".cache/huggingface/hub/models--handy-computer--parakeet-tdt-0.6b-v3-gguf/snapshots/r1/parakeet-tdt-0.6b-v3-Q8_0.gguf")
    #expect(ParakeetEngine.modelPath(Settings(), home: dir.url, models: dir.url) == tdt.path)
  }

  @Test func catalogIsPinned() {
    #expect(ParakeetEngine.ultra.revision.count == 40 && ParakeetEngine.ultra.sha256.count == 64)
    #expect(ParakeetEngine.candidates.first?.0 == ParakeetEngine.ultra.file)
    #expect(ParakeetEngine.modelsDirectory.lastPathComponent == "Models")
  }

  @Test func statusFollowsTheModelFile() async throws {
    let dir = TempDir()
    let f = try dir.file("mein.gguf")
    #expect(await engine.status(Settings.with { $0.parakeetModel = f.path }) == EngineStatus(ok: true, detail: "Lokal · mein.gguf"))
    #expect(await engine.status(Settings.with { $0.parakeetModel = "/fehlt.gguf" }) == EngineStatus(ok: false, detail: "Kein lokales Modell gefunden"))
  }

  @Test func withoutAModelNothingRuns() async throws {
    let dir = TempDir()
    let s = Settings.with { $0.parakeetModel = "/fehlt.gguf" }
    await engine.prepare(s)
    await #expect(throws: EngineError("Kein lokales Modell gefunden")) { try await engine.transcribe(wav: try dir.wav(), settings: s, vocabulary: []) }
  }

  @Test func unreadableAudioThrowsBeforeTheModelLoads() async throws {
    let dir = TempDir()
    let s = Settings.with { $0.parakeetModel = (try? dir.file("x.gguf").path) ?? "" }
    await #expect(throws: EngineError("WAV ohne Audiodaten")) { try await engine.transcribe(wav: try dir.file("leer.wav"), settings: s, vocabulary: []) }
  }

  @Test func brokenModelFileThrows() async throws {
    let dir = TempDir()
    let s = Settings.with { $0.parakeetModel = (try? dir.file("kaputt.gguf", "kein gguf").path) ?? "" }
    await #expect(throws: (any Error).self) { try await engine.transcribe(wav: try dir.wav(), settings: s, vocabulary: []) }
    await ParakeetEngine.shutdown()
  }

  static var realModel: String? { ParakeetEngine.modelPath(Settings()) }

  @Test(.tags(.integration), .enabled(if: Env.integration && realModel != nil), .timeLimit(.minutes(3)))
  func transcribesRealSpeech() async throws {
    let dir = TempDir()
    let wav = try SpokenClip.say("Hallo, das ist ein Test der Spracherkennung.", voice: "Anna", in: dir)
    await engine.prepare(Settings())
    let text = try await engine.transcribe(wav: wav, settings: Settings(), vocabulary: [])
    await ParakeetEngine.shutdown()
    #expect(text.localizedCaseInsensitiveContains("test"), "\(text)")
  }
}

// MARK: Apple SpeechAnalyzer

@Suite struct AppleEngineTests {
  let engine = AppleEngine()

  @Test func onlyLanguagesWithAnAppleModel() {
    let l = AppleEngine.locales(Settings.with { $0.languages = ["de", "pl", "en", "xx"] })
    #expect(l.map(\.language) == ["de", "en"])
    #expect(l.map { $0.locale.identifier } == ["de-DE", "en-US"])
  }

  @Test func noUsableLanguage() async throws {
    let s = Settings.with { $0.languages = ["pl", "nl"] }
    let status = await engine.status(s)
    #expect(!status.ok)
    #expect(status.detail == (SpeechTranscriber.isAvailable ? "Apple kann keine der gewählten Sprachen" : "Apple-Spracherkennung nicht verfügbar"))
    let dir = TempDir()
    await #expect(throws: EngineError("Apple kann keine der gewählten Sprachen")) { try await engine.transcribe(wav: try dir.wav(), settings: s, vocabulary: []) }
    await engine.prepare(s)
  }

  @Test(.enabled(if: SpeechTranscriber.isAvailable)) func statusNamesTheLanguages() async {
    let status = await engine.status(Settings.with { $0.languages = ["de", "en"] })
    #expect(status.detail.contains("Deutsch") || status.detail.contains("Englisch"), "\(status.detail)")
  }

  @Test(.tags(.integration), .enabled(if: Env.integration && SpeechTranscriber.isAvailable), .timeLimit(.minutes(5)))
  func transcribesRealSpeechInOneAndInSeveralLanguages() async throws {
    let dir = TempDir()
    let wav = try SpokenClip.say("Hallo, das ist ein Test der Spracherkennung.", voice: "Anna", in: dir)
    let one = try await engine.transcribe(wav: wav, settings: Settings(), vocabulary: ["Spracherkennung"])
    #expect(one.localizedCaseInsensitiveContains("test"), "\(one)")
    let several = try await engine.transcribe(wav: wav, settings: Settings.with { $0.languages = ["de", "en"] }, vocabulary: [])
    #expect(several.localizedCaseInsensitiveContains("test"), "\(several)")
  }
}

/// Real speech from macOS text-to-speech, converted to the 16 kHz mono WAV the engines read.
enum SpokenClip {
  static func say(_ text: String, voice: String, in dir: TempDir) throws -> URL {
    let aiff = dir.url.appendingPathComponent("say.aiff")
    let wav = dir.url.appendingPathComponent("say.wav")
    try run("/usr/bin/say", ["-v", voice, "-o", aiff.path, text])
    try run("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16@16000", "-c", "1", aiff.path, wav.path])
    return wav
  }

  static func run(_ tool: String, _ args: [String]) throws {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: tool)
    p.arguments = args
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { throw EngineError("\(tool) beendet mit \(p.terminationStatus)") }
  }
}

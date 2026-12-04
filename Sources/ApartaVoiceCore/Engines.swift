import AVFoundation
import Foundation
import Speech
import TranscribeCpp

// Every engine runs on this Mac. The app talks to all of them through one interface.
public protocol TranscriptionEngine: Sendable {
  var id: EngineID { get }
  func status(_ s: Settings) async -> EngineStatus
  func prepare(_ s: Settings) async
  func transcribe(wav: URL, settings s: Settings, vocabulary: [String]) async throws -> String
}

public struct EngineStatus: Sendable, Equatable {
  public var ok: Bool
  public var detail: String
  public init(ok: Bool, detail: String) {
    self.ok = ok
    self.detail = detail
  }
}

public struct EngineError: LocalizedError, Sendable {
  public let message: String
  public init(_ message: String) { self.message = message }
  public var errorDescription: String? { message }
}

/// Returns the result of `work`, or throws `message` after `seconds`.
/// Unlike a task group it never waits for work that ignores cancellation, such as a hung native model.
func withTimeout<T: Sendable>(_ seconds: Double, _ message: String, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
  let race = Race<T>()
  return try await withTaskCancellationHandler {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, Error>) in
      race.attach(continuation)
      race.add(Task {
        do { race.finish(.success(try await work())) } catch { race.finish(.failure(error)) }
      })
      race.add(Task {
        try? await Task.sleep(for: .seconds(seconds))
        race.finish(.failure(EngineError(message)))
      })
    }
  } onCancel: {
    race.finish(.failure(CancellationError()))
  }
}

/// Resumes the continuation once with whichever outcome comes first, then cancels the remaining tasks.
private final class Race<T: Sendable>: @unchecked Sendable {
  private let lock = NSLock()
  private var continuation: CheckedContinuation<T, Error>?
  private var outcome: Result<T, Error>?
  private var tasks: [Task<Void, Never>] = []

  func attach(_ c: CheckedContinuation<T, Error>) {
    lock.lock()
    if let outcome {
      lock.unlock()
      c.resume(with: outcome)
      return
    }
    continuation = c
    lock.unlock()
  }

  func add(_ task: Task<Void, Never>) {
    lock.lock()
    let done = outcome != nil
    if !done { tasks.append(task) }
    lock.unlock()
    if done { task.cancel() }
  }

  func finish(_ result: Result<T, Error>) {
    lock.lock()
    guard outcome == nil else {
      lock.unlock()
      return
    }
    outcome = result
    let c = continuation
    continuation = nil
    let running = tasks
    tasks = []
    lock.unlock()
    running.forEach { $0.cancel() }
    c?.resume(with: result)
  }
}

// MARK: Apple SpeechAnalyzer (default, in-process, no network)

public struct AppleEngine: TranscriptionEngine {
  public let id = EngineID.apple
  public init() {}

  /// Selected languages Apple has a model for, as (language, locale).
  static func locales(_ s: Settings) -> [(language: String, locale: Locale)] {
    s.languages.compactMap { id in Languages.named(id)?.apple.map { (id, Locale(identifier: $0)) } }
  }

  public func status(_ s: Settings) async -> EngineStatus {
    guard SpeechTranscriber.isAvailable else { return EngineStatus(ok: false, detail: "Apple-Spracherkennung nicht verfügbar") }
    let wanted = Self.locales(s)
    guard !wanted.isEmpty else { return EngineStatus(ok: false, detail: "Apple kann keine der gewählten Sprachen") }
    let installed = await SpeechTranscriber.installedLocales.map { $0.identifier(.bcp47) }
    let missing = wanted.filter { !installed.contains($0.locale.identifier(.bcp47)) }
    let names = Languages.summary(wanted.map(\.language))
    if missing.isEmpty { return EngineStatus(ok: true, detail: "Apple · \(names) · auf dem Gerät") }
    return EngineStatus(ok: false, detail: "Sprachpaket \(Languages.summary(missing.map(\.language))) wird beim ersten Diktat geladen")
  }

  public func prepare(_ s: Settings) async {
    for (_, locale) in Self.locales(s) {
      let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [])
      if let request = try? await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
        try? await request.downloadAndInstall()
      }
      // Warm the model so the first real dictation does not pay the load cost.
      let analyzer = SpeechAnalyzer(modules: [transcriber])
      try? await analyzer.prepareToAnalyze(in: await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]))
      await analyzer.cancelAndFinishNow()
    }
  }

  public func transcribe(wav: URL, settings s: Settings, vocabulary: [String]) async throws -> String {
    let locales = Self.locales(s)
    guard !locales.isEmpty else { throw EngineError("Apple kann keine der gewählten Sprachen") }
    return try await withTimeout(60, "Apple-Spracherkennung hat nicht rechtzeitig geantwortet") {
      if locales.count == 1 { return try await Self.run(locales[0].locale, wav: wav, vocabulary: vocabulary).text }
      // Apple cannot detect the language itself: transcribe with every selected model at once and keep the best fit.
      let results = try await withThrowingTaskGroup(of: (Int, String, Double?).self) { group in
        for (i, l) in locales.enumerated() {
          group.addTask {
            // One language failing (e.g. its model is still downloading) must not lose the dictation.
            guard let r = try? await Self.run(l.locale, wav: wav, vocabulary: vocabulary) else { return (i, "", nil) }
            return (i, r.text, r.confidence)
          }
        }
        var out = [(Int, String, Double?)]()
        for try await r in group { out.append(r) }
        return out.sorted { $0.0 < $1.0 }
      }
      let candidates = results.map { (language: locales[$0.0].language, text: $0.1, confidence: $0.2) }
      guard let best = Languages.pick(candidates) else { throw EngineError("Keine der gewählten Sprachen hat etwas erkannt") }
      return candidates[best].text
    }
  }

  static func run(_ locale: Locale, wav: URL, vocabulary: [String]) async throws -> (text: String, confidence: Double?) {
    let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.transcriptionConfidence])
    // Nil when the model is already installed; otherwise it is fetched once on first use.
    if let request = try? await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
      try await request.downloadAndInstall()
    }
    let analyzer = SpeechAnalyzer(modules: [transcriber])
    if !vocabulary.isEmpty {
      let context = AnalysisContext()
      context.contextualStrings[.general] = vocabulary
      try? await analyzer.setContext(context)
    }
    let file = try AVAudioFile(forReading: wav)
    async let collected: (text: String, sum: Double, count: Int) = transcriber.results.reduce(into: ("", 0, 0)) { acc, result in
      acc.text += String(result.text.characters)
      for run in result.text.runs {
        if let c = run[AttributeScopes.SpeechAttributes.ConfidenceAttribute.self] {
          acc.sum += c
          acc.count += 1
        }
      }
    }
    try await analyzer.start(inputAudioFile: file, finishAfterFile: true)
    let r = try await collected
    return (r.text.trimmingCharacters(in: .whitespacesAndNewlines), r.count > 0 ? r.sum / Double(r.count) : nil)
  }
}

// MARK: Parakeet (transcribe.cpp in-process, Metal)

public struct ParakeetEngine: TranscriptionEngine {
  public let id = EngineID.parakeet
  public init() {}

  /// Shorter clips go to Apple: on 1–4 s clips Parakeet often guesses the wrong language
  /// ("Allora", "We launch at …") while Apple stays on the selected one (own recordings, docs/recherche/MODELL-RECHERCHE.md).
  public static let minSeconds = 4.0

  /// Best model first. Pinned revision and sha256 come from Handy's catalog.
  public static let ultra = (
    file: "parakeet-ultra-Q8_0.gguf", repo: "handy-computer/parakeet-ultra-gguf",
    revision: "39eeb55181f0d354fd934f06e92fd8d5037fed8e",
    sha256: "007a59761e9258779f189df396b50d12b83bb5b79e66df4b955c230d2f2a0a59")
  static let candidates = [(ultra.file, ultra.repo), ("parakeet-tdt-0.6b-v3-Q8_0.gguf", "handy-computer/parakeet-tdt-0.6b-v3-gguf")]

  public static var modelsDirectory: URL { FileStore.defaultDirectory.appendingPathComponent("Models", isDirectory: true) }

  /// The model file in use: the one set in the settings, else our Models folder, else a copy Handy already downloaded.
  public static func modelPath(
    _ s: Settings, home: URL = FileManager.default.homeDirectoryForCurrentUser, models: URL = modelsDirectory
  ) -> String? {
    let fm = FileManager.default
    if !s.parakeetModel.isEmpty {
      let p = (s.parakeetModel as NSString).expandingTildeInPath
      return fm.fileExists(atPath: p) ? p : nil
    }
    let hub = home.appendingPathComponent(".cache/huggingface/hub")
    for (file, repo) in candidates {
      let own = models.appendingPathComponent(file).path
      if fm.fileExists(atPath: own) { return own }
      let snapshots = hub.appendingPathComponent("models--" + repo.replacingOccurrences(of: "/", with: "--") + "/snapshots")
      for rev in (try? fm.contentsOfDirectory(atPath: snapshots.path)) ?? [] {
        let p = snapshots.appendingPathComponent(rev).appendingPathComponent(file).path
        if fm.fileExists(atPath: p) { return p }
      }
    }
    return nil
  }

  public func status(_ s: Settings) async -> EngineStatus {
    guard let path = Self.modelPath(s) else { return EngineStatus(ok: false, detail: "Kein lokales Modell gefunden") }
    let file = (path as NSString).lastPathComponent
    return EngineStatus(ok: true, detail: "Lokal · \(ModelCatalog.file(file)?.name ?? file)")
  }

  public func prepare(_ s: Settings) async {
    if let path = Self.modelPath(s) { await ParakeetRuntime.shared.warm(path) }
  }

  /// Call before quitting (see `ParakeetRuntime.unload`).
  public static func shutdown() async { await ParakeetRuntime.shared.unload() }

  public func transcribe(wav: URL, settings s: Settings, vocabulary: [String]) async throws -> String {
    guard let path = Self.modelPath(s) else { throw EngineError("Kein lokales Modell gefunden") }
    let pcm = try Wav.read(wav)
    // Most local models take no vocabulary; the dictionary still applies in the pipeline afterwards.
    let languages = s.languages
    return try await withTimeout(60, "Das lokale Modell hat nicht rechtzeitig geantwortet") {
      try await ParakeetRuntime.shared.transcribe(pcm, path: path, languages: languages, vocabulary: vocabulary)
    }
  }
}

/// What a loaded model accepts, read once at load time.
struct LocalModelTraits: Sendable, Equatable {
  /// Language codes the model names; empty when it does not say.
  var languages: [String]
  var vocabulary: Bool

  /// Options for one run: a language hint only when exactly one language is chosen and the model
  /// knows it (Canary and Whisper otherwise guess or default to English), the dictionary only where
  /// the model takes one. Everything else stays at the model's defaults.
  func options(languages chosen: [String], vocabulary terms: [String]) -> RunOptions {
    var o = RunOptions()
    if chosen.count == 1, let lang = chosen.first, languages.contains(lang) { o.language = lang }
    if vocabulary, !terms.isEmpty { o.vocabulary = Array(terms.prefix(100)) }
    return o
  }
}

/// Keeps one local model loaded (Parakeet ≈ 1 GB) between dictations and frees it after 5 idle minutes, like Handy.
/// Any GGUF transcribe.cpp can read works here: Parakeet, Canary, Qwen3-ASR, Whisper and the rest of the catalog.
actor ParakeetRuntime {
  static let shared = ParakeetRuntime()
  private var loaded: (path: String, session: TranscribeCpp.Session, traits: LocalModelTraits)?
  private var unloadTask: Task<Void, Never>?

  func transcribe(_ pcm: [Float], path: String, languages: [String] = [], vocabulary: [String] = []) throws -> String {
    defer { scheduleUnload() }
    let (live, traits) = try load(path)
    return try live.run(pcm, options: traits.options(languages: languages, vocabulary: vocabulary)).text
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  func warm(_ path: String) {
    _ = try? load(path)
    scheduleUnload()
  }

  private func load(_ path: String) throws -> (TranscribeCpp.Session, LocalModelTraits) {
    if let loaded, loaded.path == path { return (loaded.session, loaded.traits) }
    loaded = nil
    let model = try TranscribeCpp.Model(path: path)
    let traits = LocalModelTraits(languages: (try? model.capabilities.languages) ?? [], vocabulary: model.supports(.vocabulary))
    let session = try model.session()
    loaded = (path, session, traits)
    return (session, traits)
  }

  private func scheduleUnload() {
    unloadTask?.cancel()
    unloadTask = Task {
      try? await Task.sleep(for: .seconds(300))
      if !Task.isCancelled { self.unload() }
    }
  }

  /// Frees the model now. Must run before the process exits: ggml's Metal teardown aborts while a model is still alive.
  func unload() {
    unloadTask?.cancel()
    loaded = nil
  }
}

// MARK: VoiceStudio (Parakeet via sherpa-onnx, loopback HTTP)

public struct VoiceStudioEngine: TranscriptionEngine {
  public let id = EngineID.voicestudio
  public init() {}

  // Only loopback hosts are accepted so audio can never be routed off the machine by a typo.
  static func baseURL(_ s: Settings) throws -> URL {
    guard let url = LocalHTTP.url(s.voicestudioURL) else { throw EngineError("VoiceStudio-Adresse muss localhost oder 127.0.0.1 sein") }
    return url
  }

  struct ModelList: Decodable {
    struct Model: Decodable { let id: String; let label: String; let installed: Bool }
    let models: [Model]
  }

  public func models(_ s: Settings) async -> [(id: String, label: String, installed: Bool)] {
    guard let base = try? Self.baseURL(s) else { return [] }
    var req = URLRequest(url: base.appendingPathComponent("dictation/models"))
    req.timeoutInterval = 2.5
    guard let (data, _) = try? await LocalHTTP.session.data(for: req), let list = try? JSONDecoder().decode(ModelList.self, from: data) else { return [] }
    return list.models.map { ($0.id, $0.label, $0.installed) }
  }

  /// VoiceStudio moves to the next thousand when its port is taken (3900, 4900, …).
  static let usualAddresses = (0...3).map { "http://localhost:\(3900 + $0 * 1000)" }

  /// Finds a running VoiceStudio without any setup: the saved address first, then the usual ones. Only ever asks this Mac.
  public func discover(_ s: Settings) async -> (url: String, models: [(id: String, label: String, installed: Bool)])? {
    await discover(s, addresses: Self.usualAddresses)
  }

  func discover(_ s: Settings, addresses: [String]) async -> (url: String, models: [(id: String, label: String, installed: Bool)])? {
    var probe = s
    for url in [s.voicestudioURL] + addresses.filter({ $0 != s.voicestudioURL }) {
      probe.voicestudioURL = url
      let list = await models(probe)
      if !list.isEmpty { return (url, list) }
    }
    return nil
  }

  /// The model to dictate with: the chosen one while it is installed, else the first installed one.
  public static func installedModel(current: String, in models: [(id: String, label: String, installed: Bool)]) -> String? {
    let installed = models.filter(\.installed)
    return installed.contains { $0.id == current } ? current : installed.first?.id
  }

  public func status(_ s: Settings) async -> EngineStatus {
    if (try? Self.baseURL(s)) == nil { return EngineStatus(ok: false, detail: "Nur lokale Adressen erlaubt") }
    let list = await models(s)
    if list.isEmpty { return EngineStatus(ok: false, detail: "VoiceStudio läuft nicht") }
    guard let m = list.first(where: { $0.id == s.voicestudioModel }) else { return EngineStatus(ok: false, detail: "Modell unbekannt") }
    return m.installed ? EngineStatus(ok: true, detail: "VoiceStudio · \(m.label)") : EngineStatus(ok: false, detail: "\(m.label) nicht installiert")
  }

  public func prepare(_ s: Settings) async {}

  public func transcribe(wav: URL, settings s: Settings, vocabulary: [String]) async throws -> String {
    let base = try Self.baseURL(s)
    let (boundary, body) = try Self.multipart(wav: wav, settings: s, vocabulary: vocabulary)
    var req = URLRequest(url: base.appendingPathComponent("v1/audio/transcriptions"))
    req.httpMethod = "POST"
    req.timeoutInterval = 90
    req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    let (data, response) = try await LocalHTTP.session.upload(for: req, from: body)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
      throw EngineError("VoiceStudio-Fehler \((response as? HTTPURLResponse)?.statusCode ?? 0)")
    }
    struct Out: Decodable { let text: String? }
    return (try JSONDecoder().decode(Out.self, from: data).text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// The OpenAI-style multipart upload VoiceStudio expects.
  static func multipart(wav: URL, settings s: Settings, vocabulary: [String]) throws -> (boundary: String, body: Data) {
    let boundary = "apa-\(UUID().uuidString)"
    var body = Data()
    func field(_ name: String, _ value: String) {
      body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".data(using: .utf8)!)
    }
    field("model", s.voicestudioModel)
    field("response_format", "json")
    // With several languages the model detects which one was spoken.
    if s.languages.count == 1 { field("language", s.languages[0]) }
    if !vocabulary.isEmpty { field("prompt", vocabulary.joined(separator: ", ")) }
    body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\nContent-Type: audio/wav\r\n\r\n".data(using: .utf8)!)
    body.append(try Data(contentsOf: wav))
    body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
    return (boundary, body)
  }
}

// MARK: whisper.cpp (local CLI)

public struct WhisperEngine: TranscriptionEngine {
  public let id = EngineID.whisper
  public init() {}

  static let binaries = ["~/.local/bin/whisper-cli", "/opt/homebrew/bin/whisper-cli", "/usr/local/bin/whisper-cli"]
  static let models = [
    "~/Library/Application Support/Aparta Voice/Models/ggml-large-v3-turbo.bin",
    "~/Library/Application Support/Aparta Voice/Models/ggml-small.bin",
    "~/Library/Application Support/Aparta Voice/Models/ggml-base.bin",
    "~/.local/src/whisper.cpp/models/ggml-large-v3-turbo.bin", "~/.local/src/whisper.cpp/models/ggml-small.bin",
    "~/.local/src/whisper.cpp/models/ggml-base.bin",
  ]

  static func expand(_ p: String) -> String { (p as NSString).expandingTildeInPath }

  public static func paths(_ s: Settings) -> (binary: String?, model: String?) { paths(s, binaries: binaries, models: models) }

  static func paths(_ s: Settings, binaries: [String], models: [String]) -> (binary: String?, model: String?) {
    let fm = FileManager.default
    let binary = s.whisperBinary.isEmpty ? binaries.map(expand).first(where: fm.isExecutableFile) : expand(s.whisperBinary)
    let model = s.whisperModel.isEmpty ? models.map(expand).first(where: fm.fileExists) : expand(s.whisperModel)
    return (binary, model)
  }

  public func status(_ s: Settings) async -> EngineStatus {
    let p = Self.paths(s)
    guard let binary = p.binary, FileManager.default.isExecutableFile(atPath: binary) else { return EngineStatus(ok: false, detail: "whisper-cli nicht gefunden") }
    guard let model = p.model, FileManager.default.fileExists(atPath: model) else { return EngineStatus(ok: false, detail: "Kein ggml-Modell gefunden") }
    return EngineStatus(ok: true, detail: "whisper.cpp · \((model as NSString).lastPathComponent)")
  }

  public func prepare(_ s: Settings) async {}

  public func transcribe(wav: URL, settings s: Settings, vocabulary: [String]) async throws -> String {
    let p = Self.paths(s)
    guard let binary = p.binary, let model = p.model else { throw EngineError("whisper.cpp ist nicht eingerichtet") }
    var args = ["-m", model, "-f", wav.path, "-nt", "-np", "-l", s.languages.count == 1 ? s.languages[0] : "auto"]
    if !vocabulary.isEmpty { args += ["--prompt", vocabulary.joined(separator: ", ")] }
    let arguments = args
    return try await withTimeout(120, "whisper.cpp hat nicht rechtzeitig geantwortet") {
      let proc = Process()
      proc.executableURL = URL(fileURLWithPath: binary)
      proc.arguments = arguments
      let out = Pipe()
      proc.standardOutput = out
      proc.standardError = FileHandle.nullDevice
      // On timeout the process is killed instead of being left running in the background.
      return try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
          do { try proc.run() } catch { return cont.resume(throwing: error) }
          // Read while it runs: output larger than the pipe buffer would otherwise block the process forever.
          DispatchQueue.global().async {
            let text = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            proc.waitUntilExit()
            if proc.terminationStatus != 0 { return cont.resume(throwing: EngineError("whisper.cpp beendet mit \(proc.terminationStatus)")) }
            cont.resume(returning: text.replacingOccurrences(of: "\\[[^\\]]*\\]", with: "", options: .regularExpression)
              .split(whereSeparator: { $0.isWhitespace }).joined(separator: " "))
          }
        }
      } onCancel: {
        if proc.isRunning { proc.terminate() }
      }
    }
  }
}

public enum Engines {
  public static let all: [EngineID: any TranscriptionEngine] = [
    .apple: AppleEngine(), .parakeet: ParakeetEngine(), .voicestudio: VoiceStudioEngine(), .whisper: WhisperEngine(),
  ]
  public static func engine(_ id: EngineID) -> any TranscriptionEngine { all[id] ?? AppleEngine() }

  /// The engine that actually runs a clip: Parakeet hands very short clips to Apple,
  /// but only when Apple has a model for every selected language (it has none for Polish, Dutch and others).
  public static func route(_ id: EngineID, seconds: Double, languages: [String] = ["de"]) -> EngineID {
    let appleKnowsAll = languages.allSatisfy { Languages.named($0)?.apple != nil }
    return id == .parakeet && seconds < ParakeetEngine.minSeconds && appleKnowsAll ? .apple : id
  }
}

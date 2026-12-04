import ApartaVoiceCore
import AppKit
import Observation

enum BarMode: Equatable {
  case idle
  case recording(handsFree: Bool, command: Bool)
  case processing(String)
  case message(String, error: Bool)
  case done(UUID)
}

// Hotkey → microphone → local engine → text pipeline → paste. One dictation at a time.
@MainActor
@Observable
final class DictationController {
  var mode: BarMode = .idle
  var levels: [Float] = Array(repeating: 0, count: 9)
  var startedAt = Date()
  /// Agent mode (agent key while recording): the model reads the dictation as content plus spoken instructions.
  var agent = false

  @ObservationIgnored let model: AppModel
  @ObservationIgnored let hotkeys = HotkeyMonitor()
  @ObservationIgnored let recorder = AudioRecorder()
  @ObservationIgnored let paster = Paster()
  @ObservationIgnored let watcher = CorrectionWatcher()
  @ObservationIgnored private var pressAt = Date.distantPast
  @ObservationIgnored private var lastTapAt = Date.distantPast
  @ObservationIgnored private var targetApp = FrontApp()
  /// Tap mode starts on release, so a modifier used for a shortcut (⌘C) never starts a dictation.
  @ObservationIgnored private var limitTask: Task<Void, Never>?
  @ObservationIgnored private var messageTask: Task<Void, Never>?
  @ObservationIgnored private var doneTask: Task<Void, Never>?
  /// While the pointer rests on the success pill, its quick actions stay open.
  var holdDone = false {
    didSet { if !holdDone, case let .done(id) = mode { scheduleIdle(after: 2.5, from: id) } }
  }

  static let maxSeconds: Double = 20 * 60

  init(model: AppModel) {
    self.model = model
    recorder.onLevel = { [weak self] level in self?.push(level) }
    hotkeys.onEvent = { [weak self] ev in self?.handle(ev) }
    watcher.onCorrections = { [weak self] found in self?.learn(found) }
  }

  func start() {
    hotkeys.trigger = model.settings.trigger
    hotkeys.triggerEnabled = !model.settings.pushToTalkOff
    hotkeys.handsFree = model.settings.handsFreeKey
    hotkeys.agentKey = model.settings.agentKey
    hotkeys.start()
  }

  var isRecording: Bool { if case .recording = mode { true } else { false } }

  private func push(_ level: Float) {
    levels.removeFirst()
    levels.append(level)
  }

  private func handle(_ ev: HotkeyEvent) {
    switch ev {
    case let .down(control, app):
      switch mode {
      case .recording(handsFree: true, _): finish()
      case .processing: break
      default:
        pressAt = Date()
        // A second press within 500 ms of a short tap locks hands-free mode.
        let doubleTap = Date().timeIntervalSince(lastTapAt) < 0.5
        begin(handsFree: doubleTap, command: control && !doubleTap, app: app)
      }
    case .up:
      guard case .recording(handsFree: false, _) = mode else { return }
      if Date().timeIntervalSince(pressAt) < 0.3 {
        lastTapAt = Date()
        cancel(silent: true)
      } else {
        finish()
      }
    case let .toggleHandsFree(app):
      switch mode {
      case .recording(handsFree: true, _): finish()
      case let .recording(false, command): mode = .recording(handsFree: true, command: command)
      case .processing: break
      default: begin(handsFree: true, command: false, app: app)
      }
    case .space:
      if case let .recording(false, command) = mode { mode = .recording(handsFree: true, command: command) }
    case .escape:
      if isRecording { cancel(silent: false) }
    case .interrupted:
      if case .recording(handsFree: false, _) = mode { cancel(silent: true) }
    case .agent:
      guard case .recording(_, command: false) = mode else { return }
      agent.toggle()
      if model.settings.sounds { NSSound(named: agent ? "Morse" : "Bottle")?.play() }
    case let .transform(slot, app):
      // Only from idle: starting a transform while recording would leave the microphone running.
      guard case .idle = mode, model.settings.transformsEnabled, let t = model.data.transforms.first(where: { $0.slot == slot })
      else { return }
      Task { await applyTransformToSelection(t, app: app) }
    }
  }

  // MARK: Recording

  func begin(handsFree: Bool, command: Bool, app: FrontApp = .current()) {
    guard !isRecording else { return }
    switch AudioRecorder.permission {
    case .authorized:
      break
    case .notDetermined:
      show("Bitte Mikrofon erlauben", error: false)
      Task {
        // Start right away once the user allows access in the system dialog.
        if await AudioRecorder.requestPermission() { begin(handsFree: true, command: command, app: app) } else { show("Mikrofon-Zugriff fehlt · Einstellungen → Datenschutz", error: true) }
      }
      return
    default:
      show("Mikrofon-Zugriff fehlt · Einstellungen → Datenschutz", error: true)
      return
    }
    if command && !model.settings.transformsEnabled {
      show("Befehlsmodus: Transforms in den Einstellungen aktivieren", error: true)
      return
    }
    targetApp = app
    watcher.finish()
    do {
      try recorder.start(microphoneUID: model.settings.microphoneUID)
    } catch {
      show(error.localizedDescription, error: true)
      return
    }
    startedAt = Date()
    agent = false
    levels = Array(repeating: 0, count: levels.count)
    mode = .recording(handsFree: handsFree, command: command)
    hotkeys.recording = true
    if model.settings.sounds { NSSound(named: "Purr")?.play() }
    limitTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(Self.maxSeconds - 60))
      guard !Task.isCancelled else { return }
      self?.playLimitWarning()
      try? await Task.sleep(for: .seconds(60))
      guard !Task.isCancelled else { return }
      self?.finish()
    }
  }

  /// One minute before the recording limit: a sound only, so the user can finish the sentence.
  private func playLimitWarning() {
    NSSound(named: "Purr")?.play()
  }

  func toggleHandsFree() {
    if isRecording { finish() } else { begin(handsFree: true, command: false) }
  }

  func cancel(silent: Bool) {
    limitTask?.cancel()
    _ = recorder.stop()
    hotkeys.recording = false
    agent = false
    mode = .idle
    if !silent, model.settings.sounds { NSSound(named: "Bottle")?.play() }
  }

  func finish() {
    guard case let .recording(_, command) = mode else { return }
    limitTask?.cancel()
    let samples = recorder.stop()
    hotkeys.recording = false
    let duration = Double(samples.count) / Double(Wav.sampleRate)
    if model.settings.sounds { NSSound(named: "Pop")?.play() }
    if duration < 0.35 || Wav.rms(samples[...]) < 0.002 {
      agent = false
      show("Nichts gehört", error: false)
      return
    }
    mode = .processing(command ? "Befehl wird ausgeführt" : "Transkribiere")
    let app = targetApp
    let agent = agent
    Task {
      await process(samples: samples, duration: duration, app: app, command: command, agent: agent)
      self.agent = false
    }
  }

  // MARK: Processing

  private func process(samples: [Float], duration: Double, app: FrontApp, command: Bool, agent: Bool) async {
    let s = model.settings
    var t = Transcript()
    t.durationMs = Int(duration * 1000)
    t.appName = app.name
    t.appBundleID = app.bundleID
    t.category = Pipeline.categorize(bundleID: app.bundleID)
    // Audio is written before transcription so a failed run can be retried from the history.
    let fileName = "\(t.id.uuidString).wav"
    let wav = model.audioURL(fileName)
    do {
      try Wav.write(samples, to: wav)
      t.audioFile = fileName
    } catch {
      return finishWithError(t, "Audio konnte nicht gespeichert werden")
    }
    let vocabulary = model.data.dictionary.map(\.term)
    let raw: String
    do {
      (raw, t.engine) = try await transcribeWithFallback(wav: wav, seconds: duration, settings: s, vocabulary: vocabulary)
    } catch {
      return finishWithError(t, error.localizedDescription)
    }
    t.rawText = raw
    guard !raw.isEmpty else {
      t.status = .empty
      model.add(t)
      dropAudioIfNeeded(t)
      return show("Nichts erkannt", error: false)
    }

    var output: String
    var agentError: String?
    if command {
      mode = .processing("Befehl wird ausgeführt")
      let selection = await paster.copySelection()
      do {
        output = selection.isEmpty
          ? try await LLM.run(s, instruction: "Erledige diese Aufgabe und gib nur das Ergebnis aus.", text: raw)
          : try await LLM.run(s, instruction: "Wende diese Anweisung auf den Text an: \(raw)", text: selection)
        t.transform = "Befehl"
      } catch {
        return finishWithError(t, error.localizedDescription)
      }
    } else {
      let result = Pipeline.run(raw: raw, dictionary: model.data.dictionary, snippets: model.data.snippets, cleanup: s.cleanup, style: s.styles[t.category] ?? .formal)
      output = result.text
      t.fixes = result.fixes
      bumpUses(result.usedDictionary, result.usedSnippets)
      if agent {
        // On failure the rule-based text is still inserted, and the pill says why the agent did not run.
        mode = .processing("Agent")
        do {
          output = try await LLM.agent(s, text: output, vocabulary: model.data.dictionary.map(\.term))
          t.transform = "Agent"
        } catch {
          agentError = error.localizedDescription
        }
      }
      // Smart cleanup on the local language model; on any failure the rule-based text is used.
      if !agent, result.usedSnippets.isEmpty, s.smartCleanup != .off, output.count > 12 {
        mode = .processing("Verfeinere")
        if let smart = try? await LLM.smartClean(s, text: output, vocabulary: model.data.dictionary.map(\.term)) {
          output = Pipeline.applyStyle(Pipeline.applyDictionary(smart, model.data.dictionary).text, s.styles[t.category] ?? .formal)
        }
      }
      if !agent, s.transformsEnabled, s.autoTransform, let tr = model.data.transforms.first(where: { $0.id == s.autoTransformID }), result.usedSnippets.isEmpty {
        mode = .processing(tr.name)
        if let out = try? await LLM.run(s, instruction: tr.prompt, text: output) {
          output = out
          t.transform = tr.name
        }
      }
    }
    t.finalText = output
    t.words = Pipeline.countWords(output)
    if s.languages.count > 1 { t.language = Languages.detect(output, among: s.languages) }
    model.add(t)
    dropAudioIfNeeded(t)
    if await paster.paste(output, keepOnClipboard: model.settings.keepOnClipboard, target: app.bundleID) {
      if let agentError { return show("Agent: \(agentError)", error: true) }
      showDone(t.id)
      if s.autoLearn, !command, !agent { watcher.watch(inserted: output) }
    } else {
      show("In Zwischenablage · ⌘V zum Einfügen", error: false)
    }
  }

  private func transcribeWithFallback(wav: URL, seconds: Double, settings s: Settings, vocabulary: [String]) async throws -> (String, EngineID) {
    let engine = Engines.route(s.engine, seconds: seconds, languages: s.languages)
    do {
      return (try await Engines.engine(engine).transcribe(wav: wav, settings: s, vocabulary: vocabulary), engine)
    } catch where engine != .apple {
      // An optional engine is down: fall back to the on-device Apple engine instead of losing the dictation.
      return (try await AppleEngine().transcribe(wav: wav, settings: s, vocabulary: vocabulary), .apple)
    }
  }

  private func bumpUses(_ dict: Set<UUID>, _ snippets: Set<UUID>) {
    for i in model.data.dictionary.indices where dict.contains(model.data.dictionary[i].id) { model.data.dictionary[i].uses += 1 }
    for i in model.data.snippets.indices where snippets.contains(model.data.snippets[i].id) { model.data.snippets[i].uses += 1 }
  }

  private func dropAudioIfNeeded(_ t: Transcript) {
    guard !model.settings.saveAudio, let f = t.audioFile else { return }
    try? FileManager.default.removeItem(at: model.audioURL(f))
    var copy = t
    copy.audioFile = nil
    model.update(copy)
  }

  private func finishWithError(_ t: Transcript, _ message: String) {
    var t = t
    t.status = .error
    t.error = message
    model.add(t)
    show(message, error: true)
  }

  /// Re-runs a stored recording through the current engine and pipeline (from the history).
  func retry(_ old: Transcript) async {
    guard let f = old.audioFile else { return }
    let s = model.settings
    do {
      let (raw, engine) = try await transcribeWithFallback(wav: model.audioURL(f), seconds: Double(old.durationMs) / 1000, settings: s, vocabulary: model.data.dictionary.map(\.term))
      let r = Pipeline.run(raw: raw, dictionary: model.data.dictionary, snippets: model.data.snippets, cleanup: s.cleanup, style: s.styles[old.category] ?? .formal)
      var t = old
      t.rawText = raw
      t.finalText = r.text
      t.words = Pipeline.countWords(r.text)
      t.fixes = r.fixes
      t.engine = engine
      t.status = raw.isEmpty ? .empty : .ok
      t.error = nil
      model.update(t)
    } catch {
      show(error.localizedDescription, error: true)
    }
  }

  func applyTransformToSelection(_ tr: Transform, app: FrontApp) async {
    mode = .processing(tr.name)
    let selection = await paster.copySelection()
    guard !selection.isEmpty else { return show("Kein Text markiert", error: false) }
    do {
      let out = try await LLM.run(model.settings, instruction: tr.prompt, text: selection)
      if await paster.paste(out, keepOnClipboard: model.settings.keepOnClipboard, target: app.bundleID) { mode = .idle } else { show("In Zwischenablage · ⌘V zum Einfügen", error: false) }
    } catch {
      show(error.localizedDescription, error: true)
    }
  }

  /// Corrections the user made after an insert; repeated ones become dictionary entries.
  private func learn(_ found: [Learning.Correction]) {
    var counts = model.data.learnCounts ?? [:]
    let learned = Learning.record(found, counts: &counts, dictionary: &model.data.dictionary)
    model.data.learnCounts = counts
    model.save()
    if let e = learned.first, mode == .idle { show("Gelernt: \(e.from ?? "") → \(e.term)", error: false) }
  }

  func showDone(_ id: UUID) {
    mode = .done(id)
    scheduleIdle(after: 4.5, from: id)
  }

  private func scheduleIdle(after seconds: Double, from id: UUID) {
    doneTask?.cancel()
    doneTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(seconds))
      guard !Task.isCancelled, let self, !self.holdDone, self.mode == .done(id) else { return }
      self.mode = .idle
    }
  }

  /// Rewrites the dictation that was just inserted (Polish, Enhance, Correct) and swaps it in place.
  func refine(_ transformID: String, transcript id: UUID) async {
    guard let tr = model.data.transforms.first(where: { $0.id == transformID }),
      var t = model.data.transcripts.first(where: { $0.id == id })
    else { return }
    doneTask?.cancel()
    holdDone = false
    mode = .processing(tr.name)
    watcher.cancel()
    do {
      let out = try await LLM.run(model.settings, instruction: tr.prompt, text: t.finalText)
      // ⌘Z in another app would undo something unrelated there.
      guard Paster.isFrontmost(t.appBundleID) else {
        _ = await paster.paste(out, keepOnClipboard: true, target: t.appBundleID)
        return show("In Zwischenablage · ⌘V zum Einfügen", error: false)
      }
      await paster.undoLastPaste()
      guard await paster.paste(out, keepOnClipboard: model.settings.keepOnClipboard, target: t.appBundleID) else { return show("In Zwischenablage · ⌘V zum Einfügen", error: false) }
      t.finalText = out
      t.words = Pipeline.countWords(out)
      t.transform = tr.name
      model.update(t)
      showDone(id)
    } catch {
      show(error.localizedDescription, error: true)
    }
  }

  func pasteLast() {
    guard let text = model.lastText else { return }
    Task { _ = await paster.paste(text, keepOnClipboard: model.settings.keepOnClipboard) }
  }

  func show(_ text: String, error: Bool) {
    mode = .message(text, error: error)
    messageTask?.cancel()
    messageTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(error ? 3.5 : 2.2))
      guard !Task.isCancelled, let self, case .message = self.mode else { return }
      self.mode = .idle
    }
  }
}

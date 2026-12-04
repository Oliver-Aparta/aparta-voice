import ApartaVoiceCore
import AppKit
import Observation
import ServiceManagement
import os

private let log = Logger(subsystem: "github.oliver-aparta.aparta-voice", category: "store")

enum Page: String, CaseIterable, Identifiable {
  case home, history, insights, dictionary, snippets, style, models, transforms, notes
  var id: String { rawValue }
  var title: String {
    switch self {
    case .home: "Diktat"
    case .history: "Verlauf"
    case .insights: "Statistiken"
    case .dictionary: "Wörterbuch"
    case .snippets: "Snippets"
    case .style: "Stil"
    case .models: "Modelle"
    case .transforms: "Transforms"
    case .notes: "Notizen"
    }
  }
  var icon: String {
    switch self {
    case .home: "mic"
    case .history: "clock.arrow.circlepath"
    case .insights: "chart.bar"
    case .dictionary: "book.closed"
    case .snippets: "scissors"
    case .style: "textformat"
    case .models: "cpu"
    case .transforms: "arrow.triangle.2.circlepath"
    case .notes: "note.text"
    }
  }
}

enum SettingsSection: String, CaseIterable, Identifiable {
  case general, system, privacy, legal, developer
  var id: String { rawValue }
  var title: String {
    switch self {
    case .general: "Allgemein"
    case .system: "System"
    case .privacy: "Datenschutz"
    case .legal: "Rechtliches"
    case .developer: "Entwickler"
    }
  }
  var icon: String {
    switch self {
    case .general: "slider.horizontal.3"
    case .system: "laptopcomputer"
    case .privacy: "lock.shield"
    case .legal: "doc.text"
    case .developer: "hammer"
    }
  }
}

// Single source of truth for the UI. Persists through FileStore with a short debounce.
@MainActor
@Observable
final class AppModel {
  var data: StoreData
  var page: Page = .home
  var settingsOpen = false
  /// The first dictation in the setup arrived (not saved; only changes the last button).
  var onboardingTried = false
  var settingsSection: SettingsSection = .general
  var engineStatus = EngineStatus(ok: false, detail: "Prüfe …")
  var llmStatus = EngineStatus(ok: false, detail: "Prüfe …")
  var accessibilityTrusted = HotkeyMonitor.trusted
  var microphoneAllowed = AudioRecorder.permission == .authorized
  var hotkeyRunning = false
  var microphones: [Microphone] = []
  let downloads = ModelDownloader()

  let store: FileStore
  @ObservationIgnored private var saveTask: Task<Void, Never>?

  init() {
    store = FileStore(directory: FileStore.defaultDirectory)
    data = store.load()
    data.settings.llmKey = Keychain.get("llm")
    // Built-in transforms added in later versions appear for existing users too.
    for t in Transform.defaults where !data.transforms.contains(where: { $0.id == t.id }) { data.transforms.append(t) }
    applyRetention()
    store.removeOrphanAudio(keeping: Set(data.transcripts.compactMap(\.audioFile)))
  }

  var settings: Settings {
    get { data.settings }
    set {
      let keyChanged = newValue.llmKey != data.settings.llmKey
      data.settings = newValue
      if keyChanged, !Keychain.set("llm", newValue.llmKey) { log.error("Keychain refused to store the LLM key") }
      save()
    }
  }

  func save() {
    saveTask?.cancel()
    saveTask = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(200))
      guard let self, !Task.isCancelled else { return }
      self.write()
    }
  }

  func flush() {
    saveTask?.cancel()
    write()
  }

  /// A failed write (full disk, missing rights) is logged instead of silently dropped.
  private func write() {
    do { try store.save(data) } catch { log.error("Saving the store failed: \(error.localizedDescription, privacy: .public)") }
  }

  /// What still keeps dictation from working, nil when ready.
  var setupBlocker: String? { Onboarding.blocker(microphone: microphoneAllowed, accessibility: accessibilityTrusted, engine: engineStatus) }

  /// Writes only what changed: every write to an observed property redraws the views that read it,
  /// so a periodic check that rewrites equal values redraws the hub for nothing.
  func refreshStatus() async {
    setIfChanged(\.accessibilityTrusted, HotkeyMonitor.trusted)
    setIfChanged(\.microphoneAllowed, AudioRecorder.permission == .authorized)
    setIfChanged(\.microphones, AudioRecorder.microphones())
    let s = settings
    setIfChanged(\.engineStatus, await Engines.engine(s.engine).status(s))
    setIfChanged(\.llmStatus, await LLM.status(s))
  }

  private func setIfChanged<T: Equatable>(_ key: ReferenceWritableKeyPath<AppModel, T>, _ value: T) {
    if self[keyPath: key] != value { self[keyPath: key] = value }
  }

  // MARK: Transcripts

  func add(_ t: Transcript) {
    data.transcripts.insert(t, at: 0)
    applyRetention()
    save()
  }

  /// Deletes dictations and recordings past the retention period. Runs at launch, after each
  /// dictation and when the period changes, so a long-running app keeps the promise too.
  func applyRetention() {
    let files = data.pruneHistory()
    guard !files.isEmpty else { return }
    for f in files { try? FileManager.default.removeItem(at: audioURL(f)) }
    save()
  }

  func update(_ t: Transcript) {
    guard let i = data.transcripts.firstIndex(where: { $0.id == t.id }) else { return }
    data.transcripts[i] = t
    save()
  }

  func delete(_ t: Transcript) {
    if let f = t.audioFile { try? FileManager.default.removeItem(at: audioURL(f)) }
    data.transcripts.removeAll { $0.id == t.id }
    save()
  }

  func deleteAllHistory() {
    for t in data.transcripts { if let f = t.audioFile { try? FileManager.default.removeItem(at: audioURL(f)) } }
    data.transcripts.removeAll()
    save()
  }

  func audioURL(_ name: String) -> URL { store.audioDirectory.appendingPathComponent(name) }

  var lastText: String? { data.transcripts.first(where: { $0.status == .ok && !$0.finalText.isEmpty })?.finalText }

  // MARK: Stats

  var okTranscripts: [Transcript] { data.transcripts.filter { $0.status == .ok } }
  var totalWords: Int { okTranscripts.reduce(0) { $0 + $1.words } }

  /// Minutes saved against typing at 40 WpM.
  var minutesSaved: Int {
    let spoken = Double(okTranscripts.reduce(0) { $0 + $1.durationMs }) / 60_000
    return max(0, Int((Double(totalWords) / 40 - spoken).rounded()))
  }

  var wordsPerMinute: Int {
    let ms = okTranscripts.reduce(0) { $0 + $1.durationMs }
    return ms > 3000 ? Int(Double(totalWords) / (Double(ms) / 60_000)) : 0
  }

  var activeDays: Set<Date> {
    Set(okTranscripts.map { Calendar.current.startOfDay(for: $0.createdAt) })
  }

  func streak(from days: Set<Date>) -> Int {
    var day = Calendar.current.startOfDay(for: Date())
    if !days.contains(day) { day = Calendar.current.date(byAdding: .day, value: -1, to: day)! }
    var n = 0
    while days.contains(day) {
      n += 1
      day = Calendar.current.date(byAdding: .day, value: -1, to: day)!
    }
    return n
  }

  var currentStreak: Int { streak(from: activeDays) }

  var longestStreak: Int {
    let sorted = activeDays.sorted()
    var best = 0, run = 0
    var prev: Date?
    for d in sorted {
      if let p = prev, Calendar.current.dateComponents([.day], from: p, to: d).day == 1 { run += 1 } else { run = 1 }
      best = max(best, run)
      prev = d
    }
    return best
  }

  // MARK: System

  func applySystemSettings() {
    NSApp.setActivationPolicy(settings.showInDock ? .regular : .accessory)
    let service = SMAppService.mainApp
    if settings.launchAtLogin, service.status != .enabled { try? service.register() }
    if !settings.launchAtLogin, service.status == .enabled { try? service.unregister() }
  }
}

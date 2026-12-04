import ApartaVoiceCore
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

// One page for everything a normal user decides about models. Addresses and paths live in Einstellungen → Entwickler.
struct ModelsView: View {
  @Bindable var model: AppModel
  @State private var voiceStudio: (url: String, models: [(id: String, label: String, installed: Bool)])?
  @State private var statuses: [EngineID: EngineStatus] = [:]
  @State private var confirmDelete: LocalFile?
  @State private var query = ""
  @State private var showAll = false
  @State private var linkText = ""
  @State private var addingLink = false

  private var downloads: ModelDownloader { model.downloads }
  private var engine: EngineID { model.settings.engine }

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      PageHeader(title: "Modelle")
      VStack(alignment: .leading, spacing: 10) {
        heading("Spracherkennung")
        apple
        localModels
        // Appears by itself once VoiceStudio runs on this Mac, so nobody has to enter an address.
        if voiceStudio != nil || engine == .voicestudio { voiceStudioCard }
        if engine == .whisper { whisperCard }
        if let err = downloads.error { Text(err).font(.system(size: 12)).foregroundStyle(Brand.danger) }
      }
      VStack(alignment: .leading, spacing: 10) {
        heading("Text verbessern")
        textModel
      }
      Button("Eigene Server und Pfade: Einstellungen → Entwickler") {
        model.settingsSection = .developer
        model.settingsOpen = true
      }
      .buttonStyle(.link)
      .font(.system(size: 12))
      .foregroundStyle(Brand.faint)
    }
    .task {
      while !Task.isCancelled {
        await reload()
        try? await Task.sleep(for: .seconds(Polling.modelsSeconds))
      }
    }
    .confirmationDialog(
      "\(confirmDelete?.title ?? "Modell") löschen?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }),
      presenting: confirmDelete
    ) { file in
      Button("\(file.size) freigeben", role: .destructive) {
        Task {
          await downloads.delete(file.name)
          if model.settings.parakeetModel == downloads.path(file.name).path { model.settings.parakeetModel = "" }
          if engine == .parakeet, ParakeetEngine.modelPath(model.settings) == nil { model.settings.engine = .apple }
          await reload()
        }
      }
    } message: { _ in
      Text("Du kannst das Modell jederzeit wieder laden.")
    }
    .sheet(isPresented: $addingLink) { linkSheet }
  }

  private func heading(_ title: String) -> some View {
    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Brand.ink)
  }

  private func reload() async {
    let s = model.settings
    let found = await VoiceStudioEngine().discover(s)
    voiceStudio = found
    // VoiceStudio can come back on another port; follow it instead of losing the engine.
    if engine == .voicestudio, let found, found.url != s.voicestudioURL { model.settings.voicestudioURL = found.url }
    for id in EngineID.allCases { statuses[id] = await Engines.engine(id).status(model.settings) }
    await model.refreshStatus()
  }

  private func use(_ id: EngineID) {
    downloads.error = nil
    model.settings.engine = id
    Task {
      await Engines.engine(id).prepare(model.settings)
      await reload()
    }
  }

  /// The problem of the engine in use, if any. Dictation keeps working through Apple meanwhile.
  private func problem(_ id: EngineID) -> String? {
    guard engine == id, let status = statuses[id], !status.ok else { return nil }
    return id == .apple ? status.detail : "\(status.detail). Bis dahin übernimmt Apple."
  }

  // MARK: Cards

  private var apple: some View {
    let missing = model.settings.languages.filter { Languages.named($0)?.apple == nil }
    return ModelCard(
      title: "Apple", detail: "Am schnellsten, in macOS eingebaut, kein Download",
      active: engine == .apple,
      problem: missing.isEmpty ? problem(.apple) : "\(Languages.summary(missing)) geht nur mit einem lokalen Modell."
    ) {
      if engine != .apple { Button("Verwenden") { use(.apple) }.buttonStyle(.brand) }
    }
  }

  // MARK: Local models (transcribe.cpp)

  /// A model file in our Models folder, from the catalog or added by the user.
  struct LocalFile: Identifiable {
    let name: String
    let title: String
    let size: String
    var id: String { name }
  }

  private var activeFile: String? { engine == .parakeet ? ParakeetEngine.modelPath(model.settings).map { ($0 as NSString).lastPathComponent } : nil }
  private var memoryGB: Int { Int(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) }

  private var localModels: some View {
    let langs = model.settings.languages
    let suggestion = ModelCatalog.recommended(for: langs, memoryGB: memoryGB)
    let list = ModelCatalog.filter(query: query, languages: langs, everything: showAll)
    let shown = query.isEmpty && !showAll ? list.filter { $0.tier == .recommended } : list
    let own = downloads.ownFiles()
    return VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        TextField("Modelle suchen", text: $query).brandField().frame(maxWidth: 260)
        Toggle("Alle Modelle", isOn: $showAll).toggleStyle(.switch).controlSize(.small)
        Spacer()
        Menu("Eigenes Modell") {
          Button("GGUF-Datei auswählen …") { importFile() }
          Button("Link von Hugging Face …") { addingLink = true }
        }
        .fixedSize()
      }
      Text(showAll ? "Alle \(list.count) Modelle. Ausgegraut: für diesen Mac zu groß." : "Empfohlen für \(Languages.summary(langs)). „Alle Modelle“ zeigt \(ModelCatalog.all.count) zur Auswahl.")
        .font(.system(size: 12)).foregroundStyle(Brand.faint)
      ForEach(shown) { m in catalogCard(m, recommended: m.id == suggestion?.id) }
      if shown.isEmpty { Text("Kein Modell passt zur Suche.").font(.system(size: 12)).foregroundStyle(Brand.muted) }
      ForEach(own) { f in ownCard(f) }
    }
  }

  private func catalogCard(_ m: CatalogModel, recommended: Bool) -> some View {
    let installed = downloads.isInstalled(m.file)
    let tooBig = m.minMemoryGB > max(memoryGB, 8)
    let missing = model.settings.languages.filter { !m.supports($0) }
    var detail = "\(m.summary) \(m.languageText) · \(m.sizeText) · \(m.license)"
    if !missing.isEmpty { detail += " · ohne \(Languages.summary(missing))" }
    return ModelCard(
      title: m.name, detail: detail, active: activeFile == m.file, recommended: recommended,
      problem: activeFile == m.file ? problem(.parakeet) : (tooBig ? "Braucht etwa \(m.minMemoryGB) GB Arbeitsspeicher." : nil)
    ) {
      if let p = downloads.progress[m.file] {
        ProgressView(value: p).frame(width: 110)
        Button("Abbrechen") { downloads.cancel(m.file) }.buttonStyle(.brand)
      } else if installed {
        Button { confirmDelete = LocalFile(name: m.file, title: m.name, size: m.sizeText) } label: { Image(systemName: "trash") }
          .buttonStyle(.brand).accessibilityLabel("\(m.name) löschen")
        if activeFile != m.file { Button("Verwenden") { select(m.file) }.buttonStyle(.brand) }
      } else {
        Button { load(.catalog(m)) } label: { Label("Laden · \(m.sizeText)", systemImage: "arrow.down.circle") }
          .buttonStyle(recommended ? .brandPrimary : .brand)
      }
    }
    .opacity(tooBig && !installed ? 0.55 : 1)
  }

  private func ownCard(_ f: LocalFile) -> some View {
    ModelCard(
      title: f.title, detail: "Eigenes Modell · \(f.size) · nicht von Aparta Voice geprüft", active: activeFile == f.name,
      problem: activeFile == f.name ? problem(.parakeet) : nil
    ) {
      Button { confirmDelete = f } label: { Image(systemName: "trash") }.buttonStyle(.brand).accessibilityLabel("\(f.title) löschen")
      if activeFile != f.name { Button("Verwenden") { select(f.name) }.buttonStyle(.brand) }
    }
  }

  private var linkSheet: some View {
    let link = ModelCatalog.parseLink(linkText)
    return VStack(alignment: .leading, spacing: 12) {
      Text("Modell von Hugging Face laden").font(.system(size: 15, weight: .semibold))
      Text("Link zu einer GGUF-Datei, die transcribe.cpp lesen kann, z. B. https://huggingface.co/<name>/<modell>/blob/main/<datei>.gguf. Prüfe die Lizenz des Modells selbst.")
        .font(.system(size: 12)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
      TextField("https://huggingface.co/…", text: $linkText).brandField()
      if !linkText.isEmpty && link == nil {
        Text("Nur Links auf .gguf-Dateien bei huggingface.co.").font(.system(size: 12)).foregroundStyle(Brand.orange)
      }
      HStack {
        Spacer()
        Button("Abbrechen") { addingLink = false }.buttonStyle(.brand)
        Button("Laden") {
          // A link to a catalog file still gets the catalog's pinned checksum.
          if let link { load(ModelCatalog.file((link.file as NSString).lastPathComponent).map { ModelDownloader.Source.catalog($0) } ?? .link(link)) }
          addingLink = false
          linkText = ""
        }
        .buttonStyle(.brandPrimary).disabled(link == nil)
      }
    }
    .padding(20)
    .frame(width: 460)
  }

  private func select(_ file: String) {
    model.settings.parakeetModel = file == ParakeetEngine.ultra.file ? "" : downloads.path(file).path
    use(.parakeet)
  }

  private func load(_ source: ModelDownloader.Source) {
    Task {
      guard await downloads.fetch(source) else { return }
      select(source.file)
    }
  }

  private func importFile() {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = false
    panel.allowedContentTypes = [.data]
    panel.message = "GGUF-Modell auswählen. Die Datei wird in den Modellordner von Aparta Voice kopiert."
    guard panel.runModal() == .OK, let url = panel.url else { return }
    guard url.pathExtension.lowercased() == "gguf" else {
      downloads.error = "Nur GGUF-Dateien gehen. Andere Formate kann transcribe.cpp nicht lesen."
      return
    }
    Task {
      guard await downloads.importFile(url) else { return }
      select(url.lastPathComponent)
    }
  }

  private var voiceStudioCard: some View {
    let found = voiceStudio
    let installed = found.flatMap { VoiceStudioEngine.installedModel(current: model.settings.voicestudioModel, in: $0.models) }
    let detail =
      found == nil ? "Nicht gestartet"
      : installed == nil ? "Gefunden, aber noch kein Diktatmodell in VoiceStudio installiert" : "Auf diesem Mac gefunden, keine Einrichtung nötig"
    return ModelCard(title: "VoiceStudio", detail: detail, active: engine == .voicestudio, problem: problem(.voicestudio)) {
      if engine != .voicestudio, let found, let installed {
        Button("Verwenden") {
          model.settings.voicestudioURL = found.url
          model.settings.voicestudioModel = installed
          use(.voicestudio)
        }
        .buttonStyle(.brand)
      }
    }
  }

  private var whisperCard: some View {
    ModelCard(title: "whisper.cpp", detail: "Eingerichtet unter Einstellungen → Entwickler", active: true, problem: problem(.whisper)) {}
  }

  private var textModel: some View {
    let own = !model.settings.llmModel.isEmpty
    return ModelCard(
      title: own ? model.settings.llmModel : "Apple Intelligence",
      detail: own ? "Eigenes Modell aus Einstellungen → Entwickler" : "Für Agent-Modus, Bereinigung und Transforms"
    ) {
      if model.llmStatus.ok {
        Label("Bereit", systemImage: "checkmark").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Brand.success)
      } else {
        Text(model.llmStatus.detail).font(.system(size: 12)).foregroundStyle(Brand.orange)
      }
    }
  }
}

private struct ModelCard<Action: View>: View {
  let title: String
  let detail: String
  var active = false
  var recommended = false
  var problem: String?
  @ViewBuilder var action: Action

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 8) {
          Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Brand.ink)
          if active {
            badge("Aktiv", Brand.ink)
          } else if recommended {
            badge("Empfohlen", Brand.success)
          }
        }
        Text(detail).font(.system(size: 12)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
        if let problem { Text(problem).font(.system(size: 12)).foregroundStyle(Brand.orange).fixedSize(horizontal: false, vertical: true) }
      }
      Spacer(minLength: 12)
      action
    }
    .padding(.horizontal, 16)
    .frame(minHeight: 62)
    .padding(.vertical, 4)
    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Brand.ink.opacity(active ? 0.06 : 0.035)))
    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(active ? Brand.ink.opacity(0.6) : .clear))
  }

  private func badge(_ text: String, _ color: Color) -> some View {
    Text(text)
      .font(.system(size: 11, weight: .medium))
      .foregroundStyle(color)
      .padding(.horizontal, 8)
      .frame(height: 20)
      .background(Capsule().fill(color.opacity(0.12)))
  }
}

// Downloads model files with a pinned revision and checksum. Lives on the AppModel, so a download survives leaving the page.
@MainActor
@Observable
final class ModelDownloader {
  /// What to download: a catalog entry (pinned and checked) or a link the user pasted (pinned to what they linked, not checked).
  /// whisper.cpp files for the separate whisper.cpp engine (Einstellungen → Entwickler).
  struct Entry: Sendable {
    let title: String
    let file: String
    let size: String
    var url: URL { URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/\(ModelDownloader.whisperRevision)/\(file)")! }
    let sha256: String
  }
  // Pinned revision with the sha256 of each file (Hugging Face LFS ids), so a changed upload is rejected.
  nonisolated static let whisperRevision = "5359861c739e955e79d9a303bcbc70fb988958b1"
  static let catalog = [
    Entry(title: "Whisper Base (schnell)", file: "ggml-base.bin", size: "142 MB", sha256: "60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe"),
    Entry(title: "Whisper Small (ausgewogen)", file: "ggml-small.bin", size: "466 MB", sha256: "1be3a9b2063867b937e64e2ec7483364a79917e157fa98c5d94b5c1fffea987b"),
    Entry(
      title: "Whisper Large v3 Turbo (genau)", file: "ggml-large-v3-turbo.bin", size: "1,6 GB",
      sha256: "1fc70f774d38eb169993ac391eea357ef47c88757ef72ee5943879b7e8e2bc69"),
  ]

  enum Source: Sendable {
    case catalog(CatalogModel)
    case link(ModelCatalog.Link)
    case whisperCpp(Entry)

    var file: String {
      switch self {
      case .catalog(let m): m.file
      case .link(let l): (l.file as NSString).lastPathComponent
      case .whisperCpp(let e): e.file
      }
    }
    var title: String {
      switch self {
      case .catalog(let m): m.name
      case .link: file
      case .whisperCpp(let e): e.title
      }
    }
    var url: URL {
      switch self {
      case .catalog(let m): m.downloadURL
      case .link(let l): l.downloadURL
      case .whisperCpp(let e): e.url
      }
    }
    /// Checked after the download; a mismatch discards the file. Nil for own links.
    var sha256: String? {
      switch self {
      case .catalog(let m): m.sha256
      case .whisperCpp(let e): e.sha256
      case .link: nil
      }
    }
  }

  var progress: [String: Double] = [:]
  var error: String?
  let directory = FileStore.defaultDirectory.appendingPathComponent("Models", isDirectory: true)
  @ObservationIgnored private var tasks: [String: Task<Void, Error>] = [:]

  func path(_ file: String) -> URL { directory.appendingPathComponent(file) }
  func isInstalled(_ file: String) -> Bool { FileManager.default.fileExists(atPath: path(file).path) }

  /// GGUF files in our folder that are not in the catalog: imported or loaded from a link.
  func ownFiles() -> [ModelsView.LocalFile] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    return names.filter { $0.lowercased().hasSuffix(".gguf") && ModelCatalog.file($0) == nil }.sorted().map { name in
      let bytes = (try? FileManager.default.attributesOfItem(atPath: path(name).path)[.size] as? Int64) ?? 0
      return ModelsView.LocalFile(name: name, title: (name as NSString).deletingPathExtension, size: ModelCatalog.sizeText(bytes))
    }
  }

  func cancel(_ file: String) { tasks[file]?.cancel() }

  /// Removes our own copy only; a file Handy downloaded stays where it is.
  func delete(_ file: String) async {
    await ParakeetEngine.shutdown()
    try? FileManager.default.removeItem(at: path(file))
  }

  /// Copies a GGUF the user picked into our folder, so it stays even if the original moves.
  func importFile(_ url: URL) async -> Bool {
    let target = path(url.lastPathComponent)
    guard !isInstalled(url.lastPathComponent) else {
      error = "\(url.lastPathComponent) liegt schon im Modellordner."
      return false
    }
    error = nil
    let dir = directory
    do {
      try await Task.detached {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: url, to: target)
      }.value
      return true
    } catch {
      self.error = "Import fehlgeschlagen: \(error.localizedDescription)"
      return false
    }
  }

  func fetch(_ m: Source) async -> Bool {
    let file = m.file
    guard tasks[file] == nil else { return false }
    if case .link = m, isInstalled(file) {
      error = "\(file) liegt schon im Modellordner."
      return false
    }
    error = nil
    progress[file] = 0
    defer {
      progress[file] = nil
      tasks[file] = nil
    }
    let target = path(file)
    // Off the main actor: the file arrives byte by byte and the window has to stay responsive.
    let task = Task.detached { [directory] in
      try await Self.transfer(m, to: target, directory: directory) { value in
        await MainActor.run { [weak self] in self?.progress[file] = value }
      }
    }
    tasks[file] = task
    do {
      try await task.value
      return true
    } catch is CancellationError {
      return false
    } catch let error as URLError where error.code == .cancelled {
      // A cancel while still connecting arrives from URLSession instead of as a CancellationError.
      return false
    } catch is URLError {
      self.error = "\(m.title): Keine Verbindung zu Hugging Face. Prüfe das Internet und, falls vorhanden, deine Firewall."
      return false
    } catch {
      self.error = "\(m.title): \(error.localizedDescription)"
      return false
    }
  }

  private nonisolated static func transfer(_ m: Source, to target: URL, directory: URL, progress: @Sendable (Double) async -> Void) async throws {
    let fm = FileManager.default
    try fm.createDirectory(at: directory, withIntermediateDirectories: true)
    var request = URLRequest(url: m.url)
    request.timeoutInterval = 30
    let (bytes, response) = try await URLSession.shared.bytes(for: request)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw EngineError("Download fehlgeschlagen") }
    let total = max(response.expectedContentLength, 1)
    let tmp = target.appendingPathExtension("part")
    fm.createFile(atPath: tmp.path, contents: nil)
    let handle = try FileHandle(forWritingTo: tmp)
    var done = false
    defer {
      try? handle.close()
      if !done { try? fm.removeItem(at: tmp) }
    }
    var buffer = Data()
    var written: Int64 = 0
    var hasher = SHA256()
    for try await byte in bytes {
      buffer.append(byte)
      if buffer.count >= 1 << 20 {
        try Task.checkCancellation()
        hasher.update(data: buffer)
        try handle.write(contentsOf: buffer)
        written += Int64(buffer.count)
        buffer.removeAll(keepingCapacity: true)
        await progress(Double(written) / Double(total))
      }
    }
    try Task.checkCancellation()
    hasher.update(data: buffer)
    try handle.write(contentsOf: buffer)
    let digest = hasher.finalize().map({ String(format: "%02x", $0) }).joined()
    if let expected = m.sha256, digest != expected { throw EngineError("Prüfsumme stimmt nicht, Datei verworfen") }
    try? fm.removeItem(at: target)
    try fm.moveItem(at: tmp, to: target)
    done = true
  }
}

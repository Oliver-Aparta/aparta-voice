import ApartaVoiceCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
  @Bindable var model: AppModel
  let dictation: DictationController

  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 2) {
        Text("EINSTELLUNGEN").font(.system(size: 10.5, weight: .semibold)).tracking(0.7).foregroundStyle(Brand.faint).padding(.leading, 10).padding(.bottom, 8)
        ForEach(SettingsSection.allCases) { s in
          NavItem(title: s.title, icon: s.icon, active: model.settingsSection == s) { model.settingsSection = s }
        }
        Spacer()
        Text("Aparta Voice 0.1 · lokal").font(.system(size: 11)).foregroundStyle(Brand.faint).padding(.leading, 10)
      }
      .padding(14)
      .padding(.top, 30)
      .frame(width: 210)
      .frame(maxHeight: .infinity, alignment: .top)
      .background(Brand.ink.opacity(0.03))

      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          HStack {
            Text(model.settingsSection.title).font(Brand.display(26)).tracking(-0.6).foregroundStyle(Brand.ink)
            Spacer()
            Label("Änderungen gelten sofort", systemImage: "checkmark.circle").font(.system(size: 12)).foregroundStyle(Brand.faint)
          }
          switch model.settingsSection {
          case .general: GeneralSettings(model: model, dictation: dictation)
          case .system: SystemSettings(model: model)
          case .privacy: PrivacySettings(model: model)
          case .legal: LegalSettings()
          case .developer: DeveloperSettings(model: model)
          }
        }
        .padding(28)
        .padding(.top, 26)
        .frame(maxWidth: 900, alignment: .leading)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .task(id: model.settings.engine) { await model.refreshStatus() }
  }
}

struct SettingsGroup<Content: View>: View {
  var title: String?
  @ViewBuilder var content: Content
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let title { Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Brand.ink) }
      VStack(alignment: .leading, spacing: 0) { content }
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Brand.ink.opacity(0.045)))
    }
  }
}

struct SettingRow<Control: View>: View {
  let title: String
  var detail: String?
  var last = false
  @ViewBuilder var control: Control
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 16) {
        if let detail {
          settingLabel(title, detail)
        } else {
          Text(title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Brand.ink)
        }
        Spacer()
        control
      }
      .padding(.vertical, 13)
      if !last { Divider().overlay(Brand.line) }
    }
  }
}

// MARK: General

struct GeneralSettings: View {
  @Bindable var model: AppModel
  let dictation: DictationController

  private var microphoneDetail: String {
    if model.microphones.first(where: { $0.id == model.settings.microphoneUID })?.bluetooth == true {
      return "Bluetooth-Mikrofone schalten Kopfhörer in Telefonqualität, Musik klingt dann hohl."
    }
    return "Automatisch nutzt bei Bluetooth-Kopfhörern das eingebaute Mikrofon, damit Musik normal weiterläuft."
  }

  private var languageDetail: String {
    let s = model.settings
    var text = s.languages.count > 1
      ? "Sprich in einer der Sprachen, geschrieben wird in genau dieser Sprache. Es wird nicht übersetzt."
      : "Wähle mehrere, wenn du zwischen Sprachen wechselst."
    let noApple = s.languages.filter { Languages.named($0)?.apple == nil }
    if s.engine == .apple, !noApple.isEmpty {
      text += " \(Languages.summary(noApple)) geht mit Apple nicht. Wähle auf der Seite Modelle ein lokales Modell."
    }
    return text
  }

  var body: some View {
    SettingsGroup {
      SettingRow(title: "Name", detail: "Für die Begrüßung auf der Startseite.") {
        TextField("Dein Name", text: $model.settings.name).brandField().frame(width: 200)
      }
      SettingRow(title: "Push-to-Talk", detail: "Optional. Taste gedrückt halten und sprechen, beim Loslassen wird eingefügt. Klicken und neue Taste oder Kombination drücken.") {
        HotkeyRecorder(
          hotkey: Binding(
            get: { model.settings.pushKey },
            set: {
              model.settings.pushToTalkOff = $0 == nil
              if let k = $0 { model.settings.trigger = k }
            }),
          hotkeys: dictation.hotkeys, fallback: .fn, optional: true, taken: [model.settings.handsFreeKey, model.settings.agentKey]
        ) {
          dictation.hotkeys.triggerEnabled = $0 != nil
          if let k = $0 { dictation.hotkeys.trigger = k }
        }
      }
      SettingRow(title: "Freihand", detail: "Einmal drücken startet das Diktat, nochmal drücken fügt ein. So bleiben die Hände frei. Esc bricht ab.") {
        HotkeyRecorder(
          hotkey: $model.settings.handsFreeKey, hotkeys: dictation.hotkeys,
          fallback: nil, taken: [model.settings.pushKey, model.settings.agentKey]
        ) { dictation.hotkeys.handsFree = $0 }
      }
      SettingRow(title: "Agent-Modus", detail: "Während der Aufnahme drücken: Ein Ring in den Aparta-Farben zeigt den Agenten an. Anweisungen wie „auf Englisch“ oder „als Bullet Points“ einfach mitsprechen.") {
        HotkeyRecorder(
          hotkey: Binding(get: { model.settings.agentKey }, set: { if let k = $0 { model.settings.agentKey = k } }),
          hotkeys: dictation.hotkeys, fallback: .agent, taken: [model.settings.pushKey, model.settings.handsFreeKey]
        ) { if let k = $0 { dictation.hotkeys.agentKey = k } }
      }
      if model.settings.pushKey == .fn {
        SettingRow(title: "Tipp für die fn-Taste", detail: "Stelle in den Systemeinstellungen → Tastatur „Globustaste drücken“ auf „Nichts tun“, damit sich nicht zusätzlich die Emoji-Auswahl öffnet.") {
          Button("Öffnen") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!) }.buttonStyle(.brand)
        }
      }
      SettingRow(title: "Mikrofon", detail: microphoneDetail) {
        Picker("", selection: $model.settings.microphoneUID) {
          Text("Automatisch").tag("")
          ForEach(model.microphones) { Text($0.bluetooth ? "\($0.name) (Bluetooth)" : $0.name).tag($0.id) }
        }
        .labelsHidden().brandMenu().frame(width: 200)
      }
      SettingRow(title: "Sprachen", detail: languageDetail) {
        Menu {
          ForEach(Languages.all) { l in
            Toggle(l.apple == nil ? "\(l.name) (nicht mit Apple)" : l.name, isOn: Binding(
              get: { model.settings.languages.contains(l.id) },
              set: { on in
                var list = model.settings.languages.filter { $0 != l.id }
                if on { list.append(l.id) }
                guard !list.isEmpty else { return }  // at least one language
                model.settings.languages = list
                Task { await Engines.engine(model.settings.engine).prepare(model.settings); await model.refreshStatus() }
              }))
          }
        } label: {
          Text(Languages.summary(model.settings.languages)).lineLimit(1)
        }
        .brandMenu()
        .frame(width: 200)
      }
      SettingRow(title: "Erscheinungsbild", detail: nil, last: true) {
        GlassSegmented(ThemeMode.allCases.map { ($0, $0.title) }, selection: $model.settings.theme, width: 240)
      }
    }
    SettingsGroup(title: "Berechtigungen") {
      SettingRow(title: "Bedienungshilfen", detail: "Für die globale Taste und das Einfügen in andere Apps.") {
        permission(model.accessibilityTrusted) {
          HotkeyMonitor.requestTrust()
          NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
      }
      SettingRow(title: "Mikrofon", detail: "Aufnahme nur, solange du diktierst.") {
        permission(AudioRecorder.permission == .authorized) {
          NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
        }
      }
      SettingRow(title: "Einrichtung", detail: "Die Schritte vom ersten Start noch einmal durchgehen: Sprache, Freigaben, Modell und ein Probediktat.", last: true) {
        Button("Erneut starten") {
          model.settings.onboardingStep = 0
          model.settings.onboardingDone = false
          model.settingsOpen = false
        }
        .buttonStyle(.brand)
      }
    }
  }

  private func permission(_ ok: Bool, _ open: @escaping () -> Void) -> some View {
    Group {
      if ok {
        Label("Erteilt", systemImage: "checkmark.circle.fill").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Brand.success)
      } else {
        Button("Freigeben", action: open).buttonStyle(.brandPrimary)
      }
    }
  }
}

// MARK: System

struct SystemSettings: View {
  @Bindable var model: AppModel
  var body: some View {
    SettingsGroup {
      SettingRow(title: "Beim Anmelden starten", detail: nil) {
        Toggle("", isOn: $model.settings.launchAtLogin).toggleStyle(.brand).labelsHidden()
          .onChange(of: model.settings.launchAtLogin) { model.applySystemSettings() }
      }
      SettingRow(title: "Auch in der Zwischenablage", detail: "Der Text wird immer direkt eingefügt. Eingeschaltet liegt er danach zusätzlich in der Zwischenablage, ausgeschaltet kommt dein vorheriger Inhalt zurück.") {
        Toggle("", isOn: $model.settings.keepOnClipboard).toggleStyle(.brand).labelsHidden()
      }
      SettingRow(title: "Pille im Ruhezustand", detail: "Kompakt: kleine Pille bleibt sichtbar und öffnet sich beim Sprechen. Nur beim Diktieren: erscheint erst, wenn du die Taste drückst.") {
        GlassSegmented([(true, "Kompakt sichtbar"), (false, "Nur beim Diktieren")], selection: $model.settings.showBarAlways, width: 300)
      }
      SettingRow(title: "Im Dock anzeigen", detail: "Ausgeschaltet bleibt Aparta Voice in der Menüleiste.") {
        Toggle("", isOn: $model.settings.showInDock).toggleStyle(.brand).labelsHidden()
          .onChange(of: model.settings.showInDock) { model.applySystemSettings() }
      }
      SettingRow(title: "Töne beim Diktieren", detail: nil) {
        Toggle("", isOn: $model.settings.sounds).toggleStyle(.brand).labelsHidden()
      }
      SettingRow(title: "Pillen-Position zurücksetzen", detail: "Zurück an den unteren Bildschirmrand. Zum Verschieben: Pille frei ziehen. Lässt du sie nahe der Mitte eines Rands los, rastet sie dort ein, links und rechts senkrecht.", last: true) {
        Button("Zurücksetzen") { FlowBarController.current?.resetPosition() }
        .buttonStyle(.brand)
      }
    }
    SettingsGroup(title: "Schnellaktionen nach dem Diktat") {
      ForEach(QuickActions.actions, id: \.id) { a in
        SettingRow(title: a.title, detail: model.data.transforms.first { $0.id == a.id }?.summary, last: a.id == QuickActions.actions.last?.id) {
          Toggle("", isOn: quickActionBinding(a.id)).toggleStyle(.brand).labelsHidden()
        }
      }
    }
    Text("Erscheinen neben der Pille, wenn ein lokales Sprachmodell verbunden ist. Sind alle aus, bleibt nur das Häkchen.")
      .font(.system(size: 12)).foregroundStyle(Brand.faint).fixedSize(horizontal: false, vertical: true)
  }

  private func quickActionBinding(_ id: String) -> Binding<Bool> {
    Binding(
      get: { !model.settings.hiddenQuickActions.contains(id) },
      set: { on in
        var hidden = model.settings.hiddenQuickActions.filter { $0 != id }
        if !on { hidden.append(id) }
        model.settings.hiddenQuickActions = hidden
      })
  }
}

// MARK: Developer

// Everything that needs an address or a path. Normal dictation works without any of it.
struct DeveloperSettings: View {
  @Bindable var model: AppModel
  @State private var vsModels: [(id: String, label: String, installed: Bool)] = []
  @State private var statuses: [EngineID: EngineStatus] = [:]
  @State private var llmModels: [String] = []

  private var downloads: ModelDownloader { model.downloads }

  var body: some View {
    Text("Für eigene Server und Dateien. Zum normalen Diktieren brauchst du hier nichts einzustellen.")
      .font(.system(size: 12.5)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
    SettingsGroup(title: "VoiceStudio") {
      SettingRow(title: "Adresse", detail: statuses[.voicestudio]?.detail ?? "Nur localhost oder 127.0.0.1.") {
        HStack {
          TextField("http://localhost:3900", text: $model.settings.voicestudioURL).brandField().frame(width: 220)
          Button("Prüfen") { Task { await reload() } }.buttonStyle(.brand)
        }
      }
      SettingRow(title: "Modell", detail: nil) {
        Picker("", selection: $model.settings.voicestudioModel) {
          ForEach(vsModels, id: \.id) { m in Text(m.installed ? m.label : "\(m.label) (nicht installiert)").tag(m.id) }
          if !vsModels.contains(where: { $0.id == model.settings.voicestudioModel }) { Text(model.settings.voicestudioModel).tag(model.settings.voicestudioModel) }
        }
        .labelsHidden().brandMenu().frame(width: 260)
      }
      engineRow(.voicestudio)
    }
    SettingsGroup(title: "whisper.cpp") {
      SettingRow(title: "Programm", detail: WhisperEngine.paths(model.settings).binary == nil ? "whisper-cli fehlt. Installation: brew install whisper-cpp" : "Leer lassen, um whisper-cli automatisch zu suchen.") {
        TextField("whisper-cli automatisch suchen", text: $model.settings.whisperBinary).brandField().frame(width: 260)
      }
      ForEach(ModelDownloader.catalog, id: \.file) { m in
        SettingRow(title: m.title, detail: m.size) { whisperControl(m) }
      }
      engineRow(.whisper)
    }
    if let err = downloads.error { Text(err).font(.system(size: 12)).foregroundStyle(Brand.danger) }
    SettingsGroup(title: "Parakeet") {
      SettingRow(title: "Eigene Modelldatei", detail: "GGUF-Datei für transcribe.cpp. Leer lassen, um das geladene Modell zu nutzen.", last: true) {
        TextField("automatisch", text: $model.settings.parakeetModel).brandField().frame(width: 260)
      }
    }
    SettingsGroup(title: "Eigenes Sprachmodell") {
      SettingRow(title: "Modell", detail: model.llmStatus.detail) {
        Picker("", selection: $model.settings.llmModel) {
          Text("Apple Intelligence (auf dem Gerät)").tag("")
          ForEach(llmModels, id: \.self) { Text($0).tag($0) }
          if !model.settings.llmModel.isEmpty && !llmModels.contains(model.settings.llmModel) { Text(model.settings.llmModel).tag(model.settings.llmModel) }
        }
        .labelsHidden().brandMenu().frame(width: 260)
      }
      SettingRow(title: "Lokale Schnittstelle", detail: "OpenAI-kompatibel, z. B. Ollama oder LM Studio. Nur localhost oder 127.0.0.1.") {
        HStack {
          TextField("http://localhost:11434/v1", text: $model.settings.llmURL).brandField().frame(width: 220)
          Button("Laden") { Task { await reload() } }.buttonStyle(.brand)
        }
      }
      SettingRow(title: "API-Schlüssel", detail: "Optional, z. B. für LM Studio. Wird im macOS-Schlüsselbund gespeichert.", last: true) {
        SecureField("leer lassen", text: $model.settings.llmKey).brandField().frame(width: 220)
      }
    }
    .task { await reload() }
    .onChange(of: model.settings.llmModel) { Task { await model.refreshStatus() } }
  }

  private func reload() async {
    let s = model.settings
    vsModels = await VoiceStudioEngine().models(s)
    for id in [EngineID.voicestudio, .whisper] { statuses[id] = await Engines.engine(id).status(s) }
    llmModels = await LLM.listModels(s)
    await model.refreshStatus()
  }

  private func engineRow(_ id: EngineID) -> some View {
    SettingRow(title: "Für die Spracherkennung", detail: id == .whisper ? statuses[id]?.detail : nil, last: true) {
      if model.settings.engine == id {
        Label("Aktiv", systemImage: "checkmark").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Brand.success)
      } else {
        Button("Verwenden") {
          model.settings.engine = id
          Task { await reload() }
        }
        .buttonStyle(.brand)
      }
    }
  }

  @ViewBuilder private func whisperControl(_ m: ModelDownloader.Entry) -> some View {
    let path = downloads.path(m.file).path
    if let p = downloads.progress[m.file] {
      ProgressView(value: p).frame(width: 110)
      Button("Abbrechen") { downloads.cancel(m.file) }.buttonStyle(.brand)
    } else if downloads.isInstalled(m.file) {
      Button(model.settings.whisperModel == path ? "Aktiv" : "Verwenden") {
        model.settings.whisperModel = path
        Task { await reload() }
      }
      .buttonStyle(.brand)
      .disabled(model.settings.whisperModel == path)
    } else {
      Button("Laden") {
        Task {
          if await downloads.fetch(.whisperCpp(m)) {
            model.settings.whisperModel = path
            await reload()
          }
        }
      }
      .buttonStyle(.brand)
    }
  }
}

// MARK: Privacy

struct PrivacySettings: View {
  @Bindable var model: AppModel
  @State private var confirmDelete = false

  var body: some View {
    GlassCard(radius: 14, padding: 16) {
      HStack(spacing: 12) {
        Image(systemName: "lock.shield").font(.system(size: 20)).foregroundStyle(Brand.success)
        VStack(alignment: .leading, spacing: 6) {
          Text("Audio und Text verlassen diesen Mac nicht. Kein Konto, keine Telemetrie. Optionale Engines und Sprachmodelle sind auf lokale Adressen beschränkt. Nur das Laden von Modellen und Apple-Sprachpaketen nutzt das Internet.")
            .font(.system(size: 12.5)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
          Button("Datenschutzhinweise lesen") { model.settingsSection = .legal }
            .buttonStyle(.link).font(.system(size: 12.5))
        }
      }
    }
    SettingsGroup {
      SettingRow(title: "Aufnahmen speichern", detail: "Zum Anhören und erneuten Transkribieren im Verlauf. Standardmäßig aus.") {
        Toggle("", isOn: $model.settings.saveAudio).toggleStyle(.brand).labelsHidden()
      }
      SettingRow(title: "Diktate aufbewahren", detail: "Ältere Diktate und Aufnahmen werden automatisch gelöscht.") {
        Picker("", selection: $model.settings.retentionDays) {
          ForEach(Retention.choices, id: \.self) { Text(Retention.title($0)).tag($0) }
        }
        .labelsHidden().brandMenu().frame(width: 160)
      }
      SettingRow(title: "Datenordner", detail: model.store.directory.path) {
        Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([model.store.directory]) }.buttonStyle(.brand)
      }
      SettingRow(title: "Daten exportieren", detail: "Verlauf, Wörterbuch, Snippets, Stile und Notizen als JSON.") {
        Button("Exportieren") {
          let panel = NSSavePanel()
          panel.nameFieldStringValue = "Aparta-Voice-Export.json"
          panel.allowedContentTypes = [.json]
          if panel.runModal() == .OK, let url = panel.url { try? model.store.export(model.data, to: url) }
        }
        .buttonStyle(.brand)
      }
      SettingRow(title: "Verlauf löschen", detail: "Entfernt alle Diktate und Aufnahmen. Wörterbuch und Snippets bleiben.", last: true) {
        Button("Löschen …") { confirmDelete = true }.buttonStyle(.brand)
      }
    }
    .onChange(of: model.settings.retentionDays) { model.applyRetention() }
    .confirmationDialog("Gesamten Verlauf löschen?", isPresented: $confirmDelete) {
      Button("\(model.data.transcripts.count) Diktate löschen", role: .destructive) { model.deleteAllHistory() }
    } message: {
      Text("Das lässt sich nicht rückgängig machen.")
    }
  }
}

// MARK: Legal

struct LegalSettings: View {
  private let notice = LegalNotice.current

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Datenschutzhinweise").font(.system(size: 13, weight: .semibold)).foregroundStyle(Brand.ink)
      GlassCard(radius: 14, padding: 16) {
        VStack(alignment: .leading, spacing: 14) {
          ForEach(PrivacyNotice.sections) { s in
            VStack(alignment: .leading, spacing: 4) {
              Text(s.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Brand.ink)
              Text(s.body).font(.system(size: 12.5)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
          }
          Text("Stand: \(PrivacyNotice.updated)").font(.system(size: 11)).foregroundStyle(Brand.faint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    // Shown only with complete operator details: a half-filled legal notice is worse than none.
    if notice.isComplete {
      SettingsGroup(title: "Impressum") {
        VStack(alignment: .leading, spacing: 3) {
          Text("Angaben gemäß § 5 DDG").font(.system(size: 11)).foregroundStyle(Brand.faint).padding(.bottom, 4)
          ForEach([notice.name] + notice.address, id: \.self) { Text($0) }
          Text("E-Mail: \(notice.email)")
          if let phone = notice.phone { Text("Telefon: \(phone)") }
          if let vat = notice.vatID { Text("USt-IdNr.: \(vat)") }
        }
        .font(.system(size: 12.5)).foregroundStyle(Brand.muted).textSelection(.enabled)
        .padding(.vertical, 13)
      }
    } else if let url = AppLinks.legalNotice {
      SettingsGroup(title: "Impressum") {
        SettingRow(title: "Impressum", detail: "Angaben zum Anbieter stehen auf der Website.", last: true) {
          Link("Öffnen", destination: url).font(.system(size: 12.5))
        }
      }
    }
    SettingsGroup(title: "Lizenz") {
      SettingRow(title: "Aparta Voice", detail: "\(AppLicense.name)\n\(AppLicense.summary)", last: true) {
        HStack(spacing: 12) {
          ForEach(AppLicense.files, id: \.self) { file in
            if let url = Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "licenses") {
              Button(file == "LICENSE" ? "Lizenztext" : "Hinweise") { NSWorkspace.shared.open(url) }.buttonStyle(.link).font(.system(size: 12.5))
            }
          }
          Link("Quelle", destination: URL(string: AppLicense.url)!).font(.system(size: 12.5))
        }
      }
    }
    SettingsGroup(title: "Open-Source-Komponenten und Modelle") {
      ForEach(Array(ThirdPartyNotices.withModels.enumerated()), id: \.element.id) { i, n in
        SettingRow(title: n.name, detail: "\(n.author) · \(n.license)" + (n.note.map { "\n\($0)" } ?? ""), last: i == ThirdPartyNotices.withModels.count - 1) {
          HStack(spacing: 12) {
            if let file = n.licenseFile, let url = Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "licenses") {
              Button("Lizenztext") { NSWorkspace.shared.open(url) }.buttonStyle(.link).font(.system(size: 12.5))
            }
            Link("Quelle", destination: URL(string: n.url)!).font(.system(size: 12.5))
          }
        }
      }
    }
    Text("Aparta Voice wird kostenlos bereitgestellt. Der Entwickler haftet nur nach den gesetzlichen Regeln für unentgeltliche Leistungen (§§ 521, 524 BGB).")
      .font(.system(size: 11.5)).foregroundStyle(Brand.faint)
  }
}

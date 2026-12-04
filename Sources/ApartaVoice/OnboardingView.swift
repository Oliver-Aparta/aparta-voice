import ApartaVoiceCore
import AppKit
import AVFoundation
import SwiftUI

// First-run setup in five steps (see Onboarding in the core and docs/research/): one permission per
// screen, each explained before macOS asks, live checks, and a real first dictation at the end.
// No account, no consent checkbox, nothing leaves the Mac except a model download the user starts.
struct OnboardingView: View {
  @Bindable var model: AppModel
  let dictation: DictationController
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var step: OnboardingStep { OnboardingStep.resume(model.settings.onboardingStep) }

  var body: some View {
    ZStack {
      BrandBackdrop()
      VStack(alignment: .leading, spacing: 22) {
        header
        GlassCard(radius: 20, padding: 28) {
          Group {
            switch step {
            case .welcome: WelcomeStep(model: model)
            case .microphone: MicrophoneStep(model: model)
            case .accessibility: AccessibilityStep(model: model)
            case .model: ModelStep(model: model)
            case .tryIt: TryItStep(model: model, dictation: dictation)
            }
          }
          .frame(maxWidth: .infinity, minHeight: 360, alignment: .topLeading)
          .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
          .id(step)
        }
        footer
      }
      .frame(maxWidth: 680)
      .padding(40)
    }
  }

  private var header: some View {
    HStack(alignment: .firstTextBaseline) {
      Text(step.title).font(Brand.display(30)).tracking(-0.8).foregroundStyle(Brand.ink)
      Spacer()
      Text(step.progress).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Brand.muted)
    }
    .overlay(alignment: .bottom) {
      // Progress as a bar and as text, never only as color.
      GeometryReader { geo in
        Capsule().fill(Brand.line).frame(height: 3)
          .overlay(alignment: .leading) {
            Capsule().fill(Brand.ink).frame(width: geo.size.width * CGFloat(step.rawValue + 1) / CGFloat(OnboardingStep.allCases.count), height: 3)
          }
      }
      .frame(height: 3)
      .offset(y: 14)
      .accessibilityHidden(true)
    }
  }

  private var footer: some View {
    HStack {
      if let previous = step.previous {
        Button("Zurück") { go(previous) }.buttonStyle(.brand)
      }
      Spacer()
      if let next = step.next {
        Button("Weiter") { go(next) }.buttonStyle(.brandPrimary).keyboardShortcut(.defaultAction)
      } else {
        // After the first dictation the last button celebrates; before it, finishing is still allowed.
        Button(model.onboardingTried ? "Los geht's" : "Später ausprobieren") { finish() }
          .buttonStyle(BrandButtonStyle(primary: model.onboardingTried)).keyboardShortcut(.defaultAction)
      }
    }
  }

  private func go(_ target: OnboardingStep) {
    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { model.settings.onboardingStep = target.rawValue }
    // Saved right away: the Accessibility step may need a restart, and setup continues where it was.
    model.flush()
  }

  private func finish() {
    model.settings.onboardingDone = true
    model.settings.onboardingStep = 0
    model.onboardingTried = false
    model.applySystemSettings()
    model.flush()
    Task { await model.refreshStatus() }
  }
}

// MARK: Shared pieces

private struct StepIntro: View {
  let icon: String
  let title: String
  let text: String

  var body: some View {
    HStack(alignment: .top, spacing: 16) {
      Image(systemName: icon).font(.system(size: 26, weight: .light)).foregroundStyle(Brand.ink).frame(width: 34)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 8) {
        Text(title).font(Brand.medium(19)).foregroundStyle(Brand.ink)
        Text(text).font(.system(size: 13.5)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}

/// Status with symbol and word, so it never depends on color alone.
private struct StatusLine: View {
  let ok: Bool
  let okText: String
  let missingText: String

  var body: some View {
    Label(ok ? okText : missingText, systemImage: ok ? "checkmark.circle.fill" : "circle.dashed")
      .font(.system(size: 13, weight: .medium))
      .foregroundStyle(ok ? Brand.success : Brand.muted)
  }
}

private func openPrivacySettings(_ anchor: String) {
  NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")!)
}

// MARK: 1 · Welcome and language

private struct WelcomeStep: View {
  @Bindable var model: AppModel
  @State private var showPrivacy = false

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      StepIntro(icon: "waveform", title: "Halte fn, sprich, lass los.", text: "Dein Text steht am Cursor, in jeder App.")
      Label("Alles bleibt auf deinem Mac. Kein Konto, keine Telemetrie.", systemImage: "lock")
        .font(.system(size: 13)).foregroundStyle(Brand.ink)
      Button("Datenschutz lesen") { showPrivacy = true }.buttonStyle(.link).font(.system(size: 12.5))
      VStack(alignment: .leading, spacing: 10) {
        Text("In welchen Sprachen diktierst du?").font(.system(size: 13, weight: .semibold)).foregroundStyle(Brand.ink)
        FlowChips(selected: Binding(get: { model.settings.languages }, set: { model.settings.languages = $0 }))
        Text("Mehrere gehen. Jedes Diktat wird in der gesprochenen Sprache geschrieben, nichts wird übersetzt.")
          .font(.system(size: 12)).foregroundStyle(Brand.faint)
      }
    }
    .onAppear {
      // Preselect the Mac's language on a fresh install; a choice the user made stays.
      if model.settings.languages == ["de"] { model.settings.languages = [Onboarding.defaultLanguage()] }
    }
    .sheet(isPresented: $showPrivacy) {
      VStack(alignment: .leading, spacing: 14) {
        Text("Datenschutz").font(Brand.medium(18))
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            ForEach(PrivacyNotice.sections) { s in
              Text(s.title).font(.system(size: 13, weight: .semibold))
              Text(s.body).font(.system(size: 12.5)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
            }
          }
        }
        HStack {
          Spacer()
          Button("Schließen") { showPrivacy = false }.buttonStyle(.brandPrimary).keyboardShortcut(.defaultAction)
        }
      }
      .padding(22)
      .frame(width: 520, height: 520)
    }
  }
}

private struct FlowChips: View {
  @Binding var selected: [String]

  var body: some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], alignment: .leading, spacing: 8) {
      ForEach(Languages.all) { l in
        let on = selected.contains(l.id)
        Button {
          var list = selected.filter { $0 != l.id }
          if !on { list.append(l.id) }
          if !list.isEmpty { selected = list }  // at least one language
        } label: {
          Label(l.name, systemImage: on ? "checkmark" : "plus")
            .font(.system(size: 12.5, weight: on ? .semibold : .regular))
            .foregroundStyle(on ? Brand.ink : Brand.muted)
            .frame(maxWidth: .infinity, minHeight: 30)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Brand.ink.opacity(on ? 0.1 : 0.04)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? Brand.ink.opacity(0.5) : .clear))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
      }
    }
  }
}

// MARK: 2 · Microphone

private struct MicrophoneStep: View {
  @Bindable var model: AppModel
  @State private var status = AudioRecorder.permission

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      StepIntro(
        icon: "mic", title: "Mikrofon",
        text: "Aparta Voice hört nur zu, solange du die Taste hältst, und wandelt deine Stimme auf diesem Mac in Text um. Aufnahmen werden ab Werk nicht gespeichert.")
      StatusLine(ok: status == .authorized, okText: "Erteilt", missingText: status == .denied || status == .restricted ? "Nicht erteilt" : "Noch nicht gefragt")
      switch status {
      case .notDetermined:
        // One button that leads to the system dialog; the dialog itself has the choice.
        Button("Weiter zur Abfrage") {
          Task {
            _ = await AudioRecorder.requestPermission()
            status = AudioRecorder.permission
            await model.refreshStatus()
          }
        }
        .buttonStyle(.brandPrimary)
      case .denied, .restricted:
        Text("Ohne Mikrofon geht kein Diktat. Du kannst es jederzeit in den Systemeinstellungen erlauben.")
          .font(.system(size: 12.5)).foregroundStyle(Brand.muted)
        Button("Systemeinstellungen öffnen") { openPrivacySettings("Privacy_Microphone") }.buttonStyle(.brand)
      default:
        EmptyView()
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      status = AudioRecorder.permission
    }
  }
}

// MARK: 3 · Accessibility

private struct AccessibilityStep: View {
  @Bindable var model: AppModel
  @State private var trusted = HotkeyMonitor.trusted
  @State private var waitingSince: Date?
  @State private var now = Date()

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      StepIntro(
        icon: "accessibility", title: "Bedienungshilfen",
        text: "Damit Aparta Voice die Taste in jeder App erkennt und den Text am Cursor einfügt. Danach liest die App das Textfeld kurz, um deine Korrekturen als Wörterbuch-Vorschläge zu lernen. Passwortfelder werden übersprungen, und das Lernen lässt sich im Wörterbuch abschalten.")
      StatusLine(ok: trusted, okText: "Erteilt", missingText: "Noch nicht erteilt")
      if !trusted {
        Button("Systemeinstellungen öffnen") {
          HotkeyMonitor.requestTrust()
          openPrivacySettings("Privacy_Accessibility")
          waitingSince = waitingSince ?? Date()
        }
        .buttonStyle(.brandPrimary)
        Text("Schalte dort „Aparta Voice“ ein. Diese Seite merkt es von selbst.").font(.system(size: 12)).foregroundStyle(Brand.faint)
        if let since = waitingSince, Onboarding.showAccessibilityHelp(waited: now.timeIntervalSince(since)) {
          VStack(alignment: .leading, spacing: 8) {
            Text("Schon eingeschaltet, aber hier tut sich nichts?").font(.system(size: 13, weight: .semibold))
            Text("macOS meldet die Freigabe oft erst nach einem Neustart der App. Steht Aparta Voice schon in der Liste, entferne den Eintrag mit „–“ und füge ihn neu hinzu.")
              .font(.system(size: 12.5)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
            Button("Aparta Voice neu starten") { relaunch() }.buttonStyle(.brand)
          }
          .padding(14)
          .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.orange.opacity(0.08)))
        }
      }
    }
    .task {
      // Checked every second and whenever the window comes back to the front.
      while !Task.isCancelled && !trusted {
        try? await Task.sleep(for: .seconds(1))
        check()
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in check() }
  }

  private func check() {
    now = Date()
    trusted = HotkeyMonitor.trusted
    if trusted { Task { await model.refreshStatus() } }
  }

  /// The step is already saved, so setup continues here after the restart.
  private func relaunch() {
    model.flush()
    let config = NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance = true
    NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
      DispatchQueue.main.async { NSApp.terminate(nil) }
    }
  }
}

// MARK: 4 · Model

private struct ModelStep: View {
  @Bindable var model: AppModel
  @State private var chosen: String?

  private var memoryGB: Int { Int(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) }

  var body: some View {
    let cards = Onboarding.modelCards(languages: model.settings.languages, memoryGB: memoryGB)
    VStack(alignment: .leading, spacing: 16) {
      StepIntro(
        icon: "cpu", title: "Spracherkennung",
        text: cards.isEmpty
          ? "Für \(Languages.summary(model.settings.languages)) nutzt Aparta Voice die Spracherkennung von macOS. Nichts zu laden."
          : "Ein Modell auf deinem Mac erkennt Fachbegriffe genauer. Es lädt im Hintergrund, bis dahin schreibt Apples eingebaute Erkennung.")
      ForEach(cards) { card in cardView(card) }
      if !cards.isEmpty {
        Text("Alle \(ModelCatalog.all.count) Modelle findest du später unter Modelle. Lieber erst ohne Download? Einfach weiter.")
          .font(.system(size: 12)).foregroundStyle(Brand.faint)
      }
      if let err = model.downloads.error { Text(err).font(.system(size: 12)).foregroundStyle(Brand.danger) }
    }
  }

  private func cardView(_ card: Onboarding.ModelCard) -> some View {
    let m = card.model
    let installed = model.downloads.isInstalled(m.file)
    let loading = model.downloads.progress[m.file]
    let selected = chosen == m.id || (chosen == nil && installed && card.kind == .recommended)
    return Button { choose(m) } label: {
      HStack(spacing: 14) {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.system(size: 18)).foregroundStyle(selected ? Brand.ink : Brand.faint)
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 8) {
            Text(m.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Brand.ink)
            Text(card.kind.title).font(.system(size: 11, weight: .medium)).foregroundStyle(Brand.muted)
              .padding(.horizontal, 7).frame(height: 18).background(Capsule().fill(Brand.ink.opacity(0.07)))
          }
          Text("\(m.summary) \(m.sizeText).").font(.system(size: 12)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 8)
        if let loading {
          ProgressView(value: loading).frame(width: 90)
        } else if installed {
          Text("Geladen").font(.system(size: 12, weight: .medium)).foregroundStyle(Brand.success)
        }
      }
      .padding(14)
      .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Brand.ink.opacity(selected ? 0.07 : 0.03)))
      .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(selected ? Brand.ink.opacity(0.55) : .clear))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  /// Starts the download and moves on; the engine switches once the file is there, Apple writes until then.
  /// Only one download at a time: picking another card stops the one still running.
  private func choose(_ m: CatalogModel) {
    chosen = m.id
    for file in model.downloads.progress.keys where file != m.file { model.downloads.cancel(file) }
    if model.downloads.isInstalled(m.file) { return use(m) }
    guard model.downloads.progress[m.file] == nil else { return }
    Task {
      // Switch only if this card is still the chosen one when the file arrives.
      guard await model.downloads.fetch(.catalog(m)), chosen == m.id else { return }
      use(m)
    }
  }

  private func use(_ m: CatalogModel) {
    model.settings.parakeetModel = m.file == ParakeetEngine.ultra.file ? "" : model.downloads.path(m.file).path
    model.settings.engine = .parakeet
    Task {
      await Engines.engine(.parakeet).prepare(model.settings)
      await model.refreshStatus()
    }
  }
}

// MARK: 5 · Key and first dictation

private struct TryItStep: View {
  @Bindable var model: AppModel
  let dictation: DictationController
  @State private var text = ""
  @State private var startCount: Int?
  @FocusState private var focused: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var latest: Transcript? {
    guard let startCount, model.data.transcripts.count > startCount else { return nil }
    return model.data.transcripts.first
  }
  private var pasted: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  /// A real dictation arrived and landed in the field; typed text alone does not count.
  private var success: Bool { Onboarding.tryItSucceeded(status: latest?.status, pasted: pasted) }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      StepIntro(icon: "keyboard", title: "Jetzt ausprobieren", text: "Klick ins Feld, halte die Taste, sag einen Satz und lass los.")
      HStack(spacing: 12) {
        Text("Deine Taste").font(.system(size: 13, weight: .semibold)).foregroundStyle(Brand.ink)
        HotkeyRecorder(
          hotkey: Binding(
            get: { model.settings.pushKey },
            set: {
              model.settings.pushToTalkOff = $0 == nil
              if let k = $0 { model.settings.trigger = k }
            }),
          hotkeys: dictation.hotkeys, fallback: .fn, taken: [model.settings.handsFreeKey, model.settings.agentKey]
        ) {
          dictation.hotkeys.triggerEnabled = $0 != nil
          if let k = $0 { dictation.hotkeys.trigger = k }
        }
      }
      TextEditor(text: $text)
        .font(.system(size: 14))
        .focused($focused)
        .scrollContentBackground(.hidden)
        .frame(height: 90)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.ink.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(focused ? Brand.ink.opacity(0.5) : Brand.line))
        .accessibilityLabel("Testfeld für das erste Diktat")
      if success {
        FirstWinView(win: latest.flatMap { Onboarding.firstWin(words: $0.words, durationMs: $0.durationMs) })
          .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
      } else if let help = Onboarding.tryItHelp(status: latest?.status, pasted: pasted) {
        Text(help).font(.system(size: 12.5)).foregroundStyle(Brand.orange).fixedSize(horizontal: false, vertical: true)
      }
      Divider().overlay(Brand.line)
      // Visible and off by default: the user decides about login items (Apple HIG).
      Toggle("Beim Anmelden starten", isOn: $model.settings.launchAtLogin).toggleStyle(.checkbox)
    }
    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: success)
    .onAppear {
      startCount = model.data.transcripts.count
      focused = true
    }
    .onChange(of: success) { _, now in model.onboardingTried = now }
  }
}

/// The aha moment: the first dictation in numbers, compared with typing, and the next thing to learn.
private struct FirstWinView: View {
  let win: Onboarding.FirstWin?

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Label(win?.headline ?? "Geklappt. So geht es in jeder App.", systemImage: "checkmark.circle.fill")
        .font(.system(size: 14, weight: .semibold)).foregroundStyle(Brand.success)
      if let win {
        Text("\(win.detail) So geht es in jeder App.")
          .font(.system(size: 12.5)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
        Text("Vergleich mit \(Onboarding.typingWordsPerMinute) Wörtern pro Minute beim Tippen, geschätzt.")
          .font(.system(size: 11)).foregroundStyle(Brand.faint)
      }
      if let tip = Onboarding.tip(afterDictations: 1) {
        Label("Nächster Tipp: \(tip)", systemImage: "lightbulb")
          .font(.system(size: 12.5)).foregroundStyle(Brand.ink).fixedSize(horizontal: false, vertical: true)
          .padding(.top, 4)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

import ApartaVoiceCore
import AVFoundation
import SwiftUI

struct HubView: View {
  @Bindable var model: AppModel
  let dictation: DictationController

  var body: some View {
    ZStack {
      BrandBackdrop()
      HStack(spacing: 0) {
        Sidebar(model: model)
        if model.settingsOpen {
          // A page like the others: every change is saved at once, so there is nothing to confirm.
          SettingsView(model: model, dictation: dictation)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.vertical, 10)
            .padding(.trailing, 10)
        } else {
          ScrollView {
            content
              .frame(maxWidth: 980)
              .padding(.horizontal, 44)
              .padding(.top, 54)
              .padding(.bottom, 48)
              .frame(maxWidth: .infinity)
          }
          .scrollContentBackground(.hidden)
        }
      }
    }
    .task {
      // Returning to the app refreshes right away (didBecomeActive); this only catches changes made meanwhile.
      while !Task.isCancelled {
        if Polling.shouldRefresh(windowVisible: NSApp.windows.contains { $0.canBecomeMain && $0.isVisible && $0.occlusionState.contains(.visible) }) {
          await model.refreshStatus()
        }
        try? await Task.sleep(for: .seconds(Polling.statusSeconds))
      }
    }
  }

  @ViewBuilder private var content: some View {
    switch model.page {
    case .home: HomeView(model: model, dictation: dictation)
    case .history: HistoryView(model: model, dictation: dictation)
    case .insights: InsightsView(model: model)
    case .dictionary: DictionaryView(model: model)
    case .snippets: SnippetsView(model: model)
    case .style: StyleView(model: model)
    case .models: ModelsView(model: model)
    case .transforms: TransformsView(model: model)
    case .notes: NotesView(model: model)
    }
  }
}

struct Sidebar: View {
  @Bindable var model: AppModel

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 9) {
        Image(nsImage: Brand.logo).resizable().frame(width: 26, height: 26).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        HStack(alignment: .firstTextBaseline, spacing: 1) {
          Text("Aparta").font(Brand.medium(20)).tracking(-0.8)
          Circle().fill(Brand.ink).frame(width: 4, height: 4)
          Text(" Voice").font(Brand.display(20)).tracking(-0.6).foregroundStyle(Brand.muted)
        }
        .foregroundStyle(Brand.ink)
      }
      .padding(.leading, 10)
      .padding(.top, 44)
      .padding(.bottom, 22)

      ForEach(Page.allCases) { page in
        NavItem(title: page.title, icon: page.icon, active: !model.settingsOpen && model.page == page) {
          model.page = page
          model.settingsOpen = false
        }
      }
      Spacer()
      // Only surfaces when something blocks dictation; a healthy app needs no "Bereit" badge.
      if model.setupBlocker != nil {
        StatusChip(model: model)
          .padding(.bottom, 8)
      }
      NavItem(title: "Einstellungen", icon: "gearshape", active: model.settingsOpen) { model.settingsOpen = true }
    }
    .padding(12)
    .frame(width: 228)
    .frame(maxHeight: .infinity, alignment: .top)
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .padding(10)
  }
}

struct NavItem: View {
  let title: String
  let icon: String
  let active: Bool
  let action: () -> Void
  @State private var hover = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        Image(systemName: icon).font(.system(size: 13.5)).frame(width: 18)
        Text(title).font(.system(size: 13.5, weight: active ? .semibold : .regular))
        Spacer()
      }
      .foregroundStyle(active ? Brand.ink : Brand.muted)
      .padding(.horizontal, 10)
      .frame(height: 34)
      .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Brand.ink.opacity(active ? 0.08 : (hover ? 0.04 : 0))))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hover = $0 }
    .animation(.easeOut(duration: 0.12), value: hover)
  }
}

struct StatusChip: View {
  let model: AppModel
  var body: some View {
    // Name the actual blocker: a missing permission otherwise hides behind a healthy engine line.
    let engineOK = model.engineStatus.ok
    Button {
      if engineOK || !model.microphoneAllowed {
        model.settingsSection = .general
        model.settingsOpen = true
      } else {
        model.page = .models
        model.settingsOpen = false
      }
    } label: {
      HStack(spacing: 8) {
        Circle().fill(Brand.orange).frame(width: 7, height: 7)
        VStack(alignment: .leading, spacing: 1) {
          Text("Einrichtung offen").font(.system(size: 12, weight: .medium)).foregroundStyle(Brand.ink)
          Text(model.setupBlocker ?? model.engineStatus.detail)
            .font(.system(size: 11)).foregroundStyle(Brand.muted).lineLimit(2)
        }
        Spacer(minLength: 0)
      }
      .padding(10)
      .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.orange.opacity(0.08)))
    }
    .buttonStyle(.plain)
  }
}

// MARK: Home

struct HomeView: View {
  @Bindable var model: AppModel
  let dictation: DictationController

  private var ready: Bool { model.setupBlocker == nil }

  private var greeting: String {
    let hour = Calendar.current.component(.hour, from: Date())
    let base = hour < 11 ? "Guten Morgen" : (hour < 18 ? "Hallo" : "Guten Abend")
    let name = model.settings.name.trimmingCharacters(in: .whitespaces)
    return name.isEmpty ? base : "\(base), \(name)"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 30) {
      VStack(alignment: .leading, spacing: 8) {
        Text(greeting).font(Brand.display(34)).tracking(-1).foregroundStyle(Brand.ink)
        // Readiness is the default and goes unannounced; only a blocker gets a line.
        if !ready {
          HStack(spacing: 7) {
            Circle().fill(Brand.orange).frame(width: 7, height: 7)
            Text("Einrichtung offen · \(model.setupBlocker ?? "")")
              .font(.system(size: 13)).foregroundStyle(Brand.muted)
          }
        }
      }

      HeroCard(model: model, dictation: dictation, ready: ready)

      // One tip per early dictation, then the page stays quiet.
      if let tip = Onboarding.tip(afterDictations: model.stats.count) {
        Label("Tipp: \(tip)", systemImage: "lightbulb")
          .font(.system(size: 13)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
      }

      StatsStrip(model: model)

      VStack(alignment: .leading, spacing: 12) {
        HStack(alignment: .firstTextBaseline) {
          Text("Zuletzt").font(Brand.medium(17)).foregroundStyle(Brand.ink)
          Spacer()
          if !model.data.transcripts.isEmpty {
            Button { model.page = .history } label: {
              HStack(spacing: 4) { Text("Ganzer Verlauf"); Image(systemName: "arrow.right") }
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Brand.muted)
            }
            .buttonStyle(.plain)
          }
        }
        let recent = Array(model.data.transcripts.prefix(4))
        if recent.isEmpty {
          GlassCard(radius: 16) {
            EmptyState(
              icon: "waveform", title: "Noch keine Diktate",
              text: model.settings.pushKey.map { "Halte \($0.short) in einer beliebigen App und sprich. Dein erstes Diktat steht danach hier." }
                ?? "Dein erstes Diktat steht danach hier.")
          }
        } else {
          VStack(spacing: 0) {
            ForEach(recent) { t in
              TranscriptRow(t: t, model: model, dictation: dictation, showDate: false)
              if t.id != recent.last?.id { Divider().overlay(Brand.line).padding(.leading, 96) }
            }
          }
          .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
      }
    }
  }
}

/// The one thing to do on this page: hold the key and speak. Shows the pill as it looks in use.
struct HeroCard: View {
  let model: AppModel
  let dictation: DictationController
  let ready: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .center, spacing: 28) {
        VStack(alignment: .leading, spacing: 14) {
          HStack(alignment: .firstTextBaseline, spacing: 10) {
            if let key = model.settings.pushKey {
              Text("Halte").font(Brand.display(26)).tracking(-0.6)
              KeyCap(text: key.short)
              Text("und sprich.").font(Brand.display(26)).tracking(-0.6)
            } else if let key = model.settings.handsFreeKey {
              Text("Drücke").font(Brand.display(26)).tracking(-0.6)
              KeyCap(text: key.short)
              Text("und sprich.").font(Brand.display(26)).tracking(-0.6)
            } else {
              Text("Klicke die Pille und sprich.").font(Brand.display(26)).tracking(-0.6)
            }
          }
          .foregroundStyle(Brand.ink)
          Text(model.settings.pushKey == nil
            ? "In jeder App. Nochmal drücken, und der bereinigte Text landet am Cursor. Tasten stellst du in den Einstellungen ein."
            : model.settings.handsFreeKey.map { "In jeder App. Beim Loslassen landet der bereinigte Text am Cursor. Freihand: \($0.short) drücken, sprechen, nochmal drücken." }
              ?? "In jeder App. Beim Loslassen landet der bereinigte Text am Cursor. Doppeltipp für Freihand.")
            .font(.system(size: 13.5)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
          Button(dictation.isRecording ? "Diktat beenden" : "Freihand ausprobieren") { dictation.toggleHandsFree() }
            .buttonStyle(.brandPrimary)
            .padding(.top, 4)
        }
        Spacer(minLength: 0)
        PillPreview(dictation: dictation)
      }
      .padding(26)

      if !model.accessibilityTrusted {
        Divider().overlay(Brand.line)
        HStack(spacing: 10) {
          Image(systemName: "hand.raised.fill").font(.system(size: 12)).foregroundStyle(Brand.orange)
          Text("Bedienungshilfen freigeben, damit die Taste überall funktioniert und Text eingefügt wird.")
            .font(.system(size: 12.5)).foregroundStyle(Brand.muted)
          Spacer()
          Button("Freigeben") {
            HotkeyMonitor.requestTrust()
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
          }
          .buttonStyle(.brand)
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 14)
      }
    }
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }
}

/// Miniature of the floating pill: a still waveform at rest, real input levels while recording.
/// No idle animation: a 20 fps timeline under a glass effect keeps the app and WindowServer drawing
/// for as long as the start page is open.
struct PillPreview: View {
  let dictation: DictationController

  var body: some View {
    let levels = dictation.isRecording ? dictation.levels : Self.restLevels
    HStack(spacing: 10) {
      Image(nsImage: Brand.logo).resizable().frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
      Waveform(levels: levels, maxHeight: 26)
    }
    .padding(.horizontal, 14)
    .frame(height: 44)
    .background(Capsule().fill(Color.black.opacity(0.8)))
    .glassEffect(.regular.tint(.black.opacity(0.3)), in: Capsule())
    .shadow(color: .black.opacity(0.2), radius: 12, y: 5)
    .padding(.trailing, 6)
    .accessibilityHidden(true)
  }

  static let restLevels: [Float] = Polling.restLevels
}

struct StatsStrip: View {
  let model: AppModel
  @State private var hover = false

  var body: some View {
    let stats = model.stats
    let streak = stats.currentStreak()
    HStack(spacing: 0) {
      item(stats.words.formatted(.number.notation(.compactName)), "Wörter diktiert")
      divider
      item("\(stats.wordsPerMinute)", "Wörter pro Minute")
      divider
      item("\(streak)", streak == 1 ? "Tag in Folge" : "Tage in Folge")
      divider
      item("\(stats.minutesSaved)", "Minuten gespart")
    }
    .padding(.vertical, 12)
    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.ink.opacity(hover ? 0.04 : 0)))
    .contentShape(Rectangle())
    .onHover { hover = $0 }
    .animation(.easeOut(duration: 0.12), value: hover)
    .onTapGesture { model.page = .insights }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isButton)
    .accessibilityHint("Öffnet die Statistiken")
    .accessibilityAction { model.page = .insights }
    .help("Zu den Statistiken")
  }

  private var divider: some View { Rectangle().fill(Brand.line).frame(width: 1, height: 34) }

  private func item(_ value: String, _ label: String) -> some View {
    VStack(spacing: 3) {
      Text(value).font(Brand.display(24)).tracking(-0.6).foregroundStyle(Brand.ink).monospacedDigit().contentTransition(.numericText())
      Text(label).font(.system(size: 11.5)).foregroundStyle(Brand.muted)
    }
    .frame(maxWidth: .infinity)
  }
}

// MARK: History

struct HistoryView: View {
  @Bindable var model: AppModel
  let dictation: DictationController
  @State private var query = ""
  @State private var filter: HistoryFilter = .all
  /// Rebuilt when the history, search or filter changes, not on every redraw.
  @State private var list = HistoryList()
  @State private var rebuildTask: Task<Void, Never>?

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      PageHeader(title: "Verlauf", subtitle: "\(model.data.transcripts.count) Diktate, nur auf diesem Mac gespeichert.")
      HStack(spacing: 10) {
        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Brand.faint)
          TextField("Text oder App suchen", text: $query).textFieldStyle(.plain).font(.system(size: 13))
        }
        .padding(.horizontal, 12)
        .frame(width: 280, height: 32)
        .glassEffect(.regular, in: Capsule())
        GlassSegmented(selection: $filter, width: 270)
        Spacer()
      }
      if list.isEmpty {
        GlassCard(radius: 16) {
          EmptyState(icon: "clock.arrow.circlepath", title: model.data.transcripts.isEmpty ? "Noch keine Diktate" : "Nichts gefunden",
            text: model.data.transcripts.isEmpty ? "\(model.settings.pushKey.map { "Halte \($0.short)" } ?? model.settings.handsFreeKey.map { "Drücke \($0.short)" } ?? "Klicke die Pille") in einer beliebigen App und sprich." : "Anderen Suchbegriff oder Filter versuchen.")
        }
      }
      // Lazy: with thousands of dictations only the rows on screen are built.
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(list.items) { item in
          switch item {
          case let .day(day):
            Text(dayTitle(day)).font(.system(size: 11, weight: .semibold)).tracking(0.6).foregroundStyle(Brand.faint)
              .padding(.top, item.id == list.items.first?.id ? 0 : 22)
              .padding(.bottom, 10)
          case let .row(t, first, last):
            TranscriptRow(t: t, model: model, dictation: dictation, showDate: false)
              .overlay(alignment: .bottom) { if !last { Rectangle().fill(Brand.line).frame(height: 1).padding(.leading, 96) } }
              .background(Brand.card)
              .clipShape(UnevenRoundedRectangle(
                topLeadingRadius: first ? 16 : 0, bottomLeadingRadius: last ? 16 : 0,
                bottomTrailingRadius: last ? 16 : 0, topTrailingRadius: first ? 16 : 0, style: .continuous))
          }
        }
      }
    }
    .onChange(of: model.data.transcripts, initial: true) { rebuild() }
    .onChange(of: filter) { rebuild() }
    .onChange(of: query) { rebuild(after: .milliseconds(120)) }
  }

  /// The plain list is ready at once. A search runs in the background after a short typing pause,
  /// so the text field never stutters; a newer search replaces the running one.
  private func rebuild(after delay: Duration = .zero) {
    rebuildTask?.cancel()
    let transcripts = model.data.transcripts, query = query, filter = filter
    guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
      list = HistoryList(transcripts, filter: filter)
      return
    }
    rebuildTask = Task {
      try? await Task.sleep(for: delay)
      guard !Task.isCancelled else { return }
      let found = await Task.detached { HistoryList(transcripts, query: query, filter: filter) }.value
      if !Task.isCancelled { list = found }
    }
  }

  private func dayTitle(_ d: Date) -> String {
    if Calendar.current.isDateInToday(d) { return "HEUTE" }
    if Calendar.current.isDateInYesterday(d) { return "GESTERN" }
    return d.formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased()
  }
}

struct TranscriptRow: View {
  let t: Transcript
  let model: AppModel
  let dictation: DictationController
  var showDate = false
  @State private var hover = false
  /// The buttons are built on the first hover and then stay, so an open menu survives leaving the row.
  /// Building a menu for every row made scrolling slow.
  @State private var actionsBuilt = false
  @State private var copied = false
  @State private var showRaw = false

  /// Space the buttons take, reserved from the start so the text does not rewrap on hover.
  private var actionsWidth: CGFloat { 28 + (t.audioFile != nil ? 30 : 0) + (t.status == .ok ? 30 : 0) }

  var body: some View {
    HStack(alignment: .top, spacing: 18) {
      Text(t.createdAt.formatted(date: .omitted, time: .shortened))
        .font(.system(size: 12)).foregroundStyle(Brand.faint).monospacedDigit()
        .frame(width: 60, alignment: .leading)
      VStack(alignment: .leading, spacing: 5) {
        switch t.status {
        case .ok:
          Text(showRaw ? t.rawText : t.finalText).font(.system(size: 13.5)).foregroundStyle(Brand.ink).textSelection(.enabled)
            .lineSpacing(2)
        case .empty:
          Text("Keine Sprache erkannt").font(.system(size: 13.5)).italic().foregroundStyle(Brand.faint)
        case .cancelled:
          Text("Abgebrochen").font(.system(size: 13.5)).italic().foregroundStyle(Brand.faint)
        case .error:
          Text(t.error ?? "Fehler").font(.system(size: 13.5)).foregroundStyle(Brand.danger)
        }
        HStack(spacing: 6) {
          if !t.appName.isEmpty {
            HStack(spacing: 5) {
              AppIcon(bundleID: t.appBundleID).frame(width: 15, height: 15)
              Text(t.appName).font(.system(size: 11, weight: .medium)).foregroundStyle(Brand.muted)
            }
            .padding(.trailing, 2)
          }
          if let l = t.language { meta(l.uppercased()) }
          meta(t.engine.title)
          if t.words > 0 { meta("\(t.words) Wörter · \(String(format: "%.0f", Double(t.durationMs) / 1000)) s") }
          if let tr = t.transform { meta(tr) }
          if t.flagged { Image(systemName: "flag.fill").font(.system(size: 10)).foregroundStyle(Brand.orange) }
        }
      }
      Spacer(minLength: 8)
      HStack(spacing: 4) {
        if actionsBuilt { actions }
      }
      .frame(width: actionsWidth, alignment: .trailing)
      .frame(minHeight: 26)
      .opacity(hover ? 1 : 0)
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 14)
    .background(Brand.ink.opacity(hover ? 0.03 : 0))
    .onHover {
      hover = $0
      if $0 { actionsBuilt = true }
    }
    .animation(.easeOut(duration: 0.12), value: hover)
  }

  @ViewBuilder private var actions: some View {
    if t.audioFile != nil { icon("play.fill", "Aufnahme abspielen") { play() } }
    if t.status == .ok { icon(copied ? "checkmark" : "doc.on.doc", "Kopieren") { copy() } }
    Menu {
      if t.status == .ok && t.rawText != t.finalText { Button(showRaw ? "Bearbeitete Fassung zeigen" : "Rohtext zeigen") { showRaw.toggle() } }
      if t.audioFile != nil { Button("Erneut transkribieren") { Task { await dictation.retry(t) } } }
      Button(t.flagged ? "Markierung entfernen" : "Markieren") { var c = t; c.flagged.toggle(); model.update(c) }
      Divider()
      Button("Löschen", role: .destructive) { model.delete(t) }
    } label: { Image(systemName: "ellipsis").frame(width: 26, height: 26).accessibilityLabel("Weitere Aktionen") }
      .menuStyle(.borderlessButton)
      .menuIndicator(.hidden)
      .frame(width: 28)
  }

  private func meta(_ s: String) -> some View {
    Text(s).font(.system(size: 11)).foregroundStyle(Brand.faint)
  }

  private func icon(_ name: String, _ help: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: name).font(.system(size: 11.5)).foregroundStyle(Brand.muted).frame(width: 26, height: 26)
        .contentTransition(.symbolEffect(.replace))
    }
    .buttonStyle(.plain)
    .help(help)
    .accessibilityLabel(help)
  }

  private func copy() {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(t.finalText, forType: .string)
    copied = true
    Task { try? await Task.sleep(for: .seconds(1.2)); copied = false }
  }

  private func play() {
    guard let f = t.audioFile else { return }
    AudioPlayback.shared.play(model.audioURL(f))
  }
}

/// The icon of the app a dictation went into, looked up once per bundle ID.
struct AppIcon: View {
  let bundleID: String
  /// Also remembers apps that are not installed (nil), so they are not searched again for every row.
  @MainActor private static var cache: [String: NSImage?] = [:]

  var body: some View {
    if let img = Self.icon(bundleID) {
      Image(nsImage: img).resizable().interpolation(.high)
    } else {
      Image(systemName: "app.dashed").resizable().scaledToFit().foregroundStyle(Brand.faint)
    }
  }

  @MainActor private static func icon(_ id: String) -> NSImage? {
    if let img = cache[id] { return img }
    guard !id.isEmpty else { return nil }
    let img = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
    cache[id] = .some(img)
    return img
  }
}

@MainActor
final class AudioPlayback {
  static let shared = AudioPlayback()
  private var player: AVAudioPlayer?
  func play(_ url: URL) {
    player?.stop()
    player = try? AVAudioPlayer(contentsOf: url)
    player?.play()
  }
}

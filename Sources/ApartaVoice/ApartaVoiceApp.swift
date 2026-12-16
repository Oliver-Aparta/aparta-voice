import ApartaVoiceCore
import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  let model: AppModel
  lazy var dictation = DictationController(model: model)
  var flowBar: FlowBarController?

  override init() {
    // First, before AppModel or the model downloader open the data folder under the new name.
    FileStore.migrateLegacyDirectory()
    model = AppModel()
    super.init()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    if MicTest.requested {
      Task { await MicTest.run(model: model) }
      return
    }
    Brand.registerFonts()
    model.applySystemSettings()
    dictation.start()
    flowBar = FlowBarController(model: model, dictation: dictation)
    // No permission dialogs at launch: the first-run setup asks for each one with an explanation first,
    // and the home page names whatever is still missing (Apple HIG, NN/g).
    Task {
      await model.refreshStatus()
      // Warm the selected engine so the first dictation is fast.
      await Engines.engine(model.settings.engine).prepare(model.settings)
      await model.refreshStatus()
    }
    // Permissions are changed in System Settings; check again whenever the user comes back.
    NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        Task { await self.model.refreshStatus() }
      }
    }
    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        Task { await Engines.engine(self.model.settings.engine).prepare(self.model.settings) }
      }
    }
  }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    // A loaded Parakeet model must be freed first, or ggml aborts during exit.
    Task {
      await ParakeetEngine.shutdown()
      sender.reply(toApplicationShouldTerminate: true)
    }
    return .terminateLater
  }

  func applicationWillTerminate(_ notification: Notification) { model.flush() }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct ApartaVoiceApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
  @Environment(\.openWindow) private var openWindow

  var body: some Scene {
    Window("Aparta Voice", id: "hub") {
      Group {
        if delegate.model.settings.onboardingDone {
          HubView(model: delegate.model, dictation: delegate.dictation)
        } else {
          OnboardingView(model: delegate.model, dictation: delegate.dictation)
        }
      }
        .preferredColorScheme(delegate.model.settings.theme == .system ? nil : (delegate.model.settings.theme == .dark ? .dark : .light))
        .tint(Brand.accent)
        .frame(minWidth: 980, minHeight: 640)
    }
    .windowStyle(.hiddenTitleBar)
    .defaultSize(width: 1240, height: 820)
    .commands {
      CommandGroup(replacing: .appInfo) {
        Button("Über Aparta Voice") { openWindow(id: "about"); NSApp.activate() }
      }
      CommandGroup(replacing: .appSettings) {
        Button("Einstellungen …") { delegate.model.settingsOpen = true }.keyboardShortcut(",")
      }
    }

    Window("Über Aparta Voice", id: "about") {
      AboutView(model: delegate.model)
        .preferredColorScheme(delegate.model.settings.theme == .system ? nil : (delegate.model.settings.theme == .dark ? .dark : .light))
        .tint(Brand.accent)
    }
    .windowResizability(.contentSize)
    .defaultPosition(.center)

    MenuBarExtra {
      MenuContent(model: delegate.model, dictation: delegate.dictation)
    } label: {
      Image(nsImage: {
        let img = Bundle.main.image(forResource: "trayTemplate") ?? NSImage(systemSymbolName: "mic", accessibilityDescription: nil)!
        img.size = NSSize(width: 16, height: 16)
        img.isTemplate = true
        return img
      }())
    }
  }
}

struct MenuContent: View {
  let model: AppModel
  let dictation: DictationController
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    Button("Aparta Voice öffnen") {
      openWindow(id: "hub")
      NSApp.activate()
    }
    Button(dictation.isRecording ? "Diktat beenden" : "Freihand-Diktat starten") { dictation.toggleHandsFree() }
    Button("Letztes Diktat einfügen") { dictation.pasteLast() }.disabled(model.lastText == nil)
    Button("Letztes Diktat kopieren") {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(model.lastText ?? "", forType: .string)
    }
    .disabled(model.lastText == nil)
    Divider()
    Button("Einstellungen …") {
      openWindow(id: "hub")
      model.settingsOpen = true
      NSApp.activate()
    }
    Button("Über Aparta Voice") {
      openWindow(id: "about")
      NSApp.activate()
    }
    Divider()
    Button("Aparta Voice beenden") { NSApp.terminate(nil) }.keyboardShortcut("q")
  }
}

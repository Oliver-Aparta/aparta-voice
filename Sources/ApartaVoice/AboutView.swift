import ApartaVoiceCore
import AppKit
import SwiftUI

// "Über Aparta Voice": version, own license, links to privacy, third-party licenses, legal notice and source.
// The legal notice is only a link to the website; no operator data lives in the app or the repository.
struct AboutView: View {
  let model: AppModel
  @Environment(\.openWindow) private var openWindow
  @Environment(\.dismissWindow) private var dismissWindow

  private var version: String {
    let info = Bundle.main.infoDictionary
    let short = info?["CFBundleShortVersionString"] as? String ?? "–"
    let build = info?["CFBundleVersion"] as? String
    return build.map { $0 == short ? "Version \(short)" : "Version \(short) (\($0))" } ?? "Version \(short)"
  }

  var body: some View {
    VStack(spacing: 14) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
      VStack(spacing: 3) {
        Text("Aparta Voice").font(Brand.display(22)).foregroundStyle(Brand.ink)
        Text(version).font(.system(size: 12)).foregroundStyle(Brand.faint).textSelection(.enabled)
      }
      Text(AppLicense.summary)
        .font(.system(size: 12)).foregroundStyle(Brand.muted)
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
      VStack(spacing: 8) {
        HStack(spacing: 14) {
          Button("Datenschutz") { open(.privacy) }
          Button("Drittlizenzen") { open(.legal) }
          Link("Lizenztext", destination: URL(string: AppLicense.url)!)
        }
        HStack(spacing: 14) {
          if let url = AppLinks.legalNotice { Link("Impressum", destination: url) }
          Link("Quellcode", destination: AppLinks.source)
        }
      }
      .buttonStyle(.link).font(.system(size: 12.5))
    }
    .padding(28)
    .frame(width: 380)
  }

  private func open(_ section: SettingsSection) {
    model.settingsSection = section
    model.settingsOpen = true
    openWindow(id: "hub")
    dismissWindow(id: "about")
    NSApp.activate()
  }
}

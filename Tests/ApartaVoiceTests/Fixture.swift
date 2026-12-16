import ApartaVoiceCore
import AppKit
@testable import ApartaVoice

/// An app model on a temporary folder with made-up dictations. Never touches the user's data or keychain.
@MainActor
final class Fixture {
  let directory: URL
  let model: AppModel
  lazy var dictation = DictationController(model: model)

  init(transcripts: [Transcript] = []) {
    directory = FileManager.default.temporaryDirectory.appendingPathComponent("aparta-app-tests-\(UUID().uuidString)", isDirectory: true)
    model = AppModel(store: FileStore(directory: directory), llmKey: "")
    model.data.transcripts = transcripts
  }

  deinit { try? FileManager.default.removeItem(at: directory) }

  /// Newest first, spread over `days` days, about 250 characters each, with some failed and flagged ones.
  nonisolated static func history(_ count: Int, days: Int, now: Date = Date()) -> [Transcript] {
    let apps = [("Notizen", "com.apple.Notes"), ("Mail", "com.apple.mail"), ("Weg", "example.not.installed")]
    return (0..<count).map { i in
      var t = Transcript()
      t.createdAt = now.addingTimeInterval(-Double(i) * Double(days) * 86_400 / Double(max(count, 1)))
      t.finalText = String(repeating: "Das ist ein Beispielsatz Nummer \(i). ", count: 2 + i % 11)
      t.rawText = "äh " + t.finalText
      t.words = Pipeline.countWords(t.finalText)
      t.durationMs = 4000 + i % 9 * 1000
      (t.appName, t.appBundleID) = apps[i % apps.count]
      t.audioFile = "\(i).wav"
      t.flagged = i % 50 == 0
      if i % 40 == 39 { t.status = .empty }
      return t
    }
  }

  static func scrollView(in view: NSView) -> NSScrollView? {
    if let s = view as? NSScrollView { return s }
    for v in view.subviews { if let s = scrollView(in: v) { return s } }
    return nil
  }
}

import AppKit

// Inserts text at the cursor of the frontmost app via the clipboard and ⌘V.
// Afterwards the clipboard either keeps the dictation or gets its previous content back, the latter only
// after the target app has actually read our text (data is provided lazily, so a read is observable).
@MainActor
final class Paster: NSObject, NSPasteboardItemDataProvider {
  private var pending = ""
  private var lastRead: Date?
  private var pasteSentAt = Date.distantPast
  private var ownedChangeCount = 0
  private var saved: [[NSPasteboard.PasteboardType: Data]] = []

  static func sendKey(_ code: CGKeyCode) {
    let src = CGEventSource(stateID: .hidSystemState)
    let down = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true)
    let up = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: false)
    down?.flags = .maskCommand
    up?.flags = .maskCommand
    down?.post(tap: .cghidEventTap)
    up?.post(tap: .cghidEventTap)
  }

  /// True when the frontmost app is still the one the text is meant for (empty: unknown, not checked).
  static func isFrontmost(_ bundleID: String) -> Bool {
    bundleID.isEmpty || NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleID
  }

  /// Returns false when the paste keystroke could not be sent; the text then stays on the clipboard.
  /// With `target`, it is only sent while that app is frontmost, so a dictation never lands in an app the user switched to.
  func paste(_ text: String, keepOnClipboard: Bool = false, target: String = "") async -> Bool {
    let pb = NSPasteboard.general
    saved = Self.snapshot(pb)
    pending = text
    lastRead = nil
    pb.clearContents()
    let item = NSPasteboardItem()
    item.setDataProvider(self, forTypes: [.string])
    // Clipboard managers skip transient items (nspasteboard.org), so dictations do not pile up in their history.
    item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
    pb.writeObjects([item])
    ownedChangeCount = pb.changeCount
    guard AXIsProcessTrusted() else { return false }
    try? await Task.sleep(for: .milliseconds(40))
    guard Self.isFrontmost(target) else {
      keep(text)
      return false
    }
    pasteSentAt = Date()
    Self.sendKey(9)  // V
    // Wait for a read after the keystroke plus a short quiet period, at most 1.5 s.
    let deadline = Date().addingTimeInterval(1.5)
    while Date() < deadline {
      try? await Task.sleep(for: .milliseconds(30))
      if let r = lastRead, Date().timeIntervalSince(r) > 0.25 { break }
    }
    if keepOnClipboard { keep(text) } else { restore() }
    return true
  }

  /// Replaces our lazy item with the plain text, so it can still be pasted after the next dictation.
  private func keep(_ text: String) {
    let pb = NSPasteboard.general
    saved = []
    guard pb.changeCount == ownedChangeCount else { return }
    pb.clearContents()
    pb.setString(text, forType: .string)
  }

  /// Every item with every type, so images and rich text survive, not only plain text.
  static func snapshot(_ pb: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
    pb.pasteboardItems?.map { item in
      Dictionary(uniqueKeysWithValues: item.types.compactMap { t in item.data(forType: t).map { (t, $0) } })
    } ?? []
  }

  static func write(_ snapshot: [[NSPasteboard.PasteboardType: Data]], to pb: NSPasteboard) {
    pb.clearContents()
    let items = snapshot.map { entry -> NSPasteboardItem in
      let item = NSPasteboardItem()
      for (type, data) in entry { item.setData(data, forType: type) }
      return item
    }
    if !items.isEmpty { pb.writeObjects(items) }
  }

  private func restore() {
    let pb = NSPasteboard.general
    // If the user copied something in the meantime, their clipboard wins.
    guard pb.changeCount == ownedChangeCount else { return }
    Self.write(saved, to: pb)
    saved = []
  }

  /// Reverts the last paste in the frontmost app (⌘Z), used before replacing it with a refined version.
  func undoLastPaste() async {
    Self.sendKey(6)  // Z
    try? await Task.sleep(for: .milliseconds(120))
  }

  /// Copies the current selection of the frontmost app. Returns "" if nothing is selected.
  func copySelection() async -> String {
    let pb = NSPasteboard.general
    let before = pb.changeCount
    let old = Self.snapshot(pb)
    Self.sendKey(8)  // C
    for _ in 0..<20 {
      try? await Task.sleep(for: .milliseconds(25))
      if pb.changeCount != before { break }
    }
    guard pb.changeCount != before else { return "" }
    let selection = pb.string(forType: .string) ?? ""
    Self.write(old, to: pb)
    return selection
  }

  nonisolated func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
    MainActor.assumeIsolated {
      if Date() >= pasteSentAt { lastRead = Date() }
      item.setString(pending, forType: type)
    }
  }
}

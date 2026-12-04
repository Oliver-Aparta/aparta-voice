import ApartaVoiceCore
import AppKit
import ApplicationServices

// After an insert, follows the focused text field for a while. When the user fixes a word of the
// dictation, the "heard → meant" pair is reported. Reads the field's text only, locally, never stores it.
@MainActor
final class CorrectionWatcher {
  var onCorrections: (([Learning.Correction]) -> Void)?
  private var task: Task<Void, Never>?
  private var run: Run?

  /// Per watch, so a cancelled run that is still winding down cannot learn after a new one started.
  private final class Run { var evaluate = true }

  static let watchSeconds: Double = 90

  func watch(inserted: String) {
    cancel()
    guard let app = NSWorkspace.shared.frontmostApplication else { return }
    let pid = app.processIdentifier
    let run = Run()
    self.run = run
    task = Task { [weak self] in
      // The field needs a moment to show the pasted text.
      var element: AXUIElement?
      var before: String?
      for _ in 0..<8 {
        try? await Task.sleep(for: .milliseconds(250))
        if Task.isCancelled { return }
        if let e = Self.focusedField(pid: pid), let v = Self.text(e), v.contains(inserted) {
          element = e
          before = v
          break
        }
      }
      guard let element, let before else { return }
      var last = before
      let end = Date().addingTimeInterval(Self.watchSeconds)
      while Date() < end, !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1))
        if Task.isCancelled { break }
        // Leaving the app or the field ends the edit; the last seen text counts.
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
          let now = Self.focusedField(pid: pid), CFEqual(now, element), let v = Self.text(element)
        else { break }
        last = v
      }
      guard let self, run.evaluate else { return }
      let found = Learning.corrections(inserted: inserted, before: before, after: last)
      if !found.isEmpty { self.onCorrections?(found) }
    }
  }

  /// Ends watching and evaluates what was seen so far (a new dictation is starting).
  func finish() {
    task?.cancel()
    task = nil
  }

  /// Ends watching without learning (the app itself is about to replace the text).
  func cancel() {
    run?.evaluate = false
    task?.cancel()
    task = nil
  }

  private static func focusedField(pid: pid_t) -> AXUIElement? {
    let app = AXUIElementCreateApplication(pid)
    // These calls run on the main thread with the hotkey event tap: a hung app must not block typing for seconds.
    AXUIElementSetMessagingTimeout(app, 0.25)
    var ref: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &ref) == .success, let ref,
      CFGetTypeID(ref) == AXUIElementGetTypeID()
    else { return nil }
    let element = ref as! AXUIElement
    var subrole: CFTypeRef?
    AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
    if (subrole as? String) == kAXSecureTextFieldSubrole { return nil }
    return element
  }

  private static func text(_ element: AXUIElement) -> String? {
    var ref: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &ref) == .success, let s = ref as? String, s.count < 50_000 else { return nil }
    return s
  }
}

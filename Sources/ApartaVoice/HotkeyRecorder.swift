import ApartaVoiceCore
import AppKit
import SwiftUI

// Click, then press the new dictation key: a single modifier (fn, right ⌥ …) pressed and released
// on its own, or a combination such as ⌃⌥Space. Esc cancels. Dictation is paused while recording.
struct HotkeyRecorder: View {
  @Binding var hotkey: Hotkey?
  let hotkeys: HotkeyMonitor
  /// Value the reset button restores; nil means the key is optional and can be cleared.
  var fallback: Hotkey?
  /// Can be cleared even though it has a default.
  var optional = false
  /// The other keys, which this one must not duplicate.
  var taken: [Hotkey?] = []
  let apply: (Hotkey?) -> Void
  @State private var recording = false
  @State private var monitor: Any?
  @State private var pendingModifier: Int?
  @State private var hint: String?

  var body: some View {
    VStack(alignment: .trailing, spacing: 5) {
      HStack(spacing: 6) {
        if let fallback, hotkey != fallback, !recording {
          Button { save(fallback) } label: { Image(systemName: "arrow.counterclockwise").frame(width: 24, height: 24) }
            .buttonStyle(.plain).foregroundStyle(Brand.muted).help("Auf \(fallback.title) zurücksetzen")
        }
        if hotkey != nil, fallback == nil || optional, !recording {
          Button { save(nil) } label: { Image(systemName: "xmark.circle.fill").frame(width: 24, height: 24) }
            .buttonStyle(.plain).foregroundStyle(Brand.muted).help("Taste entfernen")
        }
        Button { recording ? stop() : start() } label: {
          Text(recording ? "Taste drücken …" : hotkey?.title ?? "Nicht belegt")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(recording ? Brand.ink : hotkey == nil ? Brand.faint : Brand.ink)
            .frame(width: 200, height: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(recording ? Brand.ink.opacity(0.1) : Brand.ink.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(recording ? Brand.ink : Brand.line, lineWidth: recording ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Klicken und neue Taste oder Kombination drücken")
      }
      if let hint {
        Text(hint).font(.system(size: 11)).foregroundStyle(Brand.faint)
      }
    }
    .onDisappear { stop() }
  }

  private func start() {
    recording = true
    pendingModifier = nil
    hint = "Einzelne Sondertaste oder Kombination drücken · Esc bricht ab"
    hotkeys.paused = true
    monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
      handle(event)
      return nil
    }
  }

  private func handle(_ e: NSEvent) {
    let code = Int(e.keyCode)
    let flags = UInt64(e.modifierFlags.rawValue)
    if e.type == .flagsChanged {
      guard let m = Hotkey.modifierKeys[code] else { return }
      if flags & m.mask != 0 {
        pendingModifier = code
      } else if pendingModifier == code, flags & (Hotkey.Mask.combo | Hotkey.Mask.fn) == 0 {
        // Pressed and released on its own: this modifier alone is the new key.
        let h = Hotkey(keyCode: code)
        if taken.contains(h) { hint = "Diese Taste ist schon belegt" } else { save(h) }
      }
      return
    }
    pendingModifier = nil
    let mods = flags & Hotkey.Mask.combo
    if code == 53 && mods == 0 { return stop() }
    let key = Hotkey.keyName(code) ?? (e.charactersIgnoringModifiers ?? "").uppercased()
    let candidate = Hotkey(keyCode: code, modifiers: mods, key: key)
    guard candidate.isValid else {
      hint = "Mit ⌃ ⌥ ⇧ ⌘ kombinieren oder eine F-Taste nehmen"
      return
    }
    if taken.contains(candidate) { hint = "Diese Kombination ist schon belegt"; return }
    save(candidate)
  }

  private func save(_ h: Hotkey?) {
    hotkey = h
    apply(h)
    stop()
  }

  private func stop() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    recording = false
    pendingModifier = nil
    hint = nil
    hotkeys.paused = false
  }
}

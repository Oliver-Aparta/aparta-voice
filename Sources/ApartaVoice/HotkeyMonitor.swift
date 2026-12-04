import AppKit
import ApartaVoiceCore
import ApplicationServices

struct FrontApp: Sendable {
  var name = ""
  var bundleID = ""
  static func current() -> FrontApp {
    let app = NSWorkspace.shared.frontmostApplication
    return FrontApp(name: app?.localizedName ?? "", bundleID: app?.bundleIdentifier ?? "")
  }
}

enum HotkeyEvent {
  case down(control: Bool, app: FrontApp)
  case up
  case space
  case escape
  /// The separate hands-free key was pressed: start hands-free dictation, or insert if one is running.
  case toggleHandsFree(app: FrontApp)
  case transform(slot: Int, app: FrontApp)
  /// The agent key during a recording: switch agent mode on or off.
  case agent
  /// Another key was pressed while a modifier trigger was held (e.g. ⌘C): a shortcut, not a dictation.
  case interrupted
}

// Global keyboard monitoring through a session event tap. Needs the Accessibility permission.
@MainActor
final class HotkeyMonitor {
  static let digits: [Int: Int] = [18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9]

  var triggerEnabled = true {
    didSet { held = false }
  }
  var trigger: Hotkey = .fn {
    didSet { held = false }
  }
  var handsFree: Hotkey? {
    didSet { hfHeld = false; hfPending = false }
  }
  private var hfHeld = false
  var agentKey: Hotkey = .agent {
    didSet { agentPending = false }
  }
  /// A modifier-only agent key fires on release, and only if no other key was pressed meanwhile.
  private var agentPending = false
  /// A modifier-only hands-free key fires on release, and only if no other key was pressed meanwhile (⌘C is a shortcut).
  private var hfPending = false
  var recording = false
  /// While a new shortcut is being recorded in the settings, keys are not interpreted.
  var paused = false
  var onEvent: ((HotkeyEvent) -> Void)?
  private(set) var running = false
  private var held = false
  private var tap: CFMachPort?
  private var retry: Timer?

  static var trusted: Bool { AXIsProcessTrusted() }

  static func requestTrust() {
    let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    _ = AXIsProcessTrustedWithOptions(opts)
  }

  func start() {
    guard !running else { return }
    if install() { return }
    // Without Accessibility the tap cannot be created; keep trying until it is granted.
    retry?.invalidate()
    retry = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        if self.install() { self.retry?.invalidate() }
      }
    }
  }

  private func install() -> Bool {
    let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
    let me = Unmanaged.passUnretained(self).toOpaque()
    guard let t = CGEvent.tapCreate(
      tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
      eventsOfInterest: CGEventMask(mask),
      callback: { _, type, event, ref in
        let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(ref!).takeUnretainedValue()
        return MainActor.assumeIsolated { monitor.handle(type, event) }
      },
      userInfo: me)
    else { return false }
    tap = t
    CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0), .commonModes)
    CGEvent.tapEnable(tap: t, enable: true)
    running = true
    return true
  }

  private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
      return Unmanaged.passUnretained(event)
    }
    let pass = Unmanaged.passUnretained(event)
    if paused { return pass }
    let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
    let flags = event.flags.rawValue
    if let hf = handsFree {
      if type == .flagsChanged, let mask = hf.holdMask, code == hf.keyCode {
        let now = flags & mask != 0
        if now { hfPending = true } else if hfPending {
          hfPending = false
          onEvent?(.toggleHandsFree(app: .current()))
        }
        return pass
      }
      if !hf.isModifierOnly, code == hf.keyCode {
        if type == .keyUp {
          guard hfHeld else { return pass }
          hfHeld = false
          return nil
        }
        if hfHeld { return nil }
        if hf.matches(keyCode: code, flags: flags) {
          hfHeld = true
          onEvent?(.toggleHandsFree(app: .current()))
          return nil
        }
      }
      if type == .keyDown { hfPending = false }
    }
    if recording, type == .flagsChanged, let mask = agentKey.holdMask, code == agentKey.keyCode {
      if flags & mask != 0 { agentPending = true } else if agentPending {
        agentPending = false
        onEvent?(.agent)
      }
      return pass
    }
    if type == .keyDown { agentPending = false }
    if type == .flagsChanged {
      if triggerEnabled, let mask = trigger.holdMask, code == trigger.keyCode {
        let now = flags & mask != 0
        if now != held {
          held = now
          if now {
            onEvent?(.down(control: flags & Hotkey.Mask.control != 0 && mask != Hotkey.Mask.control, app: .current()))
          } else {
            onEvent?(.up)
          }
        }
      }
      return pass
    }
    // A key combination: pressing starts, releasing the key ends. Its events never reach the app.
    if triggerEnabled, !trigger.isModifierOnly, code == trigger.keyCode {
      if type == .keyUp {
        guard held else { return pass }
        held = false
        onEvent?(.up)
        return nil
      }
      if held { return nil }  // key repeat
      if trigger.matches(keyCode: code, flags: flags) {
        held = true
        onEvent?(.down(control: flags & Hotkey.Mask.control != 0 && trigger.modifiers & Hotkey.Mask.control == 0, app: .current()))
        return nil
      }
    }
    guard type == .keyDown else { return pass }
    if code == 49 && held {  // Space while the trigger is held: switch to hands-free.
      onEvent?(.space)
      return nil
    }
    if code == 53 && recording {  // Escape cancels a recording and never reaches the app.
      onEvent?(.escape)
      return nil
    }
    // The agent key toggles agent mode and never reaches the app. Extra held modifiers (a ⌘ push-to-talk key) are fine.
    let agentMods = agentKey.modifiers & Hotkey.Mask.combo
    if recording, !agentKey.isModifierOnly, code == agentKey.keyCode, flags & agentMods == agentMods {
      if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 { onEvent?(.agent) }
      return nil
    }
    if held && trigger.isModifierOnly { onEvent?(.interrupted) }
    let f = event.flags
    if f.contains(.maskControl) && f.contains(.maskAlternate) && !f.contains(.maskCommand), let slot = Self.digits[code] {
      onEvent?(.transform(slot: slot, app: .current()))
      return nil
    }
    return pass
  }
}

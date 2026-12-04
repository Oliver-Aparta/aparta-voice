import ApartaVoiceCore
import AppKit
import SwiftUI

// The floating pill. At rest a small glass capsule with the Brand mark; while dictating it opens up
// around the live waveform, with a short hint above it. Always above other apps, never takes focus,
// and can be dragged anywhere with the left mouse button. Dropped near the middle of an edge it snaps
// there; at the left/right edge it stands upright.
final class FlowBarPanel: NSPanel {
  static let size = NSSize(width: 440, height: 96)

  init() {
    super.init(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    isFloatingPanel = true
    level = .statusBar
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    backgroundColor = .clear
    isOpaque = false
    hasShadow = false
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

final class FirstMouseHostingView<V: View>: NSHostingView<V> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

extension BarDock {
  /// Left/right docks stand the pill upright.
  var isVertical: Bool { self == .left || self == .right }
}

@MainActor
final class FlowBarController {
  private(set) static weak var current: FlowBarController?
  let panel = FlowBarPanel()
  private let model: AppModel
  private let dictation: DictationController
  private lazy var spring = PanelSpring(panel: panel)
  private let ghost = SnapGhost()

  init(model: AppModel, dictation: DictationController) {
    self.model = model
    self.dictation = dictation
    // Content anchored to the pill's edge: the pill grows away from the edge and the
    // transparent rest of the panel lets clicks through to the apps below.
    panel.contentView = FirstMouseHostingView(rootView: FlowBarView(dictation: dictation, model: model, onDrag: { [weak self] in self?.drag($0) }))
    placeInitially()
    observe()
    Self.current = self
  }

  /// Horizontal docks use a wide, flat panel; left/right docks a narrow, tall one: upright pill plus a compact hint beside it.
  static func panelSize(_ dock: BarDock) -> NSSize {
    dock.isVertical ? NSSize(width: 232, height: 320) : FlowBarPanel.size
  }

  /// Release within this distance of an edge's middle and the pill snaps there; anywhere else it stays where it was dropped.
  private static let snapDistance: CGFloat = 130
  private static let inset: CGFloat = 18

  /// Pill center relative to the panel origin, per layout (the pill sits at the panel's bottom/top/leading/trailing edge).
  private static func pillOffset(_ dock: BarDock) -> NSPoint {
    let s = panelSize(dock)
    switch dock {
    case .free, .bottom: return NSPoint(x: s.width / 2, y: 21)
    case .top: return NSPoint(x: s.width / 2, y: s.height - 21)
    case .left: return NSPoint(x: 21, y: s.height / 2)
    case .right: return NSPoint(x: s.width - 21, y: s.height / 2)
    }
  }

  /// Where the pill center rests when docked to an edge of this screen: clear of the menu bar and Dock,
  /// but centered on the whole screen along the edge so it looks exactly in the middle.
  private static func dockCenter(_ dock: BarDock, on screen: NSScreen?) -> NSPoint {
    guard let screen else { return .zero }
    let f = screen.frame, v = screen.visibleFrame
    switch dock {
    case .free, .bottom: return NSPoint(x: f.midX, y: v.minY + inset + 21)
    case .top: return NSPoint(x: f.midX, y: v.maxY - inset - 21)
    case .left: return NSPoint(x: v.minX + inset + 21, y: f.midY)
    case .right: return NSPoint(x: v.maxX - inset - 21, y: f.midY)
    }
  }

  private static func origin(forCenter c: NSPoint, dock: BarDock) -> NSPoint {
    let o = pillOffset(dock)
    return NSPoint(x: c.x - o.x, y: c.y - o.y)
  }

  private var pillCenter: NSPoint {
    let o = Self.pillOffset(model.settings.barDock)
    return NSPoint(x: panel.frame.origin.x + o.x, y: panel.frame.origin.y + o.y)
  }

  /// Lays the panel out for `dock` with the pill centered on `center` (no animation).
  private func place(_ dock: BarDock, center: NSPoint) {
    panel.setFrame(NSRect(origin: Self.origin(forCenter: center, dock: dock), size: Self.panelSize(dock)), display: true)
  }

  private func placeInitially() {
    let dock = model.settings.barDock
    // The saved origin also tells which screen the pill was on, so a docked pill comes back on that screen.
    let saved = model.settings.barOrigin.flatMap { $0.count == 2 ? NSPoint(x: $0[0], y: $0[1]) : nil }
    let center = saved.map { NSPoint(x: $0.x + Self.pillOffset(dock).x, y: $0.y + Self.pillOffset(dock).y) }
    let screen = center.flatMap { c in NSScreen.screens.first { $0.frame.contains(c) } }
    if dock != .free {
      place(dock, center: Self.dockCenter(dock, on: screen ?? NSScreen.screens.first))
    } else if let center, screen != nil {
      place(.free, center: center)
    } else {
      // The primary display (with the menu bar), not whatever screen happens to be key at launch.
      place(.free, center: Self.dockCenter(.bottom, on: NSScreen.screens.first))
    }
  }

  /// Back to the middle of the bottom edge of the primary display.
  func resetPosition() {
    snap(to: .bottom, center: Self.dockCenter(.bottom, on: NSScreen.screens.first))
  }

  // Keeps the panel visible according to the setting and the current dictation state.
  private func observe() {
    withObservationTracking {
      _ = dictation.mode
      _ = model.settings.showBarAlways
    } onChange: {
      Task { @MainActor [weak self] in
        self?.updateVisibility()
        self?.observe()
      }
    }
    updateVisibility()
  }

  func updateVisibility() {
    if model.settings.showBarAlways || dictation.mode != .idle { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
  }

  /// Re-lays the pill out for `dock` where it is, then springs it to `center`.
  private func snap(to dock: BarDock, center: NSPoint) {
    let current = pillCenter
    model.settings.barDock = dock
    place(dock, center: current)
    let target = Self.origin(forCenter: center, dock: dock)
    model.settings.barOrigin = [target.x, target.y]
    spring.move(to: target)
  }

  private var dragStart: (mouse: NSPoint, center: NSPoint)?
  private var dragTracker: Timer?

  // The pill follows the mouse 1:1 everywhere, across screens. Edges only matter on release.
  // SwiftUI only starts the drag: once it runs, the pointer and button are polled directly, because a fast
  // flick can outrun the window and SwiftUI then never reports the release.
  func drag(_ phase: DragPhase) {
    switch phase {
    case .changed:
      guard dragStart == nil else { return }
      spring.stop()
      let center = pillCenter
      dragStart = (NSEvent.mouseLocation, center)
      if model.settings.barDock != .free {
        model.settings.barDock = .free
        place(.free, center: center)
      }
      let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.trackDrag() }
      }
      RunLoop.main.add(timer, forMode: .common)
      dragTracker = timer
      trackDrag()
    case .ended:
      endDrag()
    }
  }

  private func trackDrag() {
    guard let start = dragStart else { return }
    guard NSEvent.pressedMouseButtons & 1 != 0 else { return endDrag() }
    let mouse = NSEvent.mouseLocation
    place(.free, center: NSPoint(x: start.center.x + mouse.x - start.mouse.x, y: start.center.y + mouse.y - start.mouse.y))
    // Preview where a release would snap to: an outline at the target, with a haptic tick on entering it.
    if let target = snapTarget(mouse: mouse) {
      if ghost.dock != target.dock { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
      ghost.show(target.dock, center: target.center)
      panel.orderFrontRegardless()
    } else {
      ghost.hide()
    }
  }

  private func endDrag() {
    dragTracker?.invalidate()
    dragTracker = nil
    guard dragStart != nil else { return }
    dragStart = nil
    ghost.hide()
    let mouse = NSEvent.mouseLocation
    if let target = snapTarget(mouse: mouse) {
      snap(to: target.dock, center: target.center)
      return
    }
    // Dropped freely: keep the whole pill on the screen under the mouse.
    let v = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.screens.first)?.visibleFrame ?? .zero
    let c = pillCenter, margin: CGFloat = 40
    let clamped = NSPoint(x: min(max(c.x, v.minX + margin), v.maxX - margin), y: min(max(c.y, v.minY + 20), v.maxY - 20))
    let origin = Self.origin(forCenter: clamped, dock: .free)
    model.settings.barOrigin = [origin.x, origin.y]
    if clamped != c { spring.move(to: origin) }
  }
}

extension FlowBarController {
  /// The edge a release right now would snap to, if the pill is close enough to one.
  fileprivate func snapTarget(mouse: NSPoint) -> (dock: BarDock, center: NSPoint)? {
    let center = pillCenter
    let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.screens.first
    var best = Self.snapDistance
    var target: (dock: BarDock, center: NSPoint)?
    for d in [BarDock.bottom, .top, .left, .right] {
      let c = Self.dockCenter(d, on: screen)
      let dist = hypot(c.x - center.x, c.y - center.y)
      if dist < best { best = dist; target = (d, c) }
    }
    return target
  }
}

/// Dashed outline marking the spot the pill will snap to when released. Click-through, fades in and out.
@MainActor
final class SnapGhost {
  private static let size = NSSize(width: 120, height: 120)
  private let panel: NSPanel
  private(set) var dock: BarDock?

  init() {
    panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    panel.level = .statusBar
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.isReleasedWhenClosed = false
    panel.alphaValue = 0
  }

  func show(_ dock: BarDock, center: NSPoint) {
    let origin = NSPoint(x: center.x - Self.size.width / 2, y: center.y - Self.size.height / 2)
    guard self.dock != dock || panel.frame.origin != origin else { return }
    self.dock = dock
    panel.contentView = NSHostingView(rootView: SnapGhostView(vertical: dock.isVertical))
    panel.setFrameOrigin(origin)
    panel.orderFrontRegardless()
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = 0.14
      panel.animator().alphaValue = 1
    }
  }

  func hide() {
    guard dock != nil else { return }
    dock = nil
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = 0.16
      panel.animator().alphaValue = 0
    } completionHandler: { [panel] in
      MainActor.assumeIsolated { if panel.alphaValue == 0 { panel.orderOut(nil) } }
    }
  }
}

struct SnapGhostView: View {
  let vertical: Bool
  @State private var appeared = false

  var body: some View {
    Capsule()
      .fill(Color.black.opacity(0.22))
      .overlay(Capsule().strokeBorder(.white.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, dash: [5, 3.5])))
      .frame(width: vertical ? 36 : 78, height: vertical ? 78 : 36)
      .shadow(color: .black.opacity(0.3), radius: 5)
      .scaleEffect(appeared ? 1 : 0.8)
      .frame(width: 120, height: 120)
      .onAppear { withAnimation(.spring(response: 0.26, dampingFraction: 0.65)) { appeared = true } }
  }
}

/// Moves a window with a critically-damped-ish spring (a touch of overshoot), retargetable mid-flight.
@MainActor
final class PanelSpring {
  private weak var panel: NSWindow?
  private var timer: Timer?
  private var pos = NSPoint.zero
  private var vel = CGVector.zero
  private var target = NSPoint.zero
  private var last = Date()

  init(panel: NSWindow) { self.panel = panel }

  func move(to t: NSPoint) {
    guard let panel else { return }
    if timer == nil { pos = panel.frame.origin; vel = .zero }
    target = t
    last = Date()
    guard timer == nil else { return }
    let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.step() }
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
  }

  func stop() {
    timer?.invalidate()
    timer = nil
  }

  private func step() {
    guard let panel else { return stop() }
    let now = Date()
    var remaining = min(now.timeIntervalSince(last), 1.0 / 30)
    last = now
    // Stiffness 340, damping 30: settles in ~0.35 s with a small overshoot.
    let k: CGFloat = 340, c: CGFloat = 30, h = 1.0 / 480
    while remaining > 0 {
      let dt = CGFloat(min(h, remaining))
      vel.dx += (k * (target.x - pos.x) - c * vel.dx) * dt
      vel.dy += (k * (target.y - pos.y) - c * vel.dy) * dt
      pos.x += vel.dx * dt
      pos.y += vel.dy * dt
      remaining -= Double(dt)
    }
    if hypot(target.x - pos.x, target.y - pos.y) < 0.5, hypot(vel.dx, vel.dy) < 8 {
      panel.setFrameOrigin(target)
      return stop()
    }
    panel.setFrameOrigin(NSPoint(x: pos.x.rounded(), y: pos.y.rounded()))
  }
}

enum DragPhase { case changed, ended }

struct FlowBarView: View {
  let dictation: DictationController
  let model: AppModel
  let onDrag: (DragPhase) -> Void
  @State private var hovering = false
  @State private var showHint = false
  @State private var hintTask: Task<Void, Never>?
  @State private var idleDragging = false

  private var trigger: String { model.settings.pushKey?.short ?? model.settings.handsFreeKey?.short ?? "" }

  private var agentKey: String { model.settings.agentKey.short }
  private var dock: BarDock { model.settings.barDock }
  private var vertical: Bool { dock.isVertical }
  private var frameAlignment: Alignment {
    switch dock {
    case .left: .leading
    case .right: .trailing
    case .top: .top
    default: .bottom
    }
  }

  var body: some View {
    let size = FlowBarController.panelSize(dock)
    Group {
      if vertical {
        // Upright pill at the edge, hint and quick actions beside it.
        HStack(spacing: 8) {
          if dock == .right { hintStack; pillStack } else { pillStack; hintStack }
        }
        .padding(dock == .left ? .leading : .trailing, 6)
      } else {
        VStack(spacing: 8) {
          if dock == .top { pillStack } else { hintStack; pillStack }
          if dock == .top { hintStack }
        }
        .padding(dock == .top ? .top : .bottom, 6)
      }
    }
    .frame(width: size.width, height: size.height, alignment: frameAlignment)
    .animation(.spring(response: 0.34, dampingFraction: 0.8), value: dictation.mode)
    .animation(.spring(response: 0.32, dampingFraction: 0.72), value: dictation.agent)
    .animation(.spring(response: 0.3, dampingFraction: 0.78), value: vertical)
    .animation(.easeOut(duration: 0.16), value: hovering)
    .animation(.easeOut(duration: 0.2), value: showHint)
    .onChange(of: dictation.mode) { _, mode in flashHint(for: mode) }
    .onChange(of: dictation.agent) { _, _ in flashHint(for: dictation.mode) }
  }

  private var quickActions: [QuickActions.Action] {
    QuickActions.actions.filter { !model.settings.hiddenQuickActions.contains($0.id) }
  }

  @ViewBuilder private var hintStack: some View {
    Group {
      if case let .done(id) = dictation.mode, model.llmStatus.ok, !quickActions.isEmpty {
        QuickActions(dictation: dictation, transcript: id, actions: quickActions, dock: dock)
          .transition(vertical ? sideTransition : .opacity.combined(with: .offset(y: 8)).combined(with: .scale(scale: 0.96, anchor: .bottom)))
      } else if vertical {
        if case let .message(text, error) = dictation.mode {
          SideHint(text: Text(text), lines: 4, tint: error ? Color(red: 1, green: 0.78, blue: 0.7) : .white)
            .transition(sideTransition)
        } else if let hint = sideHint, showHint || hovering {
          SideHint(text: hint).transition(sideTransition)
        }
      } else if let hint, showHint || hovering {
        hint
          .font(.system(size: 12))
          .foregroundStyle(.white)
          .padding(.horizontal, 12)
          .frame(height: 26)
          .background(Capsule().fill(Color.black.opacity(0.82)))
          .glassEffect(.regular.tint(.black.opacity(0.4)), in: Capsule())
          .transition(.opacity.combined(with: .offset(y: 6)))
          .allowsHitTesting(false)
      }
    }
  }

  private var pillStack: some View {
    Group {
      capsule
        .onHover { inside in
          hovering = inside
          if case .done = dictation.mode { dictation.holdDone = inside }
        }
        .gesture(
          DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { _ in onDrag(.changed) }
            .onEnded { _ in onDrag(.ended) }
        )
    }
  }

  /// Beside an upright pill the hint moves in from the pill, not from below.
  private var sideTransition: AnyTransition {
    .opacity.combined(with: .offset(x: dock == .right ? 6 : -6))
  }

  /// Short form of `hint` for left/right docks, where every extra word reaches further into the screen.
  private var sideHint: Text? {
    switch dictation.mode {
    case .idle:
      if model.settings.pushKey == nil, model.settings.handsFreeKey == nil { return Text("Klicken zum Diktieren") }
      return Text("Diktieren mit **\(trigger)**")
    case .recording(handsFree: false, command: true):
      return Text("Anweisung sprechen")
    case .recording(_, command: false) where dictation.agent:
      return Text("Agent aktiv")
    case .recording(handsFree: false, _):
      return Text("Loslassen zum Einfügen")
    case .recording(handsFree: true, _):
      return Text("**\(model.settings.handsFreeKey?.short ?? trigger)** zum Einfügen")
    default:
      return nil
    }
  }

  /// Hint above the pill: shortly after a dictation starts, and while hovering the resting pill.
  private var hint: Text? {
    switch dictation.mode {
    case .idle:
      if model.settings.pushKey == nil {
        return model.settings.handsFreeKey == nil ? Text("Klicken zum Diktieren") : Text("Klicken oder **\(trigger)** drücken zum Diktieren")
      }
      return Text("Klicken oder **\(trigger)** halten zum Diktieren")
    case .recording(handsFree: false, command: true):
      return Text("Anweisung sprechen · Loslassen zum Ausführen")
    case .recording(_, command: false) where dictation.agent:
      return Text("Agent aktiv · Anweisungen einfach mitsprechen · **\(agentKey)** aus")
    case .recording(handsFree: false, _):
      return Text("Loslassen zum Einfügen · **\(trigger) + Leertaste** für Freihand · **\(agentKey)** Agent")
    case .recording(handsFree: true, _):
      return Text("**\(model.settings.handsFreeKey?.short ?? trigger)** oder ✓ zum Einfügen · **\(agentKey)** Agent · **Esc** bricht ab")
    case .done:
      return nil
    default:
      return nil
    }
  }

  private func flashHint(for mode: BarMode) {
    hintTask?.cancel()
    guard case .recording = mode else { showHint = false; return }
    showHint = true
    hintTask = Task {
      try? await Task.sleep(for: .seconds(2.6))
      guard !Task.isCancelled else { return }
      showHint = false
    }
  }

  private var logo: some View {
    Image(nsImage: Brand.logo)
      .resizable()
      .interpolation(.high)
      .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
  }

  @ViewBuilder private var capsule: some View {
    Group {
      switch dictation.mode {
      case .idle:
        pillFrame(lead: 9, trail: 9, thickness: 28) {
          logo.frame(width: 17, height: 17)
          stack(spacing: 2.5) {
            ForEach(0..<5, id: \.self) { i in
              let len: CGFloat = [5, 8, 11, 8, 5][i]
              Capsule().fill(.white.opacity(0.6)).frame(width: vertical ? len : 2.5, height: vertical ? 2.5 : len)
            }
          }
        }
        .contentShape(Capsule())
        // One gesture for click and drag: a Button here would swallow the drag, so the resting pill could not be moved.
        .gesture(
          DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { v in
              // A fresh press: forget a drag whose end SwiftUI never reported.
              if v.translation == .zero { idleDragging = false }
              if idleDragging || hypot(v.translation.width, v.translation.height) > 3 {
                idleDragging = true
                onDrag(.changed)
              }
            }
            .onEnded { _ in
              if idleDragging { onDrag(.ended) } else { dictation.toggleHandsFree() }
              idleDragging = false
            }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Diktat starten")
        .accessibilityAction { dictation.toggleHandsFree() }
      case let .recording(handsFree, command):
        pillFrame(lead: 7, trail: handsFree ? 5 : 12) {
          logo.frame(width: 18, height: 18)
          if handsFree {
            circleButton("xmark", filled: false, help: "Abbrechen (Esc)") { dictation.cancel(silent: false) }
          }
          if command {
            Image(systemName: "pencil").font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.blue)
          }
          Waveform(levels: dictation.levels, tint: command ? Brand.blue : .white, vertical: vertical)
          if handsFree {
            circleButton("checkmark", filled: true, help: "Fertig") { dictation.finish() }
          }
        }
      case let .processing(label):
        pillFrame(lead: 7, trail: vertical ? 9 : 12) {
          logo.frame(width: 18, height: 18)
          ProgressDots(vertical: vertical)
          // Upright there is no room for the label; the dots alone say "working".
          if !vertical {
            Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.85))
          }
        }
      case .done:
        pillFrame(lead: 7, trail: 5) {
          logo.frame(width: 18, height: 18)
          SuccessCheck()
        }
      case let .message(_, error) where vertical:
        // Upright the text sits beside the pill (see hintStack).
        pillFrame(lead: 7, trail: 9) {
          logo.frame(width: 18, height: 18)
          Image(systemName: error ? "exclamationmark.triangle.fill" : "info.circle.fill")
            .font(.system(size: 11))
            .foregroundStyle(error ? Color(red: 1, green: 0.62, blue: 0.5) : .white.opacity(0.8))
        }
      case let .message(text, error):
        HStack(spacing: 8) {
          logo.frame(width: 18, height: 18)
          Image(systemName: error ? "exclamationmark.triangle.fill" : "info.circle.fill")
            .font(.system(size: 11))
            .foregroundStyle(error ? Color(red: 1, green: 0.62, blue: 0.5) : .white.opacity(0.8))
          Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(.white).lineLimit(1)
        }
        .padding(.leading, 7)
        .padding(.trailing, 12)
        .frame(height: 29)
      }
    }
    .background(Capsule().fill(Color.black.opacity(0.72)))
    .glassEffect(.regular.tint(.black.opacity(0.3)), in: Capsule())
    .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
    .overlay {
      if showsAgentRing { AgentRing().transition(.opacity.combined(with: .scale(scale: 1.12))) }
    }
    .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
    .scaleEffect(hovering && dictation.mode == .idle ? 1.08 : 1)
    .help("Aparta Voice – ziehen zum Verschieben")
  }

  private var showsAgentRing: Bool {
    guard dictation.agent else { return false }
    switch dictation.mode {
    case .recording, .processing: return true
    default: return false
    }
  }

  /// Horizontal or vertical stack, depending on the dock.
  private func stack<C: View>(spacing: CGFloat, @ViewBuilder _ content: () -> C) -> some View {
    let layout = vertical ? AnyLayout(VStackLayout(spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))
    return layout(content)
  }

  /// Pill body: content along the pill's long axis, `lead`/`trail` padding at its ends, fixed thickness across.
  private func pillFrame<C: View>(lead: CGFloat, trail: CGFloat, thickness: CGFloat = 29, @ViewBuilder _ content: () -> C) -> some View {
    stack(spacing: 8, content)
      .padding(vertical ? .top : .leading, lead)
      .padding(vertical ? .bottom : .trailing, trail)
      .frame(width: vertical ? thickness : nil, height: vertical ? nil : thickness)
  }

  private func circleButton(_ icon: String, filled: Bool, help: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 9, weight: .bold))
        .foregroundStyle(filled ? Color.black : .white)
        .frame(width: 20, height: 20)
        .background(Circle().fill(filled ? Color.white : Color.white.opacity(0.22)))
    }
    .buttonStyle(.plain)
    .help(help)
  }
}

/// Agent mode: a second border around the pill in the logo gradient, slowly circling (still with Reduce Motion).
struct AgentRing: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  // The pill is always dark glass, so the ring uses the dark-mode hues of the Brand gradient.
  private static let warm = Color(red: 0xF0 / 255, green: 0x8A / 255, blue: 0x5B / 255)
  private static let cool = Color(red: 0x9A / 255, green: 0xA3 / 255, blue: 0xEE / 255)

  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
      let turn = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.2) / 3.2
      Capsule()
        .strokeBorder(
          AngularGradient(colors: [Self.warm, Self.cool, Self.warm], center: .center, angle: .degrees(turn * 360)),
          lineWidth: 2)
    }
    .padding(-3.5)
    .shadow(color: Self.cool.opacity(0.5), radius: 5)
    .allowsHitTesting(false)
    .accessibilityLabel("Agent-Modus aktiv")
  }
}

/// White disc that pops in, then the check is drawn into it.
struct SuccessCheck: View {
  @State private var drawn = false

  var body: some View {
    ZStack {
      Circle().fill(.white).scaleEffect(drawn ? 1 : 0.3).opacity(drawn ? 1 : 0)
      CheckShape()
        .trim(from: 0, to: drawn ? 1 : 0)
        .stroke(Color.black, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        .frame(width: 9, height: 7)
    }
    .frame(width: 20, height: 20)
    .onAppear {
      withAnimation(.spring(response: 0.3, dampingFraction: 0.62)) { drawn = true }
    }
    .accessibilityLabel("Eingefügt")
  }
}

struct CheckShape: Shape {
  func path(in r: CGRect) -> Path {
    var p = Path()
    p.move(to: CGPoint(x: r.minX, y: r.midY + r.height * 0.05))
    p.addLine(to: CGPoint(x: r.minX + r.width * 0.36, y: r.maxY))
    p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
    return p
  }
}

/// Compact bubble beside an upright pill: as narrow as its text, wraps instead of reaching further into the screen.
struct SideHint: View {
  let text: Text
  var lines = 2
  var tint: Color = .white

  var body: some View {
    CappedWidth(maxWidth: 180) {
      text
        .font(.system(size: 11.5))
        .foregroundStyle(tint)
        .lineLimit(lines)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(minHeight: 26)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.black.opacity(0.82)))
        .glassEffect(.regular.tint(.black.opacity(0.4)), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
    .allowsHitTesting(false)
  }
}

/// Sizes its content to fit, but never wider than `maxWidth`. A plain `.frame(maxWidth:)` would stretch short text to the cap.
struct CappedWidth: Layout {
  let maxWidth: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    subviews.first?.sizeThatFits(ProposedViewSize(width: min(proposal.width ?? maxWidth, maxWidth), height: nil)) ?? .zero
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
  }
}

/// Quick refinements of the dictation that was just inserted, shown next to the success pill.
/// Which ones appear is chosen in the settings. Beside an upright pill they are an icon column; the title opens on hover.
struct QuickActions: View {
  typealias Action = (id: String, title: String, icon: String)
  let dictation: DictationController
  let transcript: UUID
  let actions: [Action]
  let dock: BarDock
  @State private var hovered: String?

  static let actions: [Action] = [
    ("polish", "Polish", "sparkles"), ("prompt", "Enhance", "wand.and.stars"), ("correct", "Correct", "textformat.abc"),
  ]

  var body: some View {
    let layout = dock.isVertical
      ? AnyLayout(VStackLayout(alignment: dock == .right ? .trailing : .leading, spacing: 5))
      : AnyLayout(HStackLayout(spacing: 5))
    layout {
      ForEach(actions, id: \.id) { a in
        Button { Task { await dictation.refine(a.id, transcript: transcript) } } label: {
          let titled = !dock.isVertical || hovered == a.id
          HStack(spacing: 5) {
            // The icon stays at the pill's side, so it does not jump when the title opens.
            if titled && dock == .right { title(a) }
            Image(systemName: a.icon).font(.system(size: 10.5, weight: .semibold))
            if titled && dock != .right { title(a) }
          }
          .foregroundStyle(.white)
          .padding(.horizontal, titled ? 11 : 0)
          .frame(minWidth: 26, minHeight: 26)
          .background(Capsule().fill(Color.black.opacity(0.78)))
          .glassEffect(.regular.tint(.black.opacity(0.35)).interactive(), in: Capsule())
          .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(a.title)
        .onHover { hovered = $0 ? a.id : (hovered == a.id ? nil : hovered) }
      }
    }
    .animation(.easeOut(duration: 0.14), value: hovered)
    .onHover { dictation.holdDone = $0 }
  }

  private func title(_ a: Action) -> some View {
    Text(a.title).font(.system(size: 12, weight: .medium)).fixedSize()
  }
}

/// Live input level: few narrow bars, tall swings. Quiet speech is boosted so the pill clearly reacts.
struct Waveform: View {
  let levels: [Float]
  var tint: Color = .white
  var maxHeight: CGFloat = 22
  var vertical = false

  var body: some View {
    let layout = vertical ? AnyLayout(VStackLayout(spacing: 2.5)) : AnyLayout(HStackLayout(spacing: 2.5))
    layout {
      ForEach(Array(levels.enumerated()), id: \.offset) { i, level in
        // Center bars swing the most, which reads as a voice rather than a meter.
        let center = 1 - abs(Double(i) - Double(levels.count - 1) / 2) / (Double(levels.count) / 2)
        let boosted = CGFloat(sqrt(Double(max(level, 0))))
        let len = max(3, 3 + boosted * (maxHeight - 3) * CGFloat(0.45 + 0.55 * center))
        Capsule()
          .fill(tint)
          .frame(width: vertical ? len : 2.5, height: vertical ? 2.5 : len)
      }
    }
    .frame(width: vertical ? maxHeight : nil, height: vertical ? nil : maxHeight)
    .animation(.spring(response: 0.16, dampingFraction: 0.6), value: levels)
  }
}

struct ProgressDots: View {
  var vertical = false

  var body: some View {
    // 30 fps is plenty for three fading dots; uncapped it follows the display (up to 120 Hz).
    TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
      let t = context.date.timeIntervalSinceReferenceDate
      let layout = vertical ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
      layout {
        ForEach(0..<3, id: \.self) { i in
          Circle()
            .fill(.white)
            .frame(width: 4.5, height: 4.5)
            .opacity(0.35 + 0.65 * max(0, sin(t * 5 - Double(i) * 0.7)))
        }
      }
    }
  }
}

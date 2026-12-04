import ApartaVoiceCore
import SwiftUI

struct InsightsView: View {
  let model: AppModel

  var body: some View {
    let ok = model.okTranscripts
    let fixesDict = ok.reduce(0) { $0 + $1.fixes.dictionary }
    let fixesClean = ok.reduce(0) { $0 + $1.fixes.cleanup }
    VStack(alignment: .leading, spacing: 22) {
      PageHeader(title: "Statistiken", subtitle: "Alles wird lokal aus deinem Verlauf berechnet.")
      HStack(alignment: .top, spacing: 16) {
        GlassCard(radius: 16) {
          VStack(alignment: .leading, spacing: 10) {
            big("\(model.wordsPerMinute)", "Wörter pro Minute")
            SpeedGauge(wpm: model.wordsPerMinute).frame(maxWidth: 220).frame(maxWidth: .infinity).padding(.top, 6)
            Text("Strich = Tippen (≈ 40 WpM)").font(.system(size: 11.5)).foregroundStyle(Brand.muted)
          }
          .frame(maxHeight: .infinity, alignment: .top)
        }
        GlassCard(radius: 16) {
          VStack(alignment: .leading, spacing: 10) {
            big("\(fixesDict + fixesClean)", "Korrekturen")
            Spacer(minLength: 16)
            row("Bereinigt (Füllwörter, Wiederholungen)", fixesClean)
            row("Wörterbuch-Korrekturen", fixesDict)
          }
          .frame(maxHeight: .infinity, alignment: .top)
        }
        GlassCard(radius: 16) {
          VStack(alignment: .leading, spacing: 10) {
            big(model.totalWords.formatted(), "Wörter diktiert")
            Spacer(minLength: 16)
            row("Diktate", ok.count)
            row("Sprechzeit (Min.)", ok.reduce(0) { $0 + $1.durationMs } / 60_000)
          }
          .frame(maxHeight: .infinity, alignment: .top)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      HStack(alignment: .top, spacing: 16) {
        GlassCard(radius: 16) {
          VStack(alignment: .leading, spacing: 14) {
            Text("Nach App-Kategorie").font(Brand.medium(17)).foregroundStyle(Brand.ink)
            let total = max(ok.count, 1)
            ForEach(AppCategory.allCases) { c in
              let n = ok.filter { $0.category == c }.count
              HStack(spacing: 12) {
                ZStack(alignment: .leading) {
                  Capsule().fill(Brand.ink.opacity(0.06))
                  Capsule().fill(Brand.ink.opacity(0.75)).frame(width: max(4, 120 * CGFloat(n) / CGFloat(total)))
                }
                .frame(width: 120, height: 8)
                Text("\(Int((Double(n) / Double(total) * 100).rounded())) %").font(.system(size: 12)).monospacedDigit().foregroundStyle(Brand.muted).frame(width: 40, alignment: .trailing)
                Text(c.title).font(.system(size: 13)).foregroundStyle(Brand.ink)
                Spacer()
                Text("\(n)").font(.system(size: 12)).foregroundStyle(Brand.faint).monospacedDigit()
              }
            }
            let apps = Dictionary(grouping: ok.filter { !$0.appName.isEmpty }, by: \.appName).mapValues(\.count).sorted { $0.value > $1.value }.prefix(5)
            if !apps.isEmpty {
              Divider().overlay(Brand.line)
              Text("Häufigste Apps: " + apps.map { "\($0.key) (\($0.value))" }.joined(separator: ", "))
                .font(.system(size: 12)).foregroundStyle(Brand.muted)
            }
          }
          .frame(maxHeight: .infinity, alignment: .top)
        }
        GlassCard(radius: 16) {
          VStack(alignment: .leading, spacing: 14) {
            HStack {
              Text("\(model.currentStreak) Tage in Folge").font(Brand.medium(17)).foregroundStyle(Brand.ink)
              Spacer()
              Text("Rekord: \(model.longestStreak)").font(.system(size: 12)).foregroundStyle(Brand.muted)
            }
            Spacer(minLength: 0)
            Heatmap(byDay: Dictionary(grouping: ok) { Calendar.current.startOfDay(for: $0.createdAt) })
          }
          .frame(maxHeight: .infinity, alignment: .top)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  private func big(_ value: String, _ label: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(value).font(Brand.display(34)).tracking(-1).foregroundStyle(Brand.ink).monospacedDigit().contentTransition(.numericText())
      Text(label.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.6).foregroundStyle(Brand.faint)
    }
  }

  private func row(_ label: String, _ value: Int) -> some View {
    HStack {
      Text(label).font(.system(size: 12.5)).foregroundStyle(Brand.muted)
      Spacer()
      Text("\(value)").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Brand.ink).monospacedDigit()
    }
  }
}

/// Half-circle speed gauge (0–220 WpM). Sweeps in from zero; a tick marks typing speed (40 WpM).
struct SpeedGauge: View {
  let wpm: Int
  static let maxWpm = 220.0
  static let typing = 40.0
  @State private var shown = 0.0

  var body: some View {
    GeometryReader { geo in
      let line: CGFloat = 12
      let radius = min(geo.size.width / 2, geo.size.height) - line / 2
      let center = CGPoint(x: geo.size.width / 2, y: geo.size.height - line / 2)
      let arc = GaugeArc(center: center, radius: radius)
      ZStack {
        arc.stroke(Brand.ink.opacity(0.08), style: StrokeStyle(lineWidth: line, lineCap: .round))
        arc.trim(from: 0, to: shown)
          .stroke(
            AngularGradient(colors: [Brand.ramp(0), Brand.ramp(0.5), Brand.ramp(1)], center: .init(x: center.x / geo.size.width, y: center.y / geo.size.height), startAngle: .degrees(180), endAngle: .degrees(360)),
            style: StrokeStyle(lineWidth: line, lineCap: .round))
          .opacity(shown > 0.001 ? 1 : 0)
        // Typing reference tick.
        let a = Angle.degrees(180 + 180 * Self.typing / Self.maxWpm).radians
        Path { p in
          p.move(to: CGPoint(x: center.x + cos(a) * (radius - line), y: center.y + sin(a) * (radius - line)))
          p.addLine(to: CGPoint(x: center.x + cos(a) * (radius + line), y: center.y + sin(a) * (radius + line)))
        }
        .stroke(Brand.muted, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
      }
    }
    .aspectRatio(2, contentMode: .fit)
    .onAppear { animate() }
    .onChange(of: wpm) { animate() }
    .accessibilityLabel("\(wpm) Wörter pro Minute")
  }

  private func animate() {
    withAnimation(.spring(response: 0.7, dampingFraction: 1).delay(0.1)) {
      shown = min(Double(wpm) / Self.maxWpm, 1)
    }
  }
}

struct GaugeArc: Shape {
  let center: CGPoint
  let radius: CGFloat
  func path(in rect: CGRect) -> Path {
    var p = Path()
    p.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
    return p
  }
}

/// Contribution-style heatmap. Shows as many weeks as fit the available width (up to one year).
/// The cube toggle folds the flat grid up into an isometric skyline: one camera swings from straight down
/// to the corner while each week's bars rise in a wave from the oldest week to the newest, and back.
/// In the skyline, hovering or clicking a bar shows that day's numbers.
struct Heatmap: View {
  let byDay: [Date: [Transcript]]
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var skyline = false
  @State private var width: CGFloat = 0
  @State private var morphStart: Date?
  @State private var morphFrom = 0.0
  @State private var hovered: Date?
  @State private var pinned: Date?
  @State private var tipSize: CGSize = .zero
  @Namespace private var toggleNS
  private let cell: CGFloat = 13
  private let gap: CGFloat = 4
  private let labelWidth: CGFloat = 18
  private let maxWeeks = 53
  private let duration = 1.3

  private struct Day {
    let date: Date, week: Int, weekday: Int, count: Int, words: Int, seconds: Int, future: Bool, today: Bool
  }

  private struct Grid {
    let weeks: Int, days: [Day], maxCount: Int
  }

  /// One projected box, in painter's order. Sides are nil while too thin to see.
  private struct Bar {
    let day: Day, top: [CGPoint], left: [CGPoint]?, right: [CGPoint]?
  }

  var body: some View {
    let g = layout()
    VStack(alignment: .leading, spacing: 8) {
      TimelineView(.animation(paused: morphStart == nil)) { tl in
        let t = progress(at: tl.date)
        let e = Self.ease(t)
        let flat = 7 * cell + 6 * gap
        let height = flat + (skylineHeight(g) - flat) * e
        let settled = skyline && morphStart == nil
        Group {
          if morphStart == nil && !skyline {
            grid(g)
          } else {
            let size = CGSize(width: width, height: height)
            Canvas { ctx, size in draw(&ctx, scene(size: size, t: t, grid: g), grid: g, e: e) }
              .onContinuousHover { phase in
                guard settled else { return }
                if case .active(let p) = phase { hovered = hit(p, size: size, grid: g)?.date } else { hovered = nil }
              }
              .gesture(SpatialTapGesture().onEnded { v in
                guard settled else { return }
                let d = hit(v.location, size: size, grid: g)?.date
                pinned = d == pinned ? nil : d
              })
              .overlay(alignment: .topLeading) { if settled { tooltip(size: size, grid: g) } }
              .accessibilityLabel("Aktivität als 3D-Skyline")
          }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: height, alignment: .topLeading)
      }
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
      HStack(spacing: 4) {
        Text("Weniger").font(.system(size: 10)).foregroundStyle(Brand.faint)
        ForEach([0.0, 0.35, 0.65, 1.0], id: \.self) { v in
          RoundedRectangle(cornerRadius: 2).fill(v == 0 ? Brand.ink.opacity(0.06) : Brand.ramp(v)).frame(width: 10, height: 10)
        }
        Text("Mehr").font(.system(size: 10)).foregroundStyle(Brand.faint)
        Spacer()
        viewToggle
      }
    }
  }

  // MARK: Layout

  private func layout() -> Grid {
    let weeks = min(maxWeeks, max(1, Int((width - labelWidth) / (cell + gap))))
    let cal = Calendar.current
    let today = cal.startOfDay(for: Date())
    let weekday = (cal.component(.weekday, from: today) + 5) % 7  // Monday = 0
    let start = cal.date(byAdding: .day, value: -(weeks - 1) * 7 - weekday, to: today)!
    var days: [Day] = []
    for w in 0..<weeks {
      for d in 0..<7 {
        let day = cal.date(byAdding: .day, value: w * 7 + d, to: start)!
        let ts = byDay[day] ?? []
        days.append(Day(
          date: day, week: w, weekday: d, count: ts.count, words: ts.reduce(0) { $0 + $1.words },
          seconds: ts.reduce(0) { $0 + $1.durationMs } / 1000, future: day > today, today: day == today))
      }
    }
    return Grid(weeks: weeks, days: days, maxCount: max(byDay.values.map(\.count).max() ?? 1, 1))
  }

  private func color(_ d: Day, _ g: Grid) -> Color {
    d.count == 0 ? Brand.ink.opacity(0.06) : Brand.ramp(Double(d.count) / Double(g.maxCount))
  }

  private func grid(_ g: Grid) -> some View {
    HStack(alignment: .top, spacing: gap) {
      VStack(alignment: .leading, spacing: gap) {
        ForEach(Array(Self.weekdayLabels.enumerated()), id: \.offset) { _, label in
          Text(label).font(.system(size: 9)).foregroundStyle(Brand.faint).frame(width: labelWidth, height: cell, alignment: .leading)
        }
      }
      ForEach(0..<g.weeks, id: \.self) { w in
        VStack(spacing: gap) {
          ForEach(0..<7, id: \.self) { d in
            let day = g.days[w * 7 + d]
            RoundedRectangle(cornerRadius: 3)
              .fill(day.future ? Color.clear : color(day, g))
              .overlay(RoundedRectangle(cornerRadius: 3).stroke(day.today ? Brand.ink.opacity(0.5) : .clear))
              .frame(width: cell, height: cell)
              .help("\(day.date.formatted(date: .abbreviated, time: .omitted)): \(day.count) Diktate, \(day.words) Wörter")
          }
        }
      }
    }
  }

  private static let weekdayLabels = ["Mo", "", "Mi", "", "Fr", "", "So"]

  // MARK: Day details

  private var active: Date? { hovered ?? pinned }

  private func tooltip(size: CGSize, grid g: Grid) -> some View {
    let bar = active.flatMap { a in scene(size: size, t: 1, grid: g).first { $0.day.date == a } }
    return Group {
      if let bar {
        let d = bar.day
        let tx = bar.top.map(\.x).reduce(0, +) / 4
        let ty = bar.top.map(\.y).min() ?? 0
        let half = tipSize.width / 2
        let cx = min(max(tx, half + 2), size.width - half - 2)
        VStack(spacing: 0) {
          VStack(alignment: .leading, spacing: 3) {
            Text(d.date.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
              .font(.system(size: 11, weight: .semibold))
            Text(d.count == 0 ? "Keine Diktate" : Self.summary(d))
              .font(.system(size: 11)).opacity(0.8).monospacedDigit()
          }
          .padding(.horizontal, 9).padding(.vertical, 6)
          .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Brand.ink))
          Triangle().fill(Brand.ink).frame(width: 10, height: 5).offset(x: tx - cx)
        }
        .foregroundStyle(Brand.onInk)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { tipSize = $0 }
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        .offset(x: cx - half, y: ty - tipSize.height - 4)
        .allowsHitTesting(false)
        .transition(.opacity)
      }
    }
    .animation(.easeOut(duration: 0.12), value: active)
  }

  private static func summary(_ d: Day) -> String {
    let time = d.seconds < 60 ? "\(d.seconds) s" : "\(d.seconds / 60):\(String(format: "%02d", d.seconds % 60)) Min."
    let wpm = d.seconds > 3 ? " · \(Int(Double(d.words) / (Double(d.seconds) / 60))) WpM" : ""
    return "\(d.count) \(d.count == 1 ? "Diktat" : "Diktate") · \(d.words.formatted()) Wörter · \(time)\(wpm)"
  }

  private func hit(_ p: CGPoint, size: CGSize, grid g: Grid) -> Day? {
    for bar in scene(size: size, t: 1, grid: g).reversed() {
      if Self.contains(bar.top, p) || bar.left.map({ Self.contains($0, p) }) == true || bar.right.map({ Self.contains($0, p) }) == true {
        return bar.day
      }
    }
    return nil
  }

  /// Point in a convex quad: the point sits on the same side of every edge.
  private static func contains(_ q: [CGPoint], _ p: CGPoint) -> Bool {
    var sign = 0.0
    for k in 0..<q.count {
      let a = q[k], b = q[(k + 1) % q.count]
      let cross = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
      if abs(cross) < 1e-9 { continue }
      if sign == 0 { sign = cross > 0 ? 1 : -1 } else if (cross > 0 ? 1 : -1) != sign { return false }
    }
    return sign != 0
  }

  // MARK: Morph

  private var viewToggle: some View {
    HStack(spacing: 0) {
      segment("square.grid.2x2", "Flache Heatmap", on: false)
      segment("cube", "3D-Skyline", on: true)
    }
    .padding(2)
    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Brand.line))
    .animation(.smooth(duration: 0.35), value: skyline)
  }

  private func segment(_ symbol: String, _ label: String, on: Bool) -> some View {
    let selected = skyline == on
    return Button { if !selected { toggle() } } label: {
      Image(systemName: symbol)
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(selected ? Brand.onInk : Brand.muted)
        .frame(width: 26, height: 20)
        .background {
          if selected { RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Brand.accent).matchedGeometryEffect(id: "selection", in: toggleNS) }
        }
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(label)
    .accessibilityLabel(label)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  /// Linear morph time: 0 = flat heat map, 1 = skyline. The camera eases it, the bars wave it.
  private func progress(at date: Date) -> Double {
    let target = skyline ? 1.0 : 0.0
    guard let start = morphStart else { return target }
    let step = date.timeIntervalSince(start) / duration
    return target > morphFrom ? min(target, morphFrom + step) : max(target, morphFrom - step)
  }

  private func toggle() {
    let now = Date()
    let current = progress(at: now)
    skyline.toggle()
    hovered = nil
    pinned = nil
    guard !reduceMotion else { morphStart = nil; return }
    morphFrom = current
    morphStart = now
    let remaining = abs((skyline ? 1 : 0) - current) * duration
    Task { @MainActor in
      try? await Task.sleep(for: .seconds(remaining + 0.05))
      if morphStart == now { morphStart = nil }
    }
  }

  private static func ease(_ x: Double) -> Double {
    let t = min(max(x, 0), 1)
    return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
  }

  /// 0 → 1 as a bar rises; the wave sweeps oldest week → newest, with a slight weekday stagger.
  private static func rise(_ t: Double, _ week: Int, _ weeks: Int, _ day: Int) -> Double {
    let delay = (weeks > 1 ? Double(week) / Double(weeks - 1) : 0) * 0.36 + Double(day) / 6 * 0.06
    return 1 - pow(1 - min(max((t - delay) / 0.58, 0), 1), 3)
  }

  /// Bar height in cell units. Empty days are thin slabs.
  private static func barHeight(_ count: Int, _ maxCount: Int) -> Double {
    count > 0 ? 0.4 + pow(Double(count) / Double(maxCount), 0.85) * 5.6 : 0.2
  }

  private struct Camera {
    let cs, sn, se, ce: Double
    /// e = 0 looks straight down (a plain heat map), e = 1 is the isometric corner view.
    init(_ e: Double) {
      let yaw = e * .pi / 4
      let elev = .pi / 2 + (34 * .pi / 180 - .pi / 2) * e
      cs = cos(yaw); sn = sin(yaw); se = sin(elev); ce = cos(elev)
    }
    func project(_ x: Double, _ y: Double, _ z: Double) -> CGPoint {
      CGPoint(x: x * cs - y * sn, y: (x * sn + y * cs) * se - z * ce)
    }
  }

  private func bounds(_ cam: Camera, _ days: [Day], _ zs: [Double], inset off: Double, side w: Double) -> CGRect {
    var minX = Double.infinity, maxX = -Double.infinity, minY = Double.infinity, maxY = -Double.infinity
    for (i, d) in days.enumerated() {
      let x0 = Double(d.week) + off, y0 = Double(d.weekday) + off
      for (x, y) in [(x0, y0), (x0 + w, y0), (x0, y0 + w), (x0 + w, y0 + w)] {
        for z in [0, zs[i]] {
          let p = cam.project(x, y, z)
          minX = min(minX, p.x); maxX = max(maxX, p.x); minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
      }
    }
    return CGRect(x: minX, y: minY, width: max(maxX - minX, 1e-6), height: max(maxY - minY, 1e-6))
  }

  private func skylineHeight(_ g: Grid) -> CGFloat {
    let days = g.days.filter { !$0.future }
    guard width > 0, !days.isEmpty else { return 7 * cell + 6 * gap }
    let b = bounds(Camera(1), days, days.map { Self.barHeight($0.count, g.maxCount) }, inset: 0.05, side: 0.9)
    return min(max(b.height / b.width * (width - 20) + 20, 150), 260)
  }

  /// Projects every past day into screen space, farthest first. Drawing and hit-testing share it.
  private func scene(size: CGSize, t: Double, grid g: Grid) -> [Bar] {
    let e = Self.ease(t)
    let cam = Camera(e)
    let unit = Double(cell + gap)
    let w = Double(cell) / unit + (0.9 - Double(cell) / unit) * e
    let off = (1 - w) / 2
    let days = g.days.filter { !$0.future }
    guard !days.isEmpty else { return [] }
    let zs = days.map { Self.rise(t, $0.week, g.weeks, $0.weekday) * Self.barHeight($0.count, g.maxCount) }

    // Fit the scene to the canvas, blended from the flat grid's exact pixel layout so the swap is seamless.
    let b = bounds(cam, days, zs, inset: off, side: w)
    let pad = 10 * e
    let aw = size.width - 2 * pad, ah = size.height - 2 * pad
    let fs = min(aw / b.width, ah / b.height)
    let fox = pad + (aw - b.width * fs) / 2 - b.minX * fs
    let foy = pad + (ah - b.height * fs) / 2 - b.minY * fs
    let flatX = Double(labelWidth + gap) - off * unit, flatY = -off * unit
    let s = unit + (fs - unit) * e
    let ox = flatX + (fox - flatX) * e
    let oy = flatY + (foy - flatY) * e
    func pt(_ x: Double, _ y: Double, _ z: Double) -> CGPoint {
      let p = cam.project(x, y, z)
      return CGPoint(x: ox + p.x * s, y: oy + p.y * s)
    }

    let order = days.indices.sorted {
      (Double(days[$0].week) + 0.5) * cam.sn + (Double(days[$0].weekday) + 0.5) * cam.cs
        < (Double(days[$1].week) + 0.5) * cam.sn + (Double(days[$1].weekday) + 0.5) * cam.cs
    }
    return order.map { i in
      let d = days[i]
      let x0 = Double(d.week) + off, y0 = Double(d.weekday) + off, x1 = x0 + w, y1 = y0 + w
      let z = zs[i] + (d.date == active ? 0.6 * e : 0)
      let sides = z * cam.ce * s > 0.35
      return Bar(
        day: d,
        top: [pt(x0, y0, z), pt(x1, y0, z), pt(x1, y1, z), pt(x0, y1, z)],
        left: sides ? [pt(x0, y1, 0), pt(x1, y1, 0), pt(x1, y1, z), pt(x0, y1, z)] : nil,
        right: sides ? [pt(x1, y0, 0), pt(x1, y1, 0), pt(x1, y1, z), pt(x1, y0, z)] : nil)
    }
  }

  private func draw(_ ctx: inout GraphicsContext, _ bars: [Bar], grid g: Grid, e: Double) {
    let radius = 3 - 2 * e
    for bar in bars {
      let d = bar.day
      let fill = color(d, g)
      let lit = d.date == active
      for (face, shade) in [(bar.left, 0.16), (bar.right, 0.3)] {
        guard let face else { continue }
        let path = Self.quad(face, radius: 0)
        ctx.fill(path, with: .color(fill))
        ctx.fill(path, with: .color(.black.opacity(shade)))
        if lit { ctx.fill(path, with: .color(.white.opacity(0.14))) }
      }
      let top = Self.quad(bar.top, radius: radius)
      ctx.fill(top, with: .color(fill))
      if lit {
        ctx.fill(top, with: .color(.white.opacity(0.18)))
        ctx.stroke(top, with: .color(Brand.ink.opacity(0.85)), lineWidth: 1.5)
      } else if d.today {
        ctx.stroke(top, with: .color(Brand.ink.opacity(0.5)), lineWidth: 1)
      }
    }

    // Weekday labels belong to the flat view; they fade rather than pop.
    var labels = ctx
    labels.opacity = 1 - min(max(e / 0.4, 0), 1)
    if labels.opacity > 0.004 {
      let unit = Double(cell + gap)
      for (d, label) in Self.weekdayLabels.enumerated() where !label.isEmpty {
        labels.draw(Text(label).font(.system(size: 9)).foregroundStyle(Brand.faint), at: CGPoint(x: 0, y: Double(d) * unit + Double(cell) / 2), anchor: .leading)
      }
    }
  }

  private static func quad(_ p: [CGPoint], radius r: Double) -> Path {
    Path { path in
      guard r > 0.3 else { path.addLines(p); path.closeSubpath(); return }
      path.move(to: CGPoint(x: (p[3].x + p[0].x) / 2, y: (p[3].y + p[0].y) / 2))
      for k in 0..<4 { path.addArc(tangent1End: p[k], tangent2End: p[(k + 1) % 4], radius: r) }
      path.closeSubpath()
    }
  }
}

private struct Triangle: Shape {
  func path(in rect: CGRect) -> Path {
    Path { p in
      p.move(to: CGPoint(x: rect.minX, y: rect.minY))
      p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
      p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
      p.closeSubpath()
    }
  }
}

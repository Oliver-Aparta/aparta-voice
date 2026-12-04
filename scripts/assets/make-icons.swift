// Draws Aparta Voice app icon variants (1024 px) in the APA family look.
// Usage: swift scripts/assets/make-icons.swift <out-dir>
import AppKit

let S: CGFloat = 1024
let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."

func hex(_ v: UInt32, _ a: CGFloat = 1) -> NSColor {
  NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a)
}

let ink = hex(0x252525)
let orange = hex(0xF6B087)
let paleBlue = hex(0xC6D5E0)
let white = hex(0xFBFBF9)

func squircle() -> NSBezierPath { NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: S, height: S), xRadius: 230, yRadius: 230) }

// Light APA field: orange from the bottom-left, pale blue from the top-right (y grows downward).
func lightField() {
  squircle().addClip()
  white.setFill()
  NSRect(x: 0, y: 0, width: S, height: S).fill()
  let ctx = NSGraphicsContext.current!.cgContext
  let space = CGColorSpace(name: CGColorSpace.sRGB)!
  let og = CGGradient(colorsSpace: space, colors: [orange.cgColor, orange.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
  ctx.drawRadialGradient(og, startCenter: CGPoint(x: 0, y: S), startRadius: 0, endCenter: CGPoint(x: 0, y: S), endRadius: S * 0.85, options: [])
  let bg = CGGradient(colorsSpace: space, colors: [paleBlue.cgColor, paleBlue.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
  ctx.drawRadialGradient(bg, startCenter: CGPoint(x: S, y: 0), startRadius: 0, endCenter: CGPoint(x: S, y: 0), endRadius: S * 0.95, options: [])
}

func darkField() {
  squircle().addClip()
  hex(0x16171A).setFill()
  NSRect(x: 0, y: 0, width: S, height: S).fill()
  let ctx = NSGraphicsContext.current!.cgContext
  let space = CGColorSpace(name: CGColorSpace.sRGB)!
  let og = CGGradient(colorsSpace: space, colors: [hex(0xE9733F, 0.85).cgColor, hex(0xE9733F, 0).cgColor] as CFArray, locations: [0, 1])!
  ctx.drawRadialGradient(og, startCenter: CGPoint(x: 0, y: S), startRadius: 0, endCenter: CGPoint(x: 0, y: S), endRadius: S * 0.8, options: [])
  let bg = CGGradient(colorsSpace: space, colors: [hex(0x5F86B0, 0.8).cgColor, hex(0x5F86B0, 0).cgColor] as CFArray, locations: [0, 1])!
  ctx.drawRadialGradient(bg, startCenter: CGPoint(x: S, y: 0), startRadius: 0, endCenter: CGPoint(x: S, y: 0), endRadius: S * 0.85, options: [])
}

/// The APA "A": two rounded legs meeting in a rounded apex. Geometry measured from the APA icon.
func drawA(center: CGPoint = CGPoint(x: 512, y: 512), scale: CGFloat = 1, color: NSColor = ink, crossbar: Bool = true) {
  func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: center.x + (x - 512) * scale, y: center.y + (y - 512) * scale) }
  color.setStroke()
  let a = NSBezierPath()
  a.lineWidth = 74 * scale
  a.lineCapStyle = .round
  a.lineJoinStyle = .round
  a.move(to: p(222, 790)); a.line(to: p(512, 220)); a.line(to: p(802, 790))
  a.stroke()
  if crossbar {
    let bar = NSBezierPath()
    bar.lineWidth = 74 * scale
    bar.lineCapStyle = .round
    bar.move(to: p(450, 610)); bar.line(to: p(574, 610))
    bar.stroke()
  }
}

func bars(center: CGPoint, heights: [CGFloat], width: CGFloat, gap: CGFloat, color: NSColor) {
  let total = CGFloat(heights.count) * width + CGFloat(heights.count - 1) * gap
  var x = center.x - total / 2
  color.setFill()
  for h in heights {
    NSBezierPath(roundedRect: NSRect(x: x, y: center.y - h / 2, width: width, height: h), xRadius: width / 2, yRadius: width / 2).fill()
    x += width + gap
  }
}

func render(_ name: String, _ draw: @escaping () -> Void) {
  let img = NSImage(size: NSSize(width: S, height: S), flipped: true) { _ in draw(); return true }
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  img.draw(in: NSRect(x: 0, y: 0, width: S, height: S))
  NSGraphicsContext.restoreGraphicsState()
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(outDir)/\(name).png"))
}

// 0: Reference — the APA environment mark, redrawn.
render("0-environment") {
  lightField()
  drawA()
}

// 1: Wave A — the crossbar becomes a short waveform.
render("1-wellen-a") {
  lightField()
  drawA(crossbar: false)
  bars(center: CGPoint(x: 512, y: 612), heights: [44, 96, 140, 96, 44], width: 30, gap: 16, color: ink)
}

// 2: A + Pill — smaller A above the dark dictation pill from the app.
render("2-a-pille") {
  lightField()
  drawA(center: CGPoint(x: 512, y: 420), scale: 0.62)
  let pill = NSRect(x: 232, y: 636, width: 560, height: 168)
  let shadow = NSShadow()
  shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
  shadow.shadowBlurRadius = 30
  shadow.shadowOffset = NSSize(width: 0, height: -10)
  NSGraphicsContext.saveGraphicsState()
  shadow.set()
  hex(0x17191C).setFill()
  NSBezierPath(roundedRect: pill, xRadius: 84, yRadius: 84).fill()
  NSGraphicsContext.restoreGraphicsState()
  bars(center: CGPoint(x: 512, y: 720), heights: [30, 58, 92, 120, 92, 58, 30], width: 22, gap: 17, color: white)
}

// 3: Dark — inverted field with the APA glow, white A, waveform crossbar in the brand gradient.
render("3-dunkel") {
  darkField()
  drawA(color: white, crossbar: false)
  let center = CGPoint(x: 512, y: 612)
  let heights: [CGFloat] = [44, 96, 140, 96, 44]
  let colors = [hex(0xF2A177), hex(0xF5B795), white, hex(0xBFD2E6), hex(0x9DBCE0)]
  let w: CGFloat = 30, gap: CGFloat = 16
  var x = center.x - (5 * w + 4 * gap) / 2
  for (h, c) in zip(heights, colors) {
    c.setFill()
    NSBezierPath(roundedRect: NSRect(x: x, y: center.y - h / 2, width: w, height: h), xRadius: w / 2, yRadius: w / 2).fill()
    x += w + gap
  }
}

// 4: Badge — the environment icon with a voice badge, like a sub-brand.
render("4-badge") {
  lightField()
  drawA(center: CGPoint(x: 470, y: 470), scale: 0.86)
  let badge = NSRect(x: 640, y: 640, width: 300, height: 300)
  hex(0xFBFBF9).setFill()
  NSBezierPath(ovalIn: badge.insetBy(dx: -18, dy: -18)).fill()
  hex(0x17191C).setFill()
  NSBezierPath(ovalIn: badge).fill()
  bars(center: CGPoint(x: badge.midX, y: badge.midY), heights: [40, 84, 124, 84, 40], width: 22, gap: 14, color: white)
}

// 6: Speaking A (chosen app icon) — a wider, flatter, heavier A; the crossbar becomes a three-bar waveform.
render("6-sprechendes-a") {
  lightField()
  ink.setStroke()
  let a = NSBezierPath()
  a.lineWidth = 96
  a.lineCapStyle = .round
  a.lineJoinStyle = .round
  a.move(to: NSPoint(x: 182, y: 770)); a.line(to: NSPoint(x: 512, y: 260)); a.line(to: NSPoint(x: 842, y: 770))
  a.stroke()
  let w: CGFloat = 66
  var x: CGFloat = 512 - 94
  ink.setFill()
  for h: CGFloat in [140, 240, 140] {
    NSBezierPath(roundedRect: NSRect(x: x - w / 2, y: 640 - h / 2, width: w, height: h), xRadius: w / 2, yRadius: w / 2).fill()
    x += 94
  }
}

print("ok")

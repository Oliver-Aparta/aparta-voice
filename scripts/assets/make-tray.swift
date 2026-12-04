// Draws the speaking APA "A" (waveform instead of crossbar) as a monochrome menu bar template image (18pt @1x and @2x).
import AppKit
func draw(_ size: CGFloat, _ out: String) {
  let img = NSImage(size: NSSize(width: size, height: size))
  img.lockFocus()
  NSColor.black.setStroke()
  let s = size / 18
  let a = NSBezierPath()
  a.lineWidth = 2.6 * s; a.lineCapStyle = .round; a.lineJoinStyle = .round
  a.move(to: NSPoint(x: 2.4 * s, y: 3.0 * s)); a.line(to: NSPoint(x: 9 * s, y: 14.2 * s)); a.line(to: NSPoint(x: 15.6 * s, y: 3.0 * s))
  a.stroke()
  NSColor.black.setFill()
  for (x, h) in [(7.2, 2.0), (9.0, 4.4), (10.8, 2.0)] as [(CGFloat, CGFloat)] {
    let w = 1.2 * s
    NSBezierPath(roundedRect: NSRect(x: x * s - w / 2, y: (5.8 - h / 2) * s, width: w, height: h * s), xRadius: w / 2, yRadius: w / 2).fill()
  }
  img.unlockFocus()
  let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
}
draw(18, "resources/trayTemplate.png")
draw(36, "resources/trayTemplate@2x.png")

import AppKit

let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size)
image.lockFocus()
NSColor(srgbRed: 0.045, green: 0.19, blue: 0.79, alpha: 1).setFill()
NSRect(origin: .zero, size: size).fill()
let path = NSBezierPath()
path.lineWidth = 115
path.lineJoinStyle = .round
path.lineCapStyle = .round
path.move(to: NSPoint(x: 252, y: 210))
path.line(to: NSPoint(x: 252, y: 390))
path.curve(
  to: NSPoint(x: 374, y: 512), controlPoint1: NSPoint(x: 252, y: 470),
  controlPoint2: NSPoint(x: 300, y: 512))
path.line(to: NSPoint(x: 650, y: 512))
path.curve(
  to: NSPoint(x: 772, y: 634), controlPoint1: NSPoint(x: 724, y: 512),
  controlPoint2: NSPoint(x: 772, y: 554))
path.line(to: NSPoint(x: 772, y: 814))
NSColor.white.setStroke()
path.stroke()
for x in [154, 302, 450, 598, 746] {
  NSColor(srgbRed: 1, green: 0.69, blue: 0.04, alpha: 1).setFill()
  NSBezierPath(roundedRect: NSRect(x: x, y: 474, width: 120, height: 76), xRadius: 38, yRadius: 38)
    .fill()
}
image.unlockFocus()
let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
try bitmap.representation(using: .png, properties: [:])!.write(
  to: URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset/AppIcon.png"))

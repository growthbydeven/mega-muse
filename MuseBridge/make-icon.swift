import AppKit
let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size)
image.lockFocus()
let navy = NSColor(red: 0, green: 0.125, blue: 0.239, alpha: 1)
let blue = NSColor(red: 0, green: 0.514, blue: 0.980, alpha: 1)
let bg = NSBezierPath(roundedRect: NSRect(x: 64, y: 64, width: 896, height: 896), xRadius: 200, yRadius: 200)
navy.setFill(); bg.fill()
// two agent dots + bridge arc
blue.setStroke()
let arc = NSBezierPath()
arc.move(to: NSPoint(x: 272, y: 430))
arc.curve(to: NSPoint(x: 752, y: 430), controlPoint1: NSPoint(x: 400, y: 760), controlPoint2: NSPoint(x: 624, y: 760))
arc.lineWidth = 56; arc.lineCapStyle = .round; arc.stroke()
for x in [272.0, 752.0] {
    let dot = NSBezierPath(ovalIn: NSRect(x: x - 92, y: 338, width: 184, height: 184))
    NSColor.white.setFill(); dot.fill()
    let inner = NSBezierPath(ovalIn: NSRect(x: x - 44, y: 386, width: 88, height: 88))
    blue.setFill(); inner.fill()
}
image.unlockFocus()
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
if let tiff = image.tiffRepresentation,
   let rep = NSBitmapImageRep(data: tiff),
   let png = rep.representation(using: .png, properties: [:]) {
    try! png.write(to: URL(fileURLWithPath: out))
    print("icon written: \(out)")
}

import AppKit
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
func draw(_ pixels: Int) -> Data {
    let image = NSImage(size: NSSize(width: pixels, height: pixels))
    image.lockFocus()
    let cg = NSGraphicsContext.current!.cgContext
    cg.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let background = NSBezierPath(roundedRect: NSRect(x: 46, y: 46, width: 932, height: 932), xRadius: 210, yRadius: 210)
    NSGradient(colors: [NSColor(srgbRed: 0.81, green: 0.71, blue: 1, alpha: 1), NSColor(srgbRed: 0.40, green: 0.24, blue: 0.73, alpha: 1)])!.draw(in: background, angle: -60)
    cg.saveGState(); cg.setShadow(offset: CGSize(width: 0, height: -15), blur: 28, color: NSColor.black.withAlphaComponent(0.16).cgColor)
    NSColor.white.withAlphaComponent(0.38).setFill()
    NSBezierPath(roundedRect: NSRect(x: 252, y: 226, width: 426, height: 560), xRadius: 52, yRadius: 52).fill()
    cg.restoreGState()
    cg.saveGState(); cg.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: NSColor.black.withAlphaComponent(0.16).cgColor)
    NSColor.white.withAlphaComponent(0.96).setFill()
    NSBezierPath(roundedRect: NSRect(x: 326, y: 174, width: 426, height: 560), xRadius: 52, yRadius: 52).fill()
    cg.restoreGState()
    NSColor(srgbRed: 0.60, green: 0.44, blue: 0.86, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 430, y: 682, width: 218, height: 83), xRadius: 29, yRadius: 29).fill()
    for (index, width) in [240.0, 206, 152].enumerated() {
        NSColor(srgbRed: 0.73, green: 0.64, blue: 0.87, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 418, y: 549 - Double(index) * 86, width: width, height: 24), xRadius: 12, yRadius: 12).fill()
    }
    let star = NSBezierPath(); star.move(to: NSPoint(x: 773, y: 476))
    star.curve(to: NSPoint(x: 870, y: 379), controlPoint1: NSPoint(x: 789, y: 399), controlPoint2: NSPoint(x: 793, y: 395))
    star.curve(to: NSPoint(x: 773, y: 282), controlPoint1: NSPoint(x: 793, y: 363), controlPoint2: NSPoint(x: 789, y: 359))
    star.curve(to: NSPoint(x: 676, y: 379), controlPoint1: NSPoint(x: 757, y: 359), controlPoint2: NSPoint(x: 753, y: 363))
    star.curve(to: NSPoint(x: 773, y: 476), controlPoint1: NSPoint(x: 753, y: 395), controlPoint2: NSPoint(x: 757, y: 399))
    NSColor(srgbRed: 1, green: 0.88, blue: 0.69, alpha: 1).setFill(); star.fill()
    image.unlockFocus()
    return NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
}
for (name, size) in [("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64), ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512), ("icon_512x512", 512), ("icon_512x512@2x", 1024)] {
    try draw(size).write(to: root.appendingPathComponent(name + ".png"))
}

import AppKit

/// Original clipboard outline paired with one tapered Sparkle four-point star.
enum MenuBarIcon {
    static func makeImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 18), flipped: false) { _ in
            NSColor.black.setStroke(); NSColor.black.setFill()
            let board = NSBezierPath(roundedRect: NSRect(x: 2.5, y: 1.8, width: 11.8, height: 13), xRadius: 2, yRadius: 2)
            board.lineWidth = 1.45; board.stroke()
            let clip = NSBezierPath(roundedRect: NSRect(x: 5.7, y: 13.3, width: 5.4, height: 3), xRadius: 0.8, yRadius: 0.8); clip.fill()
            let lines = NSBezierPath(); lines.move(to: NSPoint(x: 5.4, y: 10)); lines.line(to: NSPoint(x: 10.8, y: 10)); lines.move(to: NSPoint(x: 5.4, y: 6.8)); lines.line(to: NSPoint(x: 9.4, y: 6.8)); lines.lineWidth = 1.25; lines.lineCapStyle = .round; lines.stroke()
            let star = NSBezierPath(); let x: CGFloat = 17.6, y: CGFloat = 12.6, r: CGFloat = 3.7, neck: CGFloat = 0.7
            star.move(to: NSPoint(x: x, y: y + r))
            star.curve(to: NSPoint(x: x+r, y: y), controlPoint1: NSPoint(x: x+neck, y: y+neck), controlPoint2: NSPoint(x: x+neck, y: y+neck))
            star.curve(to: NSPoint(x: x, y: y-r), controlPoint1: NSPoint(x: x+neck, y: y-neck), controlPoint2: NSPoint(x: x+neck, y: y-neck))
            star.curve(to: NSPoint(x: x-r, y: y), controlPoint1: NSPoint(x: x-neck, y: y-neck), controlPoint2: NSPoint(x: x-neck, y: y-neck))
            star.curve(to: NSPoint(x: x, y: y+r), controlPoint1: NSPoint(x: x-neck, y: y+neck), controlPoint2: NSPoint(x: x-neck, y: y+neck)); star.close(); star.fill()
            return true
        }
        image.isTemplate = true; image.accessibilityDescription = "SparkleCopy"; return image
    }
}

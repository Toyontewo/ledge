import AppKit

/// The menu bar mark: a check resting on a ledge. Drawn in code as a template image
/// so it follows light/dark menu bars automatically.
enum LedgeGlyph {
    static let image: NSImage = {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: true) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()
            let check = NSBezierPath()
            check.move(to: NSPoint(x: 4.2, y: 8.2))
            check.line(to: NSPoint(x: 7.4, y: 11.2))
            check.line(to: NSPoint(x: 13.8, y: 3.8))
            check.lineWidth = 2
            check.lineCapStyle = .round
            check.lineJoinStyle = .round
            check.stroke()
            NSBezierPath(roundedRect: NSRect(x: 2.5, y: 13.6, width: 13, height: 1.9), xRadius: 0.95, yRadius: 0.95).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Ledge"
        return image
    }()
}

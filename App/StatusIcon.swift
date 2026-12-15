import AppKit

/// The menu bar icon, drawn on the design's 22 × 16 grid.
enum StatusIcon {
    enum State { case off, awake, lidClosed }

    static func image(_ state: State) -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 16), flipped: true) { _ in
            draw(state, color: .black)
            return true
        }
        // A template image lets macOS pick black or white to suit the menu bar.
        image.isTemplate = true
        return image
    }

    nonisolated static func draw(_ state: State, color: NSColor) {
        color.set()
        switch state {
        case .off:
            let screen = NSBezierPath(roundedRect: NSRect(x: 4, y: 2, width: 14, height: 9), xRadius: 1.6, yRadius: 1.6)
            screen.lineWidth = 1.5
            screen.stroke()
        case .awake:
            NSBezierPath(roundedRect: NSRect(x: 3.3, y: 1.3, width: 15.4, height: 10.2), xRadius: 2, yRadius: 2).fill()
        case .lidClosed:
            line(from: NSPoint(x: 3, y: 10.2), to: NSPoint(x: 18.2, y: 4.8), width: 2.5)
        }
        line(from: NSPoint(x: 1.5, y: 13.5), to: NSPoint(x: 20.5, y: 13.5), width: 1.7)
    }

    nonisolated private static func line(from start: NSPoint, to end: NSPoint, width: CGFloat) {
        let path = NSBezierPath()
        path.move(to: start)
        path.line(to: end)
        path.lineWidth = width
        path.lineCapStyle = .round
        path.stroke()
    }
}

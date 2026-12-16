import AppKit

/// The menu bar icon: the bellboy himself, as in the setup (his tilted pillbox cap, his body and feet), drawn on a
/// 22 × 16 grid. Only his eyes change: shut while nothing keeps the Mac awake, open while he does, and a moon
/// beside him while he keeps it awake with the lid closed.
enum StatusIcon {
    nonisolated enum State { case off, awake, lidClosed }

    /// With a `fan`, a small one stands next to the icon, turned by that many degrees.
    static func image(_ state: State, fan: Double? = nil) -> NSImage {
        let image = NSImage(size: NSSize(width: fan == nil ? 22 : 40, height: 16), flipped: true) { _ in
            draw(state, color: .black)
            if let fan { drawFan(turned: fan, color: .black) }
            return true
        }
        // A template image lets macOS pick black or white to suit the menu bar.
        image.isTemplate = true
        return image
    }

    nonisolated static func draw(_ state: State, color: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        // His eyes, his cap's band and the ring round the moon are cut out of him. On a layer of his own,
        // the cuts stay inside him and never reach whatever is drawn behind.
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        defer { context.endTransparencyLayer() }
        color.set()
        cap(center: NSPoint(x: 11, y: 2.55), width: 7.8, height: 3.3, angle: -7, in: context)
        rounded(5.6, 4.9, 10.8, 10.1, 4.4).fill()
        rounded(6.7, 14.15, 3.4, 1.75, 0.87).fill()
        rounded(11.9, 14.15, 3.4, 1.75, 0.87).fill()
        cut(in: context) {
            for x: CGFloat in [9, 13] {
                // Open: a tall pill, like his eyes in the setup. Shut: a short line, as when he blinks.
                let eye = state == .off ? rounded(x - 1.08, 9.12, 2.16, 0.76, 0.38) : rounded(x - 0.875, 7.25, 1.75, 3.3, 0.875)
                eye.fill()
            }
        }
        if state == .lidClosed { moon(at: NSPoint(x: 18.7, y: 3.5), radius: 2.4, in: context) }
    }

    /// His pillbox cap: rounder on top, a band cut along its bottom edge, tilted like his.
    nonisolated private static func cap(center: NSPoint, width w: CGFloat, height h: CGFloat, angle: CGFloat, in context: CGContext) {
        let top = min(h * 0.45, w * 0.2), bottom = h * 0.16
        let shape = NSBezierPath()
        shape.move(to: NSPoint(x: -w / 2 + top, y: -h / 2))
        shape.appendArc(from: NSPoint(x: w / 2, y: -h / 2), to: NSPoint(x: w / 2, y: h / 2), radius: top)
        shape.appendArc(from: NSPoint(x: w / 2, y: h / 2), to: NSPoint(x: -w / 2, y: h / 2), radius: bottom)
        shape.appendArc(from: NSPoint(x: -w / 2, y: h / 2), to: NSPoint(x: -w / 2, y: -h / 2), radius: bottom)
        shape.appendArc(from: NSPoint(x: -w / 2, y: -h / 2), to: NSPoint(x: w / 2, y: -h / 2), radius: top)
        shape.close()
        let band = NSBezierPath()
        band.move(to: NSPoint(x: -w / 2, y: h * 0.16))
        band.line(to: NSPoint(x: w / 2, y: h * 0.16))
        band.lineWidth = 0.6
        for path in [shape, band] {
            path.transform(using: AffineTransform(rotationByDegrees: angle))
            path.transform(using: AffineTransform(translationByX: center.x, byY: center.y))
        }
        shape.fill()
        context.saveGState()
        shape.addClip()
        cut(in: context) { band.stroke() }
        context.restoreGState()
    }

    /// A crescent with a clear ring around it, like the badges on SF Symbols.
    nonisolated private static func moon(at center: NSPoint, radius r: CGFloat, in context: CGContext) {
        cut(in: context) { circle(center, r + 1.3).fill() }
        circle(center, r).fill()
        cut(in: context) { circle(NSPoint(x: center.x + r * 0.55, y: center.y - r * 0.45), r * 0.85).fill() }
    }

    nonisolated private static func cut(in context: CGContext, _ draw: () -> Void) {
        context.saveGState()
        context.setBlendMode(.clear)
        draw()
        context.restoreGState()
    }

    nonisolated private static func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: width, height: height), xRadius: radius, yRadius: radius)
    }

    nonisolated private static func circle(_ center: NSPoint, _ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    /// Three blades around a hub, 14 points wide.
    nonisolated static func drawFan(turned degrees: Double, color: NSColor) {
        color.set()
        let middle = NSPoint(x: 32, y: 8)
        for blade in 0..<3 {
            let path = NSBezierPath()
            path.move(to: .zero)
            path.curve(to: NSPoint(x: 3.4, y: -6.4), controlPoint1: NSPoint(x: -2.6, y: -3), controlPoint2: NSPoint(x: -1, y: -7.6))
            path.curve(to: .zero, controlPoint1: NSPoint(x: 5.4, y: -4.6), controlPoint2: NSPoint(x: 2.8, y: -2))
            path.close()
            let turn = AffineTransform(translationByX: middle.x, byY: middle.y)
            path.transform(using: AffineTransform(rotationByDegrees: degrees + Double(blade) * 120))
            path.transform(using: turn)
            path.fill()
        }
        NSBezierPath(ovalIn: NSRect(x: middle.x - 1.5, y: middle.y - 1.5, width: 3, height: 3)).fill()
    }
}

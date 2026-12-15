import AppKit

/// The way Hidden Bar and Ice worked up to macOS 26: a divider that stretches so wide it pushes the icons
/// to its left off the screen. macOS 27 drops a stretched item from the layout instead, so Blink uses
/// `AssessmentMode` there and this only on older macOS.
final class Dividers {
    /// Wide enough to push everything to its left off any screen.
    nonisolated static let hidingLength: CGFloat = 10_000

    private var divider: NSStatusItem?
    private var deepDivider: NSStatusItem?

    func set(up deep: Bool) {
        if divider == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.autosaveName = "WinkHiderDivider"
            item.button?.setAccessibilityLabel("Blink divider: icons to the left of it are hidden")
            item.button?.toolTip = "Hold ⌘ and drag icons to the left of this line to hide them."
            item.button?.appearsDisabled = true
            divider = item
        }
        if deep, deepDivider == nil {
            let item = NSStatusBar.system.statusItem(withLength: Self.hidingLength)
            item.autosaveName = "WinkHiderAlwaysDivider"
            item.button?.setAccessibilityLabel("Blink divider: icons to the left of it are always hidden")
            item.button?.appearsDisabled = true
            deepDivider = item
        } else if !deep, let item = deepDivider {
            NSStatusBar.system.removeStatusItem(item)
            deepDivider = nil
        }
    }

    func layout(showing: Bool, showingAll: Bool) {
        divider?.length = showing ? NSStatusItem.variableLength : Self.hidingLength
        divider?.button?.image = showing ? Self.line(dashed: false) : nil
        deepDivider?.length = showingAll ? NSStatusItem.variableLength : Self.hidingLength
        deepDivider?.button?.image = showingAll ? Self.line(dashed: true) : nil
    }

    func tearDown() {
        for item in [divider, deepDivider].compactMap({ $0 }) { NSStatusBar.system.removeStatusItem(item) }
        divider = nil
        deepDivider = nil
    }

    private static func line(dashed: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 8, height: 16), flipped: false) { _ in
            let line = NSBezierPath()
            line.move(to: NSPoint(x: 4, y: 2))
            line.line(to: NSPoint(x: 4, y: 14))
            line.lineWidth = 1.5
            line.lineCapStyle = .round
            if dashed { line.setLineDash([2, 2.5], count: 2, phase: 0) }
            NSColor.black.set()
            line.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}

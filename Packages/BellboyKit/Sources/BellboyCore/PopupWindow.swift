import AppKit

/// A window that hangs under the menu bar icon and goes away when you click elsewhere or press Esc.
/// The panel and the mirror both use it.
public final class PopupWindow: NSPanel {
    public var closesOnOutsideClick: () -> Bool = { true }
    public var onClose: () -> Void = {}
    /// Called after you drag the window somewhere else.
    public var onMove: () -> Void = {}

    private var monitors: [Any] = []
    /// When a click outside last closed this window, in seconds since the Mac started.
    private var closedByClickAt: TimeInterval?
    /// Where the icon is. Clicks there are left to the icon itself.
    private var anchor = NSRect.zero
    nonisolated private static let gap: CGFloat = 6
    nonisolated private static let margin: CGFloat = 8

    public init(size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
    }

    public override var canBecomeKey: Bool { true }

    public override func cancelOperation(_ sender: Any?) { dismiss() }

    public func present(under anchor: NSRect) {
        self.anchor = anchor
        place(size: frame.size)
        show()
    }

    /// Opens with the top-left corner at this point, for a window you moved yourself.
    public func present(at topLeft: NSPoint) {
        anchor = .zero
        setFrame(NSRect(x: topLeft.x, y: topLeft.y - frame.height, width: frame.width, height: frame.height), display: true)
        show()
    }

    private func show() {
        makeKeyAndOrderFront(nil)
        invalidateShadow()
        watchClicks()
        if moveObserver == nil {
            moveObserver = NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: self, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.onMove() }
            }
        }
    }

    private var moveObserver: Any?

    public func dismiss() {
        guard isVisible else { return }
        #if DEBUG
        if CommandLine.arguments.contains("--tour") { print("closing because:", Thread.callStackSymbols.dropFirst().prefix(5).map { $0.split(separator: " ", maxSplits: 3).last ?? "" }) }
        #endif
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        orderOut(nil)
        onClose()
    }

    /// Keeps the top edge where it is while the content grows or shrinks.
    public func place(size: NSSize) {
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main
        setFrame(Self.frame(size: size, under: anchor, in: screen?.visibleFrame ?? .zero), display: true)
        invalidateShadow()
    }

    public nonisolated static func frame(size: NSSize, under anchor: NSRect, in area: NSRect) -> NSRect {
        let x = min(max(anchor.midX - size.width / 2, area.minX + margin), area.maxX - margin - size.width)
        return NSRect(x: x.rounded(), y: (min(anchor.minY, area.maxY) - gap - size.height).rounded(), width: size.width, height: size.height)
    }

    private func watchClicks() {
        guard monitors.isEmpty else { return }
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let outside = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in self?.clickedElsewhere() }) {
            monitors.append(outside)
        }
        if let inside = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { [weak self] event in
            if let self, event.window !== self { clickedElsewhere() }
            return event
        }) { monitors.append(inside) }
    }

    private func clickedElsewhere() {
        guard !anchor.contains(NSEvent.mouseLocation), closesOnOutsideClick() else { return }
        closedByClickAt = ProcessInfo.processInfo.systemUptime
        dismiss()
    }

    /// True right after a click outside closed this window. macOS 27 reports a click on the menu bar icon
    /// as a click outside too, so without this the icon's own click would open the window straight again.
    public var justClosedByClick: Bool { Self.isSameClick(closedAt: closedByClickAt, now: ProcessInfo.processInfo.systemUptime) }

    /// A click takes well under half a second from press to release.
    public nonisolated static func isSameClick(closedAt: TimeInterval?, now: TimeInterval) -> Bool {
        guard let closedAt else { return false }
        return (0..<0.6).contains(now - closedAt)
    }
}

import AppKit
import Observation

/// Hides menu bar icons you don't need all the time, like Hidden Bar and Ice.
///
/// Wink adds a thin divider and a ‹ button to the menu bar. Icons you ⌘-drag to the left of the divider
/// are hidden by stretching the divider so wide that it pushes them off the screen. An optional second
/// divider further left makes an "always hidden" section that only Option-click shows.
@Observable
final class MenuBarHider {
    /// Wide enough to push everything to its left off any screen.
    nonisolated static let hidingLength: CGFloat = 10_000

    private let preferences: Preferences
    private(set) var isShowing = true
    private(set) var isShowingAll = false

    @ObservationIgnored private var button: NSStatusItem?
    @ObservationIgnored private var divider: NSStatusItem?
    @ObservationIgnored private var deepDivider: NSStatusItem?
    @ObservationIgnored private var hideTimer: Timer?
    @ObservationIgnored private var hoverMonitor: Any?
    @ObservationIgnored private var hoverStart: Date?

    init(preferences: Preferences) { self.preferences = preferences }

    func start() {
        Task { [weak self, preferences] in
            let changes = Observations {
                HiderSettings(on: preferences.hiderOn, button: preferences.hiderButton, deep: preferences.hiderAlwaysHidden, hover: preferences.hiderHover)
            }
            for await settings in changes { self?.apply(settings) }
        }
    }

    // MARK: Showing and hiding

    func toggle(all: Bool = false) {
        guard preferences.hiderOn else { return }
        if isShowing, !all || isShowingAll { hide() } else { show(all: all) }
    }

    func show(all: Bool = false) {
        guard preferences.hiderOn else { return }
        isShowing = true
        isShowingAll = all || isShowingAll
        layout()
        scheduleHide()
    }

    func hide() {
        guard preferences.hiderOn else { return }
        isShowing = false
        isShowingAll = false
        hideTimer?.invalidate()
        layout()
    }

    /// Sets each divider's length and look for the current state.
    private func layout() {
        divider?.length = isShowing ? NSStatusItem.variableLength : Self.hidingLength
        divider?.button?.image = isShowing ? Self.dividerImage : nil
        deepDivider?.length = isShowingAll ? NSStatusItem.variableLength : Self.hidingLength
        deepDivider?.button?.image = isShowingAll ? Self.dividerImage(dashed: true) : nil
        button?.button?.image = Self.chevron(open: isShowing)
        button?.button?.setAccessibilityLabel(isShowing ? "Hide menu bar icons" : "Show hidden menu bar icons")
        button?.button?.toolTip = isShowing ? "Click to hide the icons left of the divider" : "Click to show hidden icons. Option-click shows the always hidden ones too."
    }

    private func scheduleHide() {
        hideTimer?.invalidate()
        hideTimer = nil
        guard preferences.hiderAutoHide > 0 else { return }
        let timer = Timer(timeInterval: TimeInterval(preferences.hiderAutoHide), repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.hideUnlessInUse() }
        }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
    }

    /// Waits while the pointer is still up in the menu bar, so icons don't vanish while you aim for one.
    private func hideUnlessInUse() {
        guard !Self.pointerInMenuBar else { return }
        hide()
    }

    // MARK: Setting up

    private struct HiderSettings: Equatable, Sendable {
        var on: Bool, button: Bool, deep: Bool, hover: Bool
    }

    private func apply(_ settings: HiderSettings) {
        guard settings.on else {
            for item in [button, divider, deepDivider].compactMap({ $0 }) { NSStatusBar.system.removeStatusItem(item) }
            button = nil
            divider = nil
            deepDivider = nil
            stopHover()
            isShowing = true
            isShowingAll = false
            return
        }
        // New items appear to the left of older ones, so create them right to left: ‹, divider, always-hidden divider.
        if settings.button, button == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.autosaveName = "WinkHiderButton"
            item.button?.target = self
            item.button?.action = #selector(clicked)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button = item
        } else if !settings.button, let item = button {
            NSStatusBar.system.removeStatusItem(item)
            button = nil
        }
        if divider == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.autosaveName = "WinkHiderDivider"
            item.button?.setAccessibilityLabel("Wink divider: icons to the left of it are hidden")
            item.button?.toolTip = "Hold ⌘ and drag icons to the left of this line to hide them."
            item.button?.appearsDisabled = true
            divider = item
        }
        if settings.deep, deepDivider == nil {
            let item = NSStatusBar.system.statusItem(withLength: Self.hidingLength)
            item.autosaveName = "WinkHiderAlwaysDivider"
            item.button?.setAccessibilityLabel("Wink divider: icons to the left of it are always hidden")
            item.button?.toolTip = "Icons to the left of this dashed line stay hidden until you Option-click ‹."
            item.button?.appearsDisabled = true
            deepDivider = item
        } else if !settings.deep, let item = deepDivider {
            NSStatusBar.system.removeStatusItem(item)
            deepDivider = nil
        }
        if settings.hover { startHover() } else { stopHover() }
        layout()
        if isShowing { scheduleHide() }
    }

    @objc private func clicked() {
        let flags = NSApp.currentEvent?.modifierFlags ?? []
        toggle(all: flags.contains(.option) || NSApp.currentEvent?.type == .rightMouseUp)
    }

    // MARK: Hover

    /// Shows the hidden icons after the pointer rests in the menu bar for a moment. Mouse moves need no permission.
    private func startHover() {
        guard hoverMonitor == nil else { return }
        hoverMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }
    }

    private func stopHover() {
        if let hoverMonitor { NSEvent.removeMonitor(hoverMonitor) }
        hoverMonitor = nil
    }

    private func pointerMoved() {
        guard !isShowing, Self.pointerInMenuBar, Self.pointerRightOfMiddle else { hoverStart = nil; return }
        let start = hoverStart ?? .now
        hoverStart = start
        if Date.now.timeIntervalSince(start) > 0.35 {
            hoverStart = nil
            show()
        }
    }

    // MARK: Helpers

    private static var pointerScreen: NSScreen? {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(pointer) }
    }

    static var pointerInMenuBar: Bool {
        guard let screen = pointerScreen else { return false }
        return inMenuBar(NSEvent.mouseLocation, screen: screen.frame, visible: screen.visibleFrame)
    }

    /// Icons live right of the middle (and right of the notch), so hovering over app menus doesn't count.
    private static var pointerRightOfMiddle: Bool {
        guard let screen = pointerScreen else { return false }
        return NSEvent.mouseLocation.x > screen.frame.midX
    }

    nonisolated static func inMenuBar(_ point: NSPoint, screen: NSRect, visible: NSRect) -> Bool {
        // When the menu bar hides itself, visibleFrame reaches the top. Treat the top 24 points as the bar then.
        let bar = max(screen.maxY - visible.maxY, 24)
        return point.y >= screen.maxY - bar && point.y <= screen.maxY && point.x >= screen.minX && point.x <= screen.maxX
    }

    private static let dividerImage = dividerImage(dashed: false)

    private static func dividerImage(dashed: Bool) -> NSImage {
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

    private static func chevron(open: Bool) -> NSImage? {
        let image = NSImage(systemSymbolName: open ? "chevron.right" : "chevron.left", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))
        image?.isTemplate = true
        return image
    }
}

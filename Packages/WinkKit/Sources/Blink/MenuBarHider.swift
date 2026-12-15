import AppKit
import Observation
import WinkCore

/// Shows and hides menu bar icons. On macOS 27 it hides whole apps' icons through `AssessmentMode`;
/// on older macOS it uses `Dividers` like Hidden Bar did.
@Observable
final class MenuBarHider {
    let usesAppList = AssessmentMode.isAvailable
    private let settings: BlinkSettings
    private(set) var isShowing = true
    private(set) var isShowingAll = false
    /// Why macOS turned hiding down, if it did.
    private(set) var problem: String?

    @ObservationIgnored private var button: NSStatusItem?
    @ObservationIgnored private let dividers = Dividers()
    @ObservationIgnored private var assertion: AnyObject?
    @ObservationIgnored private var hideTimer: Timer?
    @ObservationIgnored private var monitors: [Any] = []
    @ObservationIgnored private var hoverStart: Date?
    @ObservationIgnored private var observers: [Any] = []
    @ObservationIgnored private var running = false

    init(settings: BlinkSettings) { self.settings = settings }

    func start() {
        guard !running else { return }
        running = true
        Task { [weak self, settings] in
            let changes = Observations { Look(button: settings.hiderButton, deep: settings.hiderAlwaysHidden, hover: settings.hiderHover, apps: settings.hiddenApps) }
            for await look in changes {
                guard let self, running else { return }
                apply(look)
            }
        }
        // An app that opens while icons are hidden would be hidden too, so take a fresh look at the list.
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.isShowing == false { self?.hideApps() } }
        })
        // A display change or a new Space can reset the menu bar, so apply the state again.
        for name in [NSApplication.didChangeScreenParametersNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            let target: NotificationCenter = name == NSWorkspace.activeSpaceDidChangeNotification ? center : .default
            observers.append(target.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
        hide()
    }

    func stop() {
        running = false
        show(all: true, timer: false)
        observers.forEach { NotificationCenter.default.removeObserver($0); NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers = []
        stopWatchingPointer()
        dividers.tearDown()
        if let button { NSStatusBar.system.removeStatusItem(button) }
        button = nil
    }

    // MARK: Showing and hiding

    func toggle(all: Bool = false) {
        if isShowing, !all || isShowingAll { hide() } else { show(all: all) }
    }

    func show(all: Bool = false, timer: Bool = true) {
        isShowing = true
        isShowingAll = all || isShowingAll
        if let assertion {
            AssessmentMode.invalidate(assertion)
            self.assertion = nil
        }
        layout()
        if timer { scheduleHide() }
    }

    func hide() {
        guard running else { return }
        isShowing = false
        isShowingAll = false
        hideTimer?.invalidate()
        if usesAppList { hideApps() }
        layout()
    }

    private func refresh() {
        guard running else { return }
        if isShowing { layout() } else { hide() }
    }

    /// Puts up a new assertion before taking the old one down, so nothing flickers.
    private func hideApps() {
        let hidden = Set(settings.hiddenApps)
        guard !hidden.isEmpty else { return }
        let running = NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        let allowed = AssessmentMode.allowList(running: running, hidden: hidden, own: Bundle.main.bundleIdentifier)
        let old = assertion
        assertion = AssessmentMode.hide(allowing: allowed) { [weak self] error in
            guard let self else { return }
            problem = error.map { "macOS didn't allow hiding: \($0.localizedDescription)" }
            if error != nil { show(timer: false) }
        }
        if let old { AssessmentMode.invalidate(old) }
    }

    private func layout() {
        if !usesAppList { dividers.layout(showing: isShowing, showingAll: isShowingAll) }
        button?.button?.image = Self.chevron(open: isShowing)
        button?.button?.setAccessibilityLabel(isShowing ? "Hide menu bar icons" : "Show hidden menu bar icons")
        button?.button?.toolTip = isShowing ? "Click to hide icons" : "Click to show hidden icons"
    }

    private func scheduleHide() {
        hideTimer?.invalidate()
        hideTimer = nil
        guard settings.hiderAutoHide > 0 else { return }
        let timer = Timer(timeInterval: TimeInterval(settings.hiderAutoHide), repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                // Never while the pointer is still up in the menu bar, so icons don't vanish while you aim.
                guard let self, !Self.pointerInMenuBar else { return }
                self.hide()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
    }

    // MARK: Setting up

    private struct Look: Equatable, Sendable {
        var button: Bool, deep: Bool, hover: Bool, apps: [String]
    }

    private func apply(_ look: Look) {
        // New items appear to the left of older ones, so the ‹ comes first and the dividers to its left.
        if look.button, button == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.autosaveName = "WinkHiderButton"
            item.button?.target = self
            item.button?.action = #selector(clicked)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button = item
        } else if !look.button, let item = button {
            NSStatusBar.system.removeStatusItem(item)
            button = nil
        }
        if !usesAppList { dividers.set(up: look.deep) }
        stopWatchingPointer()
        watchPointer(hover: look.hover)
        if !isShowing, usesAppList { hideApps() }
        layout()
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        toggle(all: event?.modifierFlags.contains(.option) == true || event?.type == .rightMouseUp)
    }

    // MARK: Pointer

    /// Resting the pointer on the menu bar shows the icons. While apps are hidden on macOS 27, a click on the
    /// menu bar also lifts the hiding first, because macOS ignores clicks on its own icons until then.
    /// Neither needs a permission.
    private func watchPointer(hover: Bool) {
        if hover, let moves = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }) { monitors.append(moves) }
        if usesAppList, let clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isShowing, Self.pointerInMenuBar else { return }
                self.show()
            }
        }) { monitors.append(clicks) }
    }

    private func stopWatchingPointer() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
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

    private static var pointerScreen: NSScreen? {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
    }

    static var pointerInMenuBar: Bool {
        guard let screen = pointerScreen else { return false }
        return inMenuBar(NSEvent.mouseLocation, screen: screen.frame, visible: screen.visibleFrame)
    }

    /// Icons live right of the middle, so hovering over app menus doesn't count.
    private static var pointerRightOfMiddle: Bool {
        guard let screen = pointerScreen else { return false }
        return NSEvent.mouseLocation.x > screen.frame.midX
    }

    nonisolated static func inMenuBar(_ point: NSPoint, screen: NSRect, visible: NSRect) -> Bool {
        // When the menu bar hides itself, visibleFrame reaches the top. Treat the top 24 points as the bar then.
        let bar = max(screen.maxY - visible.maxY, 24)
        return point.y >= screen.maxY - bar && point.y <= screen.maxY && point.x >= screen.minX && point.x <= screen.maxX
    }

    private static func chevron(open: Bool) -> NSImage? {
        let image = NSImage(systemSymbolName: open ? "chevron.right" : "chevron.left", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))
        image?.isTemplate = true
        return image
    }
}

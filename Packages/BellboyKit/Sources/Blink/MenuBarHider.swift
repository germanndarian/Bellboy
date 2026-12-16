import AppKit
import Observation
import os
import BellboyCore

/// Shows and hides menu bar icons, Hidden Bar style: hold ⌘ and drag icons left of ‹, and they hide.
/// On macOS 27 Blink reads where the icons are (`MenuBarLayout`) and hides those apps through `AssessmentMode`;
/// on older macOS it uses `Dividers`.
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
    /// Where ‹ sits, in screen coordinates with the origin top left, as Accessibility last reported it.
    @ObservationIgnored private var arrowFrame: CGRect?
    /// Where Bellboy's own icon sits, the same way. Clicking it or resting on it leaves the hidden icons alone.
    @ObservationIgnored private var iconFrame: CGRect?
    /// When a click in the menu bar (› included), or resting the pointer there, last brought the icons back.
    @ObservationIgnored private var revealedAt: Date?
    @ObservationIgnored private var observers: [Any] = []
    @ObservationIgnored private var running = false
    /// The panel under the menu bar with the hidden apps. Only used the macOS 27 way.
    @ObservationIgnored let bar = BlinkBar()
    /// Where Bellboy's own icon is, for when the bar opens from the shortcut.
    @ObservationIgnored var anchor: () -> NSRect = { .zero }
    /// What a click on Bellboy's own icon does (it opens the panel), for clicks macOS holds back while icons are hidden.
    @ObservationIgnored var iconClicked: () -> Void = {}

    /// True in test runs: icons only seem to hide, and the hidden apps are made up.
    @ObservationIgnored private let pretends: Bool

    init(settings: BlinkSettings, pretends: Bool = false) {
        self.settings = settings
        self.pretends = pretends
        if pretends {
            isShowing = false
            settings.hiddenApps = BarApp.samples.map(\.id)
        }
        bar.open = { [weak self] id in self?.reveal(id) }
        bar.showAll = { [weak self] in self?.show(all: true) }
    }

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
    }

    @ObservationIgnored private var hidOnStart = false
    @ObservationIgnored private let log = Logger(subsystem: "com.germanndarian.bellboy", category: "Blink")
    /// One line about what Blink could see the last time it looked, for Settings.
    private(set) var status = ""

    func stop() {
        running = false
        bar.close()
        show(all: true, timer: false)
        observers.forEach { NotificationCenter.default.removeObserver($0); NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers = []
        stopWatchingPointer()
        dividers.tearDown()
        if let button { NSStatusBar.system.removeStatusItem(button) }
        button = nil
    }

    // MARK: Showing and hiding

    /// What clicking ‹ or pressing the shortcut does: on macOS 27 it opens the Blink bar while icons are hidden.
    /// The shortcut: hides the icons, or opens the Blink bar once they are hidden.
    func primary(under anchor: NSRect? = nil) {
        guard usesAppList, !isShowing else { return toggle() }
        if bar.justClosedByClick { return }
        bar.toggle(under: anchor ?? self.anchor(), apps: hiddenBarApps)
    }

    /// The hidden apps that are open right now, for the bar.
    var hiddenBarApps: [BarApp] {
        guard !pretends else { return BarApp.samples }
        let hidden = Set(settings.hiddenApps)
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications.compactMap { app -> BarApp? in
            guard let id = app.bundleIdentifier, hidden.contains(id), seen.insert(id).inserted else { return nil }
            return BarApp(id: id, name: app.localizedName ?? id, icon: app.icon ?? NSImage())
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Shows the icons and, with Accessibility allowed, opens this app's icon as if you clicked it.
    func reveal(_ id: String) {
        show()
        guard !pretends, MenuExtras.allowed, let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { return }
        let pid = app.processIdentifier
        // Give the menu bar a moment to put the icon back before pressing it.
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            MenuExtras.press(pid: pid)
        }
    }

    func toggle(all: Bool = false) {
        if isShowing, !all || isShowingAll { hide(userAsked: true) } else { show(all: all) }
    }

    func show(all: Bool = false, timer: Bool = true) {
        isShowing = true
        isShowingAll = all || isShowingAll
        guard !pretends else { return }
        if let assertion {
            AssessmentMode.invalidate(assertion)
            self.assertion = nil
        }
        layout()
        if timer { scheduleHide() }
    }

    /// What to do when hiding can't work yet: Blink's settings page, with the Accessibility button.
    @ObservationIgnored var needsSetup: () -> Void = {}

    /// `userAsked` is true when you clicked ‹ or pressed the shortcut, rather than a timer hiding things again.
    func hide(userAsked: Bool = false) {
        guard !pretends else { isShowing = false; return }
        guard running else { return }
        hideTimer?.invalidate()
        guard usesAppList else {
            isShowing = false
            isShowingAll = false
            layout()
            return
        }
        // Everything is still showing, so this is the moment to see what sits left of ‹.
        let alreadyHidden = assertion != nil
        Task {
            if !alreadyHidden { await learnLayout() }
            // Looking can take a few seconds right after Bellboy starts, and Blink may have been turned off meanwhile.
            guard running else { return }
            guard !settings.hiddenApps.isEmpty else {
                // Nothing would hide, so don't pretend: the arrow stays ‹.
                if userAsked, !readsLayout { needsSetup() }
                return
            }
            isShowing = false
            isShowingAll = false
            layout()
            hideApps()
        }
    }

    /// True once Blink could see the menu bar, so dragging decides what hides.
    private(set) var readsLayout = false

    /// Looks at the menu bar and remembers the apps with an icon left of ‹. Keeps the last answer if it can't look.
    private func learnLayout() async {
        guard MenuExtras.allowed else {
            readsLayout = false
            status = "Blink isn't allowed to see where your icons are yet."
            log.notice("layout: Accessibility not allowed")
            return
        }
        guard button != nil else { readsLayout = false; return }
        let (reading, looks) = await MenuBarLayout.settledRead()
        guard let arrow = reading.arrow else {
            readsLayout = false
            status = "Blink can see \(reading.icons.count) icons, but can't find its own arrow among them."
            log.notice("layout: \(reading.icons.count) icons read, arrow not found after \(looks) looks")
            return
        }
        readsLayout = true
        arrowFrame = arrow
        iconFrame = reading.icon
        let left = MenuBarLayout.appsLeft(of: arrow, among: reading.icons, own: Bundle.main.bundleIdentifier)
        let sorted = left.sorted()
        status = left.isEmpty ? "Blink can see \(reading.icons.count) icons. None of them is left of ‹ yet."
                              : "Blink can see \(reading.icons.count) icons. \(left.count) app\(left.count == 1 ? " is" : "s are") left of ‹."
        let waited = looks > 1 ? " (after \(looks) looks)" : ""
        log.notice("layout: \(reading.icons.count) icons, arrow at x \(Int(arrow.minX))\(waited, privacy: .public), left of it: \(sorted.joined(separator: ", "), privacy: .public)")
        if sorted != settings.hiddenApps.sorted() { settings.hiddenApps = sorted }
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
            log.notice("hide: \(hidden.count) app(s), result: \(error.map { $0.localizedDescription } ?? "ok", privacy: .public)")
            if error != nil { show(timer: false) }
        }
        if assertion == nil {
            problem = "This macOS doesn't offer Blink's way of hiding icons."
            log.notice("hide: assertion could not be made")
            show(timer: false)
        }
        if let old { AssessmentMode.invalidate(old) }
    }

    private func layout() {
        if !usesAppList { dividers.layout(showing: isShowing, showingAll: isShowingAll) }
        button?.button?.image = Self.chevron(open: isShowing)
        button?.button?.setAccessibilityLabel(isShowing ? "\(MenuBarLayout.arrowLabel): hide the icons on the left" : "\(MenuBarLayout.arrowLabel): show hidden icons")
        button?.button?.toolTip = isShowing ? "Click to hide the icons left of ‹. Hold ⌘ and drag icons to change which." : "Click to show the hidden icons"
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
        if look.button || wantsButton, button == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.autosaveName = "BlinkArrow"
            // Lets Blink find the arrow among the menu bar icons. Everything you drag left of it hides.
            item.button?.setAccessibilityIdentifier(MenuBarLayout.arrowID)
            item.button?.target = self
            item.button?.action = #selector(clicked)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button = item
        } else if !(look.button || wantsButton), let item = button {
            NSStatusBar.system.removeStatusItem(item)
            button = nil
        }
        if !usesAppList { dividers.set(up: look.deep) }
        stopWatchingPointer()
        watchPointer(hover: look.hover)
        if !isShowing, usesAppList { hideApps() }
        layout()
        // The first hide waits until the arrow is in the menu bar, so Blink can see what sits left of it.
        if !hidOnStart {
            hidOnStart = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                hide()
            }
        }
    }

    /// The ‹ is the dividing line, so it always shows while Blink is on.
    private var wantsButton: Bool { true }

    @objc private func clicked() {
        // While icons are hidden, macOS 27 swallows clicks on the arrow itself, so the menu bar listener handles them.
        // Once that lifts the hiding, the same click can still arrive here, and must not hide everything again.
        if let at = revealedAt, Date.now.timeIntervalSince(at) < Self.sameClick {
            revealedAt = nil
            log.notice("arrow click: already handled as a click in the menu bar")
            return
        }
        log.notice("arrow click: \(self.isShowing ? "hiding" : "showing", privacy: .public)")
        // Older macOS: Option-click or right-click also shows the always hidden section. On macOS 27 every click is the same.
        let event = NSApp.currentEvent
        if !usesAppList, event?.modifierFlags.contains(.option) == true || event?.type == .rightMouseUp { return toggle(all: true) }
        // ‹ hides and › brings back, unless you chose the Blink bar for ›.
        guard usesAppList, settings.clickOpens == .bar, !isShowing else { return toggle() }
        // Hang the bar from where you clicked, because macOS 27 doesn't say where the › is.
        let point = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        let top = screen?.visibleFrame.maxY ?? point.y
        primary(under: NSRect(x: point.x - 12, y: top, width: 24, height: max(24, (screen?.frame.maxY ?? top) - top)))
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
            MainActor.assumeIsolated { self?.menuBarClicked() }
        }) { monitors.append(clicks) }
    }

    /// A click anywhere in the menu bar while icons are hidden. macOS ignores clicks on menu bar icons then, Bellboy's
    /// own included, so this is where they land. A click on Bellboy's icon opens its menu and the icons stay hidden.
    /// A click on › brings the icons back, or opens the Blink bar if you chose that. Any other click brings them back.
    private func menuBarClicked() {
        guard !isShowing, Self.pointerInMenuBar else { return }
        let point = NSEvent.mouseLocation
        Task {
            // Bellboy's icon grows and shrinks with the time left, so look where it is right now.
            await refreshOwnIcons()
            guard !isShowing else { return }
            if isOver(iconFrame, point) {
                log.notice("menu bar click while hidden on Bellboy's icon")
                return iconClicked()
            }
            let onArrow = isOver(arrowFrame, point)
            revealedAt = .now
            log.notice("menu bar click while hidden\(onArrow ? " on ›" : "", privacy: .public)")
            if onArrow, settings.clickOpens == .bar {
                primary(under: arrowAnchor)
            } else {
                show()
            }
        }
    }

    /// Looks again where Bellboy's own icons are. Keeps the last answer when it can't look.
    private func refreshOwnIcons() async {
        let own = await MenuBarLayout.readOwn()
        if let arrow = own.arrow { arrowFrame = arrow }
        if let icon = own.icon { iconFrame = icon }
    }

    /// Where to hang the Blink bar from, under ›.
    private var arrowAnchor: NSRect? {
        guard let arrowFrame, let primary = NSScreen.screens.first else { return nil }
        let height = primary.frame.height
        return NSRect(x: arrowFrame.minX, y: height - arrowFrame.maxY, width: arrowFrame.width, height: arrowFrame.height)
    }

    private func stopWatchingPointer() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    private func pointerMoved() {
        // Not while resting on › itself: it would turn into ‹ under the pointer, and the click would hide again.
        // Not on Bellboy's own icon either: you're about to open its menu, not to look for hidden icons.
        let point = NSEvent.mouseLocation
        guard !isShowing, Self.pointerInMenuBar, Self.pointerRightOfMiddle, !isOver(arrowFrame, point), !isOver(iconFrame, point) else {
            hoverStart = nil
            return
        }
        let start = hoverStart ?? .now
        hoverStart = start
        guard Date.now.timeIntervalSince(start) > 0.35 else { return }
        hoverStart = nil
        Task {
            // Bellboy's icon may have grown since Blink last looked, so check once more before showing anything.
            await refreshOwnIcons()
            let point = NSEvent.mouseLocation
            guard !isShowing, Self.pointerInMenuBar, !isOver(arrowFrame, point), !isOver(iconFrame, point) else { return }
            revealedAt = .now
            show()
        }
    }

    /// How long after the menu bar brought the icons back the arrow's own click still counts as the same click.
    nonisolated static let sameClick: TimeInterval = 1

    /// Whether `point` is on one of Bellboy's icons, as Accessibility last reported it.
    private func isOver(_ frame: CGRect?, _ point: NSPoint) -> Bool {
        guard let frame, let primary = NSScreen.screens.first else { return false }
        return Self.isOver(frame, point, primaryHeight: primary.frame.height)
    }

    /// `point` comes from AppKit (origin bottom left), `frame` from Accessibility (origin top left of the main screen).
    nonisolated static func isOver(_ frame: CGRect, _ point: NSPoint, primaryHeight: CGFloat) -> Bool {
        let flipped = CGPoint(x: point.x, y: primaryHeight - point.y)
        return frame.insetBy(dx: -4, dy: -4).contains(flipped)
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
        // ‹ while icons show: what's left of it tucks away. › once they're hidden: click to pull them back.
        let image = NSImage(systemSymbolName: open ? "chevron.left" : "chevron.right", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))
        image?.isTemplate = true
        return image
    }
}

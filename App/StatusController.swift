import AppKit
import Breeze
import Observation
import BellboyCore

/// The menu bar icon and the panel that opens from it. Every click on the icon opens the panel, or puts it away.
final class StatusController: NSObject {
    private unowned let app: AppDelegate
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel: BellboyPanel
    private var lastClick: NSPoint?
    /// When Blink passed on a click macOS held back, so the same click arriving here late doesn't count twice.
    private var clickPassedOnAt: Date?

    init(app: AppDelegate) {
        self.app = app
        panel = BellboyPanel(modules: { [unowned app] in app.activeModules }, updates: app.updates, openSettings: { [unowned app] in app.showSettings(nil) })
        super.init()
        item.autosaveName = "Bellboy"
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.imagePosition = .imageLeading

        panel.onClose = { [weak self] in self?.item.button?.highlight(false) }

        Task { [weak self, app] in
            let changes = Observations { () -> Look in
                let sleepless = app.sleepless, awake = app.general.isOn(sleepless.info)
                let breeze = BreezeModule.isAvailable && app.general.isOn(app.breeze.info) ? app.breeze : nil
                return Look(
                    isOn: awake && sleepless.isOn, holdsLid: awake && sleepless.holdsLid,
                    countdown: awake && app.general.showTimeLeft ? sleepless.countdown : nil,
                    status: awake ? sleepless.status : "Bellboy",
                    fans: breeze?.menuBarText, fan: breeze?.menuBarFan
                )
            }
            for await look in changes { self?.show(look) }
        }
    }

    private struct Look: Equatable, Sendable {
        var isOn: Bool, holdsLid: Bool, countdown: String?, status: String
        /// Breeze's fan speed or temperature, and how fast its small fan spins.
        var fans: String?, fan: Double?

        var icon: StatusIcon.State { !isOn ? .off : holdsLid ? .lidClosed : .awake }
    }
    private var look: Look?
    private var spinner: Timer?
    private var angle = 0.0

    private func show(_ look: Look) {
        guard let button = item.button else { return }
        self.look = look
        button.image = StatusIcon.image(look.icon, fan: look.fan == nil ? nil : angle)
        spin(look.fan ?? 0)
        button.attributedTitle = NSAttributedString(
            string: [look.countdown, look.fans].compactMap { $0.map { " " + $0 } }.joined(separator: " "),
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.menuBarFont(ofSize: 0).pointSize, weight: .regular)]
        )
        button.setAccessibilityLabel(look.status == "Bellboy" ? "Bellboy" : "Bellboy, keep awake: \(look.status)")
        button.toolTip = look.status
    }

    /// Turns the small fan, faster the faster the real ones spin. Only while they do, at eight pictures a second,
    /// and never with Reduce Motion on.
    private func spin(_ speed: Double) {
        guard speed > 0, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            spinner?.invalidate()
            spinner = nil
            return
        }
        guard spinner == nil else { return }
        let timer = Timer(timeInterval: 1 / 8, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let look = self.look, let speed = look.fan else { return }
                // Up to 50 degrees a picture: more, and three blades seem to turn backwards.
                self.angle = (self.angle + 8 + 42 * speed).truncatingRemainder(dividingBy: 360)
                self.item.button?.image = StatusIcon.image(look.icon, fan: self.angle)
            }
        }
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        spinner = timer
    }

    /// Where the panel and the mirror hang from.
    var anchor: NSRect {
        let button = item.button
        if let button, let window = button.window {
            let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
            if window.frame.height > 0, NSScreen.screens.contains(where: { Self.isInMenuBar(frame, of: $0) }) { return frame }
        }
        // macOS 27 draws the icons itself and doesn't always say where. Use the last click on the icon, or else the top right.
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.screens[0]
        let width = button?.bounds.width ?? 30
        let x = lastClick.flatMap { screen.frame.contains($0) ? $0.x : nil } ?? screen.frame.maxX
        let top = screen.visibleFrame.maxY
        return NSRect(x: x - width / 2, y: top, width: width, height: max(24, screen.frame.maxY - top))
    }

    /// Only a spot up in a screen's menu bar counts. macOS sometimes reports a made-up position at the bottom left.
    static func isInMenuBar(_ frame: NSRect, of screen: NSScreen) -> Bool {
        let bar = NSRect(x: screen.frame.minX, y: screen.visibleFrame.maxY - 2, width: screen.frame.width, height: screen.frame.maxY - screen.visibleFrame.maxY + 4)
        return frame.width > 0 && frame.minX > screen.frame.minX + 1 && bar.contains(NSPoint(x: frame.midX, y: frame.midY))
    }

    /// Any click, left or right, with or without a key held, does the same: it opens the panel.
    @objc private func clicked() {
        if let at = clickPassedOnAt, Date.now.timeIntervalSince(at) < 1 {
            clickPassedOnAt = nil
            return
        }
        lastClick = NSEvent.mouseLocation
        open()
    }

    /// A click on the icon that macOS held back while Blink hides icons. Blink saw it instead and passes it on,
    /// so it opens the panel like any other click, and the hidden icons stay hidden.
    func clickedWhileHidden() {
        clickPassedOnAt = .now
        lastClick = NSEvent.mouseLocation
        open()
    }

    var isPanelOpen: Bool { panel.isOpen }

    private func open() {
        let vanity = app.vanity
        if app.general.isOn(vanity.info) {
            // This click already closed the mirror. Don't open the panel on top of that.
            if vanity.justClosedByClick { return }
            // Clicking the icon puts an open mirror away, like the real Hand Mirror.
            if vanity.isOpen {
                vanity.close()
                return
            }
        }
        if panel.isOpen { return panel.close() }
        // This click already closed the panel, so it must not open it again.
        if panel.justClosedByClick { return }
        showPanel()
    }

    private func showPanel() {
        panel.open(under: anchor)
        // The icon stays lit while its panel is open. The button clears that itself when the click ends, so wait for that.
        DispatchQueue.main.async { [weak self] in
            guard let self, panel.isOpen else { return }
            item.button?.highlight(true)
        }
    }

    #if DEBUG
    /// For tours: "panel" opens the panel, any other id runs that part's action.
    func perform(_ id: String) {
        if id == "panel" { showPanel() } else { app.actions.first { $0.id == id }?.perform() }
    }
    #endif
}

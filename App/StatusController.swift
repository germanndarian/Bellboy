import AppKit
import Observation
import BellboyCore

/// The menu bar icon, what its clicks do, and the menu that opens from it.
final class StatusController: NSObject {
    private unowned let app: AppDelegate
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var menu: BellboyMenu!
    /// Counts how often the menu really opened, to notice when macOS didn't show it.
    private var menuOpenings = 0
    private var lastClick: NSPoint?

    init(app: AppDelegate) {
        self.app = app
        super.init()
        item.autosaveName = "Bellboy"
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.imagePosition = .imageLeading

        menu = BellboyMenu(modules: { [unowned app] in app.activeModules }, openSettings: { [unowned app] in app.showSettings(nil) })
        menu.onOpen = { [weak self] in self?.menuOpenings += 1 }
        // The menu is only lent to the icon while it is open, so right-click and Option-click can do other things.
        menu.onClose = { [weak self] in self?.item.menu = nil }

        Task { [weak self, app] in
            let changes = Observations { () -> Look in
                let sleepless = app.sleepless, awake = app.general.isOn(sleepless.info)
                return Look(
                    isOn: awake && sleepless.isOn, holdsLid: awake && sleepless.holdsLid,
                    countdown: awake && app.general.showTimeLeft ? sleepless.countdown : nil,
                    status: awake ? sleepless.status : "Bellboy"
                )
            }
            for await look in changes { self?.show(look) }
        }
    }

    private struct Look: Equatable, Sendable {
        var isOn: Bool, holdsLid: Bool, countdown: String?, status: String
    }

    private func show(_ look: Look) {
        guard let button = item.button else { return }
        button.image = StatusIcon.image(!look.isOn ? .off : look.holdsLid ? .lidClosed : .awake)
        button.attributedTitle = NSAttributedString(
            string: look.countdown.map { " " + $0 } ?? "",
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.menuBarFont(ofSize: 0).pointSize, weight: .regular)]
        )
        button.setAccessibilityLabel(look.status == "Bellboy" ? "Bellboy" : "Bellboy, keep awake: \(look.status)")
        button.toolTip = look.status
    }

    /// Where the menu and the mirror hang from.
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

    @objc private func clicked() {
        let event = NSApp.currentEvent
        lastClick = NSEvent.mouseLocation
        let flags = event?.modifierFlags ?? []
        let general = app.general
        let id = if event?.type == .rightMouseUp || flags.contains(.control) {
            general.rightClick
        } else if flags.contains(.option) {
            general.optionClick
        } else {
            general.click
        }
        let vanity = app.vanity, vanityOn = general.isOn(vanity.info)
        // This click already closed the mirror. Don't open it again.
        if vanityOn, vanity.justClosedByClick, id == "mirror" || id == openMenuAction { return }
        // Clicking the icon puts an open mirror away, like the real Hand Mirror.
        if vanityOn, id == openMenuAction, vanity.isOpen {
            vanity.close()
            return
        }
        perform(id)
    }

    /// Runs a click choice. Anything that isn't available opens the menu instead.
    func perform(_ id: String) {
        if id != openMenuAction, let action = app.actions.first(where: { $0.id == id }) {
            if id != "mirror", app.general.isOn(app.vanity.info) { app.vanity.close() }
            action.perform()
            return
        }
        if app.general.isOn(app.vanity.info) { app.vanity.close() }
        showMenu()
    }

    private func showMenu() {
        guard !menu.isOpen, let button = item.button else { return }
        let before = menuOpenings
        item.menu = menu.menu
        button.performClick(nil)
        // If macOS didn't open it from the icon, open it by hand right under the icon.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, menuOpenings == before, !menu.isOpen else { return }
            item.menu = nil
            let anchor = anchor
            button.highlight(true)
            menu.menu.popUp(positioning: nil, at: NSPoint(x: anchor.minX, y: anchor.minY - 4), in: nil)
            button.highlight(false)
        }
    }

    #if DEBUG
    func closeMenu() { menu.menu.cancelTracking() }
    var menuReport: String { "open \(menu.isOpen), openings \(menuOpenings), items \(menu.menu.items.map(\.title))" }
    #endif
}

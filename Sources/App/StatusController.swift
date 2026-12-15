import AppKit
import Observation
import SwiftUI

/// The menu bar icon and everything that opens from it.
final class StatusController: NSObject {
    private let preferences: Preferences
    private let awake: AwakeController
    private let displays: DisplayController
    private let mirror: MirrorController
    private let hider: MenuBarHider
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var menu: WinkMenu!
    /// Counts how often the menu really opened, to notice when macOS didn't show it.
    private var menuOpenings = 0
    private let openSettings: (SettingsTab?) -> Void
    private var lastClick: NSPoint?

    init(preferences: Preferences, awake: AwakeController, displays: DisplayController, cameras: CameraList, hider: MenuBarHider, openSettings: @escaping (SettingsTab?) -> Void) {
        self.hider = hider
        self.preferences = preferences
        self.awake = awake
        self.displays = displays
        self.openSettings = openSettings
        mirror = MirrorController(preferences: preferences, cameras: cameras) { openSettings(.mirror) }
        super.init()

        item.autosaveName = "Wink"
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.imagePosition = .imageLeading

        menu = WinkMenu(preferences: preferences, awake: awake, displays: displays, hider: hider,
                        perform: { [weak self] in self?.perform($0) }, openSettings: openSettings)
        menu.onOpen = { [weak self] in self?.menuOpenings += 1 }
        // The menu is only lent to the icon while it is open, so right-click and Option-click can do other things.
        menu.onClose = { [weak self] in self?.item.menu = nil }

        Task { [weak self] in
            let changes = Observations { [awake, preferences] in
                Look(isOn: awake.isOn, holdsLid: awake.holdsLid, countdown: preferences.showTimeLeft ? awake.countdown : nil, status: awake.status)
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
        button.setAccessibilityLabel("Wink, keep awake: \(look.status)")
        button.toolTip = look.status
    }

    /// Where the menu and the mirror hang from.
    private var anchor: NSRect {
        let button = item.button
        if let button, let window = button.window {
            let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
            if window.frame.height > 0, NSScreen.screens.contains(where: { $0.frame.contains(NSPoint(x: frame.midX, y: frame.midY)) }) { return frame }
        }
        // macOS 27 draws the icons itself and doesn't always say where. Use the last click on the icon, or else the top right.
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.screens[0]
        let width = button?.bounds.width ?? 30
        let x = lastClick.flatMap { screen.frame.contains($0) ? $0.x : nil } ?? screen.frame.maxX
        let top = screen.visibleFrame.maxY
        return NSRect(x: x - width / 2, y: top, width: width, height: max(24, screen.frame.maxY - top))
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        lastClick = NSEvent.mouseLocation
        let flags = event?.modifierFlags ?? []
        let action = if event?.type == .rightMouseUp || flags.contains(.control) {
            preferences.rightClick
        } else if flags.contains(.option) {
            preferences.optionClick
        } else {
            preferences.click
        }

        // This click already closed the mirror. Don't open it again.
        if mirror.justClosedByClick, action == .mirror || action == .panel { return }
        // Clicking the icon puts an open mirror away, like the real Hand Mirror.
        if action == .panel, mirror.isOpen {
            mirror.close()
            return
        }
        perform(action)
    }

    func perform(_ action: IconAction) {
        switch action {
        case .panel:
            mirror.close()
            showMenu()
        case .mirror:
            mirror.toggle(under: anchor)
        case .awake:
            awake.toggle()
        case .screensOff:
            mirror.close()
            awake.turnScreensOff()
        case .hiddenIcons:
            hider.toggle()
        }
    }

    private func showMenu() {
        guard !menu.isOpen, let button = item.button else { return }
        displays.refreshLevels()
        awake.update()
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
    func openMirrorWithoutCamera() { mirror.open(under: anchor, camera: false) }
    #endif
}

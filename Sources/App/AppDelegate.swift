import AppKit
import Observation
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = Preferences()
    private lazy var awake = AwakeController(preferences: preferences)
    private lazy var displays = DisplayController(preferences: preferences)
    private lazy var hider = MenuBarHider(preferences: preferences)
    private let cameras = CameraList()
    private let login = LoginItem()
    private let hotKeys = HotKeys()
    private var status: StatusController?
    private var settings: NSWindow?
    private let navigation = SettingsNavigation()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMenu()
        awake.start()
        displays.start()
        let status = StatusController(preferences: preferences, awake: awake, displays: displays, cameras: cameras, hider: hider) { [weak self] tab in self?.showSettings(tab) }
        hider.start()
        self.status = status
        Task { [preferences, hotKeys] in
            for await keys in Observations({ [preferences.mirrorShortcut, preferences.screensOffShortcut, preferences.awakeShortcut, preferences.hiderShortcut] }) {
                hotKeys.set(keys[0], id: 1) { status.perform(.mirror) }
                hotKeys.set(keys[1], id: 2) { status.perform(.screensOff) }
                hotKeys.set(keys[2], id: 3) { status.perform(.awake) }
                hotKeys.set(keys[3], id: 4) { status.perform(.hiddenIcons) }
            }
        }
        #if DEBUG
        Tour.startIfAsked(self)
        #endif
    }

    #if DEBUG
    func perform(_ action: IconAction) { status?.perform(action) }
    func closeMenu() { status?.closeMenu() }
    func openMirrorWithoutCamera() { status?.openMirrorWithoutCamera() }
    #endif

    /// wink:// links from Shortcuts, Raycast, scripts or a browser.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard let command = LinkCommand(url) else { continue }
            switch command {
            case .awake(let on): awake.setOn(on ?? !awake.isOn)
            case .awakeFor(let minutes): awake.keepAwake(until: .now.addingTimeInterval(TimeInterval(minutes * 60)))
            case .awakeUntil(let hour, let minute): awake.keepAwake(until: AwakeRules.next(hour: hour, minute: minute, after: .now))
            case .mirror: status?.perform(.mirror)
            case .screensOff: status?.perform(.screensOff)
            case .settings: showSettings(nil)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) { awake.shutDown() }

    /// Opening Wink again from Finder shows Settings, so you can always get back to them.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    @objc func showSettings() { showSettings(nil) }

    func showSettings(_ tab: SettingsTab?) {
        if let tab { navigation.tab = tab }
        login.refresh()
        cameras.refresh()
        let window = settings ?? makeSettingsWindow()
        settings = window
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeSettingsWindow() -> NSWindow {
        let controller = NSHostingController(rootView: SettingsView(preferences: preferences, awake: awake, displays: displays, cameras: cameras, login: login, navigation: navigation))
        let window = NSWindow(contentViewController: controller)
        window.title = "Wink Settings"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.setContentSize(NSSize(width: 820, height: 620))
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("WinkSettings")
        return window
    }

    /// Never shown, because Wink has no Dock icon. It is here so ⌘, ⌘W and ⌘Q work.
    private func makeMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "Settings…", action: #selector(showSettings as () -> Void), keyEquivalent: ",").target = self
        app.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        app.addItem(withTitle: "Quit Wink", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let main = NSMenu(), item = NSMenuItem()
        item.submenu = app
        main.addItem(item)
        return main
    }
}

import AppKit
import Blink
import Breeze
import Vanity
import Afterglow
import Observation
import Sleepless
import SwiftUI
import BellboyCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    let general: GeneralSettings
    private let defaults: UserDefaults
    private lazy var context = ModuleContext(
        anchor: { [weak self] in self?.status?.anchor ?? .zero },
        openSettings: { [weak self] id in self?.showSettings(id) },
        openSetup: { [weak self] id in self?.showSetup(part: id) },
        clickIcon: { [weak self] in self?.status?.clickedWhileHidden() },
        returnFocus: { [weak self] in self?.returnFocus() },
        defaults: defaults,
        pretends: isSandbox
    )
    /// True in test runs that must not touch your real settings or system.
    var isSandbox = false
    /// False when Bellboy quit at once because it runs from the disk image.
    private var launched = false
    /// True for `--preview`: only the setup, with buttons that pretend, and Bellboy ends when it closes.
    var isPreview = false
    #if DEBUG
    /// True for `--panel`: only the panel, with made-up displays and apps. Esc ends it.
    var isPanelPreview = false
    private(set) var panelPreview: BellboyPanel?
    #endif

    /// Normally your settings. Snapshots pass a throwaway file.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        general = GeneralSettings(defaults: defaults)
        super.init()
    }
    lazy var sleepless = SleeplessModule(context: context)
    lazy var afterglow = AfterglowModule(context: context)
    lazy var vanity = VanityModule(context: context)
    lazy var blink = BlinkModule(context: context)
    lazy var breeze = BreezeModule(context: context)
    /// Every part, in the order they appear in the panel and in Settings. A Mac without fans has no Breeze.
    lazy var modules: [any BellboyModule] = [sleepless, afterglow, vanity, blink] + (BreezeModule.isAvailable ? [breeze] : [])

    private let login = LoginItem()
    private let hotKeys = HotKeys()
    let updates = Updates()
    private(set) var status: StatusController?
    private var settings: NSWindow?
    let navigation = SettingsNavigation()
    private(set) lazy var setup = SetupController(app: self, general: general, login: login)

    var activeModules: [any BellboyModule] { modules.filter { general.isOn($0.info) } }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !isSandbox, InstallLocation.askToMove() { return }
        launched = true
        if !isSandbox { Migration.replaceWink() }
        NSApp.mainMenu = makeMenu()
        sleepless.cleaningCover = { CleaningCoverHost(rootView: CleaningCoverView(state: $0)) }
        // A test run starts no part, registers no shortcut and, as a preview, shows no icon: nothing reaches the real Mac.
        if !isSandbox {
            activeModules.forEach { $0.start() }
            watchShortcuts()
            startUpdates()
        }
        #if DEBUG
        let showsIcon = !isPreview && !isPanelPreview
        #else
        let showsIcon = true
        #endif
        if showsIcon { status = StatusController(app: self) }
        // The very first time, walk through what Bellboy needs. A moment later, so the icon is in the menu bar first.
        if !general.setupDone, !isSandbox {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.showSetup() }
        }
        #if DEBUG
        if isPreview { showPreview() }
        if isPanelPreview { showPanelPreview() }
        Tour.startIfAsked(self)
        #endif
    }

    #if DEBUG
    /// `--panel`: the panel, to click through. Nothing reaches the real Mac.
    func showPanelPreview() {
        let panel = panelPreview ?? BellboyPanel(modules: { [unowned self] in activeModules }, updates: updates, openSettings: { [unowned self] in showSettings(nil) })
        panelPreview = panel
        panel.onClose = {}
        panel.close()
        panel.pin()
        let area = NSScreen.screens[0].visibleFrame
        panel.open(under: NSRect(x: area.midX - 15, y: area.maxY - 40, width: 30, height: 24))
        panel.onClose = { [unowned self] in
            // Esc ends the preview. Buttons that put the panel away bring it back a moment later, to go on trying.
            if NSApp.currentEvent?.type == .keyDown { return NSApp.terminate(nil) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.showPanelPreview() }
        }
    }

    /// `--preview`: the setup as a new user gets it, to click through. Nothing is asked of macOS.
    private func showPreview() {
        setup.model.pretends = true
        setup.closed = { DispatchQueue.main.async { NSApp.terminate(nil) } }
        showSetup(again: true)
    }
    #endif

    /// Development builds have no business replacing themselves with a release.
    private func startUpdates() {
        updates.willRestart = { [unowned self] in if general.isOn(sleepless.info) { sleepless.rememberForRestart() } }
        // While the lid is closed, Bellboy may be all that keeps the Mac running.
        updates.mayRestart = { !Mac.lidClosed }
        updates.isQuiet = { [unowned self] in
            let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
            let hasWindow = status?.isPanelOpen == true || vanity.isOpen || setup.isVisible || settings?.isVisible == true
            return idle > 120 && !hasWindow
        }
        #if DEBUG
        // Only to try an update on purpose, against a server of your own (see CLAUDE.md).
        guard ProcessInfo.processInfo.environment["BELLBOY_UPDATES"] != nil else { return }
        #endif
        updates.start()
    }

    /// Switches a part on or off for good, starting or stopping it now.
    func set(_ module: any BellboyModule, on: Bool) {
        guard general.isOn(module.info) != on else { return }
        general.set(module.info, on: on)
        // A test run only remembers the choice. A part that started would reach the real Mac.
        guard !isSandbox else { return }
        if on { module.start() } else { module.stop() }
    }

    /// Every action of every part that is on, for shortcuts.
    var actions: [ModuleAction] { activeModules.flatMap(\.actions) }

    /// Registers the parts' shortcuts, and again whenever one changes or a part is switched on or off.
    private func watchShortcuts() {
        Task { [weak self] in
            let changes = Observations { [weak self] () -> [Shortcut?] in
                guard let self else { return [] }
                return modules.flatMap { module in module.actions.map { general.isOn(module.info) ? $0.shortcut() : nil } }
            }
            for await _ in changes {
                guard let self else { return }
                hotKeys.removeAll()
                for (index, action) in actions.enumerated() {
                    guard let shortcut = action.shortcut() else { continue }
                    let perform = action.perform
                    hotKeys.set(shortcut, id: UInt32(index + 1)) { perform() }
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Quitting from the "Move to Applications" message: nothing was started, so there's nothing to put back.
        guard launched else { return }
        // Each part puts the Mac back as it was: sleep allowed, icons shown, the camera off.
        modules.forEach { $0.stop() }
    }

    /// bellboy:// links from Shortcuts, Raycast, scripts or a browser.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard let command = LinkCommand(url) else { continue }
            switch command {
            case .awake(let on): if general.isOn(sleepless.info) { sleepless.setOn(on) }
            case .awakeFor(let minutes): if general.isOn(sleepless.info) { sleepless.keepAwake(minutes: minutes) }
            case .awakeUntil(let hour, let minute): if general.isOn(sleepless.info) { sleepless.keepAwake(hour: hour, minute: minute) }
            case .fans(let choice): if BreezeModule.isAvailable, general.isOn(breeze.info) { breeze.set(choice) }
            case .mirror: if general.isOn(vanity.info) { vanity.toggle() }
            case .cleanScreen: if general.isOn(sleepless.info) { sleepless.cleanScreen() }
            case .settings: showSettings(nil)
            }
        }
    }

    /// Opening Bellboy again from Finder shows Settings, so you can always get back to them.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if setup.isVisible { setup.bringBack() } else { showSettings(nil) }
        return false
    }

    /// Opens the setup from the start, or only what one part still needs.
    /// `again` is for "Set Up Bellboy Again": it walks through every step, finished ones too.
    func showSetup(part: String? = nil, again: Bool = false) {
        setup.model.dryRun = isSandbox
        setup.show(part: part, again: again)
    }

    /// After a password, Touch ID or permission prompt, puts the window you were in back in front.
    private func returnFocus() {
        if setup.isVisible {
            setup.bringBack()
        } else if let settings, settings.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            settings.makeKeyAndOrderFront(nil)
            settings.orderFrontRegardless()
        }
    }

    @objc func showSettingsFromMenu() { showSettings(nil) }

    /// Opens Settings, at a part's page when given its id.
    func showSettings(_ page: String?) {
        if let page { navigation.page = page }
        login.refresh()
        let window = settings ?? makeSettingsWindow()
        settings = window
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // Bellboy has no Dock icon, so macOS may not let it take the focus back by itself. Show the window on top anyway.
        window.orderFrontRegardless()
    }

    private func makeSettingsWindow() -> NSWindow {
        let controller = NSHostingController(rootView: SettingsView(app: self, general: general, login: login, navigation: navigation))
        let window = NSWindow(contentViewController: controller)
        window.title = "Bellboy Settings"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.setContentSize(NSSize(width: 820, height: 620))
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("WinkSettings")
        return window
    }

    /// Never shown, because Bellboy has no Dock icon. It is here so ⌘, ⌘W and ⌘Q work.
    private func makeMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "Settings…", action: #selector(showSettingsFromMenu), keyEquivalent: ",").target = self
        app.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        app.addItem(withTitle: "Quit Bellboy", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let main = NSMenu(), item = NSMenuItem()
        item.submenu = app
        main.addItem(item)
        return main
    }
}

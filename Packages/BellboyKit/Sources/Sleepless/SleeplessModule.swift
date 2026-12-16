import AppKit
import SwiftUI
import BellboyCore

/// Sleepless: keeps the Mac awake, also with the lid closed.
public final class SleeplessModule: NSObject, BellboyModule {
    public let info = ModuleInfo(
        id: "sleepless", name: "Sleepless", role: "Keep Awake",
        summary: "Keeps your Mac awake, also with the lid closed, for as long as you want or while something is going on.",
        tagline: "Keeps your Mac awake, even with the lid closed",
        symbol: "moon.stars.fill", color: .indigo
    )
    let settings: SleeplessSettings
    let awake: AwakeController
    private let cleaning = CleaningMode()

    private let header = MenuSwitchRow(title: "Keep Awake", prominent: true)
    private let lid = MenuSwitchRow(title: "Also with the Lid Closed", prominent: false)
    private var lengths: [AwakeLength: NSMenuItem] = [:]
    private var untilItem: NSMenuItem?

    public init(context: ModuleContext) {
        settings = SleeplessSettings(defaults: context.defaults)
        awake = AwakeController(preferences: settings)
        super.init()
        awake.comeBack = context.returnFocus
        header.onChange = { [weak self] on in self?.awake.setOn(on); self?.refreshMenu() }
        lid.onChange = { [weak self] on in self?.settings.lidToo = on; self?.awake.update(); self?.refreshMenu() }
    }

    // MARK: For the Bellboy app

    /// Read inside an observation, these keep the menu bar icon in step.
    public var isOn: Bool { awake.isOn }
    public var holdsLid: Bool { awake.holdsLid }
    public var countdown: String? { awake.countdown }
    public var status: String { awake.status }

    public func setOn(_ on: Bool?) { awake.setOn(on ?? !awake.isOn) }
    public func keepAwake(until date: Date) { awake.keepAwake(until: date) }
    public func keepAwake(minutes: Int) { awake.keepAwake(until: .now.addingTimeInterval(TimeInterval(minutes * 60))) }
    public func keepAwake(hour: Int, minute: Int) { awake.keepAwake(until: AwakeRules.next(hour: hour, minute: minute, after: .now)) }
    public func cleanScreen() { cleaning.start() }
    /// Draws Clean Screen's cover over each screen. The app sets it, so the cover can have the setup's look.
    public var cleaningCover: ((CleaningState) -> NSView)? {
        get { cleaning.makeCover }
        set { cleaning.makeCover = newValue }
    }

    /// The helper copy of Bellboy (`Bellboy --guard`) runs this: it waits for Bellboy to end, then lets the Mac sleep again.
    public nonisolated static func guardMain() { LidGuard.waitForWinkToEnd() }

    public var actions: [ModuleAction] {
        [
            ModuleAction(id: "awake", title: "Keep awake on or off", shortcut: { [settings] in settings.awakeShortcut }) { [awake] in awake.toggle() },
            ModuleAction(id: "screensOff", title: "Clean the screen", shortcut: { [settings] in settings.cleanShortcut }) { [cleaning] in cleaning.start() },
        ]
    }

    public func start() { awake.start() }
    public func stop() {
        cleaning.end()
        awake.shutDown()
    }

    public func settingsPage() -> AnyView { AnyView(SleeplessPage(settings: settings, awake: awake)) }

    /// Both steps are about the lid, so a Mac without one (no battery) has nothing to set up.
    public func setupSteps() -> [SetupStep] {
        guard SystemPower.current().battery != nil else { return [] }
        awake.lidSetup.check()
        return [
            SetupStep(
                id: "sleepless.lid", title: "Stay awake with the lid closed",
                explanation: "Plugged in, I can already do that. On battery, macOS wants your say first, so I ask for your Mac's password once.",
                summary: "On battery too. I ask for your Mac's password once.",
                symbol: "laptopcomputer", color: info.color, button: "Allow with Password",
                note: "If I ever quit, your Mac goes back to sleeping as usual.",
                isDone: { [awake] in awake.lidSetup.state == .ready },
                perform: { [awake] in
                    awake.lidSetup.install()
                    awake.update()
                }
            ),
            SetupStep(
                id: "sleepless.unlocked", title: "Don't lock when the lid closes",
                explanation: "Normally your Mac locks when you close it. With this on, it stays unlocked while I keep it awake. Skip it if others can reach your Mac.",
                summary: "Open the lid and carry on. Anyone who opens it gets in.",
                symbol: "lock.fill", doneSymbol: "lock.open.fill", color: info.color, button: "Turn On with Touch ID",
                note: "Anyone who opens the lid then gets straight in. Skip this if others can reach your Mac.",
                isDone: { [settings] in settings.stayUnlocked },
                perform: { [awake] in await awake.setStayUnlocked(true) }
            ),
        ]
    }

    public func diagnostics() -> [String] {
        let power = SystemPower.current()
        return [
            "Power:    \(power.pluggedIn ? "plugged in" : "on battery"), \(power.battery.map { "\($0)%" } ?? "no battery"), lid \(power.lidClosed ? "closed" : "open")\(power.tooHot ? ", too hot" : "")\(power.lowPower ? ", Low Power Mode" : "")",
            "Lid:      \(SleepSwitch.isAllowed ? "set up for battery" : "plugged in only, battery setup not done")",
            "Claude:   \(ClaudeWatcher.claudeHoldsAwake() ? "asking macOS to stay awake" : "not asking macOS to stay awake")",
            "Unlocked: \(settings.stayUnlocked ? "stays unlocked with the lid closed" : "locks as usual with the lid closed")\(VirtualScreen.isAvailable ? "" : " (invisible screen not available)")",
            "Lid test: \(awake.lidReport?.summary { $0.formatted(date: .omitted, time: .shortened) } ?? "no lid closing seen yet")",
        ]
    }

    // MARK: Menu

    public func menuItems() -> [NSMenuItem] {
        let menu = NSMenu()
        menu.addItem(holding: header)
        menu.addItem(lengthItem())
        menu.addItem(holding: lid)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem("Clean Screen", symbol: "sparkles", shortcut: settings.cleanShortcut, target: self, action: #selector(cleanScreenFromMenu)))
        let items = menu.items
        menu.removeAllItems()
        refreshMenu()
        return items
    }

    public func refreshMenu() {
        header.update(isOn: awake.isOn, detail: awake.status)
        lid.update(isOn: settings.lidToo, detail: awake.lidNote ?? "")
        for (choice, item) in lengths { item.state = awake.sessionKind == .length(choice) ? .on : .off }
        if case .until = awake.sessionKind { untilItem?.state = .on } else { untilItem?.state = .off }
    }

    /// Every way to keep the Mac awake for a while, in one submenu.
    private func lengthItem() -> NSMenuItem {
        let item = NSMenuItem("Keep Awake For", symbol: "timer", target: nil, action: nil)
        let choices = NSMenu()
        if awake.end != nil {
            for (title, seconds) in [("Add 15 Minutes", 15.0 * 60), ("Add 1 Hour", 3600.0)] {
                let add = NSMenuItem(title, symbol: "plus.circle", target: self, action: #selector(addTime))
                add.representedObject = seconds
                choices.addItem(add)
            }
            choices.addItem(.separator())
        }
        lengths = [:]
        for choice in AwakeLength.allCases {
            if choice == .noLimit { choices.addItem(.separator()) }
            let entry = NSMenuItem(choice.menuTitle, target: self, action: #selector(pickLength))
            entry.representedObject = choice.rawValue
            choices.addItem(entry)
            lengths[choice] = entry
        }
        choices.addItem(.separator())
        let until = NSMenuItem("Until a Time…", target: self, action: #selector(pickUntil))
        choices.addItem(until)
        untilItem = until

        let apps = NSMenuItem("While an App Is Open", target: nil, action: nil)
        let list = NSMenu()
        for app in Self.openApps {
            let entry = NSMenuItem(app.localizedName ?? "App", target: self, action: #selector(pickApp))
            entry.representedObject = app
            entry.image = app.icon.map { icon in
                let small = icon.copy() as! NSImage
                small.size = NSSize(width: 16, height: 16)
                return small
            }
            if case .app(let id, _) = awake.sessionKind, id == app.bundleIdentifier { entry.state = .on }
            list.addItem(entry)
        }
        apps.submenu = list
        apps.isEnabled = !list.items.isEmpty
        choices.addItem(apps)
        item.submenu = choices
        return item
    }

    /// Open apps with a window or Dock icon, by name.
    private static var openApps: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
    }

    @objc private func pickLength(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let length = AwakeLength(rawValue: raw) else { return }
        awake.setLength(length)
    }

    @objc private func addTime(_ sender: NSMenuItem) { awake.addTime(sender.representedObject as? TimeInterval ?? 0) }

    @objc private func pickApp(_ sender: NSMenuItem) {
        guard let app = sender.representedObject as? NSRunningApplication else { return }
        awake.keepAwake(whileOpen: app)
    }

    @objc private func cleanScreenFromMenu() { cleaning.start() }

    /// Asks for a time with the standard clock control.
    @objc private func pickUntil() {
        let picker = NSDatePicker()
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .hourMinute
        picker.dateValue = awake.end ?? Self.roundedUp(Date.now.addingTimeInterval(2 * 3600))
        picker.sizeToFit()
        let alert = NSAlert()
        alert.messageText = "Keep your Mac awake until"
        alert.informativeText = "A time that has already passed today means tomorrow."
        alert.accessoryView = picker
        alert.addButton(withTitle: "Keep Awake")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = picker
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: picker.dateValue)
        awake.keepAwake(until: AwakeRules.next(hour: parts.hour ?? 0, minute: parts.minute ?? 0, after: .now))
    }

    nonisolated static func roundedUp(_ date: Date, to minutes: Int = 15) -> Date {
        let step = TimeInterval(minutes * 60)
        return Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / step).rounded(.up) * step)
    }
}

extension AwakeLength {
    /// Menus use title case, like the rest of macOS.
    var menuTitle: String {
        switch self {
        case .quarterHour: "15 Minutes"
        case .halfHour: "30 Minutes"
        case .hour: "1 Hour"
        case .twoHours: "2 Hours"
        case .fourHours: "4 Hours"
        case .eightHours: "8 Hours"
        case .noLimit: "No Limit"
        case .whileClaudeWorks: "While Claude Works"
        }
    }
}

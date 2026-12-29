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
    private let pretends: Bool

    public init(context: ModuleContext) {
        settings = SleeplessSettings(defaults: context.defaults)
        awake = AwakeController(preferences: settings, pretends: context.pretends)
        pretends = context.pretends
        super.init()
        awake.comeBack = context.returnFocus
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
    /// Before a restart for an update: the running session carries on afterwards.
    public func rememberForRestart() { awake.rememberForRestart() }
    /// Not in a test run: it would really lock the keyboard.
    public func cleanScreen() { if !pretends { cleaning.start() } }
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
            ModuleAction(id: "screensOff", title: "Clean the screen", shortcut: { [settings] in settings.cleanShortcut }) { [weak self] in self?.cleanScreen() },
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
            "Battery:  \(SystemBattery.read().map { "\(BatteryRules.title($0)). \(BatteryRules.detail($0)). \(BatteryRules.hint($0))" } ?? "this Mac has none, or it doesn't say")",
            "Lid:      \(SleepSwitch.isAllowed ? "set up for battery" : "plugged in only, battery setup not done")",
            "Claude:   \(ClaudeWatcher.claudeHoldsAwake() ? "asking macOS to stay awake" : "not asking macOS to stay awake")",
            "Unlocked: \(settings.stayUnlocked ? "stays unlocked with the lid closed" : "locks as usual with the lid closed")\(VirtualScreen.isAvailable ? "" : " (invisible screen not available)")",
            "Lid test: \(awake.lidReport?.summary { $0.formatted(date: .omitted, time: .shortened) } ?? "no lid closing seen yet")",
        ]
    }

    // MARK: Panel

    public func panelCard() -> AnyView? { AnyView(AwakeCard(awake: awake, settings: settings)) }

    public func panelTiles() -> [PanelTile] {
        [PanelTile(id: "cleanScreen", title: "Clean Screen", symbol: "sparkles", shortcut: settings.cleanShortcut) { [weak self] in self?.cleanScreen() }]
    }
}

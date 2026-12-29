import AppKit
import Observation
import BellboyCore

/// Everything you can change about Sleepless, saved as you change it.
@Observable
final class SleeplessSettings {
    @ObservationIgnored private let store: SettingsStore

    /// The length the switch uses.
    var length: AwakeLength { didSet { store.set(length.rawValue, "length") } }
    var lidToo: Bool { didSet { store.set(lidToo, "lidToo") } }
    var autoClaude: Bool { didSet { store.set(autoClaude, "autoClaude") } }
    var autoXcode: Bool { didSet { store.set(autoXcode, "autoXcode") } }
    var autoDisplay: Bool { didSet { store.set(autoDisplay, "autoDisplay") } }
    var screensToo: Bool { didSet { store.set(screensToo, "screensToo") } }
    var lidOnlyPluggedIn: Bool { didSet { store.set(lidOnlyPluggedIn, "lidOnlyPluggedIn") } }
    var stopWhenHot: Bool { didSet { store.set(stopWhenHot, "stopWhenHot") } }
    /// Battery percentage to stop at, or 0 for never.
    var batteryFloor: Int { didSet { store.set(batteryFloor, "batteryFloor") } }
    var autoPower: Bool { didSet { store.set(autoPower, "autoPower") } }
    var autoDownloads: Bool { didSet { store.set(autoDownloads, "autoDownloads") } }
    /// Bundle ids of apps that keep the Mac awake while they are open.
    var autoApps: [String] { didSet { store.set(autoApps, "autoApps") } }
    var autoSchedule: Bool { didSet { store.set(autoSchedule, "autoSchedule") } }
    var schedule: AwakeSchedule { didSet { store.encode(schedule, "schedule") } }
    var endAction: EndAction { didSet { store.set(endAction.rawValue, "endAction") } }
    var notifyWhenDone: Bool { didSet { store.set(notifyWhenDone, "notifyWhenDone") } }
    var startOnLaunch: Bool { didSet { store.set(startOnLaunch, "startOnLaunch") } }
    var sleepWhenLocked: Bool { didSet { store.set(sleepWhenLocked, "sleepWhenLocked") } }
    var stopInLowPower: Bool { didSet { store.set(stopInLowPower, "stopInLowPower") } }
    /// The line in the panel that says whether the battery is used, filled or left alone.
    var showBattery: Bool { didSet { store.set(showBattery, "showBattery") } }
    /// Keeps a closed Mac running and unlocked. Only ever switched on after Touch ID.
    var stayUnlocked: Bool { didSet { store.set(stayUnlocked, "stayUnlocked") } }
    /// The session to carry on with after a restart for an update.
    var resume: AwakeResume? { didSet { store.encode(resume, "resume") } }
    var awakeShortcut: Shortcut { didSet { store.encode(awakeShortcut, "awakeShortcut") } }
    var cleanShortcut: Shortcut { didSet { store.encode(cleanShortcut, "screensOffShortcut") } }

    init(defaults: UserDefaults = .standard) {
        store = SettingsStore(defaults)
        length = store.choice("length", AwakeLength.hour)
        lidToo = store.bool("lidToo", true)
        autoClaude = store.bool("autoClaude", true)
        autoXcode = store.bool("autoXcode", false)
        autoDisplay = store.bool("autoDisplay", false)
        screensToo = store.bool("screensToo", true)
        lidOnlyPluggedIn = store.bool("lidOnlyPluggedIn", false)
        stopWhenHot = store.bool("stopWhenHot", true)
        batteryFloor = store.int("batteryFloor", 20)
        autoPower = store.bool("autoPower", false)
        autoDownloads = store.bool("autoDownloads", false)
        autoApps = store.strings("autoApps")
        autoSchedule = store.bool("autoSchedule", false)
        schedule = store.decoded("schedule", AwakeSchedule())
        endAction = store.choice("endAction", EndAction.nothing)
        notifyWhenDone = store.bool("notifyWhenDone", false)
        startOnLaunch = store.bool("startOnLaunch", false)
        sleepWhenLocked = store.bool("sleepWhenLocked", false)
        stopInLowPower = store.bool("stopInLowPower", true)
        showBattery = store.bool("showBattery", true)
        stayUnlocked = store.bool("stayUnlocked", false)
        resume = store.decoded("resume", AwakeResume?.none)
        awakeShortcut = store.decoded("awakeShortcut", Shortcut.controlOption(0, "A"))
        cleanShortcut = store.decoded("screensOffShortcut", Shortcut.controlOption(1, "S"))
    }

    var limits: AwakeLimits {
        AwakeLimits(lidToo: lidToo, lidOnlyPluggedIn: lidOnlyPluggedIn, stopWhenHot: stopWhenHot, batteryFloor: batteryFloor, stopInLowPower: stopInLowPower)
    }
}

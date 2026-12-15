import AppKit
import Observation
import SwiftUI

nonisolated enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "Same as the Mac"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// The mirror's outline.
nonisolated enum MirrorShape: String, CaseIterable, Identifiable {
    case rounded, circle
    var id: String { rawValue }
    var title: String { self == .rounded ? "Rounded rectangle" : "Circle" }
    /// Height for a given width.
    var ratio: Double { self == .rounded ? 9.0 / 16.0 : 1 }
}

/// A white glow around the mirror that lights your face in a dark room.
nonisolated enum MirrorLight: String, CaseIterable, Identifiable {
    case off, soft, bright
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var width: Double {
        switch self {
        case .off: 0
        case .soft: 10
        case .bright: 24
        }
    }
}

/// Which display the brightness keys change.
nonisolated enum KeyTarget: String, CaseIterable, Identifiable {
    case pointer, all
    var id: String { rawValue }
    var title: String { self == .pointer ? "The display with the pointer" : "All displays" }
}

nonisolated enum IconAction: String, CaseIterable, Identifiable {
    case panel, mirror, awake, screensOff, hiddenIcons
    var id: String { rawValue }
    var title: String {
        switch self {
        case .panel: "Open the menu"
        case .mirror: "Open the mirror"
        case .awake: "Keep awake on or off"
        case .screensOff: "Turn screens off"
        case .hiddenIcons: "Show or hide menu bar icons"
        }
    }
}

/// A keyboard shortcut: a key position, its modifiers, and the letter to show.
nonisolated struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt
    var label: String

    static let mirror = Shortcut(keyCode: 46, modifiers: NSEvent.ModifierFlags([.control, .option]).rawValue, label: "M")
    static let screensOff = Shortcut(keyCode: 1, modifiers: NSEvent.ModifierFlags([.control, .option]).rawValue, label: "S")
    static let hider = Shortcut(keyCode: 11, modifiers: NSEvent.ModifierFlags([.control, .option]).rawValue, label: "B")
    static let awake = Shortcut(keyCode: 0, modifiers: NSEvent.ModifierFlags([.control, .option]).rawValue, label: "A")

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var display: String {
        var text = ""
        if flags.contains(.control) { text += "⌃" }
        if flags.contains(.option) { text += "⌥" }
        if flags.contains(.shift) { text += "⇧" }
        if flags.contains(.command) { text += "⌘" }
        return text + label
    }
}

/// Everything you can change, saved as you change it.
@Observable
final class Preferences {
    @ObservationIgnored private let store: UserDefaults

    // General
    var showTimeLeft: Bool { didSet { store.set(showTimeLeft, forKey: "showTimeLeft") } }
    var click: IconAction { didSet { store.set(click.rawValue, forKey: "click") } }
    var rightClick: IconAction { didSet { store.set(rightClick.rawValue, forKey: "rightClick") } }
    var optionClick: IconAction { didSet { store.set(optionClick.rawValue, forKey: "optionClick") } }

    // Awake
    var length: AwakeLength { didSet { store.set(length.rawValue, forKey: "length") } }
    var lidToo: Bool { didSet { store.set(lidToo, forKey: "lidToo") } }
    var autoClaude: Bool { didSet { store.set(autoClaude, forKey: "autoClaude") } }
    var autoXcode: Bool { didSet { store.set(autoXcode, forKey: "autoXcode") } }
    var autoDisplay: Bool { didSet { store.set(autoDisplay, forKey: "autoDisplay") } }
    var screensToo: Bool { didSet { store.set(screensToo, forKey: "screensToo") } }
    var lidOnlyPluggedIn: Bool { didSet { store.set(lidOnlyPluggedIn, forKey: "lidOnlyPluggedIn") } }
    var stopWhenHot: Bool { didSet { store.set(stopWhenHot, forKey: "stopWhenHot") } }
    var batteryFloor: Int { didSet { store.set(batteryFloor, forKey: "batteryFloor") } }
    var autoPower: Bool { didSet { store.set(autoPower, forKey: "autoPower") } }
    var autoDownloads: Bool { didSet { store.set(autoDownloads, forKey: "autoDownloads") } }
    /// Bundle ids of apps that keep the Mac awake while they are open.
    var autoApps: [String] { didSet { store.set(autoApps, forKey: "autoApps") } }
    var autoSchedule: Bool { didSet { store.set(autoSchedule, forKey: "autoSchedule") } }
    var schedule: AwakeSchedule { didSet { store.set(try? JSONEncoder().encode(schedule), forKey: "schedule") } }
    var endAction: EndAction { didSet { store.set(endAction.rawValue, forKey: "endAction") } }
    var notifyWhenDone: Bool { didSet { store.set(notifyWhenDone, forKey: "notifyWhenDone") } }
    var startOnLaunch: Bool { didSet { store.set(startOnLaunch, forKey: "startOnLaunch") } }
    var sleepWhenLocked: Bool { didSet { store.set(sleepWhenLocked, forKey: "sleepWhenLocked") } }
    var stopInLowPower: Bool { didSet { store.set(stopInLowPower, forKey: "stopInLowPower") } }
    var awakeShortcut: Shortcut { didSet { save(awakeShortcut, forKey: "awakeShortcut") } }

    // Mirror
    /// The camera's id, or empty to let Wink choose.
    var camera: String { didSet { store.set(camera, forKey: "camera") } }
    var mirrorClosesOnClick: Bool { didSet { store.set(mirrorClosesOnClick, forKey: "mirrorClosesOnClick") } }
    /// How wide the mirror is, in points. Its height follows from the shape.
    var mirrorWidth: Double { didSet { store.set(mirrorWidth, forKey: "mirrorWidth") } }
    var mirrorShape: MirrorShape { didSet { store.set(mirrorShape.rawValue, forKey: "mirrorShape") } }
    var mirrorFlip: Bool { didSet { store.set(mirrorFlip, forKey: "mirrorFlip") } }
    var mirrorZoom: Double { didSet { store.set(mirrorZoom, forKey: "mirrorZoom") } }
    var mirrorLight: MirrorLight { didSet { store.set(mirrorLight.rawValue, forKey: "mirrorLight") } }
    /// Seconds until the mirror closes by itself, or 0 for never.
    var mirrorAutoClose: Int { didSet { store.set(mirrorAutoClose, forKey: "mirrorAutoClose") } }
    /// The mirror stays open as a window you can move anywhere.
    var mirrorFloats: Bool { didSet { store.set(mirrorFloats, forKey: "mirrorFloats") } }
    /// Where a floating mirror was left, as the window's top-left corner.
    var mirrorSpot: CGPoint? { didSet { store.set(mirrorSpot.map { [$0.x, $0.y] }, forKey: "mirrorSpot") } }
    var mirrorShortcut: Shortcut { didSet { save(mirrorShortcut, forKey: "mirrorShortcut") } }

    // Menu bar
    var hiderOn: Bool { didSet { store.set(hiderOn, forKey: "hiderOn") } }
    var hiderButton: Bool { didSet { store.set(hiderButton, forKey: "hiderButton") } }
    var hiderAlwaysHidden: Bool { didSet { store.set(hiderAlwaysHidden, forKey: "hiderAlwaysHidden") } }
    var hiderHover: Bool { didSet { store.set(hiderHover, forKey: "hiderHover") } }
    /// Seconds until shown icons hide again, or 0 for never.
    var hiderAutoHide: Int { didSet { store.set(hiderAutoHide, forKey: "hiderAutoHide") } }
    var hiderShortcut: Shortcut { didSet { save(hiderShortcut, forKey: "hiderShortcut") } }

    // Displays
    var linkSliders: Bool { didSet { store.set(linkSliders, forKey: "linkSliders") } }
    var followBuiltIn: Bool { didSet { store.set(followBuiltIn, forKey: "followBuiltIn") } }
    var brightnessKeys: Bool { didSet { store.set(brightnessKeys, forKey: "brightnessKeys") } }
    var keyTarget: KeyTarget { didSet { store.set(keyTarget.rawValue, forKey: "keyTarget") } }
    var showContrast: Bool { didSet { store.set(showContrast, forKey: "showContrast") } }
    var showVolume: Bool { didSet { store.set(showVolume, forKey: "showVolume") } }
    var eveningAtSunset: Bool { didSet { store.set(eveningAtSunset, forKey: "eveningAtSunset") } }
    var dayAtSunrise: Bool { didSet { store.set(dayAtSunrise, forKey: "dayAtSunrise") } }
    /// Photos from the mirror always go to the clipboard. This also keeps a copy in Pictures.
    var savePhotos: Bool { didSet { store.set(savePhotos, forKey: "savePhotos") } }
    var screensOffShortcut: Shortcut { didSet { save(screensOffShortcut, forKey: "screensOffShortcut") } }
    /// Scene name → display id → level.
    var sceneLevels: [String: [String: Double]] { didSet { store.set(sceneLevels, forKey: "sceneLevels") } }

    init(store: UserDefaults = .standard) {
        self.store = store
        func flag(_ key: String, _ fallback: Bool) -> Bool { store.object(forKey: key) as? Bool ?? fallback }
        func choice<T: RawRepresentable & Sendable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            store.string(forKey: key).flatMap { T(rawValue: $0) } ?? fallback
        }
        func shortcut(_ key: String, _ fallback: Shortcut) -> Shortcut {
            store.data(forKey: key).flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? fallback
        }
        showTimeLeft = flag("showTimeLeft", true)
        click = choice("click", .panel)
        rightClick = choice("rightClick", .mirror)
        optionClick = choice("optionClick", .awake)
        length = choice("length", .hour)
        lidToo = flag("lidToo", true)
        autoClaude = flag("autoClaude", true)
        autoXcode = flag("autoXcode", false)
        autoDisplay = flag("autoDisplay", false)
        screensToo = flag("screensToo", true)
        lidOnlyPluggedIn = flag("lidOnlyPluggedIn", false)
        stopWhenHot = flag("stopWhenHot", true)
        batteryFloor = store.object(forKey: "batteryFloor") as? Int ?? 20
        autoPower = flag("autoPower", false)
        autoDownloads = flag("autoDownloads", false)
        autoApps = store.stringArray(forKey: "autoApps") ?? []
        autoSchedule = flag("autoSchedule", false)
        schedule = store.data(forKey: "schedule").flatMap { try? JSONDecoder().decode(AwakeSchedule.self, from: $0) } ?? AwakeSchedule()
        endAction = choice("endAction", .nothing)
        notifyWhenDone = flag("notifyWhenDone", false)
        startOnLaunch = flag("startOnLaunch", false)
        sleepWhenLocked = flag("sleepWhenLocked", false)
        stopInLowPower = flag("stopInLowPower", true)
        awakeShortcut = shortcut("awakeShortcut", .awake)
        camera = store.string(forKey: "camera") ?? ""
        mirrorClosesOnClick = flag("mirrorClosesOnClick", true)
        mirrorWidth = store.object(forKey: "mirrorWidth") as? Double ?? 300
        mirrorShape = choice("mirrorShape", .rounded)
        mirrorFlip = flag("mirrorFlip", true)
        mirrorZoom = store.object(forKey: "mirrorZoom") as? Double ?? 1
        mirrorLight = choice("mirrorLight", .off)
        mirrorAutoClose = store.object(forKey: "mirrorAutoClose") as? Int ?? 0
        mirrorFloats = flag("mirrorFloats", false)
        mirrorSpot = (store.array(forKey: "mirrorSpot") as? [Double]).flatMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
        mirrorShortcut = shortcut("mirrorShortcut", .mirror)
        hiderOn = flag("hiderOn", false)
        hiderButton = flag("hiderButton", true)
        hiderAlwaysHidden = flag("hiderAlwaysHidden", false)
        hiderHover = flag("hiderHover", true)
        hiderAutoHide = store.object(forKey: "hiderAutoHide") as? Int ?? 10
        hiderShortcut = shortcut("hiderShortcut", .hider)
        linkSliders = flag("linkSliders", false)
        followBuiltIn = flag("followBuiltIn", false)
        brightnessKeys = flag("brightnessKeys", false)
        keyTarget = choice("keyTarget", .pointer)
        showContrast = flag("showContrast", false)
        showVolume = flag("showVolume", false)
        eveningAtSunset = flag("eveningAtSunset", false)
        dayAtSunrise = flag("dayAtSunrise", false)
        savePhotos = flag("savePhotos", true)
        screensOffShortcut = shortcut("screensOffShortcut", .screensOff)
        sceneLevels = store.dictionary(forKey: "sceneLevels") as? [String: [String: Double]] ?? [:]
    }

    var limits: AwakeLimits {
        AwakeLimits(lidToo: lidToo, lidOnlyPluggedIn: lidOnlyPluggedIn, stopWhenHot: stopWhenHot, batteryFloor: batteryFloor, stopInLowPower: stopInLowPower)
    }

    private func save(_ shortcut: Shortcut, forKey key: String) {
        store.set(try? JSONEncoder().encode(shortcut), forKey: key)
    }
}

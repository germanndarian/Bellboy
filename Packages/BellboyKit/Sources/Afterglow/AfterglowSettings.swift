import AppKit
import Observation
import BellboyCore

/// Everything you can change about Afterglow, saved as you change it.
@Observable
final class AfterglowSettings {
    @ObservationIgnored private let store: SettingsStore

    var linkSliders: Bool { didSet { store.set(linkSliders, "linkSliders") } }
    var followBuiltIn: Bool { didSet { store.set(followBuiltIn, "followBuiltIn") } }
    var brightnessKeys: Bool { didSet { store.set(brightnessKeys, "brightnessKeys") } }
    var keyTarget: KeyTarget { didSet { store.set(keyTarget.rawValue, "keyTarget") } }
    var showContrast: Bool { didSet { store.set(showContrast, "showContrast") } }
    var showVolume: Bool { didSet { store.set(showVolume, "showVolume") } }
    var eveningAtSunset: Bool { didSet { store.set(eveningAtSunset, "eveningAtSunset") } }
    var dayAtSunrise: Bool { didSet { store.set(dayAtSunrise, "dayAtSunrise") } }
    /// The scene switched to last, by you or by the sun.
    var lastScene: String { didSet { store.set(lastScene, "lastScene") } }
    /// Scene name → display id → level.
    var sceneLevels: [String: [String: Double]] { didSet { store.set(sceneLevels, "sceneLevels") } }

    init(defaults: UserDefaults = .standard) {
        store = SettingsStore(defaults)
        linkSliders = store.bool("linkSliders", false)
        followBuiltIn = store.bool("followBuiltIn", false)
        brightnessKeys = store.bool("brightnessKeys", false)
        keyTarget = store.choice("keyTarget", KeyTarget.pointer)
        showContrast = store.bool("showContrast", false)
        showVolume = store.bool("showVolume", false)
        eveningAtSunset = store.bool("eveningAtSunset", false)
        dayAtSunrise = store.bool("dayAtSunrise", false)
        lastScene = store.string("lastScene", "")
        sceneLevels = store.defaults.dictionary(forKey: "sceneLevels") as? [String: [String: Double]] ?? [:]
    }
}

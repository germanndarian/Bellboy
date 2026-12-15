import AppKit
import Observation
import WinkCore

/// Everything you can change about Blink, saved as you change it.
@Observable
final class BlinkSettings {
    @ObservationIgnored private let store: SettingsStore

    var hiderButton: Bool { didSet { store.set(hiderButton, "hiderButton") } }
    var hiderAlwaysHidden: Bool { didSet { store.set(hiderAlwaysHidden, "hiderAlwaysHidden") } }
    var hiderHover: Bool { didSet { store.set(hiderHover, "hiderHover") } }
    /// Seconds until shown icons hide again, or 0 for never.
    var hiderAutoHide: Int { didSet { store.set(hiderAutoHide, "hiderAutoHide") } }
    var hiderShortcut: Shortcut { didSet { store.encode(hiderShortcut, "hiderShortcut") } }
    /// Bundle ids of the apps whose icons Blink hides, for the macOS 27 way.
    var hiddenApps: [String] { didSet { store.set(hiddenApps, "hiddenApps") } }

    init(defaults: UserDefaults = .standard) {
        store = SettingsStore(defaults)
        hiderButton = store.bool("hiderButton", true)
        hiderAlwaysHidden = store.bool("hiderAlwaysHidden", false)
        hiderHover = store.bool("hiderHover", true)
        hiderAutoHide = store.int("hiderAutoHide", 10)
        hiderShortcut = store.decoded("hiderShortcut", Shortcut.controlOption(11, "B"))
        hiddenApps = store.strings("hiddenApps")
    }
}

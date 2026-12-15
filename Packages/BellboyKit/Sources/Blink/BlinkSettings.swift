import AppKit
import Observation
import BellboyCore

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

    /// What happens to the icon of an app you haven't seen before.
    var newIcons: NewIconRule { didSet { store.set(newIcons.rawValue, "newIcons") } }
    /// What clicking ‹ or the shortcut does on macOS 27.
    var clickOpens: ClickOpens { didSet { store.set(clickOpens.rawValue, "clickOpens") } }
    /// Apps Blink has already seen, so only really new ones count as new.
    var knownApps: [String] { didSet { store.set(knownApps, "knownApps") } }

    init(defaults: UserDefaults = .standard) {
        store = SettingsStore(defaults)
        newIcons = store.choice("newIcons", NewIconRule.show)
        clickOpens = store.choice("clickOpens", ClickOpens.menuBar)
        knownApps = store.strings("knownApps")
        hiderButton = store.bool("hiderButton", true)
        hiderAlwaysHidden = store.bool("hiderAlwaysHidden", false)
        hiderHover = store.bool("hiderHover", true)
        hiderAutoHide = store.int("hiderAutoHide", 10)
        hiderShortcut = store.decoded("hiderShortcut", Shortcut.controlOption(11, "B"))
        hiddenApps = store.strings("hiddenApps")
    }
}

nonisolated enum NewIconRule: String, CaseIterable, Identifiable {
    case show, hide
    var id: String { rawValue }
    var title: String { self == .show ? "Show it" : "Hide it" }
}

nonisolated enum ClickOpens: String, CaseIterable, Identifiable {
    case bar, menuBar
    var id: String { rawValue }
    var title: String { self == .bar ? "Opens the Blink bar" : "Brings the icons back" }
}

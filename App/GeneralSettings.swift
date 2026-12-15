import Foundation
import Observation
import BellboyCore

/// Settings that belong to Bellboy itself rather than to one of its parts.
@Observable
final class GeneralSettings {
    @ObservationIgnored private let store: SettingsStore

    var showTimeLeft: Bool { didSet { store.set(showTimeLeft, "showTimeLeft") } }
    /// What each kind of click on the icon does: "panel" for the menu, or one of the parts' action ids.
    var click: String { didSet { store.set(click, "click") } }
    var rightClick: String { didSet { store.set(rightClick, "rightClick") } }
    var optionClick: String { didSet { store.set(optionClick, "optionClick") } }
    /// True once the setup was finished or closed, so it only opens by itself the very first time.
    var setupDone: Bool { didSet { store.set(setupDone, "setupDone") } }
    /// Which parts are switched on, by id. A part not in here uses its own default.
    private var parts: [String: Bool] { didSet { store.set(parts, "parts") } }

    init(defaults: UserDefaults = .standard) {
        store = SettingsStore(defaults)
        showTimeLeft = store.bool("showTimeLeft", true)
        click = store.string("click", "panel")
        rightClick = store.string("rightClick", "mirror")
        optionClick = store.string("optionClick", "awake")
        setupDone = store.bool("setupDone", false)
        parts = store.defaults.dictionary(forKey: "parts") as? [String: Bool] ?? [:]
    }

    func isOn(_ info: ModuleInfo) -> Bool { parts[info.id] ?? info.onByDefault }
    func set(_ info: ModuleInfo, on: Bool) { parts[info.id] = on }
}

/// The click choice that isn't a part's action.
let openMenuAction = "panel"

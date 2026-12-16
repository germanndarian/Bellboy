import Foundation
import Observation
import BellboyCore

/// Settings that belong to Bellboy itself rather than to one of its parts.
@Observable
final class GeneralSettings {
    @ObservationIgnored private let store: SettingsStore

    var showTimeLeft: Bool { didSet { store.set(showTimeLeft, "showTimeLeft") } }
    /// True once the setup was finished or closed, so it only opens by itself the very first time.
    var setupDone: Bool { didSet { store.set(setupDone, "setupDone") } }
    /// Which parts are switched on, by id. A part not in here uses its own default.
    private var parts: [String: Bool] { didSet { store.set(parts, "parts") } }

    init(defaults: UserDefaults = .standard) {
        store = SettingsStore(defaults)
        showTimeLeft = store.bool("showTimeLeft", true)
        setupDone = store.bool("setupDone", false)
        parts = store.defaults.dictionary(forKey: "parts") as? [String: Bool] ?? [:]
    }

    func isOn(_ info: ModuleInfo) -> Bool { parts[info.id] ?? info.onByDefault }
    func set(_ info: ModuleInfo, on: Bool) { parts[info.id] = on }
}

import Foundation

/// Bellboy used to be called Wink. The first time Bellboy opens, it copies Wink's settings over,
/// so nothing you set is lost. Settings Bellboy already has are never overwritten.
enum Migration {
    static let oldDomain = "com.germanndarian.wink"
    private static let doneKey = "copiedSettingsFromWink"

    static func run(into defaults: UserDefaults = .standard, from old: [String: Any]? = UserDefaults.standard.persistentDomain(forName: oldDomain)) {
        guard !defaults.bool(forKey: doneKey) else { return }
        for (key, value) in old ?? [:] where defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
        }
        defaults.set(true, forKey: doneKey)
    }
}

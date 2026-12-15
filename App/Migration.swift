import AppKit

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

    /// Quits a Wink that is still running, so the two don't both keep the Mac awake or hide icons,
    /// and moves the old app to the Trash, where you can still get it back.
    static func replaceWink() {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: oldDomain) { app.terminate() }
        let old = URL(fileURLWithPath: "/Applications/Wink.app")
        guard FileManager.default.fileExists(atPath: old.path) else { return }
        NSWorkspace.shared.recycle([old])
    }
}

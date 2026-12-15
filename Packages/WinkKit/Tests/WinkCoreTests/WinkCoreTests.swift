import AppKit
import Testing
@testable import WinkCore

struct WinkCoreTests {
    @Test func linksMeanWhatTheySay() {
        func command(_ text: String) -> LinkCommand? { LinkCommand(URL(string: text)!) }
        #expect(command("wink://keep-awake/on") == .awake(true))
        #expect(command("wink://keep-awake/off") == .awake(false))
        #expect(command("wink://keep-awake") == .awake(nil))
        #expect(command("wink://keep-awake?minutes=90") == .awakeFor(minutes: 90))
        #expect(command("wink://keep-awake?until=18:30") == .awakeUntil(hour: 18, minute: 30))
        #expect(command("wink://keep-awake?until=25:00") == nil)
        #expect(command("wink://mirror") == .mirror)
        #expect(command("wink://screens-off") == .screensOff)
        #expect(command("wink://nope") == nil)
        #expect(command("https://keep-awake/on") == nil)
    }

    @Test func menuShortcutsUseLowercaseKeys() {
        #expect(Shortcut.controlOption(46, "M").menuKey == "m")
        #expect(Shortcut(keyCode: 49, modifiers: 0, label: "Space").menuKey == " ")
    }

    @Test func settingsStoreKeepsTypes() {
        let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "wink-core-\(UUID().uuidString)").path)!
        let store = SettingsStore(defaults)
        #expect(store.bool("x", true) && store.int("n", 7) == 7)
        store.set(false, "x")
        store.encode(Shortcut.controlOption(0, "A"), "s")
        #expect(!store.bool("x", true))
        #expect(store.decoded("s", Shortcut.controlOption(1, "S")).label == "A")
    }
}

import AppKit
import Testing
@testable import BellboyCore

struct BellboyCoreTests {
    @Test func noticesATemporaryPlace() {
        #expect(Mac.temporaryPlace(of: "/Applications/Bellboy.app", readOnlyVolume: false) == nil)
        #expect(Mac.temporaryPlace(of: "/Volumes/Bellboy 1.0/Bellboy.app", readOnlyVolume: true) == .diskImage)
        #expect(Mac.temporaryPlace(of: "/Volumes/External/Applications/Bellboy.app", readOnlyVolume: false) == nil,
                "apps kept on another drive are fine")
        #expect(Mac.temporaryPlace(of: "/private/var/folders/x/T/AppTranslocation/1234/d/Bellboy.app", readOnlyVolume: false) == .translocated)
        #expect(Mac.temporaryPlace(of: "/Users/someone/Downloads/Bellboy.app", readOnlyVolume: false) == nil)
    }

    @Test func linksMeanWhatTheySay() {
        func command(_ text: String) -> LinkCommand? { LinkCommand(URL(string: text)!) }
        #expect(command("bellboy://keep-awake/on") == .awake(true))
        #expect(command("bellboy://keep-awake/off") == .awake(false))
        #expect(command("bellboy://keep-awake") == .awake(nil))
        #expect(command("bellboy://keep-awake?minutes=90") == .awakeFor(minutes: 90))
        #expect(command("bellboy://keep-awake?until=18:30") == .awakeUntil(hour: 18, minute: 30))
        #expect(command("bellboy://keep-awake?until=25:00") == nil)
        #expect(command("bellboy://mirror") == .mirror)
        #expect(command("wink://keep-awake/on") == .awake(true), "links from before the rename still work")
        #expect(command("bellboy://clean-screen") == .cleanScreen)
        #expect(command("bellboy://screens-off") == .cleanScreen)
        #expect(command("bellboy://nope") == nil)
        #expect(command("https://keep-awake/on") == nil)
    }

    @Test func menuShortcutsUseLowercaseKeys() {
        #expect(Shortcut.controlOption(46, "M").menuKey == "m")
        #expect(Shortcut(keyCode: 49, modifiers: 0, label: "Space").menuKey == " ")
    }

    @Test func settingsStoreKeepsTypes() {
        let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "bellboy-core-\(UUID().uuidString)").path)!
        let store = SettingsStore(defaults)
        #expect(store.bool("x", true) && store.int("n", 7) == 7)
        store.set(false, "x")
        store.encode(Shortcut.controlOption(0, "A"), "s")
        #expect(!store.bool("x", true))
        #expect(store.decoded("s", Shortcut.controlOption(1, "S")).label == "A")
    }
}

struct SetupFlowTests {
    @Test func showsOnlyWhatIsLeft() {
        let steps = ["camera", "accessibility", "drag"]
        let done: Set<String> = ["camera"]
        #expect(SetupFlow.steps(steps, isDone: done.contains, focused: false) == ["accessibility", "drag"])
        // Everything done: the full setup skips straight to the last screen.
        #expect(SetupFlow.steps(steps, isDone: { _ in true }, focused: false).isEmpty)
        // Asked for one part with nothing left: show its steps anyway, so the window is never empty.
        #expect(SetupFlow.steps(steps, isDone: { _ in true }, focused: true) == steps)
        #expect(SetupFlow.steps(steps, isDone: done.contains, focused: true) == ["accessibility", "drag"])
    }
}

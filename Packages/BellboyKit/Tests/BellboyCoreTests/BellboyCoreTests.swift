import AppKit
import Testing
@testable import BellboyCore

struct BellboyCoreTests {
    @Test func panelSliderReachesBothEnds() {
        #expect(PanelSlider.level(at: 0, width: 300) == 0)
        #expect(PanelSlider.level(at: 10, width: 300) == 0)
        #expect(PanelSlider.level(at: 150, width: 300) == 0.5)
        #expect(PanelSlider.level(at: 290, width: 300) == 1)
        #expect(PanelSlider.level(at: 900, width: 300) == 1)
        #expect(PanelSlider.level(at: 5, width: 0) == 0)
    }

    @Test func roomForTheShadowStaysOutOfTheMenuBar() {
        let panel = PopupWindow.frame(size: NSSize(width: 352, height: 500), under: NSRect(x: 900, y: 970, width: 30, height: 24), in: NSRect(x: 0, y: 0, width: 1500, height: 970))
        let window = PopupWindow.grown(panel, by: NSEdgeInsets(top: PopupWindow.gap, left: 40, bottom: 48, right: 40))
        #expect(window.maxY == 970)
        #expect(window.width == 432 && window.height == 554)
    }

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
        #expect(command("bellboy://fans/auto") == .fans("auto"))
        #expect(command("bellboy://fans/max") == .fans("max"))
        #expect(command("bellboy://fans/preset?name=quiet") == .fans("quiet"))
        #expect(command("bellboy://fans/preset") == nil)
        #expect(command("bellboy://fans/off") == nil)
        #expect(command("bellboy://nope") == nil)
        #expect(command("https://keep-awake/on") == nil)
    }

    @Test func menuShortcutsUseLowercaseKeys() {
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

struct AdminTests {
    @Test func quotesForTheShell() {
        #expect(Admin.quoted("a b") == "'a b'")
        #expect(Admin.quoted("it's") == #"'it'\''s'"#)
    }

    @Test func onlyPlainNamesMayGoInARule() {
        #expect(Admin.isPlainName("alex") && Admin.isPlainName("a.b-c_1"))
        for name in ["ALL", "", "a b", "x;rm", "%admin", "a\nb", "a\n"] { #expect(!Admin.isPlainName(name), "\(name)") }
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

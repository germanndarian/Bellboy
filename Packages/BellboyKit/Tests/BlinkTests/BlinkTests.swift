import AppKit
import Testing
@testable import Blink

@MainActor struct BlinkTests {
    @Test func menuBarHoverOnlyCountsTheBar() {
        let screen = NSRect(x: 0, y: 0, width: 1512, height: 982), visible = NSRect(x: 0, y: 0, width: 1512, height: 944)
        #expect(MenuBarHider.inMenuBar(NSPoint(x: 1200, y: 970), screen: screen, visible: visible))
        #expect(!MenuBarHider.inMenuBar(NSPoint(x: 1200, y: 900), screen: screen, visible: visible))
        // A hidden menu bar still has a strip at the top.
        #expect(MenuBarHider.inMenuBar(NSPoint(x: 1200, y: 970), screen: screen, visible: screen))
        #expect(Dividers.hidingLength >= 5000)
    }

    @Test func appsLeftOfTheArrowHide() {
        let arrow = CGRect(x: 1000, y: 0, width: 24, height: 24)
        func icon(_ id: String, _ x: CGFloat, y: CGFloat = 0) -> MenuBarLayout.Icon {
            MenuBarLayout.Icon(bundleID: id, frame: CGRect(x: x, y: y, width: 22, height: 24))
        }
        let icons = [icon("dropbox", 900), icon("docker", 960), icon("spotify", 1040), icon("com.apple.controlcenter", 950),
                     icon("bellboy", 970), icon("rectangle", 800, y: 1100)]
        // Left of the arrow on the same bar, not Apple's, not Bellboy, not on another screen's bar.
        #expect(MenuBarLayout.appsLeft(of: arrow, among: icons, own: "bellboy") == ["dropbox", "docker"])
        // An app with one icon on each side still hides: macOS 27 hides whole apps.
        #expect(MenuBarLayout.appsLeft(of: arrow, among: [icon("x", 900), icon("x", 1050)], own: nil) == ["x"])
        #expect(MenuBarLayout.appsLeft(of: arrow, among: [], own: nil).isEmpty)
    }

    @Test func searchPutsNamesThatStartWithTheQueryFirst() {
        let names = ["Dropbox", "Bartender", "Rectangle", "Docker", "1Password"]
        #expect(BarSearch.filter(names, name: { $0 }, query: "") == names)
        #expect(BarSearch.filter(names, name: { $0 }, query: "d") == ["Dropbox", "Docker", "Bartender", "1Password"])
        #expect(BarSearch.filter(names, name: { $0 }, query: "pass") == ["1Password"])
        #expect(BarSearch.filter(names, name: { $0 }, query: "zzz").isEmpty)
    }

    @Test func allowListKeepsBellboyAndHidesOnlyThePickedApps() {
        let allowed = AssessmentMode.allowList(running: ["a", "b", "c"], hidden: ["b"], own: "bellboy")
        #expect(allowed == ["a", "bellboy", "c"])
        #expect(AssessmentMode.allowList(running: ["bellboy"], hidden: ["bellboy"], own: "bellboy") == ["bellboy"], "Bellboy never hides itself")
        #expect(AssessmentMode.allSystemItems == Array(0...8))
    }
}

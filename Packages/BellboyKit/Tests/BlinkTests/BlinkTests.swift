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

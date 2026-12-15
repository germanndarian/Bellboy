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

    @Test func allowListKeepsWinkAndHidesOnlyThePickedApps() {
        let allowed = AssessmentMode.allowList(running: ["a", "b", "c"], hidden: ["b"], own: "wink")
        #expect(allowed == ["a", "c", "wink"])
        #expect(AssessmentMode.allowList(running: ["wink"], hidden: ["wink"], own: "wink") == ["wink"], "Wink never hides itself")
        #expect(AssessmentMode.allSystemItems == Array(0...8))
    }
}

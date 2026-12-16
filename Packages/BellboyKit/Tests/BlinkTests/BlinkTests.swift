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

    @Test func clickOnTheArrowIsTheArrowsOwn() {
        // The arrow as Accessibility reports it on a 993 point high screen: x 1114 to 1140, top of the screen.
        let arrow = CGRect(x: 1114, y: 0, width: 26, height: 45)
        // AppKit counts from the bottom, so the menu bar is near y 993.
        #expect(MenuBarHider.isOver(arrow, NSPoint(x: 1127, y: 975), primaryHeight: 993))
        #expect(MenuBarHider.isOver(arrow, NSPoint(x: 1112, y: 990), primaryHeight: 993))
        // The Wi-Fi icon further right, and the app icons to its left, are not the arrow.
        #expect(!MenuBarHider.isOver(arrow, NSPoint(x: 1300, y: 975), primaryHeight: 993))
        #expect(!MenuBarHider.isOver(arrow, NSPoint(x: 1000, y: 975), primaryHeight: 993))
        // Below the menu bar is never the arrow.
        #expect(!MenuBarHider.isOver(arrow, NSPoint(x: 1127, y: 500), primaryHeight: 993))
    }

    @Test func aMissingArrowIsLookedForAgain() async {
        let arrow = CGRect(x: 1108, y: 0, width: 26, height: 45)
        let chat = MenuBarLayout.Icon(bundleID: "com.example.chat", frame: CGRect(x: 1000, y: 0, width: 24, height: 45))
        let missing = MenuBarLayout.Reading(arrow: nil, icons: [])
        let halfBuilt = MenuBarLayout.Reading(arrow: arrow, icons: [])
        let settled = MenuBarLayout.Reading(arrow: arrow, icons: [chat])

        // The arrow is there at once: one look, as before.
        var queue = [settled]
        var result = await MenuBarLayout.settledRead(pause: .zero) { queue.removeFirst() }
        #expect(result.looks == 1 && result.reading.icons == [chat])

        // Right after Bellboy starts: missing twice, then a half-built bar. One more look gets the settled one.
        queue = [missing, missing, halfBuilt, settled]
        result = await MenuBarLayout.settledRead(pause: .zero) { queue.removeFirst() }
        #expect(result.looks == 4 && result.reading.arrow == arrow && result.reading.icons == [chat])

        // If the arrow slips away again on that last look, the reading that had it counts.
        queue = [missing, settled, missing]
        result = await MenuBarLayout.settledRead(pause: .zero) { queue.removeFirst() }
        #expect(result.looks == 3 && result.reading.arrow == arrow)

        // Never there: it gives up after the first look and four more.
        queue = Array(repeating: missing, count: 5)
        result = await MenuBarLayout.settledRead(pause: .zero) { queue.removeFirst() }
        #expect(result.looks == 5 && result.reading.arrow == nil && queue.isEmpty)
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

    @Test func findsItsArrowAmongBellboysIcons() {
        func own(_ x: CGFloat, id: String? = nil, label: String? = nil) -> MenuBarLayout.OwnIcon {
            MenuBarLayout.OwnIcon(frame: CGRect(x: x, y: 0, width: 24, height: 24), identifier: id, label: label)
        }
        let main = own(1100, label: "Bellboy, keep awake: Off")
        // By identifier, by its label, or as the one that isn't Bellboy's main icon.
        #expect(MenuBarLayout.findArrow(among: [main, own(1000, id: MenuBarLayout.arrowID)])?.minX == 1000)
        #expect(MenuBarLayout.findArrow(among: [main, own(990, label: "Blink: hide the icons on the left")])?.minX == 990)
        #expect(MenuBarLayout.findArrow(among: [main, own(980)])?.minX == 980)
        // Never guess when it could be wrong.
        #expect(MenuBarLayout.findArrow(among: [main]) == nil)
        #expect(MenuBarLayout.findArrow(among: [own(1), own(2)]) == nil)
        #expect(MenuBarLayout.findArrow(among: []) == nil)
    }

    @Test func findsBellboysOwnIcon() {
        func own(_ x: CGFloat, id: String? = nil, label: String? = nil) -> MenuBarLayout.OwnIcon {
            MenuBarLayout.OwnIcon(frame: CGRect(x: x, y: 0, width: 24, height: 24), identifier: id, label: label)
        }
        let main = own(1100, label: "Bellboy, keep awake: 1:30"), arrow = own(1066, id: MenuBarLayout.arrowID)
        // By its label, whatever Keep Awake says, and never the arrow.
        #expect(MenuBarLayout.findIcon(among: [arrow, main], arrow: arrow.frame)?.minX == 1100)
        #expect(MenuBarLayout.findIcon(among: [own(1066, label: "Blink: show hidden icons"), own(1100, label: "Bellboy")], arrow: nil)?.minX == 1100)
        // Without labels, the one that isn't the arrow.
        #expect(MenuBarLayout.findIcon(among: [arrow, own(1100)], arrow: arrow.frame)?.minX == 1100)
        // Never guess when it could be wrong.
        #expect(MenuBarLayout.findIcon(among: [own(1), own(2)], arrow: nil) == nil)
        #expect(MenuBarLayout.findIcon(among: [arrow], arrow: arrow.frame) == nil)
        #expect(MenuBarLayout.findIcon(among: [], arrow: nil) == nil)
    }

    @Test func aClickOnBellboysIconIsNotOnTheArrow() {
        // Side by side as Accessibility reports them on a 993 point high screen: › at x 1066, Bellboy's icon right of it.
        let arrow = CGRect(x: 1066, y: 0, width: 26, height: 24), icon = CGRect(x: 1100, y: 0, width: 30, height: 24)
        let onIcon = NSPoint(x: 1115, y: 980)
        #expect(MenuBarHider.isOver(icon, onIcon, primaryHeight: 993))
        #expect(!MenuBarHider.isOver(arrow, onIcon, primaryHeight: 993))
        #expect(!MenuBarHider.isOver(icon, NSPoint(x: 1079, y: 980), primaryHeight: 993))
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

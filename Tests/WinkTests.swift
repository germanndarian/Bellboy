import AppKit
import Testing

struct AwakeRulesTests {
    private let end = Date(timeIntervalSince1970: 1_000_000)
    private func countdown(_ seconds: TimeInterval) -> String { AwakeRules.countdown(to: end, now: end.addingTimeInterval(-seconds)) }

    @Test func countdownRoundsUpToWholeMinutes() {
        #expect(countdown(3600) == "1:00")
        #expect(countdown(3540) == "0:59")
        #expect(countdown(3541) == "1:00")
        #expect(countdown(4 * 3600) == "4:00")
        #expect(countdown(20) == "0:01")
        #expect(countdown(-5) == "0:00")
    }

    @Test func batteryStopsOnlyOnBatteryPower() {
        var power = PowerState(pluggedIn: false, battery: 20)
        #expect(AwakeRules.stopCause(power: power, limits: AwakeLimits()) == .battery(20))
        power.battery = 21
        #expect(AwakeRules.stopCause(power: power, limits: AwakeLimits()) == nil)
        power = PowerState(pluggedIn: true, battery: 5)
        #expect(AwakeRules.stopCause(power: power, limits: AwakeLimits()) == nil)
        power = PowerState(pluggedIn: false, battery: 3)
        #expect(AwakeRules.stopCause(power: power, limits: AwakeLimits(batteryFloor: 0)) == nil)
    }

    @Test func heatStopsOnlyWithTheLidClosed() {
        var power = PowerState(battery: 80, lidClosed: true, tooHot: true)
        #expect(AwakeRules.stopCause(power: power, limits: AwakeLimits()) == .heat)
        #expect(!AwakeRules.mayHoldLid(power: power, limits: AwakeLimits()))
        #expect(AwakeRules.stopCause(power: power, limits: AwakeLimits(stopWhenHot: false)) == nil)
        power.lidClosed = false
        #expect(AwakeRules.stopCause(power: power, limits: AwakeLimits()) == nil)
    }

    @Test func lidFollowsItsSettings() {
        let battery = PowerState(pluggedIn: false, battery: 80), plugged = PowerState(pluggedIn: true, battery: 80)
        #expect(AwakeRules.mayHoldLid(power: battery, limits: AwakeLimits()))
        #expect(!AwakeRules.mayHoldLid(power: battery, limits: AwakeLimits(lidToo: false)))
        #expect(!AwakeRules.mayHoldLid(power: battery, limits: AwakeLimits(lidOnlyPluggedIn: true)))
        #expect(AwakeRules.mayHoldLid(power: plugged, limits: AwakeLimits(lidOnlyPluggedIn: true)))
    }

    @Test func screensStayOnOnlyWhenTheyAreUseful() {
        func holds(manual: Bool = true, wanted: Bool = true, off: Bool = false, shut: Bool = false, external: Bool = false) -> Bool {
            AwakeRules.holdsScreens(manual: manual, wanted: wanted, screensOff: off, power: PowerState(lidClosed: shut), hasExternalDisplay: external)
        }
        #expect(holds())
        #expect(!holds(manual: false))
        #expect(!holds(wanted: false))
        #expect(!holds(off: true))
        #expect(!holds(shut: true))
        #expect(holds(shut: true, external: true))
    }

    @Test func claudeCountsAsWorkingThroughLongSteps() {
        #expect(ClaudeActivity.isWorking(quietFor: 10) { false })
        #expect(!ClaudeActivity.isWorking(quietFor: 300) { false })
        #expect(ClaudeActivity.isWorking(quietFor: 300) { true })
        #expect(!ClaudeActivity.isWorking(quietFor: 3600) { true })
    }
}

struct NewRulesTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return calendar
    }
    /// 14 December 2026 is a Monday.
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func scheduleCoversWorkdaysAndNights() {
        let work = AwakeSchedule()
        #expect(work.contains(date(14, 9), calendar: calendar))
        #expect(!work.contains(date(14, 18), calendar: calendar))
        #expect(!work.contains(date(14, 8, 59), calendar: calendar))
        #expect(!work.contains(date(19, 10), calendar: calendar), "Saturday")
        let night = AwakeSchedule(days: [2], start: 22 * 60, end: 2 * 60)
        #expect(night.contains(date(14, 23), calendar: calendar))
        #expect(night.contains(date(15, 1), calendar: calendar), "Tuesday 1:00 still belongs to Monday night")
        #expect(!night.contains(date(15, 23), calendar: calendar))
    }

    @Test func spotsUnfinishedDownloads() {
        #expect(Downloads.isUnfinished("movie.mp4.crdownload"))
        #expect(Downloads.isUnfinished("Big File.zip.download"))
        #expect(Downloads.isUnfinished("x.PART"))
        #expect(!Downloads.isUnfinished("report.pdf"))
    }

    @Test func untilATimeMeansTheNextOne() {
        #expect(AwakeRules.next(hour: 18, minute: 0, after: date(14, 9), calendar: calendar) == date(14, 18))
        #expect(AwakeRules.next(hour: 8, minute: 0, after: date(14, 9), calendar: calendar) == date(15, 8))
        #expect(WinkMenu.roundedUp(date(14, 9, 1)) == date(14, 9, 15))
    }

    @Test func statusNamesTheSession() {
        let clock: (Date) -> String = { _ in "18:00" }
        #expect(AwakeRules.status(.app(id: "x", name: "Zoom"), end: nil, formatter: clock) == "While Zoom is open")
        #expect(AwakeRules.status(.until(date(14, 18)), end: date(14, 18), formatter: clock) == "Until 18:00")
        #expect(AwakeRules.status(.length(.whileClaudeWorks), end: nil, formatter: clock) == "Until Claude finishes")
        #expect(AwakeRules.status(.length(.noLimit), end: nil, formatter: clock) == "Until you turn it off")
    }

    @Test func readsBrightnessKeys() {
        #expect(MediaKey(data: 2 << 16 | 0x0A00) == MediaKey(data: 0x0002_0A00))
        let up = MediaKey(data: 2 << 16 | 0x0A00), down = MediaKey(data: 3 << 16 | 0x0B00)
        #expect(up?.isUp == true && up?.isDown == true)
        #expect(down?.isUp == false && down?.isDown == false, "0x0B is the release")
        #expect(MediaKey(data: 16 << 16 | 0x0A00) == nil, "play/pause is left alone")
    }

    @Test func circleMirrorIsSquare() {
        #expect(MirrorController.size(width: 220, shape: .circle) == NSSize(width: 220, height: 220))
        #expect(MirrorController.size(width: 100, shape: .circle).width == 160)
        #expect(MirrorController.zoomTitle(1) == "Actual Size")
        #expect(MirrorController.zoomTitle(1.5) == "1.5×")
    }
}

struct ResearchAdditionsTests {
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

    @Test func menuBarHoverOnlyCountsTheBar() {
        let screen = NSRect(x: 0, y: 0, width: 1512, height: 982), visible = NSRect(x: 0, y: 0, width: 1512, height: 944)
        #expect(MenuBarHider.inMenuBar(NSPoint(x: 1200, y: 970), screen: screen, visible: visible))
        #expect(!MenuBarHider.inMenuBar(NSPoint(x: 1200, y: 900), screen: screen, visible: visible))
        // A hidden menu bar still has a strip at the top.
        #expect(MenuBarHider.inMenuBar(NSPoint(x: 1200, y: 970), screen: screen, visible: screen))
        #expect(MenuBarHider.hidingLength >= 5000)
    }

    @Test func lidRuleAllowsOnlyTheTwoCommands() {
        #expect(SleepSwitch.rule(for: "darian") == "darian ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0")
        #expect(SleepSwitch.rule(for: "bad name") == nil)
        #expect(SleepSwitch.rule(for: "x;rm") == nil)
        #expect(SleepSwitch.rule(for: "ALL") == nil)
    }

    @Test func lowPowerModeStops() {
        let power = PowerState(battery: 80, lowPower: true)
        #expect(AwakeRules.stopCause(power: power, limits: AwakeLimits()) == .lowPower)
        #expect(AwakeRules.stopCause(power: power, limits: AwakeLimits(stopInLowPower: false)) == nil)
    }

    @Test func sunriseInZurich() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 12))!
        let place = Sun.Place(latitude: 47 + 23.0 / 60, longitude: 8 + 32.0 / 60)
        let rise = try #require(Sun.sunrise(on: date, at: place, calendar: calendar))
        let parts = calendar.dateComponents([.hour, .minute], from: rise)
        #expect(parts.hour == 8 && (3...12).contains(parts.minute!), "about 08:07")
    }

    @Test func photoMatchesWhatTheMirrorShowed() {
        // A 1920 × 1080 camera in a 16:9 mirror: the whole frame.
        #expect(Photo.crop(image: CGSize(width: 1920, height: 1080), view: CGSize(width: 300, height: 169), zoom: 1).width >= 1916)
        // The same camera in a circle: the middle square.
        #expect(Photo.crop(image: CGSize(width: 1920, height: 1080), view: CGSize(width: 220, height: 220), zoom: 1) == CGRect(x: 420, y: 0, width: 1080, height: 1080))
        // Zoomed 2×: half of that, still in the middle.
        #expect(Photo.crop(image: CGSize(width: 1920, height: 1080), view: CGSize(width: 220, height: 220), zoom: 2) == CGRect(x: 690, y: 270, width: 540, height: 540))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 9, minute: 10, second: 22))!
        #expect(Photo.fileName(for: date, calendar: calendar) == "Wink 2026-12-15 at 09.10.22.jpg")
    }
}

struct DDCTests {
    /// A monitor's answer: brightness 70 of 100.
    private func answer(current: UInt8 = 70, result: UInt8 = 0) -> [UInt8] {
        let body: [UInt8] = [0x6E, 0x88, 0x02, result, 0x10, 0x00, 0x00, 100, 0x00, current]
        return body + [body.reduce(0x50, ^)]
    }

    @Test func messagesMatchTheStandard() {
        #expect(DDC.writeRequest(0x10, value: 50) == [0x84, 0x03, 0x10, 0x00, 0x32, 0x9A])
        #expect(DDC.readRequest(0x10, strict: true) == [0x82, 0x01, 0x10, 0xAC])
        #expect(DDC.readRequest(0x10, strict: false) == [0x82, 0x01, 0x10, 0xFD])
    }

    @Test func readsOnlyGoodAnswers() {
        #expect(DDC.parse(answer(), code: 0x10) == DDC.Reading(current: 70, max: 100))
        #expect(DDC.parse(answer(), code: 0x12) == nil)
        #expect(DDC.parse(answer(result: 1), code: 0x10) == nil)
        var damaged = answer()
        damaged[9] = 71
        #expect(DDC.parse(damaged, code: 0x10) == nil)
        #expect(DDC.parse([UInt8](repeating: 0, count: 11), code: 0x10) == nil)
    }

    @Test func pairsOutputsWithControlLines() {
        #expect(DDC.number(after: "dispext", in: "IOService:/AppleARMPE/arm-io/dispext1@70000000/IOMobileFramebufferShim") == 1)
        #expect(DDC.number(after: "dcpext", in: "IOService:/arm-io/dcpext12@B2E00000/x/DCPAVServiceProxy") == 12)
        #expect(DDC.number(after: "dispext", in: "IOService:/arm-io/disp0@30000000") == nil)
    }
}

struct SunTests {
    private let zurich = Sun.Place(latitude: 47 + 23.0 / 60, longitude: 8 + 32.0 / 60)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return calendar
    }
    private func sunset(_ year: Int, _ month: Int, _ day: Int) -> DateComponents? {
        let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 9))!
        return Sun.sunset(on: date, at: zurich, calendar: calendar).map { calendar.dateComponents([.day, .hour, .minute], from: $0) }
    }

    @Test func readsTheTimeZoneList() throws {
        let place = try #require(Sun.place(for: "Europe/Zurich", table: "# note\nCH\t+4723+00832\tEurope/Zurich\n"))
        #expect(abs(place.latitude - 47.383) < 0.01 && abs(place.longitude - 8.533) < 0.01)
        let south = try #require(Sun.parse("-345352+1511230"))
        #expect(south.latitude < -34.8 && south.longitude > 151.2)
        #expect(Sun.place(for: "Nowhere/City", table: "CH\t+4723+00832\tEurope/Zurich") == nil)
    }

    /// Zurich: about 16:35 in mid December and about 21:26 in late June.
    @Test func sunsetIsRightInWinterAndSummer() throws {
        let winter = try #require(sunset(2026, 12, 14)), summer = try #require(sunset(2026, 6, 21))
        #expect(winter.day == 14 && winter.hour == 16 && (32...38).contains(winter.minute!))
        #expect(summer.day == 21 && summer.hour == 21 && (23...29).contains(summer.minute!))
    }

    @Test func noSunsetInTheArcticSummer() {
        let date = calendar.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 9))!
        #expect(Sun.sunset(on: date, at: Sun.Place(latitude: 78, longitude: 15), calendar: calendar) == nil)
    }
}

struct CameraTests {
    private let mac = Camera(id: "mac", name: "MacBook", kind: .builtIn)
    private let webcam = Camera(id: "c922", name: "C922", kind: .external)
    private let phone = Camera(id: "phone", name: "iPhone", kind: .phone)

    @Test func choosesACameraThatCanSeeYou() {
        let all = [phone, webcam, mac]
        #expect(Camera.choose(from: all, preferred: "", lidClosed: false) == mac)
        #expect(Camera.choose(from: all, preferred: "", lidClosed: true) == webcam)
        #expect(Camera.choose(from: [mac, phone], preferred: "", lidClosed: true) == phone)
        #expect(Camera.choose(from: all, preferred: "phone", lidClosed: false) == phone)
        #expect(Camera.choose(from: all, preferred: "mac", lidClosed: true) == webcam)
        #expect(Camera.choose(from: all, preferred: "gone", lidClosed: false) == mac)
        #expect(Camera.choose(from: [mac], preferred: "", lidClosed: true) == nil)
    }
}

@MainActor final class AppTests {
    /// Settings go to a temporary file, so the tests never touch your real ones.
    private let store = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "wink-tests-\(UUID().uuidString)").path)!

    @Test func preferencesSurviveARestart() {
        let first = Preferences(store: store)
        #expect(first.length == .hour && first.lidToo && first.batteryFloor == 20 && first.rightClick == .mirror)
        first.length = .noLimit
        first.batteryFloor = 0
        first.mirrorShortcut = Shortcut(keyCode: 40, modifiers: NSEvent.ModifierFlags.command.rawValue, label: "K")
        first.sceneLevels = ["night": ["a": 0.3]]
        let second = Preferences(store: store)
        #expect(second.length == .noLimit && second.batteryFloor == 0)
        #expect(second.mirrorShortcut.display == "⌘K")
        #expect(second.sceneLevels["night"]?["a"] == 0.3)
    }

    @Test func scenesRememberEachDisplay() {
        let preferences = Preferences(store: store)
        let displays = DisplayController(preferences: preferences, sample: [
            DisplayItem(id: 900, key: "a", name: "A", level: 0.6, method: .monitor),
            DisplayItem(id: 901, key: "b", name: "B", level: 0.3, method: .monitor),
        ])
        #expect(!displays.isCurrent(.night))
        displays.saveCurrentLevels(as: .night)
        #expect(displays.isCurrent(.night))
        displays.apply(.day)
        #expect(displays.items.map(\.level) == [0.8, 0.8])
        displays.apply(.night)
        #expect(displays.items.map(\.level) == [0.6, 0.3])
    }

    @Test func linkedSlidersMoveByTheSameAmount() {
        let preferences = Preferences(store: store)
        let displays = DisplayController(preferences: preferences, sample: [
            DisplayItem(id: 900, key: "a", name: "A", level: 0.5, method: .monitor),
            DisplayItem(id: 901, key: "b", name: "B", level: 0.1, method: .monitor),
        ])
        displays.slide(900, to: 0.6)
        #expect(displays.items[1].level == 0.1)
        preferences.linkSliders = true
        displays.slide(900, to: 0.7)
        #expect(abs(displays.items[1].level - 0.2) < 0.001)
        displays.slide(900, to: 0.2)
        #expect(displays.items[1].level == 0)
    }

    @Test func popupsStayOnScreen() {
        let area = NSRect(x: 0, y: 0, width: 1512, height: 950), size = NSSize(width: 328, height: 400)
        let middle = PopupWindow.frame(size: size, under: NSRect(x: 700, y: 950, width: 30, height: 30), in: area)
        #expect(middle.midX == 715 && middle.maxY == 944)
        let edge = PopupWindow.frame(size: size, under: NSRect(x: 1490, y: 950, width: 30, height: 30), in: area)
        #expect(edge.maxX == 1504)
    }

    @Test func iconClickThatClosedAPopupDoesNotReopenIt() {
        #expect(PopupWindow.isSameClick(closedAt: 100, now: 100.15))
        #expect(!PopupWindow.isSameClick(closedAt: 100, now: 101))
        #expect(!PopupWindow.isSameClick(closedAt: 100, now: 99))
        #expect(!PopupWindow.isSameClick(closedAt: nil, now: 100))
    }

    @Test func mirrorKeepsItsShapeAndLimits() {
        #expect(MirrorController.size(width: 300) == NSSize(width: 300, height: 169))
        #expect(MirrorController.size(width: 50) == NSSize(width: 160, height: 90))
        #expect(MirrorController.size(width: 5000).width == 960)
    }

    @Test func mirrorEdgesResizeTheRightWay() throws {
        let bounds = NSRect(x: 0, y: 0, width: 300, height: 169)
        #expect(MirrorEdge(at: NSPoint(x: 150, y: 80), in: bounds) == nil)
        #expect(MirrorEdge(at: NSPoint(x: 150, y: 165), in: bounds) == nil)
        let corner = try #require(MirrorEdge(at: NSPoint(x: 295, y: 4), in: bounds))
        #expect(corner == MirrorEdge(right: true, bottom: true))
        // Dragging the right edge 50 points out grows the centred mirror by 100.
        #expect(MirrorEdge(right: true).width(from: 300, moved: NSPoint(x: 50, y: 0)) == 400)
        #expect(MirrorEdge(left: true).width(from: 300, moved: NSPoint(x: 50, y: 0)) == 200)
        // Dragging the bottom down 90 points makes it 160 wider.
        #expect(MirrorEdge(bottom: true).width(from: 300, moved: NSPoint(x: 0, y: -90)) == 460)
    }

    @Test func menuShortcutsUseLowercaseKeys() {
        #expect(Shortcut.mirror.menuKey == "m")
        #expect(Shortcut(keyCode: 49, modifiers: 0, label: "Space").menuKey == " ")
    }

    @Test func dimmingNeverGoesBlack() {
        #expect(PictureDimmer.factor(for: 0) == 0.15)
        #expect(PictureDimmer.factor(for: 1) == 1)
    }
}

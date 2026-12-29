import AppKit
import CoreGraphics
import Testing
import BellboyCore
@testable import Sleepless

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

    @Test func cleaningLocksKeysButLetsYouReachTheButton() {
        func swallows(_ type: CGEventType, _ flags: CGEventFlags = []) -> Bool { CleaningMode.swallows(type.rawValue, flags: flags) }
        #expect(swallows(.keyDown))
        #expect(swallows(.scrollWheel))
        #expect(swallows(.rightMouseDown))
        #expect(!swallows(.mouseMoved))
        #expect(!swallows(.leftMouseDown))
        #expect(!swallows(.leftMouseUp))
        // Pressing ⌘ is swallowed. Letting go of the shortcut's keys is not, so none stays stuck.
        #expect(swallows(.flagsChanged, .maskCommand))
        #expect(!swallows(.flagsChanged))
    }

    @Test func screensStayOnOnlyWhenTheyAreUseful() {
        func holds(manual: Bool = true, wanted: Bool = true, shut: Bool = false, external: Bool = false) -> Bool {
            AwakeRules.holdsScreens(manual: manual, wanted: wanted, power: PowerState(lidClosed: shut), hasExternalDisplay: external)
        }
        #expect(holds())
        #expect(!holds(manual: false))
        #expect(!holds(wanted: false))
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

struct SleeplessRulesTests {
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

    @Test func timeLeftReadsLikeASentence() {
        let now = date(14, 9)
        #expect(AwakeRules.timeLeft(to: now.addingTimeInterval(72 * 60), now: now) == "1 h 12 min left")
        #expect(AwakeRules.timeLeft(to: now.addingTimeInterval(2 * 3600), now: now) == "2 h left")
        // Rounded up, like the countdown next to the icon: the last minute is still a minute.
        #expect(AwakeRules.timeLeft(to: now.addingTimeInterval(20), now: now) == "1 min left")
        #expect(AwakeRules.timeLeft(to: now.addingTimeInterval(-5), now: now) == "0 min left")
    }

    @Test func sessionsCarryOnAfterAnUpdate() {
        let now = date(14, 9), end = now.addingTimeInterval(3600)
        for kind: SessionKind in [.length(.hour), .length(.whileClaudeWorks), .until(end), .app(id: "x", name: "Zoom")] {
            #expect(AwakeResume(kind, end: nil, saved: now).kind(now: now.addingTimeInterval(5)) == kind)
        }
        let saved = AwakeResume(.length(.hour), end: end, saved: now)
        // Too late, already over, or a clock that went back: start fresh.
        #expect(saved.kind(now: now.addingTimeInterval(600)) == nil)
        #expect(AwakeResume(.length(.hour), end: now.addingTimeInterval(2), saved: now).kind(now: now.addingTimeInterval(5)) == nil)
        #expect(saved.kind(now: now.addingTimeInterval(-5)) == nil)
    }

    @Test func aRestartKeepsTheEndWhereItWas() throws {
        let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "bellboy-test-\(UUID().uuidString)").path)!
        let before = AwakeController(preferences: SleeplessSettings(defaults: defaults), pretends: true)
        before.setLength(.twoHours)
        before.addTime(900)
        before.rememberForRestart()
        let after = AwakeController(preferences: SleeplessSettings(defaults: defaults), pretends: true)
        #expect(after.carryOn())
        #expect(after.sessionKind == .length(.twoHours))
        #expect(abs(try #require(after.end).timeIntervalSince(try #require(before.end))) < 1)
        // Only once.
        #expect(!AwakeController(preferences: SleeplessSettings(defaults: defaults), pretends: true).carryOn())
    }

    @Test func everyLengthIsInTheRowOrInTheMenu() {
        // The panel's row shows every length but one, and the menu at its end has that one.
        #expect(AwakeLength.allCases.filter { $0.short == nil } == [.whileClaudeWorks])
    }

    @Test func aTestRunKeepsTimeWithoutAskingMacOS() {
        let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "bellboy-test-\(UUID().uuidString)").path)!
        let awake = AwakeController(preferences: SleeplessSettings(defaults: defaults), pretends: true)
        awake.setLength(.twoHours)
        #expect(awake.isOn && awake.countdown == "2:00")
        #expect(!awake.holdsLid)
        awake.setOn(false)
        #expect(!awake.isOn && awake.countdown == nil)
    }

    @Test func untilATimeMeansTheNextOne() {
        #expect(AwakeRules.next(hour: 18, minute: 0, after: date(14, 9), calendar: calendar) == date(14, 18))
        #expect(AwakeRules.next(hour: 8, minute: 0, after: date(14, 9), calendar: calendar) == date(15, 8))
        #expect(AwakeRules.roundedUp(date(14, 9, 1)) == date(14, 9, 15))
    }

    @Test func statusNamesTheSession() {
        let clock: (Date) -> String = { _ in "18:00" }
        #expect(AwakeRules.status(.app(id: "x", name: "Zoom"), end: nil, formatter: clock) == "While Zoom is open")
        #expect(AwakeRules.status(.until(date(14, 18)), end: date(14, 18), formatter: clock) == "Until 18:00")
        #expect(AwakeRules.status(.length(.whileClaudeWorks), end: nil, formatter: clock) == "Until Claude finishes")
        #expect(AwakeRules.status(.length(.noLimit), end: nil, formatter: clock) == "Until you turn it off")
    }

    @Test func lidRuleAllowsOnlyTheTwoCommands() {
        #expect(SleepSwitch.rule(for: "alex") == "alex ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0")
        #expect(SleepSwitch.rule(for: "bad name") == nil)
        #expect(SleepSwitch.rule(for: "x;rm") == nil)
        #expect(SleepSwitch.rule(for: "ALL") == nil)
    }

    @Test func lowPowerModeStops() {
        let power = PowerState(battery: 80, lowPower: true)
        #expect(AwakeRules.stopCause(power: power, limits: AwakeLimits()) == .lowPower)
        #expect(AwakeRules.stopCause(power: power, limits: AwakeLimits(stopInLowPower: false)) == nil)
    }
}

struct VirtualScreenTests {
    private func stage(wanted: Bool = true, shut: Bool = false, external: Bool = false, attached: Bool = false, own: Bool = true) -> VirtualScreen.Stage {
        AwakeRules.invisibleScreen(wanted: wanted, lidClosed: shut, hasExternalDisplay: external, isAttached: attached, ownScreenIsOn: own)
    }

    @Test func anOpenMacShowsNoSecondScreen() {
        #expect(stage() == .ready)
        // Not even while the MacBook's own screen is off: nothing is attached that wasn't before.
        #expect(stage(own: false) == .ready)
        #expect(stage(wanted: false) == .away)
    }

    @Test func aClosedMacGetsTheScreenUnlessAMonitorIsThere() {
        #expect(stage(shut: true, own: false) == .attached)
        #expect(stage(shut: true, external: true, own: false) == .ready)
        #expect(stage(wanted: false, shut: true, attached: true, own: false) == .away)
    }

    @Test func openingKeepsTheScreenUntilTheMacBooksOwnIsOn() {
        #expect(stage(attached: true, own: false) == .attached)
        #expect(stage(attached: true, own: true) == .ready)
    }

    @Test func copiesTheMacBookScreenSize() {
        let retina = VirtualScreen.shape(points: CGSize(width: 1512, height: 982), pixels: CGSize(width: 3024, height: 1964))
        #expect(retina.points == CGSize(width: 1512, height: 982) && retina.hiDPI)
        let plain = VirtualScreen.shape(points: CGSize(width: 1920, height: 1080), pixels: CGSize(width: 1920, height: 1080))
        #expect(!plain.hiDPI)
        #expect(VirtualScreen.shape(points: .zero, pixels: .zero).points == CGSize(width: 640, height: 400))
    }
}

struct LidReportTests {
    private let closed = Date(timeIntervalSince1970: 1_000_000)
    private let clock: (Date) -> String = { _ in "9:19" }

    @Test func saysWhatHappened() {
        #expect(LidReport(closed: closed, opened: closed.addingTimeInterval(42), covered: true, slept: false).summary(time: clock) == "Stayed awake for 42 s with the lid closed (9:19)")
        #expect(LidReport(closed: closed, opened: closed.addingTimeInterval(600), covered: true, slept: false).summary(time: clock) == "Stayed awake for 10 min with the lid closed (9:19)")
        #expect(LidReport(closed: closed, covered: false, slept: true).summary(time: clock) == "Slept when you closed the lid at 9:19: Keep Awake wasn't covering it")
        #expect(LidReport(closed: closed, covered: true, slept: true).summary(time: clock) == "Slept even though Keep Awake covered the lid (9:19)")
        #expect(LidReport(closed: closed, covered: true, slept: false).summary(time: clock) == "Lid closed at 9:19")
    }
}

@MainActor struct SleeplessSettingsTests {
    /// A throwaway settings file, so tests never touch your real settings.
    private let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "bellboy-tests-\(UUID().uuidString)").path)!

    @Test func settingsSurviveARestart() {
        let first = SleeplessSettings(defaults: defaults)
        #expect(first.length == .hour && first.lidToo && first.batteryFloor == 20)
        first.length = .noLimit
        first.batteryFloor = 0
        first.awakeShortcut = Shortcut(keyCode: 40, modifiers: NSEvent.ModifierFlags.command.rawValue, label: "K")
        first.schedule = AwakeSchedule(days: [1], start: 60, end: 120)
        let second = SleeplessSettings(defaults: defaults)
        #expect(second.length == .noLimit && second.batteryFloor == 0)
        #expect(second.awakeShortcut.display == "⌘K")
        #expect(second.schedule.days == [1] && second.schedule.end == 120)
    }
}

struct BatteryTests {
    /// What a MacBook's battery says about itself, as the registry hands it over.
    private func registry(_ changes: [String: Any] = [:]) -> [String: Any] {
        let usual: [String: Any] = [
            "CurrentCapacity": 89, "MaxCapacity": 100, "ExternalConnected": true, "IsCharging": true, "FullyCharged": false,
            "Amperage": 211, "Voltage": 12_893, "TimeRemaining": 160, "AdapterDetails": ["Watts": 18],
        ]
        return usual.merging(changes) { $1 }
    }

    @Test func readsTheRegistry() throws {
        let battery = try #require(BatteryReading(registry: registry()))
        #expect(battery.percent == 89)
        #expect(battery.pluggedIn)
        #expect(battery.adapterWatts == 18)
        #expect(battery.minutesLeft == 160)
        #expect(abs(battery.watts - 2.72) < 0.01)
        #expect(BatteryRules.flow(battery) == .charging)
        #expect(BatteryRules.detail(battery) == "2.7 W going in · full in 2 h 40 min")
    }

    @Test func aBatteryThatSaysTooLittleIsNoBattery() {
        #expect(BatteryReading(registry: [:]) == nil)
        #expect(BatteryReading(registry: registry(["MaxCapacity": 0])) == nil)
        #expect(BatteryReading(registry: ["CurrentCapacity": 50, "MaxCapacity": 100]) == nil)
    }

    @Test func nonsenseIsLeftOut() throws {
        // 65535 minutes means macOS doesn't know yet, and a current off the scale is a reading gone wrong.
        let battery = try #require(BatteryReading(registry: registry(["TimeRemaining": 65_535, "Amperage": 9_000_000, "AdapterDetails": ["Watts": 0]])))
        #expect(battery.minutesLeft == nil)
        #expect(battery.milliamps == 0)
        #expect(battery.adapterWatts == nil)
    }

    @Test func pluggedInAndLeftAloneIsResting() {
        var battery = BatteryReading(percent: 80, pluggedIn: true, millivolts: 12_500, adapterWatts: 96)
        #expect(BatteryRules.flow(battery) == .resting)
        #expect(BatteryRules.title(battery) == "Running on the adapter")
        #expect(BatteryRules.detail(battery) == "The battery is left alone")
        // A wobble of a few milliamps either way is still resting.
        battery.milliamps = -15
        #expect(BatteryRules.flow(battery) == .resting)
        battery.milliamps = 15
        #expect(BatteryRules.flow(battery) == .resting)
        battery = BatteryReading(percent: 100, pluggedIn: true, isFull: true, millivolts: 13_000)
        #expect(BatteryRules.detail(battery) == "The battery is full and left alone")
    }

    @Test func aWeakAdapterLetsTheBatteryHelp() {
        let battery = BatteryReading(percent: 71, pluggedIn: true, milliamps: -700, millivolts: 12_200, adapterWatts: 18)
        #expect(BatteryRules.flow(battery) == .helping)
        #expect(BatteryRules.detail(battery) == "18 W adapter · the battery adds 8.5 W")
        #expect(BatteryRules.hint(battery) == "Plugged into a 18 W adapter")
        // A small adapter under a busy Mac: just short, and the battery makes up the little that is missing.
        let barely = BatteryReading(percent: 89, pluggedIn: true, milliamps: -66, millivolts: 12_886, adapterWatts: 18)
        #expect(BatteryRules.flow(barely) == .helping)
        #expect(BatteryRules.detail(barely) == "18 W adapter · the battery adds 0.9 W")
        #expect(BatteryRules.detail(BatteryReading(percent: 50, pluggedIn: true, milliamps: -700, millivolts: 12_200)) == "The battery adds 8.5 W")
    }

    @Test func unpluggedRunsOnTheBattery() {
        var battery = BatteryReading(percent: 64, pluggedIn: false, milliamps: -1_150, millivolts: 12_000, minutesLeft: 312)
        #expect(BatteryRules.flow(battery) == .onBattery)
        #expect(BatteryRules.detail(battery) == "Using 14 W · about 5 h 12 min left")
        #expect(BatteryRules.symbol(battery) == "battery.75percent")
        battery.minutesLeft = nil
        #expect(BatteryRules.detail(battery) == "Using 14 W")
        // Right after unplugging nothing is known yet.
        battery.milliamps = 0
        #expect(BatteryRules.detail(battery) == "Nothing is plugged in")
        battery.minutesLeft = 45
        #expect(BatteryRules.detail(battery) == "About 45 min left")
    }

    @Test func everySampleHasItsOwnFlow() {
        let flows = ["resting", "full", "charging", "helping", "battery"].compactMap { BatteryReading.sample($0).map(BatteryRules.flow) }
        #expect(flows == [.resting, .resting, .charging, .helping, .onBattery])
        #expect(BatteryReading.sample("nothing") == nil)
    }

    @Test func wattsAndTimesReadShort() {
        #expect(BatteryRules.watts(0.4) == "0.4 W")
        #expect(BatteryRules.watts(9.96) == "10 W")
        #expect(BatteryRules.watts(35.96) == "36 W")
        #expect(BatteryRules.time(45) == "45 min")
        #expect(BatteryRules.time(120) == "2 h")
        #expect(BatteryRules.time(160) == "2 h 40 min")
    }
}

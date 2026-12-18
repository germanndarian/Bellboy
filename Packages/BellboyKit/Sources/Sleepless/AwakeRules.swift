import Foundation
import BellboyCore

/// How long a "Keep awake" session you start yourself runs.
nonisolated enum AwakeLength: String, CaseIterable, Identifiable, Codable {
    case quarterHour, halfHour, hour, twoHours, fourHours, eightHours, noLimit, whileClaudeWorks

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quarterHour: "15 minutes"
        case .halfHour: "30 minutes"
        case .hour: "1 hour"
        case .twoHours: "2 hours"
        case .fourHours: "4 hours"
        case .eightHours: "8 hours"
        case .noLimit: "No limit"
        case .whileClaudeWorks: "While Claude works"
        }
    }

    var seconds: TimeInterval? {
        switch self {
        case .quarterHour: 15 * 60
        case .halfHour: 30 * 60
        case .hour: 60 * 60
        case .twoHours: 2 * 60 * 60
        case .fourHours: 4 * 60 * 60
        case .eightHours: 8 * 60 * 60
        case .noLimit, .whileClaudeWorks: nil
        }
    }
}

/// A session you start yourself.
nonisolated enum SessionKind: Equatable {
    case length(AwakeLength)
    /// Until a time of day you picked.
    case until(Date)
    /// Until this app quits.
    case app(id: String, name: String)
}

/// A session to carry on with after Bellboy restarts for an update.
nonisolated struct AwakeResume: Codable, Equatable {
    var length: AwakeLength?
    var until: Date?
    var app: String?
    var appName: String?
    var end: Date?
    var saved: Date

    init(_ kind: SessionKind, end: Date?, saved: Date) {
        self.end = end
        self.saved = saved
        switch kind {
        case .length(let length): self.length = length
        case .until(let date): until = date
        case .app(let id, let name): (app, appName) = (id, name)
        }
    }

    /// Only right after it was saved. A session from before lunch is not what you want when you open Bellboy again.
    func kind(now: Date) -> SessionKind? {
        guard (0..<300).contains(now.timeIntervalSince(saved)), end.map({ $0 > now }) ?? true else { return nil }
        if let length { return .length(length) }
        if let until { return .until(until) }
        if let app { return .app(id: app, name: appName ?? "the app") }
        return nil
    }
}

/// Things that can keep the Mac awake without you pressing the switch.
nonisolated enum AwakeReason: String, CaseIterable {
    case claude, xcode, apps, downloads, externalDisplay, power, schedule

    var status: String {
        switch self {
        case .claude: "On while Claude is working"
        case .xcode: "On while Xcode is building"
        case .apps: "On while one of your apps is open"
        case .downloads: "On while a download runs"
        case .externalDisplay: "On while a display is connected"
        case .power: "On while plugged in"
        case .schedule: "On for your schedule"
        }
    }
}

/// What happens when a session with an end runs out.
nonisolated enum EndAction: String, CaseIterable, Identifiable {
    case nothing, screensOff, lock, sleep
    var id: String { rawValue }
    var title: String {
        switch self {
        case .nothing: "Nothing, the Mac sleeps as usual"
        case .screensOff: "Turn the screens off"
        case .lock: "Lock the screen"
        case .sleep: "Put the Mac to sleep"
        }
    }
}

/// Days and hours to stay awake by itself, like "weekdays 9:00 to 18:00".
nonisolated struct AwakeSchedule: Equatable, Codable {
    /// 1 is Sunday, 7 is Saturday, as in Calendar.
    var days: Set<Int> = [2, 3, 4, 5, 6]
    /// Minutes after midnight.
    var start = 9 * 60
    var end = 18 * 60

    /// An end before the start runs past midnight, so 22:00 to 2:00 works.
    func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let day = parts.weekday else { return false }
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if start == end { return days.contains(day) }
        if start < end { return days.contains(day) && minute >= start && minute < end }
        let yesterday = day == 1 ? 7 : day - 1
        return (days.contains(day) && minute >= start) || (days.contains(yesterday) && minute < end)
    }
}

/// Browsers write unfinished downloads under these endings.
nonisolated enum Downloads {
    static let endings: Set<String> = ["download", "crdownload", "part", "partial", "opdownload"]
    static func isUnfinished(_ name: String) -> Bool {
        endings.contains((name as NSString).pathExtension.lowercased())
    }
}

/// What the Mac is doing right now.
nonisolated struct PowerState: Equatable {
    var pluggedIn = true
    var battery: Int?
    var lidClosed = false
    var tooHot = false
    var lowPower = false
}

/// The limits you picked in Settings.
nonisolated struct AwakeLimits: Equatable {
    var lidToo = true
    var lidOnlyPluggedIn = false
    var stopWhenHot = true
    /// Battery percentage to stop at, or 0 for never.
    var batteryFloor = 20
    var stopInLowPower = true
}

nonisolated enum StopCause: Equatable {
    case battery(Int)
    case heat
    case lowPower

    var status: String {
        switch self {
        case .battery(let percent): "Stopped, battery at \(percent)%"
        case .heat: "Stopped, the Mac got too hot"
        case .lowPower: "Stopped, Low Power Mode is on"
        }
    }
}

/// The decisions, kept free of system calls so they can be tested.
nonisolated enum AwakeRules {
    /// Why keeping awake has to stop now, if it does.
    static func stopCause(power: PowerState, limits: AwakeLimits) -> StopCause? {
        if limits.batteryFloor > 0, !power.pluggedIn, let battery = power.battery, battery <= limits.batteryFloor {
            return .battery(battery)
        }
        if limits.stopWhenHot, power.lidClosed, power.tooHot { return .heat }
        if limits.stopInLowPower, power.lowPower { return .lowPower }
        return nil
    }

    /// Whether closing the lid may be ignored right now.
    static func mayHoldLid(power: PowerState, limits: AwakeLimits) -> Bool {
        limits.lidToo && (power.pluggedIn || !limits.lidOnlyPluggedIn) && stopCause(power: power, limits: limits) == nil
    }

    /// Screens stay on only for sessions you started, and never for a shut Mac with nothing else to show.
    static func holdsScreens(manual: Bool, wanted: Bool, power: PowerState, hasExternalDisplay: Bool) -> Bool {
        manual && wanted && (!power.lidClosed || hasExternalDisplay)
    }

    /// Where the invisible screen belongs. Attached only while the lid is closed, so an open Mac never shows a second
    /// screen. After opening it stays until the MacBook's own screen is on: a moment with no screen at all locks the Mac.
    static func invisibleScreen(
        wanted: Bool, lidClosed: Bool, hasExternalDisplay: Bool, isAttached: Bool, ownScreenIsOn: Bool
    ) -> VirtualScreen.Stage {
        guard wanted else { return .away }
        if hasExternalDisplay { return .ready }
        return lidClosed || (isAttached && !ownScreenIsOn) ? .attached : .ready
    }

    /// "1:05" for the menu bar. Rounds up, so a fresh hour reads 1:00 and the last minute reads 0:01.
    static func countdown(to end: Date, now: Date) -> String {
        let minutes = max(0, Int(((end.timeIntervalSince(now) - 0.5) / 60).rounded(.up)))
        return "\(minutes / 60):" + String(format: "%02d", minutes % 60)
    }

    /// "1 h 12 min left" for the panel, rounded up like the countdown, so the two never disagree.
    static func timeLeft(to end: Date, now: Date) -> String {
        let minutes = max(0, Int(((end.timeIntervalSince(now) - 0.5) / 60).rounded(.up)))
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(minutes) min left" }
        return rest == 0 ? "\(hours) h left" : "\(hours) h \(rest) min left"
    }

    /// The next full quarter hour at or after this time.
    static func roundedUp(_ date: Date, to minutes: Int = 15) -> Date {
        let step = TimeInterval(minutes * 60)
        return Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / step).rounded(.up) * step)
    }

    static func status(_ kind: SessionKind, end: Date?, formatter: (Date) -> String) -> String {
        if let end { return "Until " + formatter(end) }
        return switch kind {
        case .length(.whileClaudeWorks): "Until Claude finishes"
        case .app(_, let name): "While \(name) is open"
        default: "Until you turn it off"
        }
    }

    /// The next time the clock shows this hour and minute, today or tomorrow.
    static func next(hour: Int, minute: Int, after now: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
        return today > now ? today : calendar.date(byAdding: .day, value: 1, to: today) ?? today
    }
}

/// Decides from two signals whether Claude is busy.
nonisolated enum ClaudeActivity {
    /// Claude writes to its session log as it works, so a fresh write means it is busy.
    static let freshWrite: TimeInterval = 120
    /// During one long step the log goes quiet, but Claude asks macOS to stay awake. Trust that for a while.
    static let longStep: TimeInterval = 15 * 60

    static func isWorking(quietFor quiet: TimeInterval, holdsAwake: () -> Bool) -> Bool {
        if quiet < freshWrite { return true }
        return quiet < longStep && holdsAwake()
    }
}

/// One closing of the lid, as Sleepless saw it.
nonisolated struct LidReport: Codable, Equatable {
    var closed: Date
    var opened: Date?
    /// Whether Sleepless was covering the lid when it closed.
    var covered: Bool
    var slept: Bool

    /// "Stayed awake for 42 s with the lid closed (9:19)" and the like, for Settings.
    func summary(time: (Date) -> String) -> String {
        let at = time(closed)
        if slept { return covered ? "Slept even though Keep Awake covered the lid (\(at))" : "Slept when you closed the lid at \(at): Keep Awake wasn't covering it" }
        guard let opened else { return "Lid closed at \(at)" }
        let seconds = max(0, Int(opened.timeIntervalSince(closed).rounded()))
        let length = seconds < 120 ? "\(seconds) s" : "\(seconds / 60) min"
        return "Stayed awake for \(length) with the lid closed (\(at))"
    }
}

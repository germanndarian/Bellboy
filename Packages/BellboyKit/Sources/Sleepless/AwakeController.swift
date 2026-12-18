import AppKit
import CoreGraphics
import IOKit.pwr_mgt
import Observation
import UserNotifications
import BellboyCore

/// Owns the keep-awake state: what you asked for, what turned it on by itself, and what has to stop it.
@Observable
final class AwakeController {
    private struct Session {
        var kind: SessionKind
        var started: Date
        var end: Date?
        /// "While Claude works" ends once Claude has worked and then stopped.
        var sawClaude = false
    }

    private let preferences: SleeplessSettings
    /// Whether the one-time setup for lid-closed on battery is done.
    let lidSetup = LidSetup()
    private var session: Session?
    private var reasons: Set<AwakeReason> = []
    /// Automatic reasons you switched off by hand. They count again the next time they start.
    private var ignored: Set<AwakeReason> = []
    /// Why it last stopped by itself, shown until you use the switch or it comes on again.
    private var stopped: StopCause?
    @ObservationIgnored private var blocked = false
    private(set) var holdsLid = false
    /// True while a closed lid would leave the Mac running and unlocked.
    private(set) var unlockedLid = false
    /// "0:42", or nil when there is no end time.
    private(set) var countdown: String?

    @ObservationIgnored private let system = SleepAssertion(type: kIOPMAssertPreventUserIdleSystemSleep)
    @ObservationIgnored private let screens = SleepAssertion(type: kIOPMAssertPreventUserIdleDisplaySleep)
    @ObservationIgnored private let lid = LidGuard()
    @ObservationIgnored private let screen = VirtualScreen()
    @ObservationIgnored private let claude = ClaudeWatcher()
    @ObservationIgnored private let xcode = XcodeWatcher()
    @ObservationIgnored private let downloads = DownloadWatcher()
    @ObservationIgnored private lazy var lidWatcher = LidWatcher { [weak self] in self?.lidMoved() }
    /// True while the screen is locked, for "Let the Mac sleep when I lock the screen".
    private var screenLocked = false
    @ObservationIgnored private var lidWasClosed = false
    /// The last time the lid closed, kept so you can check whether it worked.
    private(set) var lidReport: LidReport? = UserDefaults.standard.data(forKey: "lidReport").flatMap { try? JSONDecoder().decode(LidReport.self, from: $0) } {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(lidReport), forKey: "lidReport") }
    }
    /// "Put the Mac to sleep" has to wait until Bellboy lets go of the lid.
    @ObservationIgnored private var sleepWhenReleased = false
    private var onBattery = false
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var endTimer: Timer?

    /// How long "While Claude works" waits for Claude to begin.
    private static let startGrace: TimeInterval = 10 * 60

    /// True in test runs: sessions start and end as usual, but macOS is never asked for anything.
    @ObservationIgnored private let pretends: Bool

    init(preferences: SleeplessSettings, pretends: Bool = false) {
        self.preferences = preferences
        self.pretends = pretends
    }

    private var activeReasons: Set<AwakeReason> { reasons.subtracting(ignored) }
    var isOn: Bool { session != nil || !activeReasons.isEmpty }
    /// True only for sessions you started yourself.
    var isManual: Bool { session != nil }
    var end: Date? { session?.end }
    var sessionKind: SessionKind? { session?.kind }

    /// A short warning for the lid switch when closing the lid wouldn't work right now, or nil.
    var lidNote: String? {
        if preferences.lidToo, onBattery, lidSetup.state == .missing { return "Plugged in only, until you set it up in Settings" }
        if unlockedLid { return "Stays unlocked when you close it" }
        return nil
    }

    /// Brings Settings back to the front after a Touch ID or password prompt.
    /// Those prompts belong to macOS, and when they close macOS hands the focus to the app you were in before,
    /// so without this Settings drops behind everything and looks closed.
    @ObservationIgnored var comeBack: () -> Void = {} {
        didSet { lidSetup.comeBack = comeBack }
    }

    /// Switches "stay unlocked" on only after Touch ID. Off needs nothing.
    func setStayUnlocked(_ on: Bool) async {
        if on {
            let confirmed = await Biometrics.confirm("keep your Mac unlocked while the lid is closed")
            comeBack()
            guard confirmed else { return }
        }
        preferences.stayUnlocked = on
        update()
    }

    /// Keep Awake still counts as on, but lets go while the screen is locked.
    var isPaused: Bool { screenLocked && preferences.sleepWhenLocked && isOn }

    var status: String {
        if isPaused { return "Paused while the screen is locked" }
        if let session {
            return AwakeRules.status(session.kind, end: session.end) { $0.formatted(date: .omitted, time: .shortened) }
        }
        if let reason = AwakeReason.allCases.first(where: activeReasons.contains) {
            if reason == .apps, let name = runningAutoApp?.localizedName { return "On while \(name) is open" }
            return reason.status
        }
        return stopped?.status ?? "Off, sleeps as usual"
    }

    func start() {
        lid.cleanUpAfterCrash()
        lidSetup.check()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
        }
        // Apps opening and quitting change "while an app is open" at once, not at the next check.
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
        }
        // Closing the lid turns the screen off at once, so look then instead of waiting for the next check.
        center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        // Going to sleep with the lid shut means closing the lid wasn't covered.
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sleeping() }
        }
        let locks = DistributedNotificationCenter.default()
        for (name, locked) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            locks.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.screenLocked = locked
                    self?.update()
                }
            }
        }
        lidWatcher.start()
        // When the lid opens, the MacBook's screen comes back and the invisible one can go.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        if !carryOn(), preferences.startOnLaunch { begin(.length(preferences.length)) }
        update()
    }

    /// Remembers the running session, because Bellboy is about to restart for an update.
    func rememberForRestart() { preferences.resume = session.map { AwakeResume($0.kind, end: $0.end, saved: .now) } }

    /// Carries on with the session from before the restart. False when there is none.
    func carryOn() -> Bool {
        guard let saved = preferences.resume else { return false }
        preferences.resume = nil
        guard let kind = saved.kind(now: .now) else { return false }
        begin(kind)
        // The end stays where it was: time added by hand counts, and the restart doesn't.
        session?.end = saved.end
        return true
    }

    /// Put everything back before Bellboy quits.
    func shutDown() {
        ticker?.invalidate()
        endTimer?.invalidate()
        claude.stop()
        lidWatcher.stop()
        session = nil
        reasons = []
        system.set(false)
        screens.set(false)
        screen.set(.away)
        lid.set(false, pluggedIn: true)
        holdsLid = false
    }

    // MARK: What you can do

    func toggle() { setOn(!isOn) }

    func setOn(_ on: Bool) {
        stopped = nil
        if on {
            ignored = []
            begin(.length(preferences.length))
        } else {
            session = nil
            ignored = reasons
        }
        update()
    }

    /// Picking a length remembers it for next time and starts it now.
    func setLength(_ length: AwakeLength) {
        preferences.length = length
        start(.length(length))
    }

    func keepAwake(until date: Date) { start(.until(date)) }

    /// Adds time to a session that has an end, keeping the rest as it is.
    func addTime(_ seconds: TimeInterval) {
        guard let end = session?.end else { return }
        session?.end = max(end, .now).addingTimeInterval(seconds)
        update()
    }

    func keepAwake(whileOpen app: NSRunningApplication) {
        guard let id = app.bundleIdentifier else { return }
        start(.app(id: id, name: app.localizedName ?? "the app"))
    }

    private func start(_ kind: SessionKind) {
        stopped = nil
        ignored = []
        begin(kind)
        update()
    }

    private func begin(_ kind: SessionKind) {
        let end: Date? = switch kind {
        case .length(let length): length.seconds.map { Date.now.addingTimeInterval($0) }
        case .until(let date): date
        case .app: nil
        }
        session = Session(kind: kind, started: .now, end: end)
    }

    private func sleeping() {
        guard Mac.lidClosed else { return }
        if lidReport == nil || lidReport?.opened != nil || lidWasClosed == false {
            lidReport = LidReport(closed: .now, covered: lid.isHolding, slept: true)
        } else {
            lidReport?.slept = true
        }
        lidWasClosed = true
    }

    /// Puts the invisible screen where it belongs.
    private func placeScreen(lidClosed: Bool) {
        screen.set(AwakeRules.invisibleScreen(
            wanted: lid.isHolding && preferences.stayUnlocked, lidClosed: lidClosed, hasExternalDisplay: Mac.hasExternalDisplay,
            isAttached: screen.stage == .attached, ownScreenIsOn: VirtualScreen.ownScreenIsOn
        ))
    }

    /// The lid just opened or closed. The invisible screen goes first: macOS can lock a fraction of a second
    /// after a close, and looking at everything else takes time.
    private func lidMoved() {
        guard !pretends else { return }
        placeScreen(lidClosed: Mac.lidClosed)
        update()
    }

    // MARK: Keeping macOS in step

    /// Looks at everything once and makes macOS match. Safe to call at any time.
    func update() {
        if pretends {
            finishSessionIfDue()
            countdown = session?.end.map { AwakeRules.countdown(to: $0, now: .now) }
            return
        }
        let power = SystemPower.current()
        let limits = preferences.limits

        updateReasons(power: power)
        finishSessionIfDue()

        if let cause = AwakeRules.stopCause(power: power, limits: limits) {
            if isOn {
                session = nil
                stopped = cause
                notify("Keep Awake stopped", cause.status + ".")
            }
            // Automatic reasons stay blocked for as long as the cause lasts.
            blocked = true
            if ignored != reasons { ignored = reasons }
        } else if blocked {
            blocked = false
            ignored = []
        }

        let on = isOn
        if on, stopped != nil { stopped = nil }
        // Holding still counts as on, but lets go of everything while the screen is locked.
        let hold = on && !isPaused
        system.set(hold)
        lid.set(hold && AwakeRules.mayHoldLid(power: power, limits: limits), pluggedIn: power.pluggedIn)
        if holdsLid != lid.isHolding { holdsLid = lid.isHolding }
        placeScreen(lidClosed: power.lidClosed)
        let staysUnlocked = screen.stage != .away && !Mac.hasExternalDisplay
        if unlockedLid != staysUnlocked { unlockedLid = staysUnlocked }
        screens.set(hold && (AwakeRules.holdsScreens(
            manual: isManual, wanted: preferences.screensToo,
            power: power, hasExternalDisplay: Mac.hasExternalDisplay
        ) || (screen.stage == .attached && power.lidClosed)))
        if onBattery == power.pluggedIn { onBattery = !power.pluggedIn }
        if sleepWhenReleased, !lid.isHolding {
            sleepWhenReleased = false
            SystemPower.sleepNow()
        }
        // A screen that stays lit under a closed lid only wastes power and can mark the panel.
        // Not when staying unlocked: a screen turning off is exactly what locks the Mac.
        if power.lidClosed, !lidWasClosed, lid.isHolding, screen.stage != .attached, !Mac.hasExternalDisplay { SystemPower.sleepDisplays() }
        if power.lidClosed, !lidWasClosed { lidReport = LidReport(closed: .now, covered: lid.isHolding, slept: false) }
        if !power.lidClosed, lidWasClosed, lidReport?.opened == nil { lidReport?.opened = .now }
        lidWasClosed = power.lidClosed
        let left = session?.end.map { AwakeRules.countdown(to: $0, now: .now) }
        if countdown != left { countdown = left }
        scheduleEnd()
    }

    private var runningAutoApp: NSRunningApplication? {
        let wanted = Set(preferences.autoApps)
        guard !wanted.isEmpty else { return nil }
        return NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier.map(wanted.contains) ?? false }
    }

    private func updateReasons(power: PowerState) {
        let needsClaude = preferences.autoClaude || session?.kind == .length(.whileClaudeWorks)
        if needsClaude { claude.start() } else { claude.stop() }
        let claudeWorks = needsClaude && claude.isWorking
        if claudeWorks, session?.kind == .length(.whileClaudeWorks), session?.sawClaude == false { session?.sawClaude = true }

        var next: Set<AwakeReason> = []
        if preferences.autoClaude, claudeWorks { next.insert(.claude) }
        if preferences.autoXcode, xcode.check() { next.insert(.xcode) }
        if runningAutoApp != nil { next.insert(.apps) }
        if preferences.autoDownloads, downloads.check() { next.insert(.downloads) }
        if preferences.autoDisplay, Mac.hasExternalDisplay { next.insert(.externalDisplay) }
        if preferences.autoPower, power.pluggedIn { next.insert(.power) }
        if preferences.autoSchedule, preferences.schedule.contains(.now) { next.insert(.schedule) }
        if next != reasons { reasons = next }
        let stillIgnored = ignored.intersection(next)
        if stillIgnored != ignored { ignored = stillIgnored }
    }

    private func finishSessionIfDue() {
        guard let session else { return }
        switch session.kind {
        case .app(let id, let name):
            if NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
                self.session = nil
                notify("Keep Awake ended", "\(name) quit, so your Mac can sleep again.")
            }
        case .length(.whileClaudeWorks):
            if !claude.isWorking, session.sawClaude || Date.now.timeIntervalSince(session.started) > Self.startGrace {
                self.session = nil
                notify("Keep Awake ended", "Claude finished, so your Mac can sleep again.")
            }
        default:
            if let end = session.end, end <= .now {
                self.session = nil
                timeRanOut()
            }
        }
    }

    /// Runs the "when time runs out" action you picked.
    private func timeRanOut() {
        notify("Keep Awake ended", "Your Mac can sleep again.")
        guard !isOn else { return }
        switch preferences.endAction {
        case .nothing: break
        case .screensOff: SystemPower.sleepDisplays()
        case .lock: SystemPower.lockScreen()
        case .sleep: sleepWhenReleased = true
        }
    }

    private func notify(_ title: String, _ body: String) {
        guard preferences.notifyWhenDone else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// Asks macOS once whether Bellboy may show notifications.
    func askForNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
    }

    private func scheduleEnd() {
        guard endTimer?.fireDate != session?.end || endTimer?.isValid == false else { return }
        endTimer?.invalidate()
        endTimer = nil
        guard let end = session?.end else { return }
        let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        RunLoop.main.add(timer, forMode: .common)
        endTimer = timer
    }
}

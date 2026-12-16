import AppKit
import Observation
import FanControl
import BellboyCore

/// Reads the fans and temperatures while somebody looks, and runs the fans while they aren't on Auto.
/// With Auto and nothing in the menu bar it does nothing at all.
@Observable
final class FanController {
    private let settings: BreezeSettings
    private let surroundings: Surroundings
    let setup: FanSetup

    private(set) var fans: [FanReading] = []
    private(set) var heat = Temperatures()
    /// Who has the fans, as the helper says.
    private(set) var state = FanState.auto
    /// What is being done right now, which can differ from what you picked while something is going on.
    private(set) var mode = FanMode.auto
    private(set) var because: FanOccasion?
    /// The share of the top speed the curve asks for, or nil while macOS decides.
    private(set) var goal: Double?

    @ObservationIgnored private let smc = SMC()
    @ObservationIgnored private lazy var hardware = smc.map { Fans($0) }
    @ObservationIgnored private var sensors: SensorKeys?
    @ObservationIgnored private var findingSensors = false
    @ObservationIgnored private let line = FanLine()
    @ObservationIgnored private let xcode = XcodeWatcher()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var running = false
    @ObservationIgnored private var asleep = false
    /// What was going on when you picked something else: your pick counts until that ends.
    @ObservationIgnored private var ignored: Set<FanOccasion> = []
    @ObservationIgnored private var occasions: Set<FanOccasion> = []
    /// The temperature the curve follows, evened out a little.
    @ObservationIgnored private var evened: Double?
    @ObservationIgnored private var beforeFull: FanMode?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var sendingSoon = false
    @ObservationIgnored private var drops = 0
    /// How often giving back fans that a killed helper left behind didn't work.
    @ObservationIgnored private var failedReleases = 0
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var isBuilding = false
    @ObservationIgnored private var lastBuildLook = Date.distantPast
    /// Keeps macOS from pausing Bellboy while it looks after the fans.
    @ObservationIgnored private var activity: NSObjectProtocol?
    /// Set while the helper may have the fans, to give them back after a Mac that lost power or a killed helper.
    @ObservationIgnored private let heldKey = "fansWereHeld"
    @ObservationIgnored private let defaults: UserDefaults

    init(settings: BreezeSettings, surroundings: Surroundings, defaults: UserDefaults, setup: FanSetup = FanSetup()) {
        self.settings = settings
        self.surroundings = surroundings
        self.defaults = defaults
        self.setup = setup
        line.heard = { [weak self] state in self?.heard(state) }
        line.dropped = { [weak self] in self?.dropped() }
        line.released = { [weak self] worked in self?.released(worked) }
        setup.changed = { [weak self] in self?.setupChanged() }
    }

    /// For pictures: made-up fans, with nothing behind them.
    init(settings: BreezeSettings, fans: [FanReading], heat: Temperatures) {
        self.settings = settings
        surroundings = Surroundings()
        defaults = UserDefaults()
        setup = FanSetup(.ready)
        self.fans = fans
        self.heat = heat
        mode = settings.mode
        goal = heat.chip.flatMap { settings.curve(of: settings.mode)?.speed(at: $0) }
        isSample = true
    }
    @ObservationIgnored private var isSample = false

    /// True when Bellboy can set the fans: the helper is there.
    var canSet: Bool { setup.state == .ready }
    /// True when the fans were never given back and the helper that could do it is gone.
    var isLeftHeld: Bool { !canSet && fans.contains(where: \.isHeld) && defaults.bool(forKey: heldKey) }
    /// The slowest share of the top speed a fan can be set to.
    var slowest: Double { fans.map { $0.minimum / $0.maximum }.max() ?? 0.25 }

    // MARK: Starting and stopping

    func start() {
        guard !running else { return }
        running = true
        let center = NSWorkspace.shared.notificationCenter
        for (name, sleeping) in [(NSWorkspace.willSleepNotification, true), (NSWorkspace.didWakeNotification, false)] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.slept(sleeping) }
            })
        }
        watching = Task { [weak self, settings, surroundings] in
            let changes = Observations { [settings.menuBar != .nothing, settings.coolWhileBuilding, settings.coolWithLidClosed, settings.quietAtNight, surroundings.isNight] }
            for await _ in changes {
                guard let self, running else { return }
                update()
            }
        }
        setup.check()
    }

    /// Gives the fans back and looks at nothing any more.
    func stop() {
        running = false
        watching?.cancel()
        watching = nil
        retry?.cancel()
        retry = nil
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
        timer?.invalidate()
        timer = nil
        giveBack()
        mode = .auto
        because = nil
    }

    private func setupChanged() {
        guard running else { return }
        failedReleases = 0
        update()
    }

    private func slept(_ sleeping: Bool) {
        asleep = sleeping
        if sleeping { giveBack() } else { update() }
    }

    // MARK: Picking

    func pick(_ choice: FanMode) {
        ignored = occasions
        if choice == .full { if settings.mode != .full { beforeFull = settings.mode } } else { beforeFull = nil }
        settings.mode = choice
        if state == .refused { state = .auto }
        drops = 0
        evened = nil
        if isSample { return pretend() }
        update()
    }

    /// For test runs: the made-up fans do at once what was picked.
    private func pretend() {
        mode = settings.mode
        goal = heat.chip.flatMap { settings.curve(of: mode)?.speed(at: $0) }
        fans = fans.map { fan in
            let share = switch mode {
            case .full: 1.0
            case .byHand: settings.byHand(fan.id)
            default: goal ?? 0.3
            }
            return FanReading(id: fan.id, rpm: fan.speed(for: share), minimum: fan.minimum, maximum: fan.maximum, isHeld: mode != .auto)
        }
    }

    /// Full speed, and back to what it was before.
    func toggleFull() { pick(settings.mode == .full ? beforeFull ?? .auto : .full) }

    /// A slider moved: from now on this is the speed. `fan` is nil for all of them together.
    func set(_ share: Double, fan: Int?) {
        let share = min(max(share, slowest), 1)
        var speeds = (0..<max(fans.count, 1)).map(settings.byHand)
        if let fan, speeds.indices.contains(fan) { speeds[fan] = share } else { speeds = speeds.map { _ in share } }
        settings.byHand = speeds
        guard settings.mode != .byHand || mode != .byHand || state == .refused else { return isSample ? pretend() : sendSoon() }
        pick(.byHand)
    }

    /// What a slider shows: where you put it, or how fast the fan really is while something else decides.
    func level(of fan: Int?) -> Double {
        if mode == .byHand { return settings.byHand(fan ?? 0) }
        return fan.map { fan in fans.first { $0.id == fan }?.share ?? 0 } ?? fans.map(\.share).max() ?? 0
    }

    // MARK: Looking

    /// Reads the fans and temperatures now. Called while a menu or Settings shows them.
    func look() {
        guard !isSample, let smc, let hardware else { return }
        let now = hardware.readAll()
        if now != fans { fans = now }
        guard let sensors else { return findSensors(smc) }
        let warm = sensors.read(with: smc)
        if warm != heat { heat = warm }
    }

    /// Finding the sensors takes a few thousand calls, so it happens once and off the main thread.
    private func findSensors(_ smc: SMC) {
        guard !findingSensors else { return }
        findingSensors = true
        Task {
            sensors = await Task.detached { SensorKeys.find(with: smc) }.value
            look()
        }
    }

    // MARK: Doing

    /// Something changed: works out what to do now and whether to keep looking.
    func update() {
        guard running, !asleep else { return }
        let reacts = settings.coolWhileBuilding || settings.coolWithLidClosed || settings.quietAtNight
        let works = canSet && (settings.mode != .auto || reacts)
        keepTicking(works || settings.menuBar != .nothing)
        tick()
    }

    private func keepTicking(_ on: Bool) {
        guard on != (timer != nil) else { return }
        timer?.invalidate()
        timer = nil
        guard on else { return }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard running, !asleep else { return }
        occasions = whatIsGoingOn()
        ignored.formIntersection(occasions)
        let (next, reason) = canSet ? FanRules.current(picked: settings.mode, occasions: occasions, ignored: ignored) : (.auto, nil)
        if next != mode { evened = nil; goal = nil; mode = next }
        if because != reason { because = reason }
        if timer != nil { look() }
        send()
    }

    private func whatIsGoingOn() -> Set<FanOccasion> {
        guard canSet else { return [] }
        var now: Set<FanOccasion> = []
        // A closed Mac with no other screen only runs because something, like Sleepless, keeps it awake.
        if settings.coolWithLidClosed, Mac.lidClosed, !Mac.hasExternalDisplay { now.insert(.lidClosed) }
        if settings.coolWhileBuilding {
            // Going through every process is more work than the rest, and builds take longer than this.
            if Date.now.timeIntervalSince(lastBuildLook) > 7 {
                lastBuildLook = .now
                isBuilding = xcode.check()
            }
            if isBuilding { now.insert(.building) }
        }
        if settings.quietAtNight, surroundings.isNight { now.insert(.night) }
        return now
    }

    /// Dragging a slider asks for many speeds a second. The fans only need the last one.
    private func sendSoon() {
        guard !sendingSoon else { return }
        sendingSoon = true
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            sendingSoon = false
            send()
        }
    }

    /// Tells the helper what to do. Said again every two seconds, which is also how it knows Bellboy is fine.
    private func send() {
        guard running, !asleep, canSet, mode != .auto, state != .refused else { return giveBack() }
        if fans.isEmpty { look() }
        guard !fans.isEmpty else { return giveBack() }
        let speeds: [Double]?
        switch mode {
        case .full: speeds = fans.map(\.maximum)
        case .byHand: speeds = fans.map { $0.speed(for: settings.byHand($0.id)) }
        default:
            goal = followCurve()
            speeds = goal.map { goal in fans.map { $0.speed(for: goal) } }
        }
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Looking after the fans")
        }
        defaults.set(true, forKey: heldKey)
        line.say(speeds.map(FanWords.hold) ?? FanWords.auto)
    }

    private func followCurve() -> Double? {
        guard let curve = settings.curve(of: mode), let now = reading(of: curve.sensor) else { return nil }
        // A single busy moment shouldn't make the fans jump.
        let even = evened.map { $0 + (now - $0) * 0.4 } ?? now
        evened = even
        return curve.next(after: goal, at: even)
    }

    func reading(of sensor: CurveSensor) -> Double? {
        switch sensor {
        case .chip: heat.chip
        case .cpu: heat.cpu
        case .gpu: heat.gpu
        case .battery: heat.battery
        }
    }

    private func giveBack() {
        goal = nil
        evened = nil
        if line.isOpen {
            line.say(FanWords.auto)
            line.hangUp()
        } else {
            releaseLeftovers()
        }
        if state != .refused { state = .auto }
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    /// Fans that a helper left held when it was killed, now or the last time Bellboy ran.
    private func releaseLeftovers() {
        guard defaults.bool(forKey: heldKey), canSet, !line.isLeaving, failedReleases < 5 else { return }
        if !line.release() { releaseSoon() }
    }

    private func releaseSoon() {
        retry?.cancel()
        retry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, let self, !line.isOpen else { return }
            releaseLeftovers()
        }
    }

    private func released(_ worked: Bool) {
        // A new helper may already hold them again.
        guard !line.isOpen, !line.isLeaving else { return }
        if worked {
            defaults.set(false, forKey: heldKey)
            failedReleases = 0
        } else {
            failedReleases += 1
            releaseSoon()
        }
    }

    private func heard(_ news: FanState) {
        drops = 0
        state = news
        // macOS keeps them. Asking again and again doesn't help, so wait until you pick something.
        if news == .refused { giveBack() }
    }

    /// The helper ended by itself. Once can happen; if it never even answers, the rule or the helper is broken.
    private func dropped() {
        drops += 1
        state = drops < 3 ? .auto : .refused
        if state == .refused { giveBack() }
        setup.check()
    }

    // MARK: Words

    /// What the panel says next to its title: only what its buttons can't show, like why the mode isn't the one you picked.
    var remark: String? {
        switch state {
        case .auto, .holding: because == nil ? nil : headline
        default: headline
        }
    }

    /// "Cool · 3,120 rpm · 61°", for Settings.
    var status: String {
        var parts = [headline]
        if let fastest = fans.map(\.rpm).max() { parts.append(Self.rpm(fastest)) }
        if let chip = heat.chip { parts.append(Self.degrees(chip)) }
        return parts.joined(separator: " · ")
    }

    var headline: String {
        switch state {
        case .hot: return "Too hot, macOS has them"
        case .refused: return "macOS keeps the fans"
        case .blind: return "No temperature, macOS has them"
        case .stuck: return "Full speed until macOS takes them"
        case .auto, .holding: break
        }
        guard let because else { return mode.title }
        return "\(mode.title), \(because.reason)"
    }

    func name(of fan: Int) -> String {
        switch fans.count {
        case 1: "Fan"
        // MacBook Pros count from the left.
        case 2 where Mac.hasLid: fan == 0 ? "Left Fan" : "Right Fan"
        default: "Fan \(fan + 1)"
        }
    }

    nonisolated static func rpm(_ speed: Double) -> String { speed < 1 ? "off" : "\(count(speed)) rpm" }
    /// "3,120", the way your Mac writes numbers. Pictures always use the same way, whoever makes them.
    nonisolated static func count(_ speed: Double) -> String {
        Int(speed.rounded()).formatted(.number.locale(BreezePictures.sample == nil ? .autoupdatingCurrent : Locale(identifier: "en_US")))
    }
    nonisolated static func degrees(_ heat: Double) -> String { "\(Int(heat.rounded()))°" }
    nonisolated static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }
}

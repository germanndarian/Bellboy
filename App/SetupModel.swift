import AppKit
import BellboyCore
import Observation

/// One screen of the setup.
enum SetupPage: Identifiable {
    /// The bellboy says hello.
    case welcome
    /// Pick the parts you want.
    case parts
    /// Everything a part has to be allowed, as tiles on one screen.
    case grants
    /// A step that only explains something.
    case step(SetupStep)
    case finish

    var id: String {
        switch self {
        case .welcome: "welcome"
        case .parts: "parts"
        case .grants: "grants"
        case .step(let step): step.id
        case .finish: "finish"
        }
    }
}

/// Where the setup is and what has been pressed. The window only draws this.
///
/// The rules that keep it simple: few screens, one obvious next action on each, skipping is always
/// possible, only things that are still open are asked for, and a tile switches itself on as soon as
/// macOS says yes.
@Observable
final class SetupModel {
    @ObservationIgnored private unowned let app: AppDelegate
    @ObservationIgnored let general: GeneralSettings
    @ObservationIgnored let login: LoginItem

    private(set) var pages: [SetupPage] = [.welcome, .parts, .finish]
    /// The steps with a button, shown as tiles on the grants screen.
    private(set) var grants: [SetupStep] = []
    private(set) var index = 0
    /// The furthest screen reached so far: the dots let you jump among those.
    private(set) var furthest = 0
    /// False once the window is closed, so nothing keeps animating or filming behind the scenes.
    private(set) var isShowing = false
    /// Which way the last move went, so screens slide in from the right side.
    private(set) var movedForward = true
    /// Steps whose button was pressed and that aren't done yet, with the time of the press.
    private(set) var waiting: [String: Date] = [:]
    /// True while a password, Touch ID or permission prompt is open.
    private(set) var busy = false
    /// Goes up once a second, so the screen notices when something was allowed in another window.
    private(set) var tick = 0
    /// Goes up each time a tile switches itself on, so the bellboy can tip his cap.
    private(set) var cheers = 0
    /// The tile that switched itself on last.
    private(set) var justGranted: String?
    var openAtLogin = true
    /// When set, only this part's steps show: no welcome and no last page.
    private(set) var focus: String?
    /// True when you asked to go through the setup again: then finished steps show too, switched on.
    private(set) var includesDone = false

    @ObservationIgnored var close: () -> Void = {}
    /// Called when a step starts or stops waiting for something you do in another window.
    @ObservationIgnored var helperChanged: () -> Void = {}
    /// Called when a step you left the window for is done, to bring the window back.
    @ObservationIgnored var cameBack: () -> Void = {}
    /// True in test runs: buttons behave as pressed, but nothing is asked of macOS and nothing is registered.
    @ObservationIgnored var dryRun = false
    #if DEBUG
    /// For pictures and test runs: every step of every part, done or not.
    @ObservationIgnored var showsEverything = false
    @ObservationIgnored var pretendDone: Set<String> = []
    /// For a preview: a pressed button turns its step done by itself a moment later.
    @ObservationIgnored var pretends = false
    #endif

    init(app: AppDelegate, general: GeneralSettings, login: LoginItem) {
        self.app = app
        self.general = general
        self.login = login
    }

    var modules: [any BellboyModule] { app.modules }
    var current: SetupPage { pages[min(index, pages.count - 1)] }
    var isLast: Bool { index >= pages.count - 1 }
    var canGoBack: Bool { index > 0 && !busy }
    /// The shortcuts of the parts that are on, for the last screen.
    var actions: [ModuleAction] { app.actions }

    // MARK: Starting and ending

    /// Starts from the first screen. With a part's id, only that part's open steps.
    /// The first run shows only what is left to do; `again` walks through everything.
    func begin(focus: String? = nil, again: Bool = false) {
        leaveCurrent()
        self.focus = focus
        includesDone = again
        index = 0
        furthest = 0
        justGranted = nil
        movedForward = true
        waiting = [:]
        busy = false
        login.refresh()
        // Ticked by default the first time, because a menu bar helper that isn't there after a restart is no help.
        openAtLogin = login.isOn || !general.setupDone
        rebuild()
        isShowing = true
    }

    func end() {
        leaveCurrent()
        isShowing = false
        waiting = [:]
        busy = false
        helperChanged()
    }

    /// Tells the steps on screen that they are going away, so they can stop what they started, like a camera preview.
    private func leaveCurrent() {
        switch current {
        case .step(let step): step.onLeave()
        case .grants: grants.forEach { $0.onLeave() }
        case .welcome, .parts, .finish: break
        }
    }

    /// Works out the screens from the parts that are on and what they still need.
    func rebuild() {
        let everything = showsAll
        let parts = everything ? app.modules : focus.map { id in app.modules.filter { $0.info.id == id } } ?? app.activeModules
        let all = parts.flatMap { $0.setupSteps() }
        let steps = everything || includesDone ? all : SetupFlow.steps(all, isDone: isDone, focused: focus != nil)
        grants = steps.filter { $0.button != nil }
        let middle = (grants.isEmpty ? [] : [SetupPage.grants]) + steps.filter { $0.button == nil }.map(SetupPage.step)
        pages = focus == nil ? [.welcome, .parts] + middle + [.finish] : middle
        if pages.isEmpty { pages = [.finish] }
        index = min(index, pages.count - 1)
    }

    private var showsAll: Bool {
        #if DEBUG
        showsEverything
        #else
        false
        #endif
    }

    func isOn(_ module: any BellboyModule) -> Bool { general.isOn(module.info) }

    func set(_ module: any BellboyModule, on: Bool) {
        app.set(module, on: on)
        // What comes after this screen just changed, so nothing beyond it counts as reached.
        furthest = index
        rebuild()
    }

    // MARK: What is on screen

    func isDone(_ step: SetupStep) -> Bool {
        #if DEBUG
        if pretendDone.contains(step.id) { return true }
        #endif
        return step.isDone()
    }

    func isWaiting(_ step: SetupStep) -> Bool { waiting[step.id] != nil && !isDone(step) }

    /// True once a step has been waiting long enough that a hint may help.
    func isSlow(_ step: SetupStep, now: Date = .now) -> Bool {
        guard let since = waiting[step.id], !isDone(step) else { return false }
        return now.timeIntervalSince(since) > 15
    }

    /// The first tile that is still off: the one obvious thing to do next.
    var nextGrant: SetupStep? { grants.first { !isDone($0) } }

    /// The tile you pressed last and that macOS hasn't answered yet.
    var waitingGrant: SetupStep? {
        grants.filter(isWaiting).max { (waiting[$0.id] ?? .distantPast) < (waiting[$1.id] ?? .distantPast) }
    }

    /// On the grants screen the tiles carry the action, so the bar only offers the way out until all are on.
    var showsPrimary: Bool {
        if case .grants = current { return nextGrant == nil }
        return true
    }

    var primaryTitle: String {
        switch current {
        case .welcome: "Let's Go"
        case .parts: "Continue"
        case .grants: nextGrant?.button ?? "Continue"
        case .step: isLast ? "Done" : "Continue"
        case .finish: "Start Using Bellboy"
        }
    }

    /// Skipping shows while something on the screen is still off.
    var canSkip: Bool {
        if case .grants = current { return nextGrant != nil && !busy }
        return false
    }

    /// The step whose instructions should float next to the window macOS opened, if any.
    var helperStep: SetupStep? {
        guard case .grants = current, let step = waitingGrant, !step.instructions().isEmpty else { return nil }
        return step
    }

    // MARK: Buttons

    /// The main action of the screen. On the grants screen that is the next tile, then moving on.
    func primary() {
        switch current {
        case .welcome:
            advance()
        case .parts:
            rebuild()
            advance()
        case .grants:
            if let step = nextGrant { press(step) } else { advance() }
        case .step:
            advance()
        case .finish:
            finish()
        }
    }

    func skip() { advance() }

    func back() {
        guard canGoBack else { return }
        leaveCurrent()
        movedForward = false
        index -= 1
        helperChanged()
    }

    /// Jumps to a screen you have already seen, from the dots.
    func go(to page: Int) {
        guard page != index, pages.indices.contains(page), page <= furthest, !busy else { return }
        leaveCurrent()
        movedForward = page > index
        index = page
        helperChanged()
    }

    private func advance() {
        guard !isLast else { return finish() }
        leaveCurrent()
        movedForward = true
        index += 1
        furthest = max(furthest, index)
        helperChanged()
    }

    /// A click on a tile. A tile that is already waiting opens the right page of System Settings again.
    func press(_ step: SetupStep) {
        guard !busy, !isDone(step) else { return }
        let again = isWaiting(step)
        waiting[step.id] = .now
        guard !dryRun else {
            helperChanged()
            #if DEBUG
            if pretends { pretendSoon(step) }
            #endif
            return
        }
        if again, let fallback = step.fallback {
            helperChanged()
            return fallback.open()
        }
        busy = true
        helperChanged()
        Task {
            await step.perform()
            busy = false
            poll()
        }
    }

    #if DEBUG
    /// As if macOS had been asked and said yes. Steps with instructions take longer, so their card can be read.
    private func pretendSoon(_ step: SetupStep) {
        Task {
            try? await Task.sleep(for: .seconds(step.instructions().isEmpty ? 1.6 : 4))
            pretendDone.insert(step.id)
            poll()
        }
    }
    #endif

    private func finish() {
        if focus == nil, !dryRun, login.isOn != openAtLogin { login.set(openAtLogin) }
        general.setupDone = true
        close()
    }

    /// Called once a second: notices a step that was finished in another window.
    func poll() {
        tick += 1
        let finished = grants.filter { waiting[$0.id] != nil && isDone($0) }
        guard !finished.isEmpty else { return }
        finished.forEach { waiting[$0.id] = nil }
        justGranted = finished.last?.id
        cheers += 1
        helperChanged()
        cameBack()
    }

    #if DEBUG
    /// For pictures: jumps to a screen and marks one of its tiles as pressed.
    func show(page: Int, waiting pressed: String? = nil, since: Date = .now) {
        index = min(max(page, 0), pages.count - 1)
        furthest = pages.count - 1
        isShowing = true
        waiting = [:]
        if let pressed { waiting[pressed] = since }
    }
    #endif
}

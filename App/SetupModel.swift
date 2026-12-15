import AppKit
import BellboyCore
import Observation

/// One screen of the setup.
enum SetupPage: Identifiable {
    case welcome
    case step(SetupStep)
    case finish

    var id: String {
        switch self {
        case .welcome: "welcome"
        case .step(let step): step.id
        case .finish: "finish"
        }
    }
}

/// Where the setup is and what has been pressed. The window only draws this.
///
/// The rules that keep it simple: one thing per screen, one main button, "Not Now" always skips,
/// only steps that are still open are shown, and a step ticks itself off as soon as it is done.
@Observable
final class SetupModel {
    @ObservationIgnored private unowned let app: AppDelegate
    @ObservationIgnored let general: GeneralSettings
    @ObservationIgnored let login: LoginItem

    private(set) var pages: [SetupPage] = [.welcome, .finish]
    private(set) var index = 0
    /// False once the window is closed, so nothing keeps animating or filming behind the scenes.
    private(set) var isShowing = false
    /// Which way the last move went, so screens slide in from the right side.
    private(set) var movedForward = true
    /// Goes up each time something is worth celebrating: a step that just got done, or the last screen.
    private(set) var celebrations = 0
    /// Steps that were already done when their screen came up, or were celebrated already.
    @ObservationIgnored private var settled: Set<String> = []
    /// Steps whose button was pressed and that aren't done yet, with the time of the press.
    private(set) var waiting: [String: Date] = [:]
    /// True while a password, Touch ID or permission prompt of the current step is open.
    private(set) var busy = false
    /// Goes up once a second, so the screen notices when something was allowed in another window.
    private(set) var tick = 0
    var openAtLogin = true
    /// When set, only this part's steps show: no welcome and no last page.
    private(set) var focus: String?
    /// True when you asked to go through the setup again: then finished steps show too, ticked off.
    private(set) var includesDone = false

    @ObservationIgnored var close: () -> Void = {}
    /// Called when the current step starts or stops waiting for something you do in another window.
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

    // MARK: Starting and ending

    /// Starts from the first screen. With a part's id, only that part's open steps.
    /// The first run shows only what is left to do; `again` walks through everything.
    func begin(focus: String? = nil, again: Bool = false) {
        leaveCurrent()
        self.focus = focus
        includesDone = again
        index = 0
        movedForward = true
        settled = []
        waiting = [:]
        busy = false
        login.refresh()
        // Ticked by default the first time, because a menu bar helper that isn't there after a restart is no help.
        openAtLogin = login.isOn || !general.setupDone
        rebuild()
        isShowing = true
        entered()
    }

    func end() {
        leaveCurrent()
        isShowing = false
        waiting = [:]
        busy = false
        helperChanged()
    }

    /// Called when a screen comes up. A step that is already done just shows its tick, without fuss.
    private func entered() {
        switch current {
        case .step(let step): if isDone(step) { settled.insert(step.id) }
        case .finish: celebrations += 1
        case .welcome: break
        }
    }

    /// A step that just turned done gets its moment, once.
    private func celebrateIfJustDone() {
        guard case .step(let step) = current, step.button != nil, isDone(step), settled.insert(step.id).inserted else { return }
        celebrations += 1
    }

    /// Tells the step on screen that it is going away, so it can stop what it started, like a camera preview.
    private func leaveCurrent() {
        if case .step(let step) = current { step.onLeave() }
    }

    /// Works out the screens from the parts that are on and what they still need.
    func rebuild() {
        let everything = showsAll
        let parts = everything ? app.modules : focus.map { id in app.modules.filter { $0.info.id == id } } ?? app.activeModules
        let all = parts.flatMap { $0.setupSteps() }
        let steps = everything || includesDone ? all : SetupFlow.steps(all, isDone: isDone, focused: focus != nil)
        pages = focus == nil ? [.welcome] + steps.map(SetupPage.step) + [.finish] : steps.map(SetupPage.step)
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
        rebuild()
    }

    // MARK: What is on screen

    func isDone(_ step: SetupStep) -> Bool {
        #if DEBUG
        if pretendDone.contains(step.id) { return true }
        #endif
        return step.isDone()
    }

    /// A step that only explains something has no button of its own.
    func needsAction(_ step: SetupStep) -> Bool { step.button != nil && !isDone(step) }

    func isWaiting(_ step: SetupStep) -> Bool { waiting[step.id] != nil && !isDone(step) }

    /// True once a step has been waiting long enough that a hint may help.
    func isSlow(_ step: SetupStep, now: Date = .now) -> Bool {
        guard let since = waiting[step.id], !isDone(step) else { return false }
        return now.timeIntervalSince(since) > 15
    }

    var primaryTitle: String {
        if case .step(let step) = current, needsAction(step) { return step.button ?? "Continue" }
        if case .welcome = current { return "Let's Go" }
        return isLast ? "Done" : "Continue"
    }

    /// "Not Now" shows whenever the main button would ask for something.
    var canSkip: Bool {
        if case .step(let step) = current { return needsAction(step) && !busy }
        return false
    }

    /// The step whose instructions should float next to the window macOS opened, if any.
    var helperStep: SetupStep? {
        guard case .step(let step) = current, isWaiting(step), !step.instructions().isEmpty else { return nil }
        return step
    }

    // MARK: Buttons

    func primary() {
        switch current {
        case .welcome:
            rebuild()
            advance()
        case .step(let step):
            if needsAction(step) { press(step) } else { advance() }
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
        entered()
    }

    private func advance() {
        guard !isLast else { return finish() }
        leaveCurrent()
        movedForward = true
        index += 1
        helperChanged()
        entered()
    }

    private func press(_ step: SetupStep) {
        guard !busy else { return }
        waiting[step.id] = .now
        guard !dryRun else {
            helperChanged()
            #if DEBUG
            if pretends { pretendSoon(step) }
            #endif
            return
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
        celebrateIfJustDone()
        guard case .step(let step) = current, waiting[step.id] != nil, isDone(step) else { return }
        waiting[step.id] = nil
        helperChanged()
        cameBack()
    }

    #if DEBUG
    /// For pictures: jumps to a screen and marks its step as pressed.
    func show(page: Int, waiting pressed: Bool = false, since: Date = .now) {
        index = min(max(page, 0), pages.count - 1)
        isShowing = true
        waiting = [:]
        if pressed, case .step(let step) = current { waiting[step.id] = since }
    }
    #endif
}

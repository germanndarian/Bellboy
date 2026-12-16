import AppKit
import Observation
import Sparkle
import BellboyCore

/// Keeps Bellboy up to date, with Sparkle doing the careful part: looking at the list of versions on GitHub, checking
/// that the download is signed with Bellboy's own key, and swapping the app. This class only decides when, and gives
/// the panel and Settings something to show instead of Sparkle's own windows.
///
/// Looking is on by default, once a day. Installing without asking is off until you switch it on.
@Observable
final class Updates: NSObject {
    enum Phase: Equatable {
        /// Nothing to say: no look yet, or the last one found nothing new.
        case idle
        case checking
        case upToDate
        case available(String)
        /// From 0 to 1, or nil while the size isn't known.
        case downloading(Double?)
        case preparing
        /// Downloaded by itself and waiting for a quiet moment.
        case ready(String)
        case installing
        case failed(String)
    }

    private(set) var phase = Phase.idle
    /// The page about the new version.
    private(set) var page = Updates.releases
    static let releases = URL(string: "https://github.com/germanndarian/Bellboy/releases/latest")!

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }

    /// Looks once a day.
    var looks: Bool { didSet { if looks != oldValue { updater?.automaticallyChecksForUpdates = looks } } }
    /// Installs what it finds without asking, when the Mac isn't being used.
    var installsItself: Bool { didSet {
        guard installsItself != oldValue else { return }
        updater?.automaticallyDownloadsUpdates = installsItself
        // Switched on while a new version is waiting: that one counts too, not only the next.
        if installsItself, case .available = phase, updater?.canCheckForUpdates == true { updater?.checkForUpdatesInBackground() }
    } }

    /// Called right before Bellboy restarts, to remember what has to carry on.
    @ObservationIgnored var willRestart: () -> Void = {}
    /// Whether a restart would go unnoticed right now.
    @ObservationIgnored var isQuiet: () -> Bool = { false }
    /// Whether a restart is allowed at all. With the lid closed it could put the Mac to sleep.
    @ObservationIgnored var mayRestart: () -> Bool = { true }

    @ObservationIgnored private var updater: SPUUpdater?
    /// You pressed Update, so what the next look finds is installed at once.
    @ObservationIgnored private var installs = false
    @ObservationIgnored private var cancelDownload: (() -> Void)?
    @ObservationIgnored private var expected: UInt64 = 0
    @ObservationIgnored private var received: UInt64 = 0
    /// Installs the waiting update. Sparkle hands it over once it has downloaded one by itself.
    @ObservationIgnored private var installWaiting: (() -> Void)?
    @ObservationIgnored private var quietTimer: Timer?

    override init() {
        looks = true
        installsItself = false
        super.init()
    }

    /// Starts looking once a day. Not called in test runs, so those never reach the network.
    func start() {
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: self)
        do { try updater.start() } catch { return phase = .failed("Updates don't work in this copy of Bellboy.") }
        self.updater = updater
        looks = updater.automaticallyChecksForUpdates
        installsItself = updater.automaticallyDownloadsUpdates
    }

    var isBusy: Bool {
        switch phase {
        case .checking, .downloading, .preparing, .installing: true
        default: false
        }
    }

    /// "Check Now" in Settings.
    func check() {
        guard !isBusy, installWaiting == nil else { return }
        installs = false
        phase = .checking
        look(tries: 20)
    }

    /// The one click: downloads the newest version, checks it, and restarts into it.
    func install() {
        guard !isBusy else { return }
        guard mayRestart() else { return phase = .failed("Open the lid first, then update.") }
        if installWaiting != nil { return restartIntoWaiting() }
        installs = true
        phase = .downloading(nil)
        look(tries: 20)
    }

    private func look(tries: Int) {
        guard let updater else { return phase = .idle }
        // A look that is running already (the daily one) ends by itself in a moment.
        guard updater.canCheckForUpdates else {
            guard tries > 0 else { return phase = .failed("Something is still going on. Try again in a minute.") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self, isBusy else { return }
                look(tries: tries - 1)
            }
            return
        }
        updater.checkForUpdates()
    }

    func cancel() {
        installs = false
        cancelDownload?()
        cancelDownload = nil
        phase = .idle
    }

    // MARK: Installing by itself

    private func waitForQuiet() {
        quietTimer?.invalidate()
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.installIfQuiet() }
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        quietTimer = timer
    }

    private func installIfQuiet() {
        guard installsItself, !isBusy, installWaiting != nil, mayRestart(), isQuiet() else { return }
        restartIntoWaiting()
    }

    /// Installs the waiting update, once. Sparkle says nothing when that goes wrong, so look whether Bellboy is still
    /// here a while later. The update isn't lost then: Sparkle installs it as soon as Bellboy quits.
    private func restartIntoWaiting() {
        guard let install = installWaiting else { return }
        installWaiting = nil
        quietTimer?.invalidate()
        quietTimer = nil
        phase = .installing
        install()
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self] in
            guard let self, phase == .installing else { return }
            phase = .failed("Quit Bellboy and open it again to finish the update.")
        }
    }

    #if DEBUG
    /// For tours and pictures: shows a phase without anything behind it.
    func show(_ phase: Phase) { self.phase = phase }
    #endif
}

// MARK: - What Sparkle asks

extension Updates: SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        installWaiting = immediateInstallHandler
        page = item.infoURL ?? Self.releases
        phase = .ready(item.displayVersionString)
        waitForQuiet()
        return true
    }

    func updaterWillRelaunchApplication(_ updater: SPUUpdater) { willRestart() }
}

// MARK: - What Sparkle wants shown

extension Updates: SPUUserDriver {
    /// Never asked: the answer is in Info.plist, and in Settings.
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: looks, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) { cancelDownload = cancellation }

    func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        page = appcastItem.infoURL ?? Self.releases
        guard installs, !appcastItem.isInformationOnlyUpdate else {
            // Only remember that there is one. Update looks again, so it always gets the newest.
            phase = .available(appcastItem.displayVersionString)
            return reply(.dismiss)
        }
        phase = .downloading(nil)
        reply(.install)
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        installs = false
        phase = .upToDate
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        installs = false
        phase = .failed(Self.words(for: error as NSError))
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        cancelDownload = cancellation
        expected = 0
        received = 0
        phase = .downloading(nil)
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) { expected = expectedContentLength }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        received += length
        phase = .downloading(Self.share(received, of: expected))
    }

    func showDownloadDidStartExtractingUpdate() {
        cancelDownload = nil
        phase = .preparing
    }

    func showExtractionReceivedProgress(_ progress: Double) {}

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        // The lid may have closed during the download. Then it installs the next time Bellboy quits or you press Update.
        guard mayRestart() else {
            installs = false
            phase = .idle
            return reply(.dismiss)
        }
        phase = .installing
        reply(.install)
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        phase = .installing
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { acknowledgement() }

    func dismissUpdateInstallation() {
        installs = false
        cancelDownload = nil
        // A found update or a problem stays on show. Everything that was going on is over.
        if isBusy { phase = .idle }
    }

    nonisolated static func share(_ received: UInt64, of expected: UInt64) -> Double? {
        expected > 0 ? min(Double(received) / Double(expected), 1) : nil
    }

    private static func words(for error: NSError) -> String {
        // Sparkle wraps what went wrong in an error of its own, sometimes twice.
        var cause: NSError? = error
        while let now = cause {
            if now.domain == NSURLErrorDomain { return "I can't reach GitHub right now." }
            cause = now.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return "The update didn't work."
    }
}

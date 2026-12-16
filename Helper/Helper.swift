// Bellboy's fan helper. It runs as root, because macOS lets nobody else set the fans, so it is as small
// as it can be: no arguments, no files, no network. It reads "hold <speeds>" and "auto" from Bellboy,
// and gives the fans back to macOS when Bellboy says so, quits, crashes or goes quiet.
import Foundation
import FanControl

@main
enum Main {
    static func main() {
        if CommandLine.arguments.dropFirst() == ["--version"] { return print(FanWords.version) }
        guard CommandLine.arguments.count == 1, geteuid() == 0 else {
            FileHandle.standardError.write(Data("Bellboy starts this by itself. It sets the fans and does nothing else.\n".utf8))
            exit(64)
        }
        guard let smc = SMC() else { exit(69) }
        let helper = Helper(smc)
        helper.start()
        withExtendedLifetime(helper) { dispatchMain() }
    }
}

/// Everything in here happens on its one queue, in order. That is what makes it safe to share.
final class Helper: @unchecked Sendable {
    private let queue = DispatchQueue(label: "fans")
    private var keeper: FanKeeper<SMC>
    private var told: FanState?
    private var pending: [UInt8] = []
    private var sources: [any DispatchSourceProtocol] = []

    init(_ smc: SMC) {
        let sensors = SensorKeys.find(with: smc)
        keeper = FanKeeper(fans: Fans(smc), now: Self.clock()) { sensors.read(with: smc).chip }
    }

    func start() {
        // Being told to stop, also by a shutdown, must not leave the fans behind.
        signal(SIGPIPE, SIG_IGN)
        for number in [SIGTERM, SIGINT, SIGHUP, SIGQUIT] {
            signal(number, SIG_IGN)
            listen(to: DispatchSource.makeSignalSource(signal: number, queue: queue)) { $0.finish() }
        }
        listen(to: DispatchSource.makeReadSource(fileDescriptor: STDIN_FILENO, queue: queue)) { $0.hear() }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 2, repeating: 2)
        listen(to: timer) { helper in
            helper.keeper.look(now: Self.clock())
            helper.report()
        }
        queue.async { self.report() }
    }

    private func listen(to source: any DispatchSourceProtocol, _ act: @escaping @Sendable (Helper) -> Void) {
        source.setEventHandler { [self] in act(self) }
        source.resume()
        sources.append(source)
    }

    /// Reads what Bellboy says, line by line.
    private func hear() {
        var buffer = [UInt8](repeating: 0, count: 256)
        let count = read(STDIN_FILENO, &buffer, buffer.count)
        guard count > 0 else {
            if count < 0, errno == EINTR || errno == EAGAIN { return }
            // Bellboy ended, for whatever reason.
            finish()
        }
        pending += buffer[..<count]
        while let end = pending.firstIndex(of: 10) {
            keeper.hear(String(decoding: pending[..<end], as: UTF8.self), now: Self.clock())
            pending.removeSubrange(...end)
        }
        // No real line is this long.
        if pending.count > 200 { pending = [] }
        report()
    }

    /// Tells Bellboy who has the fans, whenever that changes.
    private func report() {
        guard keeper.state != told else { return }
        told = keeper.state
        let line = Array("\(keeper.state.rawValue)\n".utf8)
        _ = write(STDOUT_FILENO, line, line.count)
    }

    /// Back to macOS, checked, and done.
    private func finish() -> Never {
        for _ in 0..<20 {
            if keeper.letGo() { exit(0) }
            usleep(200_000)
        }
        exit(1)
    }

    /// Stands still while the Mac sleeps, so waking up doesn't look like a Bellboy that went quiet.
    private static func clock() -> TimeInterval { TimeInterval(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1_000_000_000 }
}

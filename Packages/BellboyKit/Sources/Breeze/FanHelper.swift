import CryptoKit
import Foundation
import FanControl
import BellboyCore

/// The small program that may set the fans (`Helper/Helper.swift`). macOS only lets root do that, so setting it up
/// copies it to a folder only an admin can change, and allows you to start exactly that copy, with no arguments,
/// without a password. Bellboy's own file would be the wrong one to allow: any app of yours could swap it.
nonisolated enum FanHelper {
    static let folder = "/Library/PrivilegedHelperTools"
    static let path = folder + "/com.germanndarian.bellboy.fans"
    static let rulePath = "/etc/sudoers.d/bellboy-fans"

    enum Status: Equatable { case ready, missing, outdated }

    /// Looks at the files instead of asking sudo, which says yes to an admin even when it would want a password.
    static func status() -> Status {
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == 0, info.st_mode & 0o022 == 0,
              FileManager.default.fileExists(atPath: rulePath) else { return .missing }
        return installedVersion == FanWords.version ? .ready : .outdated
    }

    private static var installedVersion: Int? {
        let task = Process(), output = Pipe()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = ["--version"]
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return nil }
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        task.waitUntilExit()
        return Int(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// The rule's single line, for this user only. The empty quotes mean: no arguments.
    static func rule(for user: String) -> String? {
        Admin.isPlainName(user) ? "\(user) ALL=(root) NOPASSWD: \(path) \"\"" : nil
    }

    /// What the admin prompt runs. The copy is checked after it is out of everyone else's reach, so nobody can
    /// swap the file in between, and nothing is switched on unless every step worked.
    static func installScript(source: String, hash: String, rule: String) -> String {
        """
        set -e; umask 022; d=\(folder); t=; r=; trap '/bin/rm -f "$t" "$r"' EXIT; \
        /bin/mkdir -p "$d"; \
        test -z "$(/usr/bin/find "$d" -maxdepth 0 '(' -perm +022 -o '!' -user root -o -type l ')')"; \
        t=$(/usr/bin/mktemp "$d/.bellboy.XXXXXX"); /bin/cp \(Admin.quoted(source)) "$t"; \
        test "$(/usr/bin/shasum -a 256 "$t" | /usr/bin/cut -d ' ' -f 1)" = \(hash); \
        /usr/sbin/chown root:wheel "$t"; /bin/chmod 0755 "$t"; \
        r=$(/usr/bin/mktemp); printf '%s\\n' \(Admin.quoted(rule)) > "$r"; /usr/sbin/visudo -cf "$r" >/dev/null; \
        /bin/mv -f "$t" \(path); /usr/bin/install -m 0440 -o root -g wheel "$r" \(rulePath)
        """
    }

    /// Shows the macOS password prompt and puts the helper in place. Returns an error message, or nil.
    @MainActor static func install() -> String? {
        guard let rule = rule(for: NSUserName()) else { return "Your user name has characters the rule can't use." }
        guard let source = Bundle.main.url(forAuxiliaryExecutable: "BellboyFans"), let data = try? Data(contentsOf: source) else {
            return "This copy of Bellboy has no fan helper inside."
        }
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return Admin.run(installScript(source: source.path, hash: hash, rule: rule),
                         prompt: "Bellboy needs your password once, so it can set the fans.")
    }

    /// Takes the helper and its rule away again.
    @MainActor static func remove() -> String? {
        Admin.run("/bin/rm -f \(rulePath) \(path)", prompt: "Bellboy needs your password to remove its fan helper.")
    }
}

/// Whether the helper is set up, for Settings and the setup. Looking starts the helper once to ask its version, so that
/// happens off the main thread.
@Observable
final class FanSetup {
    enum State { case checking, ready, missing, outdated }
    private(set) var state = State.checking
    private(set) var problem: String?
    /// Called whenever the answer is in.
    @ObservationIgnored var changed: () -> Void = {}
    /// Brings Settings back after the password prompt, which hands the focus to another app when it closes.
    @ObservationIgnored var comeBack: () -> Void = {}

    /// For pictures: an answer without looking.
    init(_ state: State = .checking) { self.state = state }

    func check() {
        Task {
            let status = await Task.detached { FanHelper.status() }.value
            state = switch status {
            case .ready: .ready
            case .missing: .missing
            case .outdated: .outdated
            }
            changed()
        }
    }

    func install() { finish(FanHelper.install()) }
    func remove() { finish(FanHelper.remove()) }

    private func finish(_ message: String?) {
        problem = message.flatMap { $0.isEmpty ? nil : $0 }
        check()
        comeBack()
    }
}

/// The running helper and the line to it. Hanging up, for whatever reason, gives the fans back to macOS:
/// the helper notices that the line is closed, also when Bellboy crashed.
final class FanLine {
    private var process: Process?
    private var input: FileHandle?
    private var lastDrop = Date.distantPast
    /// Helpers that were hung up on and are giving the fans back right now.
    private var leaving = 0
    private let command: [String]
    /// What the helper says about the fans.
    var heard: (FanState) -> Void = { _ in }
    /// The helper stopped although nobody hung up.
    var dropped: () -> Void = {}
    /// A helper that was hung up on has ended. True when macOS really has the fans again.
    var released: (Bool) -> Void = { _ in }

    /// Tests pass a harmless command instead of the helper.
    init(command: [String] = ["/usr/bin/sudo", "-n", FanHelper.path]) { self.command = command }

    var isOpen: Bool { input != nil }
    var isLeaving: Bool { leaving > 0 }

    /// Says a line to the helper, starting it first if needed.
    func say(_ line: String) {
        guard input != nil || (process == nil && start()), let input else { return }
        let bytes = Array((line + "\n").utf8)
        if write(input.fileDescriptor, bytes, bytes.count) != bytes.count, errno != EAGAIN {
            // It is gone. `dropped` follows as soon as macOS says so.
            try? input.close()
            self.input = nil
        }
    }

    func hangUp() {
        if process != nil { leaving += 1 }
        try? input?.close()
        input = nil
        process = nil
    }

    /// Gives back fans that a helper left behind when it was killed: a new one does that as soon as it is hung up on.
    /// False when it is too early to try again.
    func release() -> Bool {
        guard !isOpen, start() else { return false }
        hangUp()
        return true
    }

    private func start() -> Bool {
        // A helper that keeps ending must not be started over and over.
        guard Date.now.timeIntervalSince(lastDrop) > 5 else { return false }
        let task = Process(), words = Pipe(), answers = Pipe()
        task.executableURL = URL(fileURLWithPath: command[0])
        task.arguments = Array(command.dropFirst())
        task.standardInput = words
        task.standardOutput = answers
        task.standardError = FileHandle.nullDevice
        answers.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return handle.readabilityHandler = nil }
            let states = String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { FanState(rawValue: String($0)) }
            Task { @MainActor in
                guard let self, self.process === task else { return }
                states.forEach(self.heard)
            }
        }
        task.terminationHandler = { [weak self] ended in
            Task { @MainActor in
                guard let self else { return }
                guard self.process === ended else {
                    self.leaving -= 1
                    return self.released(ended.terminationStatus == 0)
                }
                try? self.input?.close()
                self.input = nil
                self.process = nil
                self.lastDrop = .now
                self.dropped()
            }
        }
        do { try task.run() } catch { return false }
        let handle = words.fileHandleForWriting
        // A helper that just ended must not take Bellboy with it, and one that hangs must not block it.
        _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
        _ = fcntl(handle.fileDescriptor, F_SETFL, O_NONBLOCK)
        process = task
        input = handle
        return true
    }
}

import AppKit
import IOKit.pwr_mgt
import Observation
import BellboyCore

/// Keeps the Mac awake with the lid closed.
///
/// Plugged in, asking macOS to prevent system sleep is enough. On battery macOS only allows it through
/// `pmset disablesleep`, which needs admin rights. A one-time setup (`SleepSwitch.install`) lets Bellboy run
/// exactly `pmset -a disablesleep 1` and `0`, nothing else.
///
/// That setting survives a crash and even a restart, and a Mac that can't sleep gets hot in a bag.
/// So while it is on, a second tiny copy of Bellboy waits for this one to disappear and then switches it off again.
final class LidGuard {
    nonisolated private static let leftOnKey = "lidWasIgnored"
    private let plugged = SleepAssertion(type: "PreventSystemSleep")
    private var helper: Process?
    private var lifeline: Pipe?
    /// True while `pmset disablesleep` is on because of Bellboy.
    private var sleepDisabled = false
    private(set) var isHolding = false

    /// Undo a setting left behind by a crash, a killed helper or a Mac that lost power.
    func cleanUpAfterCrash() {
        guard UserDefaults.standard.bool(forKey: Self.leftOnKey) else { return }
        SleepSwitch.set(false)
        UserDefaults.standard.set(false, forKey: Self.leftOnKey)
    }

    func set(_ hold: Bool, pluggedIn: Bool) {
        guard hold else { return release() }
        plugged.set(true)
        if !sleepDisabled, SleepSwitch.isAllowed, startHelper() {
            UserDefaults.standard.set(true, forKey: Self.leftOnKey)
            sleepDisabled = SleepSwitch.set(true)
            if !sleepDisabled { UserDefaults.standard.set(false, forKey: Self.leftOnKey) }
        }
        isHolding = sleepDisabled || pluggedIn
    }

    private func release() {
        plugged.set(false)
        if sleepDisabled {
            SleepSwitch.set(false)
            sleepDisabled = false
            UserDefaults.standard.set(false, forKey: Self.leftOnKey)
            Self.sleepIfShut()
        }
        isHolding = false
    }

    /// Turning sleep back on doesn't make a closed Mac sleep by itself, so ask for it.
    nonisolated static func sleepIfShut() {
        guard Mac.lidClosed, !Mac.hasExternalDisplay else { return }
        SystemPower.sleepNow()
    }

    private func startHelper() -> Bool {
        if helper?.isRunning == true { return true }
        guard let me = Bundle.main.executableURL else { return false }
        let task = Process(), pipe = Pipe()
        task.executableURL = me
        task.arguments = ["--guard"]
        task.standardInput = pipe
        do { try task.run() } catch { return false }
        helper = task
        lifeline = pipe
        return true
    }

    /// Runs in the helper: blocks until the pipe from Bellboy closes, for whatever reason, then cleans up.
    nonisolated static func waitForWinkToEnd() {
        signal(SIGINT, SIG_IGN)
        signal(SIGTERM, SIG_IGN)
        while let data = try? FileHandle.standardInput.read(upToCount: 1), !data.isEmpty {}
        guard UserDefaults.standard.bool(forKey: leftOnKey) else { return }
        SleepSwitch.set(false)
        UserDefaults.standard.set(false, forKey: leftOnKey)
        sleepIfShut()
    }
}

/// `pmset disablesleep`, run through a sudo rule that allows exactly these two commands.
nonisolated enum SleepSwitch {
    static let rulePath = "/etc/sudoers.d/wink"  // Named before the rename; kept so existing setups keep working.
    private static let pmset = ["/usr/bin/pmset", "-a", "disablesleep"]

    /// True when the one-time setup was done, so Bellboy may switch sleep off without a password.
    static var isAllowed: Bool { run("/usr/bin/sudo", ["-n", "-l"] + pmset + ["1"]) == 0 }

    @discardableResult
    static func set(_ disabled: Bool) -> Bool {
        run("/usr/bin/sudo", ["-n"] + pmset + [disabled ? "1" : "0"]) == 0
    }

    /// The rule's single line, for this user only.
    static func rule(for user: String) -> String? {
        guard user.range(of: "^[a-z_][a-z0-9_.-]*$", options: .regularExpression) != nil else { return nil }
        return "\(user) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0"
    }

    /// Shows the macOS password prompt and adds the rule, checked by visudo first.
    @MainActor static func install() -> String? {
        guard let line = rule(for: NSUserName()) else { return "Your user name has characters the rule can't use." }
        let script = "set -e; t=$(/usr/bin/mktemp); printf '%s\\n' '\(line)' > \"$t\"; /usr/sbin/visudo -cf \"$t\" >/dev/null; /usr/bin/install -m 0440 -o root -g wheel \"$t\" \(rulePath); /bin/rm -f \"$t\""
        return admin(script, prompt: "Bellboy needs your password once, so it can keep your Mac awake with the lid closed on battery.")
    }

    /// Takes the rule away again, and switches sleep back on in case it was off.
    @MainActor static func remove() -> String? {
        admin("/usr/bin/pmset -a disablesleep 0; /bin/rm -f \(rulePath)", prompt: "Bellboy needs your password to remove its lid-closed permission.")
    }

    /// Runs a shell line as admin through the standard macOS password prompt. Returns an error message, or nil.
    @MainActor private static func admin(_ shell: String, prompt: String) -> String? {
        let quoted = shell.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        var error: NSDictionary?
        NSAppleScript(source: "do shell script \"\(quoted)\" with prompt \"\(prompt)\" with administrator privileges")?.executeAndReturnError(&error)
        guard let error else { return nil }
        // -128 means you pressed Cancel.
        return error[NSAppleScript.errorNumber] as? Int == -128 ? "" : (error[NSAppleScript.errorMessage] as? String ?? "It didn't work.")
    }

    @discardableResult
    private static func run(_ path: String, _ arguments: [String]) -> Int32 {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = arguments
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return -1 }
        task.waitUntilExit()
        return task.terminationStatus
    }
}

/// Whether the lid-closed setup is done, for Settings and the menu. Checking runs `sudo -l`, so it is done off the main thread.
@Observable
final class LidSetup {
    enum State { case checking, ready, missing }
    private(set) var state = State.checking
    private(set) var problem: String?
    /// Brings Settings back after the password prompt, which hands the focus to another app when it closes.
    @ObservationIgnored var comeBack: () -> Void = {}

    func check() {
        Task {
            let allowed = await Task.detached { SleepSwitch.isAllowed }.value
            state = allowed ? .ready : .missing
        }
    }

    func install() {
        problem = SleepSwitch.install().flatMap { $0.isEmpty ? nil : $0 }
        check()
        comeBack()
    }

    func remove() {
        problem = SleepSwitch.remove().flatMap { $0.isEmpty ? nil : $0 }
        check()
        comeBack()
    }
}

import Foundation

/// The few things macOS only lets an admin do. Each part keeps its own list of what that is; this only asks.
public nonisolated enum Admin {
    /// A user name that is safe to put in a sudo rule. "ALL" would mean everybody.
    public static func isPlainName(_ user: String) -> Bool {
        user.range(of: "^[a-z_][a-z0-9_.-]*$", options: .regularExpression) != nil
    }

    /// Puts a text in single quotes for the shell, so a path with spaces or quotes stays one word.
    public static func quoted(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// Runs a shell line as admin through the standard macOS password prompt.
    /// Returns an error message, an empty one when you pressed Cancel, or nil when it worked.
    @MainActor public static func run(_ shell: String, prompt: String) -> String? {
        let escaped = shell.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        var error: NSDictionary?
        NSAppleScript(source: "do shell script \"\(escaped)\" with prompt \"\(prompt)\" with administrator privileges")?.executeAndReturnError(&error)
        guard let error else { return nil }
        // -128 means you pressed Cancel.
        return error[NSAppleScript.errorNumber] as? Int == -128 ? "" : (error[NSAppleScript.errorMessage] as? String ?? "It didn't work.")
    }
}

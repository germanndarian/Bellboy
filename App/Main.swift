import AppKit
import Sleepless

@main
enum Main {
    static func main() {
        let arguments = CommandLine.arguments
        if arguments.contains("--guard") { return SleeplessModule.guardMain() }
        if arguments.contains("--check") { return Diagnostics.run() }
        #if DEBUG
        if let index = arguments.firstIndex(of: "--snapshots"), index + 1 < arguments.count {
            return Snapshots.write(to: URL(fileURLWithPath: arguments[index + 1], isDirectory: true))
        }
        #endif

        let app = NSApplication.shared
        var delegate: AppDelegate
        #if DEBUG
        if arguments.contains("--sandbox") {
            // A test run: throwaway settings and every part off, so nothing on this Mac changes.
            let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "bellboy-sandbox-\(UUID().uuidString)").path)!
            defaults.set(["sleepless": false, "afterglow": false, "vanity": false, "blink": false], forKey: "parts")
            delegate = AppDelegate(defaults: defaults)
            delegate.isSandbox = true
        } else {
            Migration.run()
            delegate = AppDelegate()
        }
        #else
        Migration.run()
        delegate = AppDelegate()
        #endif
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

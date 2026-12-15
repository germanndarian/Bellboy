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
        let preview = arguments.contains("--preview")
        if preview || arguments.contains("--sandbox") {
            // A test run: throwaway settings and no part ever starts, so nothing on this Mac changes.
            let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "bellboy-sandbox-\(UUID().uuidString)").path)!
            // A preview shows the parts a new user starts with. Other test runs start with every part off.
            if !preview {
                defaults.set(["sleepless": false, "afterglow": false, "vanity": false, "blink": false], forKey: "parts")
            }
            delegate = AppDelegate(defaults: defaults)
            delegate.isSandbox = true
            delegate.isPreview = preview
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

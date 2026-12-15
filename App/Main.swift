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

        Migration.run()
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

import AppKit
import Blink
import Vanity
import Afterglow
import Sleepless
import WinkCore

/// `Wink --check` prints what each part can see and control on this Mac. It changes nothing.
enum Diagnostics {
    static func run() {
        _ = NSApplication.shared
        let context = ModuleContext()
        let modules: [any WinkModule] = [SleeplessModule(context: context), AfterglowModule(context: context), VanityModule(context: context), BlinkModule(context: context)]
        for module in modules {
            print("— \(module.info.name) (\(module.info.role))")
            module.diagnostics().forEach { print($0) }
        }
    }
}

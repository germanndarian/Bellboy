import AppKit
import Blink
import Breeze
import Vanity
import Afterglow
import Sleepless
import BellboyCore

/// `Bellboy --check` prints what each part can see and control on this Mac. It changes nothing.
enum Diagnostics {
    static func run() {
        _ = NSApplication.shared
        let context = ModuleContext()
        let modules: [any BellboyModule] = [SleeplessModule(context: context), AfterglowModule(context: context), VanityModule(context: context), BlinkModule(context: context), BreezeModule(context: context)]
        for module in modules {
            print("— \(module.info.name) (\(module.info.role))")
            module.diagnostics().forEach { print($0) }
        }
    }
}

import AppKit
import Blink
import Glance
import Iris
import Owl
import WinkCore

/// `Wink --check` prints what each part can see and control on this Mac. It changes nothing.
enum Diagnostics {
    static func run() {
        _ = NSApplication.shared
        let context = ModuleContext()
        let modules: [any WinkModule] = [OwlModule(context: context), IrisModule(context: context), GlanceModule(context: context), BlinkModule(context: context)]
        for module in modules {
            print("— \(module.info.name) (\(module.info.role))")
            module.diagnostics().forEach { print($0) }
        }
    }
}

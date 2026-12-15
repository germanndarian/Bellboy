import AppKit

/// `Wink --check` prints what Wink can see and control on this Mac. It changes nothing.
enum Diagnostics {
    static func run() {
        let power = SystemPower.current()
        print("Power:    \(power.pluggedIn ? "plugged in" : "on battery"), \(power.battery.map { "\($0)%" } ?? "no battery"), lid \(power.lidClosed ? "closed" : "open")\(power.tooHot ? ", too hot" : "")")
        print("Lid:      \(SleepSwitch.isAllowed ? "set up for battery" : "plugged in only, battery setup not done")")
        print("Claude:   \(ClaudeWatcher.claudeHoldsAwake() ? "asking macOS to stay awake" : "not asking macOS to stay awake")")

        _ = NSApplication.shared
        let screens = NSScreen.screens.compactMap { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID).map { ($0, screen.localizedName) }
        }
        let others = screens.map(\.0).filter { !AppleBrightness.controls($0) }
        let lines = DDC.lines(for: others)
        for (id, name) in screens {
            if AppleBrightness.controls(id) {
                print("Display:  \(name), Apple brightness at \(AppleBrightness.read(id).map { "\(Int(($0 * 100).rounded()))%" } ?? "unknown")")
            } else if let line = lines[id] {
                let reading = line.read(DDC.brightness)
                print("Display:  \(name), control line found, \(reading.map { "brightness \($0.current) of \($0.max)" } ?? "but the monitor doesn't answer, so Wink darkens the picture")")
            } else {
                print("Display:  \(name), no control line, so Wink darkens the picture")
            }
        }

        for (id, name) in screens {
            let sizes = DisplayModes.sizes(id).map(\.sizeTitle).joined(separator: ", ")
            let rates = DisplayModes.refreshRates(id).map(\.refreshTitle).joined(separator: ", ")
            print("Modes:    \(name): \(DisplayModes.current(id).map { "now \($0.sizeTitle) at \($0.refreshTitle)" } ?? "unknown"); sizes \(sizes); rates \(rates.isEmpty ? "only one" : rates)")
        }
        let zone = TimeZone.current.identifier
        let sunset = Sun.place(for: zone).flatMap { Sun.sunset(on: .now, at: $0) }
        print("Sunset:   \(sunset?.formatted(date: .omitted, time: .shortened) ?? "unknown") (\(zone))")
        for camera in CameraList().cameras { print("Camera:   \(camera.name) (\(camera.kind))") }
    }
}

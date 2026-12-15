import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import BellboyCore

/// Thin wrappers around the macOS power calls.
nonisolated enum SystemPower {
    static func current() -> PowerState {
        var state = PowerState()
        state.lidClosed = Mac.lidClosed
        let heat = ProcessInfo.processInfo.thermalState
        state.tooHot = heat == .serious || heat == .critical
        state.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return state }
        state.pluggedIn = (IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?) != kIOPSBatteryPowerValue
        let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] ?? []
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = details[kIOPSCurrentCapacityKey] as? Int,
                  let full = details[kIOPSMaxCapacityKey] as? Int, full > 0 else { continue }
            state.battery = Int((Double(now) / Double(full) * 100).rounded())
        }
        return state
    }

    /// Turns every screen off now. The Mac itself keeps running.
    static func sleepDisplays() { pmset("displaysleepnow") }

    /// Puts the whole Mac to sleep now.
    static func sleepNow() { pmset("sleepnow") }

    /// Locks the screen the same way the Apple menu does. Falls back to turning the screens off,
    /// which locks too if your Mac asks for the password straight away.
    static func lockScreen() {
        typealias Lock = @convention(c) () -> Int32
        if let library = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW),
           let symbol = dlsym(library, "SACLockScreenImmediate") {
            _ = unsafeBitCast(symbol, to: Lock.self)()
        } else {
            sleepDisplays()
        }
    }

    private static func pmset(_ argument: String) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        task.arguments = [argument]
        try? task.run()
    }
}

/// One "please stay awake" request to macOS. macOS drops it by itself if Bellboy quits or crashes.
final class SleepAssertion {
    private let type: String
    private var id: IOPMAssertionID?

    init(type: String) { self.type = type }

    var isHeld: Bool { id != nil }

    func set(_ hold: Bool) {
        if hold, id == nil {
            var new: IOPMAssertionID = 0
            let made = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Bellboy keeps the Mac awake" as CFString, &new)
            if made == kIOReturnSuccess { id = new }
        } else if !hold, let held = id {
            IOPMAssertionRelease(held)
            id = nil
        }
    }
}

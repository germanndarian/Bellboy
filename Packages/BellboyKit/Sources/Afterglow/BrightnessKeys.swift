import AppKit
import ApplicationServices
import BellboyCore

/// Listens for the brightness keys, so they can work on monitors macOS can't dim.
/// macOS only shows these keys to apps you allowed under Privacy & Security, Accessibility.
final class BrightnessKeys {
    /// Called for each press: up or down, and whether Option and Shift were held for small steps.
    /// Return true to keep macOS from also handling the key.
    var onKey: (Bool, Bool) -> Bool = { _, _ in false }
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    var isRunning: Bool { tap.map(CGEvent.tapIsEnabled) ?? false }

    func askForAccess() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if AXIsProcessTrustedWithOptions(options) { start() }
    }

    func start() {
        guard tap == nil, AXIsProcessTrusted() else { return }
        // Media keys arrive as "system defined" events, number 14.
        let mask = CGEventMask(1 << 14)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, info in
            guard let info else { return Unmanaged.passUnretained(event) }
            // The tap runs on the main thread, where it was added.
            nonisolated(unsafe) let event = event
            nonisolated(unsafe) let owner = info
            let swallow = MainActor.assumeIsolated {
                Unmanaged<BrightnessKeys>.fromOpaque(owner).takeUnretainedValue().handle(type, event)
            }
            return swallow ? nil : Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.tap = tap
        self.source = source
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
    }

    /// Returns true to keep the key from macOS.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        // macOS switches a slow tap off. Switch it straight back on.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard let key = MediaKey(NSEvent(cgEvent: event)) else { return false }
        let fine = event.flags.contains(.maskAlternate) && event.flags.contains(.maskShift)
        // Act on the press only, but hide the release too when the press was handled.
        if key.isDown {
            lastHandled = onKey(key.isUp, fine)
        }
        return lastHandled
    }

    private var lastHandled = false
}

/// A brightness key press, read from a "system defined" event.
nonisolated struct MediaKey: Equatable {
    var isUp: Bool
    var isDown: Bool

    init?(_ event: NSEvent?) {
        guard let event, event.type == .systemDefined, event.subtype.rawValue == 8 else { return nil }
        self.init(data: event.data1)
    }

    /// The key sits in the top half of data1, its state in the bottom half.
    init?(data: Int) {
        let code = (data & 0xFFFF_0000) >> 16
        guard code == 2 || code == 3 else { return nil }
        isUp = code == 2
        isDown = (data & 0xFF00) >> 8 == 0x0A
    }
}

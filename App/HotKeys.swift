import AppKit
import Carbon.HIToolbox
import BellboyCore

/// Shortcuts that work in every app. macOS needs no extra permission for these.
final class HotKeys {
    private var actions: [UInt32: () -> Void] = [:]
    private var registered: [UInt32: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x57494E4B // "WINK"

    init() {
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, info in
            guard let event, let info else { return noErr }
            var key = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            let id = key.id
            let keys = Unmanaged<HotKeys>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { keys.actions[id]?() }
            return noErr
        }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Takes every shortcut away, before setting them again.
    func removeAll() {
        registered.values.forEach { UnregisterEventHotKey($0) }
        registered = [:]
        actions = [:]
    }

    /// Replaces whatever was set under this number. Returns false if another app already owns the shortcut.
    @discardableResult
    func set(_ shortcut: Shortcut, id: UInt32, action: @escaping () -> Void) -> Bool {
        if let old = registered.removeValue(forKey: id) { UnregisterEventHotKey(old) }
        actions[id] = action
        var modifiers: UInt32 = 0
        if shortcut.flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if shortcut.flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if shortcut.flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if shortcut.flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        var key: EventHotKeyRef?
        let result = RegisterEventHotKey(shortcut.keyCode, modifiers, EventHotKeyID(signature: Self.signature, id: id), GetApplicationEventTarget(), 0, &key)
        guard result == noErr, let key else { return false }
        registered[id] = key
        return true
    }
}

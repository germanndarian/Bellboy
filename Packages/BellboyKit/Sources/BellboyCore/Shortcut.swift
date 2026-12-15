import AppKit

/// A keyboard shortcut: a key position, its modifiers, and the letter to show.
public nonisolated struct Shortcut: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt
    public var label: String

    public init(keyCode: UInt32, modifiers: UInt, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }

    /// ⌃⌥ plus a letter, the pattern all of Bellboy's own shortcuts use.
    public static func controlOption(_ keyCode: UInt32, _ label: String) -> Shortcut {
        Shortcut(keyCode: keyCode, modifiers: NSEvent.ModifierFlags([.control, .option]).rawValue, label: label)
    }

    public var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    public var display: String {
        var text = ""
        if flags.contains(.control) { text += "⌃" }
        if flags.contains(.option) { text += "⌥" }
        if flags.contains(.shift) { text += "⇧" }
        if flags.contains(.command) { text += "⌘" }
        return text + label
    }

    /// What NSMenuItem wants as its key: a lowercase letter, or a space.
    public var menuKey: String { label == "Space" ? " " : label.lowercased() }
}

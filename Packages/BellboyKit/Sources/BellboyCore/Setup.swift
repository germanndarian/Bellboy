import SwiftUI

/// A key or a button worth pointing out on a step that explains something, with a few words on what it does.
public struct SetupHint: Identifiable {
    public let key: String
    public let text: String
    public var id: String { key + text }

    public init(_ key: String, _ text: String) {
        self.key = key
        self.text = text
    }
}

/// One thing of Bellboy's setup that a part brings along: something to allow, or something to know.
/// A step with a button shows as a tile with a switch; a step without one gets a screen of its own.
/// The app draws every step the same way, so each part only says what it needs, in plain words.
/// The bellboy says the words, so write them as he would: "I", short, and friendly.
public struct SetupStep: Identifiable {
    /// Stable and unique, like "blink.accessibility".
    public let id: String
    /// A short question or sentence, like "Let Vanity use the camera".
    public let title: String
    /// What it is for, in one or two plain sentences, as the bellboy says it. Three lines of his bubble at most.
    public let explanation: String
    /// The same in one short line, for the step's tile.
    public let summary: String
    public let symbol: String
    /// The symbol once the step is done, when that tells a small story: a lock that opens, an eye that sees.
    public let doneSymbol: String?
    /// Keys or buttons to point out on a step that explains something.
    public let hints: [SetupHint]
    public let color: Color
    /// What the big button says, like "Allow Camera". Nil for a step that only explains something.
    public let button: String?
    /// A consequence worth knowing before saying yes. The bellboy adds it when he has room.
    public let note: String?
    /// A small drawing that shows the idea.
    public let picture: AnyView?
    /// Something to show once the step is done, like a look at what was just allowed. It fills the small
    /// round frame the app gives it.
    public let doneView: AnyView?
    /// Called when this step's screen goes away, also when the window closes. Stop here whatever `doneView` started.
    public let onLeave: () -> Void
    /// Short numbered lines shown after the button was pressed, for things you finish in a window macOS opens.
    public let instructions: () -> [String]
    /// A way out when nothing appeared: a link that opens the right page of System Settings.
    public let fallback: SetupFallback?
    /// A hint shown when the step still isn't done after a while.
    public let slowHint: String?
    /// True once this step is done. Read about once a second while the step is on screen.
    public let isDone: () -> Bool
    public let perform: () async -> Void

    public init(id: String, title: String, explanation: String, summary: String? = nil, symbol: String, doneSymbol: String? = nil,
                hints: [SetupHint] = [], color: Color, button: String? = nil,
                note: String? = nil, picture: AnyView? = nil, doneView: AnyView? = nil, onLeave: @escaping () -> Void = {},
                instructions: @escaping () -> [String] = { [] },
                fallback: SetupFallback? = nil, slowHint: String? = nil,
                isDone: @escaping () -> Bool, perform: @escaping () async -> Void = {}) {
        self.id = id
        self.title = title
        self.explanation = explanation
        self.summary = summary ?? explanation
        self.symbol = symbol
        self.doneSymbol = doneSymbol
        self.hints = hints
        self.color = color
        self.button = button
        self.note = note
        self.picture = picture
        self.doneView = doneView
        self.onLeave = onLeave
        self.instructions = instructions
        self.fallback = fallback
        self.slowHint = slowHint
        self.isDone = isDone
        self.perform = perform
    }
}

public struct SetupFallback {
    public let title: String
    public let open: () -> Void

    public init(title: String, open: @escaping () -> Void) {
        self.title = title
        self.open = open
    }

    /// A link to one page of System Settings › Privacy & Security.
    public static func privacy(_ page: String, title: String) -> SetupFallback {
        SetupFallback(title: title) {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)") { NSWorkspace.shared.open(url) }
        }
    }
}

/// Which steps the setup shows.
public nonisolated enum SetupFlow {
    /// Only what is left to do. When you ask for one part's setup and nothing is left, all of its steps show,
    /// so the window is never empty.
    public static func steps<T>(_ all: [T], isDone: (T) -> Bool, focused: Bool) -> [T] {
        let left = all.filter { !isDone($0) }
        return left.isEmpty && focused ? all : left
    }
}

import AppKit
import SwiftUI

/// One part of Bellboy: Sleepless, Afterglow, Vanity, Blink or Breeze. Each brings its own card in the panel, Settings page,
/// actions and shortcuts, and the Bellboy app bundles whichever ones are switched on.
public protocol BellboyModule: AnyObject {
    var info: ModuleInfo { get }
    /// What global shortcuts and links can ask this part to do.
    var actions: [ModuleAction] { get }

    /// Called when the part is switched on, including when Bellboy opens.
    func start()
    /// Called when the part is switched off or Bellboy quits. Must put the Mac back as it was.
    func stop()

    /// Called right before the panel opens, to look at whatever may have changed meanwhile.
    func panelWillOpen()
    /// This part's card in Bellboy's panel, or nil when it has nothing to show there.
    func panelCard() -> AnyView?
    /// This part's one-press jobs, shown as tiles under the cards.
    func panelTiles() -> [PanelTile]
    /// This part's page in Settings.
    func settingsPage() -> AnyView
    /// Lines for `Bellboy --check`. Must not change anything.
    func diagnostics() -> [String]
    /// What this part needs you to allow before it works, one screen each, for Bellboy's setup.
    func setupSteps() -> [SetupStep]
}

public extension BellboyModule {
    func panelWillOpen() {}
    func panelCard() -> AnyView? { nil }
    func panelTiles() -> [PanelTile] { [] }
    func diagnostics() -> [String] { [] }
    func setupSteps() -> [SetupStep] { [] }
}

/// A part's name and how it shows up in Settings.
public struct ModuleInfo: Identifiable, Sendable {
    public let id: String
    /// Its own name, like "Sleepless".
    public let name: String
    /// What it does, in two or three words, like "Keep Awake".
    public let role: String
    /// One sentence for the list of parts in Settings.
    public let summary: String
    /// A few words for small places, like the cards on the setup's first screen.
    public let tagline: String
    public let symbol: String
    public let color: Color
    /// Whether it is on before you ever change it.
    public let onByDefault: Bool

    public init(id: String, name: String, role: String, summary: String, tagline: String? = nil, symbol: String, color: Color, onByDefault: Bool = true) {
        self.id = id
        self.name = name
        self.role = role
        self.summary = summary
        self.tagline = tagline ?? summary
        self.symbol = symbol
        self.color = color
        self.onByDefault = onByDefault
    }
}

/// Something a part can do on request: from a shortcut or a link.
public struct ModuleAction: Identifiable {
    /// Stable, so tours and older settings can name it. "awake", "mirror", "screensOff", "hiddenIcons", "fansFull".
    public let id: String
    public let title: String
    /// Read inside an observation, so a changed shortcut is picked up at once. Nil for no shortcut.
    public let shortcut: () -> Shortcut?
    public let perform: () -> Void

    public init(id: String, title: String, shortcut: @escaping () -> Shortcut? = { nil }, perform: @escaping () -> Void) {
        self.id = id
        self.title = title
        self.shortcut = shortcut
        self.perform = perform
    }
}

/// What the Bellboy app offers to every part.
public struct ModuleContext {
    /// Where the menu bar icon is, for windows that hang from it.
    public var anchor: () -> NSRect
    /// Opens Settings at a part's page, by its id, or at General for nil.
    public var openSettings: (String?) -> Void
    /// Opens the setup for one part, by its id, to finish what it still needs.
    public var openSetup: (String) -> Void
    /// Does what a click on the menu bar icon does. For a click macOS held back while Blink hides icons.
    public var clickIcon: () -> Void
    /// Brings Bellboy's window back to the front after a password, Touch ID or permission prompt.
    /// Those prompts belong to macOS, and when they close macOS hands the focus to another app.
    public var returnFocus: () -> Void
    /// Where settings are kept. Tests pass a throwaway one.
    public var defaults: UserDefaults
    /// What the parts let each other know.
    public var surroundings: Surroundings
    /// True in test runs: parts show made-up data and ask nothing of macOS.
    public var pretends: Bool

    public init(anchor: @escaping () -> NSRect = { .zero }, openSettings: @escaping (String?) -> Void = { _ in },
                openSetup: @escaping (String) -> Void = { _ in }, clickIcon: @escaping () -> Void = {},
                returnFocus: @escaping () -> Void = {}, defaults: UserDefaults = .standard,
                surroundings: Surroundings = Surroundings(), pretends: Bool = false) {
        self.anchor = anchor
        self.openSettings = openSettings
        self.openSetup = openSetup
        self.clickIcon = clickIcon
        self.returnFocus = returnFocus
        self.defaults = defaults
        self.surroundings = surroundings
        self.pretends = pretends
    }
}

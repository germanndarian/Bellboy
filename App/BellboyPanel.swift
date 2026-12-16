import AppKit
import SwiftUI
import BellboyCore

/// The panel that opens from the icon: a card for every part that is on, their one-press jobs as tiles,
/// then Settings. It hangs under the icon on the system's glass, like Control Center.
final class BellboyPanel {
    var onClose: () -> Void = {}
    private let window = PopupWindow(size: NSSize(width: PanelLook.width, height: 400), bleed: PanelView.bleed)
    private let modules: () -> [any BellboyModule]
    private let updates: Updates
    private let openSettings: () -> Void
    private var observers: [Any] = []
    private var windowObserver: Any?
    /// The app that was in front, if opening the panel had to take the focus from it.
    private var borrowedFrom: NSRunningApplication?

    init(modules: @escaping () -> [any BellboyModule], updates: Updates, openSettings: @escaping () -> Void) {
        self.modules = modules
        self.updates = updates
        self.openSettings = openSettings
        window.title = "Bellboy"
        window.onClose = { [weak self] in self?.closed() }
    }

    /// The settings button: the window opens once the panel is gone, so the focus goes there and stays.
    private func leaveForSettings() {
        borrowedFrom = nil
        close()
        openSettings()
    }

    var isOpen: Bool { window.isVisible }
    /// True right after a click outside closed the panel, so the icon's own click doesn't open it again.
    var justClosedByClick: Bool { window.justClosedByClick }

    func open(under anchor: NSRect) {
        let parts = modules()
        parts.forEach { $0.panelWillOpen() }
        // Made fresh each time, so every card starts from how things are now.
        var view = PanelView(
            updates: updates,
            cards: parts.compactMap { part in part.panelCard().map { PanelView.Card(id: part.info.id, view: $0) } },
            tiles: parts.flatMap { $0.panelTiles() },
            close: { [weak self] in self?.close() },
            settings: { [weak self] in self?.leaveForSettings() },
            resize: { [weak self] size in self?.resize(size) }
        )
        // Many parts or displays on a small screen can be more than fits. Then the cards scroll and the footer stays.
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main
        let room = (screen?.visibleFrame.height ?? .infinity) - PopupWindow.gap * 2
        let needed = NSHostingView(rootView: view).fittingSize.height - PanelView.bleed.top - PanelView.bleed.bottom
        if needed + PanelView.spare > room { view.cardRoom = room - PanelView.footerHeight }
        let host = NSHostingView(rootView: view)
        // The window is always exactly as big as the content says it is (`resize`). Left to itself, the hosting view
        // asked for a little more, and then clicks landed beside the buttons.
        host.sizingOptions = []
        window.contentView = host
        // The shadow's room may reach under the menu bar's edge or the notch. That must not push the content around.
        host.safeAreaRegions = []
        host.layoutSubtreeIfNeeded()
        window.present(under: anchor)
        // Esc and the clock row need the keyboard. A panel gets it without taking the focus from the app you are in,
        // except when macOS says no, and then Bellboy has to come forward for it and hand it back afterwards.
        if !window.isKeyWindow {
            borrowedFrom = NSWorkspace.shared.frontmostApplication
            NSApp.activate(ignoringOtherApps: true)
            window.makeKey()
        }
        watchForLeaving()
    }

    func close() { window.dismiss() }

    private func resize(_ size: CGSize) {
        guard size.height > 0 else { return }
        // Whole points, so the top edge stays put while the panel grows and shrinks.
        let size = NSSize(width: size.width, height: size.height.rounded(.up))
        if window.isVisible {
            window.place(size: size)
        } else {
            let edges = PanelView.bleed
            window.setContentSize(NSSize(width: size.width + edges.left + edges.right, height: size.height + edges.top + edges.bottom))
        }
    }

    /// Switching to another app or Space puts the panel away, as it does a menu.
    private func watchForLeaving() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let isBellboy = app?.processIdentifier == ProcessInfo.processInfo.processIdentifier
                MainActor.assumeIsolated { if !isBellboy, self?.window.closesOnOutsideClick() == true { self?.close() } }
            })
        }
        // So does a window of Bellboy's own, like Settings opened from a link.
        windowObserver = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeMainNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    private func closed() {
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
        if let windowObserver { NotificationCenter.default.removeObserver(windowObserver) }
        windowObserver = nil
        // Only if you didn't go somewhere else meanwhile, like to Settings or another app.
        if let app = borrowedFrom, NSApp.isActive, !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) { app.activate() }
        borrowedFrom = nil
        // Nothing is drawn or animated while the panel is closed.
        DispatchQueue.main.async { [weak self] in
            guard let self, !window.isVisible else { return }
            window.contentView = nil
        }
        onClose()
    }

    #if DEBUG
    /// For tours and `--panel`: stays open whatever you click, and can be photographed.
    func pin() { window.closesOnOutsideClick = { false } }
    var frame: NSRect { window.contentFrame }
    var picture: NSWindow { window }
    #endif
}

struct PanelView: View {
    struct Card: Identifiable {
        let id: String
        let view: AnyView
    }

    var updates: Updates?
    let cards: [Card]
    let tiles: [PanelTile]
    let close: @MainActor () -> Void
    let settings: () -> Void
    let resize: (CGSize) -> Void
    /// False for pictures, where the system's glass doesn't draw: just the cards, to put on a ground of their own.
    var onGlass = true
    /// How tall the cards may be, when the screen can't show all of them at once.
    var cardRoom: CGFloat?
    /// What a card may still grow by while the panel is open, like the row for a time.
    static let spare: CGFloat = 40
    /// The footer with the margins around it.
    static let footerHeight: CGFloat = 39
    /// Where the pointer is, for the bellboy's eyes.
    @State private var pointer: CGPoint?

    var body: some View {
        if onGlass {
            content
                // A thin ground of its own under the glass, so the words stay readable over a bright or busy window.
                .background(PanelLook.ground, in: .rect(cornerRadius: PanelLook.radius, style: .continuous))
                .glassEffect(.regular, in: .rect(cornerRadius: PanelLook.radius))
                .onGeometryChange(for: CGSize.self, of: \.size, action: resize)
                .shadow(color: .black.opacity(0.14), radius: 16, y: 6)
                .padding(.init(top: Self.bleed.top, leading: Self.bleed.left, bottom: Self.bleed.bottom, trailing: Self.bleed.right))
        } else {
            content
        }
    }

    private var content: some View {
        VStack(spacing: PanelLook.gap) {
            if let cardRoom {
                ScrollView { stack }
                    .scrollIndicators(.never)
                    .frame(height: cardRoom)
                    .clipShape(.rect(cornerRadius: PanelLook.cardRadius, style: .continuous))
            } else {
                stack
            }
            footer
        }
        .padding(PanelLook.margin)
        .frame(width: PanelLook.width)
        .fixedSize()
        .coordinateSpace(.named("panel"))
        .onContinuousHover(coordinateSpace: .named("panel")) { phase in
            if case .active(let place) = phase { pointer = place } else { pointer = nil }
        }
        .environment(\.bellboyFigure) { [pointer] mood, size in AnyView(PanelBellhop(mood: mood, size: size, pointer: pointer)) }
        .environment(\.closePanel, close)
    }

    /// Room around the glass for its shadow. Above it there is only the gap to the menu bar, so the panel never
    /// covers the icons up there.
    static let bleed = NSEdgeInsets(top: PopupWindow.gap, left: 40, bottom: 48, right: 40)

    private var stack: some View {
        VStack(spacing: PanelLook.gap) {
            if let updates { UpdateCard(updates: updates) }
            ForEach(cards) { $0.view }
            if !tiles.isEmpty {
                HStack(spacing: PanelLook.gap) {
                    ForEach(tiles) { TileButton(tile: $0, close: close) }
                }
            }
            if cards.isEmpty, tiles.isEmpty { allOff }
        }
    }

    private var allOff: some View {
        HStack(spacing: 10) {
            PanelBellhop(mood: .asleep, size: 52, pointer: pointer)
            VStack(alignment: .leading, spacing: 2) {
                Text("Nothing to do").font(.system(size: 14, weight: .semibold))
                Text("All my parts are off. Switch one on in Settings.").font(.system(size: 11)).foregroundStyle(PanelLook.quiet)
            }
            Spacer(minLength: 0)
        }
        .panelCard()
    }

    private var footer: some View {
        HStack {
            Button(action: settings) {
                HStack(spacing: 6) {
                    Image(systemName: "gearshape")
                    Text("Settings")
                    Text("⌘,").opacity(0.7)
                }
            }
            .keyboardShortcut(",")
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .help("Quit Bellboy. Your Mac sleeps as usual again.")
        }
        .buttonStyle(PanelQuietButtonStyle())
        .padding(.horizontal, 4)
    }
}

private struct TileButton: View {
    let tile: PanelTile
    let close: @MainActor () -> Void

    var body: some View {
        Button { close(); tile.perform() } label: {
            HStack(spacing: 6) {
                Image(systemName: tile.symbol).font(.system(size: 12, weight: .medium)).frame(width: 15)
                Text(tile.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 13, maxHeight: 13)
            .panelCard(padding: 9)
        }
        .buttonStyle(PanelSurfaceButtonStyle())
        .help(tile.shortcut.map { "\(tile.title), or press \($0.display)" } ?? tile.title)
        .accessibilityLabel(tile.title)
    }
}

/// The bellboy on his card: asleep on his feet while your Mac may sleep, wide awake and watching the pointer while
/// he keeps it up. He hops when he is called.
private struct PanelBellhop: View {
    let mood: BellboyMood
    let size: CGFloat
    let pointer: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hops = 0
    @State private var middle = CGPoint.zero

    var body: some View {
        Bellhop(gaze: gaze, asleep: mood == .asleep, hop: hops, size: size, still: reduceMotion)
            // He is narrower than the square he is drawn in, so let him stand at the card's edge.
            .padding(.horizontal, -size * 0.16)
            .padding(.vertical, -size * 0.04)
            .onGeometryChange(for: CGPoint.self) { space in
                let frame = space.frame(in: .named("panel"))
                return CGPoint(x: frame.midX, y: frame.midY)
            } action: { middle = $0 }
            .onChange(of: mood) { if mood == .awake { hops += 1 } }
    }

    private var gaze: CGSize {
        guard let pointer, !reduceMotion else { return .zero }
        return CGSize(width: (pointer.x - middle.x) / 110, height: (pointer.y - middle.y) / 110)
    }
}

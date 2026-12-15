import AppKit
import BellboyCore

/// The menu that opens from the icon: one section per part that is on, then Settings.
/// It is a real macOS menu, so it gets the system's glass, highlight, animation and keyboard handling for free.
final class BellboyMenu: NSObject, NSMenuDelegate {
    let menu = NSMenu()
    var onOpen: () -> Void = {}
    var onClose: () -> Void = {}
    private(set) var isOpen = false

    private let modules: () -> [any BellboyModule]
    private let openSettings: () -> Void
    private var shown: [any BellboyModule] = []
    private var ticker: Timer?

    init(modules: @escaping () -> [any BellboyModule], openSettings: @escaping () -> Void) {
        self.modules = modules
        self.openSettings = openSettings
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        menu.minimumWidth = 300
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        shown = modules()
        for module in shown {
            let items = module.menuItems()
            guard !items.isEmpty else { continue }
            if !menu.items.isEmpty { menu.addItem(.separator()) }
            items.forEach(menu.addItem)
        }
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        menu.addItem(NSMenuItem("Bellboy Settings…", symbol: "gearshape", shortcut: Shortcut(keyCode: 43, modifiers: NSEvent.ModifierFlags.command.rawValue, label: ","), target: self, action: #selector(showSettings)))
    }

    func menuWillOpen(_ menu: NSMenu) {
        isOpen = true
        // Keeps "Until 22:53", the switches and the sliders true while the menu stays open.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.shown.forEach { $0.refreshMenu() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        onOpen()
    }

    func menuDidClose(_ menu: NSMenu) {
        isOpen = false
        ticker?.invalidate()
        ticker = nil
        onClose()
    }

    @objc private func showSettings() { openSettings() }
}

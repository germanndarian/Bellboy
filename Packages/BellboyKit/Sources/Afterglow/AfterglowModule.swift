import AppKit
import SwiftUI
import BellboyCore

/// Afterglow: brightness, scenes and more for every screen.
public final class AfterglowModule: NSObject, BellboyModule {
    public let info = ModuleInfo(
        id: "afterglow", name: "Afterglow", role: "Displays",
        summary: "Brightness for every screen, including monitors, with scenes, resolution and the brightness keys.",
        tagline: "Brightness for every screen",
        symbol: "sun.horizon.fill", color: .orange
    )
    let settings: AfterglowSettings
    let displays: DisplayController
    private var sliders: [(MenuSliderRow, CGDirectDisplayID, SliderKind)] = []
    private var scenes: [DisplayScene: NSMenuItem] = [:]

    enum SliderKind { case brightness, contrast, volume }

    public init(context: ModuleContext) {
        settings = AfterglowSettings(defaults: context.defaults)
        displays = DisplayController(preferences: settings)
    }

    public var actions: [ModuleAction] { [] }

    private var started = false
    public func start() {
        guard !started else { return }
        started = true
        displays.start()
    }
    public func stop() { displays.stop() }

    public func settingsPage() -> AnyView { AnyView(AfterglowPage(settings: settings, displays: displays)) }

    // MARK: Menu

    public func menuItems() -> [NSMenuItem] {
        displays.refreshLevels()
        sliders = []
        scenes = [:]
        guard !displays.items.isEmpty else { return [] }
        var items: [NSMenuItem] = [.sectionHeader(title: displays.items.count == 1 ? "Display" : "Displays")]
        for display in displays.items {
            items.append(slider(.text(display.name), "\(display.name) brightness", display.id, .brightness))
            if settings.showContrast, display.contrast != nil { items.append(slider(.symbol("circle.lefthalf.filled"), "\(display.name) contrast", display.id, .contrast)) }
            if settings.showVolume, display.volume != nil { items.append(slider(.symbol("speaker.wave.2.fill"), "\(display.name) volume", display.id, .volume)) }
        }
        items.append(scenePalette())
        if let resolution = modeItem("Resolution", symbol: "rectangle.expand.diagonal", list: DisplayModes.sizes, title: \.sizeTitle) { items.append(resolution) }
        if let refresh = modeItem("Refresh Rate", symbol: "gauge.with.needle", list: DisplayModes.refreshRates, title: \.refreshTitle) { items.append(refresh) }
        refreshMenu()
        return items
    }

    public func refreshMenu() {
        for (row, id, kind) in sliders {
            guard let display = displays.items.first(where: { $0.id == id }) else { continue }
            switch kind {
            case .brightness: row.update(display.level)
            case .contrast: row.update(display.contrast ?? 0)
            case .volume: row.update(display.volume ?? 0)
            }
        }
        for (scene, item) in scenes { item.state = displays.isCurrent(scene) ? .on : .off }
    }

    private func slider(_ label: MenuSliderRow.Label, _ name: String, _ id: CGDirectDisplayID, _ kind: SliderKind) -> NSMenuItem {
        let row = MenuSliderRow(label: label, accessibilityLabel: name)
        row.onChange = { [weak self] value in
            guard let self else { return }
            switch kind {
            case .brightness: displays.slide(id, to: value)
            case .contrast: displays.setContrast(value, for: id)
            case .volume: displays.setVolume(value, for: id)
            }
            refreshMenu()
        }
        sliders.append((row, id, kind))
        let item = NSMenuItem()
        item.view = row
        return item
    }

    /// Day, Evening and Night as one row of symbols, the way Finder shows its tag colours.
    private func scenePalette() -> NSMenuItem {
        let palette = NSMenu()
        palette.presentationStyle = .palette
        palette.selectionMode = .selectOne
        for scene in DisplayScene.allCases {
            let item = NSMenuItem(scene.title, target: self, action: #selector(pickScene))
            item.representedObject = scene.rawValue
            item.image = NSImage(systemSymbolName: scene.symbol, accessibilityDescription: scene.title)
            item.toolTip = scene.title
            palette.addItem(item)
            scenes[scene] = item
        }
        let holder = NSMenuItem("Brightness", target: nil, action: nil)
        holder.submenu = palette
        return holder
    }

    /// A Resolution or Refresh Rate submenu, with one section per display when there are several.
    private func modeItem(_ title: String, symbol: String, list: (CGDirectDisplayID) -> [DisplayModeChoice], title text: KeyPath<DisplayModeChoice, String>) -> NSMenuItem? {
        let submenu = NSMenu()
        for display in displays.items {
            let choices = list(display.id)
            guard !choices.isEmpty else { continue }
            if displays.items.count > 1 { submenu.addItem(.sectionHeader(title: display.name)) }
            let current = DisplayModes.current(display.id)
            for choice in choices {
                let entry = NSMenuItem(choice[keyPath: text], target: self, action: #selector(pickMode))
                entry.representedObject = ModeChoice(display: display.id, choice: choice)
                entry.state = choice == current ? .on : .off
                submenu.addItem(entry)
            }
        }
        guard !submenu.items.isEmpty else { return nil }
        let item = NSMenuItem(title, symbol: symbol, target: nil, action: nil)
        item.submenu = submenu
        return item
    }

    @objc private func pickScene(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let scene = DisplayScene(rawValue: raw) else { return }
        displays.apply(scene)
        refreshMenu()
    }

    @objc private func pickMode(_ sender: NSMenuItem) {
        guard let pick = sender.representedObject as? ModeChoice else { return }
        DisplayModes.use(pick.choice, on: pick.display)
    }

    // MARK: Check

    public func diagnostics() -> [String] {
        var lines: [String] = []
        let screens = NSScreen.screens.compactMap { screen in screen.displayID.map { ($0, screen.localizedName) } }.filter { !Mac.isBellboyScreen($0.0) }
        let lines_ = DDC.lines(for: screens.map(\.0).filter { !AppleBrightness.controls($0) })
        for (id, name) in screens {
            if AppleBrightness.controls(id) {
                lines.append("Display:  \(name), Apple brightness at \(AppleBrightness.read(id).map { "\(Int(($0 * 100).rounded()))%" } ?? "unknown")")
            } else if let line = lines_[id] {
                let reading = line.read(DDC.brightness)
                lines.append("Display:  \(name), control line found, \(reading.map { "brightness \($0.current) of \($0.max)" } ?? "but the monitor doesn't answer, so Afterglow darkens the picture")")
            } else {
                lines.append("Display:  \(name), no control line, so Afterglow darkens the picture")
            }
            let sizes = DisplayModes.sizes(id).map(\.sizeTitle).joined(separator: ", ")
            let rates = DisplayModes.refreshRates(id).map(\.refreshTitle).joined(separator: ", ")
            lines.append("Modes:    \(name): \(DisplayModes.current(id).map { "now \($0.sizeTitle) at \($0.refreshTitle)" } ?? "unknown"); sizes \(sizes); rates \(rates.isEmpty ? "only one" : rates)")
        }
        let zone = TimeZone.current.identifier
        let place = Sun.place(for: zone)
        let time: (Date?) -> String = { $0?.formatted(date: .omitted, time: .shortened) ?? "unknown" }
        lines.append("Sun:      rises \(time(place.flatMap { Sun.sunrise(on: .now, at: $0) })), sets \(time(place.flatMap { Sun.sunset(on: .now, at: $0) })) (\(zone))")
        return lines
    }
}

/// What a Resolution or Refresh Rate item carries.
private final class ModeChoice: NSObject {
    let display: CGDirectDisplayID
    let choice: DisplayModeChoice
    init(display: CGDirectDisplayID, choice: DisplayModeChoice) {
        self.display = display
        self.choice = choice
    }
}

extension DisplayScene {
    var symbol: String {
        switch self {
        case .day: "sun.max"
        case .evening: "sunset"
        case .night: "moon"
        }
    }
}

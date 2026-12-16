import SwiftUI
import BellboyCore

/// Afterglow in the panel: one bar per screen, the three scenes, and the resolution behind a small menu.
struct DisplaysCard: View {
    let settings: AfterglowSettings
    let displays: DisplayController

    var body: some View {
        // While nothing is connected (a closed lid, or right after Bellboy opens) there is nothing to set.
        if !displays.items.isEmpty {
            VStack(spacing: PanelLook.gap) {
                PanelHeading(displays.items.count == 1 ? "Display" : "Displays") { modes }
                ForEach(displays.items) { display in
                    PanelSlider(display.name, symbol: "sun.max.fill", value: display.level, accessibilityName: "\(display.name) brightness") {
                        displays.slide(display.id, to: $0)
                    }
                    if settings.showContrast, let contrast = display.contrast {
                        PanelSlider("Contrast", symbol: "circle.lefthalf.filled", value: contrast, accessibilityName: "\(display.name) contrast") {
                            displays.setContrast($0, for: display.id)
                        }
                    }
                    if settings.showVolume, let volume = display.volume {
                        PanelSlider("Volume", symbol: "speaker.wave.2.fill", value: volume, accessibilityName: "\(display.name) volume") {
                            displays.setVolume($0, for: display.id)
                        }
                    }
                }
                PanelChoices(Self.scenes, selected: DisplayScene.allCases.first(where: displays.isCurrent)) { displays.apply($0) }
            }
            .panelCard()
        }
    }

    private static let scenes = DisplayScene.allCases.map { PanelChoice($0, title: $0.title, symbol: $0.symbol) }

    /// Resolution and refresh rate. With several displays, each gets its own submenu.
    @ViewBuilder private var modes: some View {
        let lists = displays.items.map { (display: $0, list: ModeList(of: $0, pretends: displays.pretends)) }.filter { !$0.list.isEmpty }
        if !lists.isEmpty {
            Menu {
                if lists.count == 1 {
                    ModeItems(list: lists[0].list)
                } else {
                    ForEach(lists, id: \.display.id) { entry in Menu(entry.display.name) { ModeItems(list: entry.list) } }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("Resolution")
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                }
            }
            .menuStyle(.button)
            .buttonStyle(PanelQuietButtonStyle())
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(.trailing, -6)
        }
    }
}

/// What one display can be set to, ready for a menu.
private struct ModeList {
    struct Option: Identifiable {
        let id: String
        let title: String
        let isCurrent: Bool
        let use: () -> Void
    }
    var sizes: [Option] = []
    var rates: [Option] = []
    var isEmpty: Bool { sizes.isEmpty && rates.isEmpty }

    init(of display: DisplayItem, pretends: Bool) {
        if pretends {
            sizes = ["2056 × 1329", "1728 × 1117 (Default)", "1496 × 967"].map { title in Option(id: title, title: title, isCurrent: title.hasSuffix(")")) {} }
            rates = ["120 Hz", "60 Hz"].map { title in Option(id: title, title: title, isCurrent: title == "120 Hz") {} }
            return
        }
        let current = DisplayModes.current(display.id)
        func options(_ list: [DisplayModeChoice], _ title: KeyPath<DisplayModeChoice, String>) -> [Option] {
            list.map { choice in
                Option(id: "\(choice.mode.ioDisplayModeID)", title: choice[keyPath: title], isCurrent: choice == current) { DisplayModes.use(choice, on: display.id) }
            }
        }
        sizes = options(DisplayModes.sizes(display.id), \.sizeTitle)
        rates = options(DisplayModes.refreshRates(display.id), \.refreshTitle)
    }
}

private struct ModeItems: View {
    let list: ModeList

    var body: some View {
        if !list.sizes.isEmpty { Section("Resolution") { items(list.sizes) } }
        if !list.rates.isEmpty { Section("Refresh Rate") { items(list.rates) } }
    }

    private func items(_ options: [ModeList.Option]) -> some View {
        ForEach(options) { option in
            // A toggle in a menu is an item with a tick.
            Toggle(option.title, isOn: Binding(get: { option.isCurrent }, set: { _ in option.use() }))
        }
    }
}

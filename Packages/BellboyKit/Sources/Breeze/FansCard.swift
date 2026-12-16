import SwiftUI
import FanControl
import BellboyCore

/// Breeze in the panel: who decides about the fans, how fast they spin and how warm the Mac is.
struct FansCard: View {
    let fans: FanController
    let settings: BreezeSettings
    let openSetup: () -> Void
    @Environment(\.closePanel) private var close

    var body: some View {
        VStack(spacing: PanelLook.gap) {
            PanelHeading("Fans") { details }
            switch fans.setup.state {
            case .ready:
                PanelChoices(modes, selected: fans.mode) { fans.pick($0) }
                if settings.eachFan, fans.fans.count > 1 {
                    ForEach(fans.fans) { bar(fans.name(of: $0.id), fan: $0.id, rpm: $0.rpm) }
                } else {
                    bar("Speed", fan: nil, rpm: fans.fans.map(\.rpm).max())
                }
            case .missing, .outdated:
                // Without the helper Breeze can only look, so offer the one step that changes that.
                Button { close(); openSetup() } label: {
                    Text(fans.setup.state == .missing ? "Set the Fans Yourself…" : "Update the Fan Helper…").frame(maxWidth: .infinity, minHeight: 22)
                }
                .buttonStyle(PanelQuietButtonStyle(filled: true))
            case .checking: EmptyView()
            }
            if let remark = fans.remark {
                Text(remark).font(.system(size: 10)).foregroundStyle(PanelLook.quiet).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .panelCard()
        // The speeds and temperatures stay true while the panel is open.
        .task {
            while !Task.isCancelled {
                fans.look()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// Auto and the presets. Your own curve joins once you made one.
    private var modes: [PanelChoice<FanMode>] {
        let own = settings.isChanged(.mine) || settings.mode == .mine
        return ([.auto, .quiet, .balanced, .cool, .full] + (own ? [.mine] : [])).map { PanelChoice($0, title: $0.short, name: $0.title) }
    }

    /// The bar starts at the slowest speed the fans can do, not at zero.
    private func bar(_ name: String, fan: Int?, rpm: Double?) -> some View {
        let slowest = fans.slowest
        return PanelSlider(name, symbol: "fan.fill", value: min(max((fans.level(of: fan) - slowest) / (1 - slowest), 0), 1),
                           reading: rpm.map(FanController.rpm) ?? "", accessibilityName: fan == nil ? "Fan speed" : "\(name) speed") {
            fans.set(slowest + $0 * (1 - slowest), fan: fan)
        }
    }

    /// A line to read. As plain text macOS would grey it out; a button that does nothing stays readable.
    private func line(_ text: String) -> some View { Button(text) {} }

    /// The temperature that matters, with every fan and sensor behind it.
    private var details: some View {
        Menu {
            Section("Speed") {
                ForEach(fans.fans) { fan in line("\(fans.name(of: fan.id)): \(FanController.rpm(fan.rpm))") }
            }
            Section("Temperature") {
                ForEach([CurveSensor.cpu, .gpu, .battery].filter { $0 != .battery || Mac.hasLid }, id: \.self) { sensor in
                    line("\(sensor.title): \(fans.reading(of: sensor).map(FanController.degrees) ?? "unknown")")
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "thermometer.medium").font(.system(size: 10))
                Text(fans.heat.chip.map(FanController.degrees) ?? "Details").monospacedDigit()
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
            }
        }
        .menuStyle(.button)
        .buttonStyle(PanelQuietButtonStyle())
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.trailing, -6)
        .help("Every fan and temperature")
        .accessibilityLabel("Speeds and temperatures")
    }
}

private extension FanMode {
    /// Short enough to stand next to the others.
    var short: String {
        switch self {
        case .full: "Full"
        case .mine: "Mine"
        default: title
        }
    }
}

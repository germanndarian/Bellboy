import SwiftUI
import BellboyCore

/// One line in the Keep Awake card: where the Mac's power comes from, and whether the battery is being used,
/// filled or left alone. Only to read, so it has nothing to press.
struct BatteryRow: View {
    let pretends: Bool
    @State private var battery: BatteryReading?

    init(pretends: Bool) {
        self.pretends = pretends
        _battery = State(initialValue: Self.now(pretends: pretends))
    }

    var body: some View {
        Group {
            if let battery {
                HStack(spacing: 7) {
                    Image(systemName: BatteryRules.symbol(battery)).font(.system(size: 12)).foregroundStyle(PanelLook.quiet).frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(BatteryRules.title(battery)).font(.system(size: 12)).lineLimit(1)
                        Text(BatteryRules.detail(battery)).font(.system(size: 10)).foregroundStyle(PanelLook.quiet).monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Text("\(battery.percent)%").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(PanelLook.quiet)
                }
                .help(BatteryRules.hint(battery))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Battery at \(battery.percent) percent. \(BatteryRules.title(battery)). \(BatteryRules.detail(battery))")
            }
        }
        // Stays true while the panel is open: plugging in or out shows within a moment.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                let now = Self.now(pretends: pretends)
                if now != battery { battery = now }
            }
        }
    }

    /// A test run shows a made-up battery, so pictures never show this Mac's.
    static func now(pretends: Bool) -> BatteryReading? {
        SleeplessPictures.battery ?? (pretends ? BatteryReading.sample("resting") : SystemBattery.read())
    }
}

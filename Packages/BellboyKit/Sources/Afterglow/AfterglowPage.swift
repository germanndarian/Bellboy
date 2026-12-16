import AppKit
import SwiftUI
import BellboyCore

/// Afterglow's page in Settings.
struct AfterglowPage: View {
    @Bindable var settings: AfterglowSettings
    let displays: DisplayController

    var body: some View {
        Group {
        if !displays.items.isEmpty {
            Section {
                ForEach(displays.items) { item in
                    LabeledContent(item.name) { Text(item.method.explanation).foregroundStyle(.secondary) }
                }
            } header: {
                Text("Connected")
            } footer: {
                Text("Monitors that don't answer over the cable get a darker picture instead of a dimmer backlight. That still saves your eyes, but not power.").foregroundStyle(.secondary)
            }
        }

        Section {
            Toggle("Move all sliders together", isOn: $settings.linkSliders)
            Toggle("Follow the MacBook's brightness", isOn: $settings.followBuiltIn)
            Toggle("Switch to Day at sunrise", isOn: $settings.dayAtSunrise)
            Toggle("Switch to Evening at sunset", isOn: $settings.eveningAtSunset)
            Toggle("Show contrast sliders", isOn: $settings.showContrast)
            Toggle("Show volume sliders", isOn: $settings.showVolume)
        } header: {
            Text("Brightness")
        } footer: {
            Text("Following means that when the MacBook's screen gets brighter or darker, by the keys or by its light sensor, your other displays change by the same amount. \(sunsetNote) Contrast and volume only show for monitors that offer them.").foregroundStyle(.secondary)
        }

        Section {
            Toggle("Use the brightness keys for external displays", isOn: Binding(get: { settings.brightnessKeys }, set: { on in
                settings.brightnessKeys = on
                if on { displays.askForKeyAccess() }
            }))
            if settings.brightnessKeys {
                Picker("The keys change", selection: $settings.keyTarget) {
                    ForEach(KeyTarget.allCases) { Text($0.title).tag($0) }
                }
                if !displays.keysWork {
                    LabeledContent("Bellboy needs Accessibility access to see the keys.") {
                        Button("Open Settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systemsettings:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                    }
                }
            }
        } header: {
            Text("Brightness keys")
        } footer: {
            Text("The MacBook's own screen keeps working as usual. Hold Option and Shift for smaller steps.").foregroundStyle(.secondary)
        }

        Section {
            ForEach(DisplayScene.allCases) { scene in
                LabeledContent {
                    HStack {
                        Text(levels(of: scene)).foregroundStyle(.secondary).monospacedDigit()
                        Button("Use Current") { displays.saveCurrentLevels(as: scene) }
                            .disabled(displays.items.isEmpty || displays.isCurrent(scene))
                    }
                } label: {
                    Label(scene.title, systemImage: scene.symbol)
                }
            }
        } header: {
            Text("Scenes")
        } footer: {
            Text("Set the sliders the way you like them, then press Use Current to keep that as the scene.").foregroundStyle(.secondary)
        }
        }
    }

    private var sunsetNote: String {
        if let sample = AfterglowPictures.sunTimes {
            return "Today the sun rises at \(sample.sunrise) and sets at \(sample.sunset) where you are, worked out from your time zone."
        }
        guard let place = Sun.place(for: TimeZone.current.identifier), let sunrise = Sun.sunrise(on: .now, at: place),
              let sunset = Sun.sunset(on: .now, at: place) else { return "" }
        let time: (Date) -> String = { $0.formatted(date: .omitted, time: .shortened) }
        return "Today the sun rises at \(time(sunrise)) and sets at \(time(sunset)) where you are, worked out from your time zone."
    }

    private func levels(of scene: DisplayScene) -> String {
        displays.items.map { "\(Int((displays.level(of: scene, for: $0) * 100).rounded()))%" }.joined(separator: " · ")
    }
}

extension BrightnessMethod {
    var explanation: String {
        switch self {
        case .apple: "Brightness like the keyboard keys"
        case .monitor: "Backlight over the cable"
        case .picture: "Darker picture"
        }
    }
}

/// For pictures of Settings, like the README's: made-up sunrise and sunset times instead of today's where
/// this Mac is, so a picture never shows roughly where the person who made it lives.
public nonisolated enum AfterglowPictures {
    /// Two made-up displays, with ids no real one has.
    static let displays = [
        DisplayItem(id: 0xB0001, key: "sample-1", name: "MacBook", level: 0.62, method: .apple),
        DisplayItem(id: 0xB0002, key: "sample-2", name: "Studio Display", level: 0.45, method: .apple),
    ]

    nonisolated(unsafe) public static var sunTimes: (sunrise: String, sunset: String)?
}

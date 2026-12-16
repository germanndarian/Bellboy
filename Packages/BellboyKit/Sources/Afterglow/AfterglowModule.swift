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
    private let surroundings: Surroundings
    private var watchingScene: Task<Void, Never>?

    public init(context: ModuleContext) {
        settings = AfterglowSettings(defaults: context.defaults)
        if context.pretends {
            displays = DisplayController(preferences: settings, sample: AfterglowPictures.displays)
            displays.saveCurrentLevels(as: .evening)
        } else {
            displays = DisplayController(preferences: settings)
        }
        surroundings = context.surroundings
    }

    public var actions: [ModuleAction] { [] }

    private var started = false
    public func start() {
        guard !started else { return }
        started = true
        displays.start()
        // Lets the other parts know when it's night, for Breeze's quiet fans.
        watchingScene = Task { [weak self, settings] in
            for await scene in Observations({ settings.lastScene }) {
                guard let self, started else { return }
                surroundings.isNight = scene == DisplayScene.night.rawValue
            }
        }
    }
    public func stop() {
        started = false
        watchingScene?.cancel()
        watchingScene = nil
        surroundings.isNight = false
        displays.stop()
    }

    public func settingsPage() -> AnyView { AnyView(AfterglowPage(settings: settings, displays: displays)) }

    // MARK: Panel

    public func panelWillOpen() { displays.refreshLevels() }
    public func panelCard() -> AnyView? { AnyView(DisplaysCard(settings: settings, displays: displays)) }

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

extension DisplayScene {
    var symbol: String {
        switch self {
        case .day: "sun.max"
        case .evening: "sunset"
        case .night: "moon"
        }
    }
}

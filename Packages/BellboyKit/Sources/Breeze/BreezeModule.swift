import AppKit
import SwiftUI
import FanControl
import BellboyCore

/// Breeze: shows how fast the fans spin and how warm the Mac is, and sets the fans.
public final class BreezeModule: NSObject, BellboyModule {
    public let info = ModuleInfo(
        id: "breeze", name: "Breeze", role: "Fans",
        summary: "Shows how fast your fans spin and how warm your Mac is, and sets them the way you like.",
        tagline: "See your fans and set them yourself",
        symbol: "fan.fill", color: .mint
    )
    let settings: BreezeSettings
    let fans: FanController
    private let openSetup: (String) -> Void

    /// Whether this Mac has fans at all. A MacBook Air doesn't, so Breeze isn't there either.
    public static let isAvailable = SMC().map { Fans($0).count > 0 } ?? false

    public init(context: ModuleContext) {
        settings = BreezeSettings(defaults: context.defaults)
        openSetup = context.openSetup
        if let sample = BreezePictures.sample {
            settings.mode = .balanced
            fans = FanController(settings: settings, fans: sample.fans, heat: sample.heat)
        } else {
            fans = FanController(settings: settings, surroundings: context.surroundings, defaults: context.defaults)
        }
        super.init()
        fans.setup.comeBack = context.returnFocus
    }

    // MARK: For the Bellboy app

    /// What to write next to the menu bar icon. Read inside an observation.
    public var menuBarText: String? {
        switch settings.menuBar {
        case .speed: fans.fans.map(\.rpm).max().map(FanController.rpm)
        case .temperature: fans.heat.chip.map(FanController.degrees)
        case .nothing, .fan: nil
        }
    }

    /// How fast a small fan next to the icon should spin, from 0 (still) to 1. Nil for no fan.
    public var menuBarFan: Double? {
        guard settings.menuBar == .fan else { return nil }
        // In steps, so the icon isn't drawn anew for every few turns.
        return ((fans.fans.map(\.share).max() ?? 0) * 10).rounded() / 10
    }

    /// "auto", "max" or a preset's name, from a link.
    public func set(_ name: String) {
        guard let mode = FanMode(link: name) else { return }
        fans.pick(mode)
    }

    public var actions: [ModuleAction] {
        [ModuleAction(id: "fansFull", title: "Fans at full speed on or off", shortcut: { [settings] in settings.fullShortcut }) { [weak self] in self?.toggleFull() }]
    }

    private func toggleFull() {
        // Nothing would happen without the helper, so offer to set it up instead.
        guard fans.canSet || fans.setup.state == .checking else { return openSetup(info.id) }
        fans.toggleFull()
    }

    public func start() { fans.start() }
    public func stop() { fans.stop() }

    public func settingsPage() -> AnyView { AnyView(BreezePage(settings: settings, fans: fans)) }

    public func setupSteps() -> [SetupStep] {
        guard Self.isAvailable else { return [] }
        if BreezePictures.sample == nil { fans.setup.check() }
        return [
            SetupStep(
                id: "breeze.helper", title: "Let me set the fans",
                explanation: "macOS only lets an admin do that, so I ask for your Mac's password once. Skip it and I just show you how fast they spin.",
                summary: "Quiet or cool. I ask for your Mac's password once.",
                symbol: "fan", doneSymbol: "fan.fill", color: info.color, button: "Allow with Password",
                note: "If I ever quit, macOS takes the fans back.",
                isDone: { [fans] in BreezePictures.sample == nil && fans.setup.state == .ready },
                perform: { [fans] in fans.setup.install() }
            ),
        ]
    }

    // MARK: Panel

    public func panelWillOpen() { fans.look() }
    public func panelCard() -> AnyView? { AnyView(FansCard(fans: fans, settings: settings, openSetup: { [openSetup, info] in openSetup(info.id) })) }

    // MARK: Check

    public func diagnostics() -> [String] {
        guard let smc = SMC() else { return ["Fans:     this Mac doesn't say"] }
        let hardware = Fans(smc), heat = SensorKeys.find(with: smc).read(with: smc)
        let degrees: (Double?) -> String = { $0.map(FanController.degrees) ?? "unknown" }
        let helper = switch FanHelper.status() {
        case .ready: "set up"
        case .missing: "not set up, so Breeze only shows the speeds"
        case .outdated: "from another version of Bellboy"
        }
        return hardware.readAll().map {
            "Fan \($0.id + 1):    \(FanController.rpm($0.rpm)), from \(Int($0.minimum)) to \(Int($0.maximum)) rpm, \($0.isHeld ? "held at a speed" : "run by macOS")"
        } + [
            "Heat:     CPU \(degrees(heat.cpu)), GPU \(degrees(heat.gpu)), battery \(degrees(heat.battery))",
            "Helper:   \(helper)\(hardware.canBeHeld ? "" : " (these fans can't be set)")",
        ]
    }
}

/// For pictures of Bellboy, like the README's: made-up fans and temperatures instead of this Mac's.
public nonisolated enum BreezePictures {
    nonisolated(unsafe) static var sample: (fans: [FanReading], heat: Temperatures)?

    public static func useSample() {
        sample = ([FanReading(id: 0, rpm: 3480, minimum: 2000, maximum: 8400, isHeld: true), FanReading(id: 1, rpm: 3760, minimum: 2000, maximum: 9072, isHeld: true)],
                  Temperatures(cpu: 73, gpu: 64, battery: 31))
    }
}

import AppKit
import SwiftUI
import FanControl
import BellboyCore

/// Breeze's page in Settings.
struct BreezePage: View {
    @Bindable var settings: BreezeSettings
    let fans: FanController

    var body: some View {
        Group {
            now
            speed
            byItself
            Section {
                Picker("Next to Bellboy's icon", selection: $settings.menuBar) {
                    ForEach(MenuBarReadout.allCases) { Text($0.title).tag($0) }
                }
            } header: {
                Text("In the menu bar")
            }
            Section {
                LabeledContent("Full speed on or off") { ShortcutField(label: "Full speed", shortcut: $settings.fullShortcut) }
            } header: {
                Text("Shortcut")
            } footer: {
                Text("Works in every app. Press it again to go back to what the fans did before.").foregroundStyle(.secondary)
            }
            permission
        }
        .background(LiveWhileVisible { fans.look() })
    }

    // MARK: Right now

    private var now: some View {
        Section {
            ForEach(fans.fans) { fan in
                LabeledContent {
                    HStack(spacing: 12) {
                        SpeedBar(fan: fan).frame(width: 150)
                        Text(fan.rpm < 1 ? "off" : "\(FanController.rpm(fan.rpm)) · \(FanController.percent(fan.share))")
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .frame(width: 118, alignment: .trailing)
                    }
                } label: {
                    Text(fans.name(of: fan.id))
                    Text("From \(FanController.count(fan.minimum)) to \(FanController.rpm(fan.maximum))")
                }
            }
            LabeledContent("Temperature") {
                HStack(spacing: 18) {
                    heat("CPU", fans.heat.cpu)
                    heat("GPU", fans.heat.gpu)
                    if Mac.hasLid { heat("Battery", fans.heat.battery) }
                }
            }
        } header: {
            Text("Right now")
        } footer: {
            Text("The hottest spot of each. Macs with Apple silicon often keep their fans off until they get warm.").foregroundStyle(.secondary)
        }
    }

    private func heat(_ name: String, _ value: Double?) -> some View {
        HStack(spacing: 5) {
            Text(name).foregroundStyle(.secondary)
            Text(value.map(FanController.degrees) ?? "–").monospacedDigit().foregroundStyle(.primary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Speed

    @ViewBuilder private var speed: some View {
        switch fans.setup.state {
        case .checking:
            EmptyView()
        case .missing, .outdated:
            Section {
                LabeledContent {
                    Button(fans.setup.state == .missing ? "Set Up…" : "Update…") { fans.setup.install() }
                } label: {
                    Text(fans.setup.state == .missing ? "Set the fans yourself" : "Bellboy's fan helper needs an update")
                    Text("Asks for your Mac's password once")
                }
                if fans.isLeftHeld {
                    Label("The fans are still held at a speed. Set this up again and Breeze gives them back to macOS.", systemImage: "exclamationmark.triangle")
                }
                problem
            } header: {
                Text("Speed")
            } footer: {
                Text(helperNote).foregroundStyle(.secondary)
            }
        case .ready:
            Section {
                Picker("The fans follow", selection: Binding(get: { settings.mode }, set: { fans.pick($0) })) {
                    Text("Auto, as macOS likes").tag(FanMode.auto)
                    Divider()
                    ForEach([FanMode.quiet, .balanced, .cool, .full]) { Text($0.title).tag($0) }
                    Divider()
                    ForEach([FanMode.mine, .byHand]) { Text($0.title).tag($0) }
                }
                if let note {
                    Label(note, systemImage: fans.because == nil ? "exclamationmark.triangle" : "sparkles").foregroundStyle(.secondary)
                }
                if settings.mode == .byHand {
                    byHand
                } else if let curve = settings.curve(of: settings.mode) {
                    editor(curve)
                }
            } header: {
                Text("Speed")
            } footer: {
                Text(explanation).foregroundStyle(.secondary)
            }
        }
    }

    /// Why the fans do something else than what you picked.
    private var note: String? {
        switch fans.state {
        case .hot: "Your Mac got too hot for this, so macOS runs the fans until it cools down."
        case .blind: "Breeze can't read this Mac's temperature, so it only offers full speed."
        case .refused: "macOS didn't let go of the fans. Pick something again to try once more."
        case .stuck: "macOS didn't take the fans back yet, so they run at full speed until it does."
        case .auto, .holding: fans.because.map { "\(fans.mode.title) right now: \($0.reason)." }
        }
    }

    private var explanation: String {
        switch settings.mode {
        case .auto: "macOS decides, as if Breeze weren't there."
        case .full: "As fast as they go, until you pick something else."
        case .byHand: "The fans keep this speed whatever the temperature. At \(Int(FanKeeper<SMC>.limit))° macOS takes over until your Mac has cooled down."
        case .quiet, .balanced, .cool, .mine: "Drag the dots to change it. Left of the first dot macOS decides, and usually keeps the fans off. At \(Int(FanKeeper<SMC>.limit))° macOS takes over, unless the fans already run at full speed."
        }
    }

    @ViewBuilder private var byHand: some View {
        if fans.fans.count > 1 {
            Toggle("Set each fan by itself", isOn: $settings.eachFan)
        }
        if settings.eachFan, fans.fans.count > 1 {
            ForEach(fans.fans) { slider(fans.name(of: $0.id), fan: $0) }
        } else if let first = fans.fans.first {
            slider(fans.fans.count > 1 ? "All fans" : "Speed", fan: first, all: true)
        }
    }

    private func slider(_ name: String, fan: FanReading, all: Bool = false) -> some View {
        let share = settings.byHand(fan.id)
        return LabeledContent(name) {
            HStack(spacing: 12) {
                SwiftUI.Slider(value: Binding(get: { max(share, fans.slowest) }, set: { fans.set($0, fan: all ? nil : fan.id) }), in: fans.slowest...1)
                    .labelsHidden()
                    .frame(width: 220)
                    .accessibilityLabel(name)
                Text(all ? FanController.percent(max(share, fans.slowest)) : FanController.rpm(fan.speed(for: share)))
                    .monospacedDigit()
                    .frame(width: 76, alignment: .trailing)
            }
        }
    }

    @ViewBuilder private func editor(_ curve: FanCurve) -> some View {
        CurveEditor(curve: curve, slowest: fans.slowest, heat: fans.reading(of: curve.sensor),
                    speed: fans.fans.map(\.share).max()) { settings.set($0, for: settings.mode) }
            .frame(height: 200)
            .padding(.vertical, 6)
        HStack {
            Picker("Temperature of", selection: Binding(get: { curve.sensor }, set: { sensor in
                var changed = curve
                changed.follow(sensor)
                settings.set(changed, for: settings.mode)
            })) {
                ForEach(CurveSensor.allCases.filter { $0 != .battery || Mac.hasLid }) { Text($0.title).tag($0) }
            }
            if settings.isChanged(settings.mode) {
                Button("Reset") { settings.set(nil, for: settings.mode) }
            }
        }
    }

    // MARK: By itself

    @ViewBuilder private var byItself: some View {
        if fans.canSet {
            Section {
                Toggle("Cool while Xcode is building", isOn: $settings.coolWhileBuilding)
                if Mac.hasLid { Toggle("Cool while the lid is closed and the Mac stays awake", isOn: $settings.coolWithLidClosed) }
                Toggle("Quiet while Afterglow is on Night", isOn: $settings.quietAtNight)
            } header: {
                Text("Change by itself")
            } footer: {
                Text("Cooling wins over quiet, and Full Speed always stays. If you pick something else while one of these is going on, that counts until it ends.").foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Permission

    @ViewBuilder private var permission: some View {
        if fans.canSet {
            Section {
                LabeledContent("Setting the fans") {
                    HStack {
                        Label("Set up", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        Button("Remove…") {
                            fans.pick(.auto)
                            fans.setup.remove()
                        }
                    }
                }
                problem
            } header: {
                Text("Permission")
            } footer: {
                Text(helperNote).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var problem: some View {
        if let problem = fans.setup.problem { Text(problem).foregroundStyle(.red) }
    }

    private var helperNote: String {
        "macOS only lets an admin set the fans. Set Up puts a tiny helper in \(FanHelper.folder) that can do this one thing: keep each fan at a speed within its own range, or give it back to macOS. It gives the fans back by itself when Bellboy quits, crashes or stops answering, and when your Mac gets too hot."
    }
}

/// How fast a fan spins, as a bar up to its top speed.
private struct SpeedBar: View {
    let fan: FanReading

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(Color.mint.gradient).frame(width: fan.rpm < 1 ? 0 : max(space.size.width * fan.share, 6))
            }
        }
        .frame(height: 6)
        .animation(.smooth(duration: 0.6), value: fan.share)
        .accessibilityHidden(true)
    }
}

/// Calls `look` once a second while the window it is in can be seen, and not at all otherwise.
private struct LiveWhileVisible: NSViewRepresentable {
    let look: () -> Void

    final class Eye: NSView {
        var look: () -> Void = {}
        private var timer: Timer?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            timer?.invalidate()
            timer = nil
            guard window != nil else { return }
            look()
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window, window.isVisible, window.occlusionState.contains(.visible) else { return }
                    self.look()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    func makeNSView(context: Context) -> Eye { Eye() }
    func updateNSView(_ eye: Eye, context: Context) { eye.look = look }
}

import AppKit
import SwiftUI
import BellboyCore

/// Sleepless in the panel: the bellboy, what he is doing right now, and every way to ask him for more.
struct AwakeCard: View {
    let awake: AwakeController
    @Bindable var settings: SleeplessSettings
    /// Read once each time the panel opens.
    @State private var openApps = Self.appsNow
    @State private var hasLid = SystemPower.current().battery != nil
    /// The clock row for "Until a Time…" is showing.
    @State private var picksTime = false
    @State private var time = AwakeRules.roundedUp(.now.addingTimeInterval(2 * 3600))
    @Environment(\.bellboyFigure) private var figure
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOn: Binding<Bool> { Binding(get: { awake.isOn }, set: { awake.setOn($0) }) }

    var body: some View {
        VStack(spacing: 8) {
            status
            PanelChoices(Self.lengths, selected: length, tint: PanelLook.red) { pick in
                picksTime = false
                awake.setLength(pick)
            } trailing: { more }
            if picksTime { clock.transition(.opacity) }
            if hasLid {
                Rectangle().fill(.primary.opacity(0.08)).frame(height: 1)
                lid
                if settings.showBattery { BatteryRow(pretends: awake.pretends) }
            }
        }
        .panelCard()
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.86), value: picksTime)
    }

    // MARK: What he is doing

    private var status: some View {
        HStack(spacing: 8) {
            figure(awake.isOn ? .awake : .asleep, 52)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .contentTransition(.opacity)
                // Counts down by itself while the panel stays open.
                TimelineView(.periodic(from: .now, by: 5)) { now in
                    Text(detail(now.date)).font(.system(size: 11)).foregroundStyle(PanelLook.quiet).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            Toggle("Keep Awake", isOn: isOn).toggleStyle(PanelSwitchStyle(tint: PanelLook.red))
        }
        // The whole top of the card is the switch, not just its small knob.
        .contentShape(.rect)
        .onTapGesture { awake.setOn(!awake.isOn) }
    }

    private var title: String {
        guard awake.isOn else { return "Keep Awake" }
        if let time = SleeplessPictures.until { return "Awake until " + time }
        return awake.end.map { "Awake until " + $0.formatted(date: .omitted, time: .shortened) } ?? "Awake"
    }

    private func detail(_ now: Date) -> String {
        if let end = awake.end, !awake.isPaused { return AwakeRules.timeLeft(to: end, now: now) }
        return awake.status
    }

    // MARK: For how long

    private static let lengths: [PanelChoice<AwakeLength>] = AwakeLength.allCases.compactMap { length in
        length.short.map { PanelChoice(length, title: $0, name: length.menuTitle, symbol: length == .noLimit ? "infinity" : nil) }
    }

    /// The length that is running, or nil when something else keeps the Mac awake.
    private var length: AwakeLength? {
        if case .length(let length) = awake.sessionKind { length } else { nil }
    }

    /// True while a choice from the menu at the end is running.
    private var runsFromMenu: Bool {
        switch awake.sessionKind {
        case .until, .app, .length(.whileClaudeWorks): true
        default: false
        }
    }

    private var more: some View {
        Menu {
            if awake.end != nil {
                Button("Add 15 Minutes", systemImage: "plus") { awake.addTime(15 * 60) }
                Button("Add 1 Hour", systemImage: "plus") { awake.addTime(3600) }
                Divider()
            }
            Button("Until a Time…", systemImage: "clock") { picksTime = true }
            Menu("While an App Is Open", systemImage: "macwindow") {
                ForEach(openApps, id: \.processIdentifier) { app in
                    Button { awake.keepAwake(whileOpen: app) } label: {
                        Label { Text(app.localizedName ?? "App") } icon: { if let icon = Self.small(app.icon) { Image(nsImage: icon) } }
                    }
                }
            }
            Button(AwakeLength.whileClaudeWorks.menuTitle, systemImage: "sparkle") { awake.setLength(.whileClaudeWorks) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(runsFromMenu ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(0.8)))
                .frame(maxWidth: .infinity, minHeight: 21)
                .background { if runsFromMenu { PanelPill(tint: PanelLook.red) } }
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(PanelSurfaceButtonStyle(radius: 13))
        .menuIndicator(.hidden)
        .help("More ways to keep your Mac awake")
        .accessibilityLabel("More ways to keep your Mac awake")
    }

    private var clock: some View {
        HStack(spacing: 4) {
            Text("Until").font(.system(size: 12, weight: .medium))
            DatePicker("Until", selection: $time, displayedComponents: .hourAndMinute)
                .labelsHidden().datePickerStyle(.stepperField).controlSize(.small)
            Spacer(minLength: 2)
            Button("Cancel") { picksTime = false }.buttonStyle(PanelQuietButtonStyle())
            Button("Keep Awake") {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
                // A time that has already passed today means tomorrow.
                awake.keepAwake(until: AwakeRules.next(hour: parts.hour ?? 0, minute: parts.minute ?? 0, after: .now))
                picksTime = false
            }
            .buttonStyle(PanelQuietButtonStyle(filled: true))
            .keyboardShortcut(.defaultAction)
        }
    }

    // MARK: The lid

    private var lid: some View {
        HStack(spacing: 7) {
            Image(systemName: "laptopcomputer").font(.system(size: 12)).foregroundStyle(PanelLook.quiet).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text("Also with the lid closed").font(.system(size: 12))
                if let note = awake.lidNote {
                    Text(note).font(.system(size: 10)).foregroundStyle(PanelLook.quiet).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            Toggle("Also with the lid closed", isOn: lidToo)
                // Red only while he really keeps the Mac awake. Until then this is just a wish.
                .toggleStyle(PanelSwitchStyle(tint: awake.isOn ? PanelLook.red : PanelLook.quiet.opacity(0.6), small: true))
        }
        .contentShape(.rect)
        .onTapGesture { lidToo.wrappedValue.toggle() }
    }

    private var lidToo: Binding<Bool> {
        Binding(get: { settings.lidToo }, set: { on in
            settings.lidToo = on
            awake.update()
        })
    }

    // MARK: Apps

    /// Open apps with a window or Dock icon, by name.
    private static var appsNow: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
    }

    private static func small(_ icon: NSImage?) -> NSImage? {
        guard let copy = icon?.copy() as? NSImage else { return nil }
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }
}

/// For pictures of Bellboy, like the README's: the time to show instead of the real one.
public nonisolated enum SleeplessPictures {
    nonisolated(unsafe) public static var until: String?
    /// The battery to show instead of the real one.
    nonisolated(unsafe) static var battery: BatteryReading?

    /// "resting", "full", "charging", "helping" or "battery". Anything else goes back to the usual one.
    public static func showBattery(_ name: String) { battery = BatteryReading.sample(name) }
}

extension AwakeLength {
    /// Short enough for a row of all of them. Nil for what only the menu offers.
    nonisolated var short: String? {
        switch self {
        case .quarterHour: "15m"
        case .halfHour: "30m"
        case .hour: "1h"
        case .twoHours: "2h"
        case .fourHours: "4h"
        case .eightHours: "8h"
        // Shown as a symbol.
        case .noLimit: ""
        case .whileClaudeWorks: nil
        }
    }

    /// Menus use title case, like the rest of macOS.
    nonisolated var menuTitle: String {
        switch self {
        case .quarterHour: "15 Minutes"
        case .halfHour: "30 Minutes"
        case .hour: "1 Hour"
        case .twoHours: "2 Hours"
        case .fourHours: "4 Hours"
        case .eightHours: "8 Hours"
        case .noLimit: "No Limit"
        case .whileClaudeWorks: "While Claude Works"
        }
    }
}

import AppKit
import SwiftUI
import UniformTypeIdentifiers
import BellboyCore

/// Sleepless's page in Settings.
struct SleeplessPage: View {
    @Bindable var settings: SleeplessSettings
    let awake: AwakeController

    var body: some View {
        Group {
        Section {
            Picker("Keep awake for", selection: $settings.length) {
                ForEach(AwakeLength.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Also with the lid closed", isOn: live(\.lidToo))
            Toggle("Keep the screens on too", isOn: live(\.screensToo))
            Picker("When the time runs out", selection: $settings.endAction) {
                ForEach(EndAction.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Tell me when it stops", isOn: Binding(get: { settings.notifyWhenDone }, set: { on in
                settings.notifyWhenDone = on
                if on { awake.askForNotifications() }
            }))
            Toggle("Turn it on when Bellboy opens", isOn: $settings.startOnLaunch)
            Toggle("Let the Mac sleep when I lock the screen", isOn: live(\.sleepWhenLocked))
        } header: {
            Text("When you turn it on")
        } footer: {
            Text("The switch in the panel uses this length. The panel has the others next to it, and ⋯ has Until a Time, While an App Is Open, and adding time while one is running. Locking the screen pauses Keep Awake instead of ending it.").foregroundStyle(.secondary)
        }

        Section {
            Toggle("While Claude is working", isOn: live(\.autoClaude))
            Toggle("While Xcode is building", isOn: live(\.autoXcode))
            Toggle("While a browser is downloading", isOn: live(\.autoDownloads))
            Toggle("While an external display is connected", isOn: live(\.autoDisplay))
            Toggle("While plugged in", isOn: live(\.autoPower))
            Toggle("On a schedule", isOn: live(\.autoSchedule))
            if settings.autoSchedule {
                LabeledContent("Days") { WeekdayPicker(days: scheduleBinding(\.days)) }
                DatePicker("From", selection: timeBinding(\.start), displayedComponents: .hourAndMinute)
                DatePicker("Until", selection: timeBinding(\.end), displayedComponents: .hourAndMinute)
            }
        } header: {
            Text("Turn on by itself")
        } footer: {
            Text("If you switch it off while one of these is going on, it stays off until that ends. Downloads are noticed by name only, in your Downloads folder.").foregroundStyle(.secondary)
        }

        Section {
            ForEach(settings.autoApps, id: \.self) { id in
                HStack {
                    AppLabel(bundleID: id)
                    Spacer()
                    Button { settings.autoApps.removeAll { $0 == id }; awake.update() } label: { Image(systemName: "minus.circle.fill") }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Remove")
                }
            }
            Button("Add App…", action: addApp)
        } header: {
            Text("While these apps are open")
        } footer: {
            Text("For example a video call app, a game or a long export.").foregroundStyle(.secondary)
        }

        Section {
            LabeledContent("On battery") {
                switch awake.lidSetup.state {
                case .checking: ProgressView().controlSize(.small)
                case .ready:
                    HStack {
                        Label("Set up", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        Button("Remove…") { awake.lidSetup.remove(); awake.update() }
                    }
                case .missing:
                    Button("Set Up…") { awake.lidSetup.install(); awake.update() }
                }
            }
            if let report = awake.lidReport {
                LabeledContent("Last time") {
                    Text(report.summary { $0.formatted(date: .omitted, time: .shortened) })
                        .foregroundStyle(report.slept ? .red : .secondary)
                }
            }
            if let problem = awake.lidSetup.problem {
                Text(problem).foregroundStyle(.red)
            }
            Toggle("Stay unlocked with the lid closed", isOn: Binding(get: { settings.stayUnlocked }, set: { on in
                Task { await awake.setStayUnlocked(on) }
            }))
            Toggle("Only when plugged in", isOn: live(\.lidOnlyPluggedIn))
            Toggle("Stop if the Mac gets too hot", isOn: live(\.stopWhenHot))
        } header: {
            Text("With the lid closed")
        } footer: {
            Text("Plugged in, closing the lid works straight away. On battery, macOS only allows it with admin rights: Set Up asks for your password once and lets Bellboy run exactly two commands, \"pmset -a disablesleep 1\" and \"0\", nothing else. If Bellboy quits or crashes, sleep is switched back on and a closed Mac goes to sleep. Staying unlocked needs your Touch ID to switch on: Bellboy then adds an invisible screen while the lid is closed, the way a monitor would, so macOS keeps running without locking. Anyone who opens the lid gets straight in. A closed Mac that stays awake can get warm, especially in a bag.").foregroundStyle(.secondary)
        }

        Section {
            Picker("Stop when the battery reaches", selection: live(\.batteryFloor)) {
                Text("10%").tag(10)
                Text("20%").tag(20)
                Text("30%").tag(30)
                Text("Never").tag(0)
            }
            Toggle("Stop when Low Power Mode is on", isOn: live(\.stopInLowPower))
            Toggle("Show the battery in the panel", isOn: $settings.showBattery)
        } header: {
            Text("Battery")
        } footer: {
            Text("The two limits apply to everything above, so the Mac never runs flat. When you close the lid with nothing else connected, the MacBook's screen goes dark at once. The line in the panel says where the power comes from: plugged in with the battery left alone, charging it, or using it.").foregroundStyle(.secondary)
        }
            shortcuts
        }
    }

    private var shortcuts: some View {
        Section {
            LabeledContent("Keep Awake on or off") { ShortcutField(label: "Keep Awake", shortcut: $settings.awakeShortcut) }
            LabeledContent("Clean Screen") { ShortcutField(label: "Clean Screen", shortcut: $settings.cleanShortcut) }
        } header: {
            Text("Shortcuts")
        } footer: {
            Text("They work in every app. Clean Screen covers the screens in gray and locks the keyboard and trackpad until you click Done Cleaning, or for five minutes at most.").foregroundStyle(.secondary)
        }
    }

    /// Sleepless settings take effect at once instead of at the next check.
    private func live<Value>(_ path: ReferenceWritableKeyPath<SleeplessSettings, Value>) -> Binding<Value> {
        Binding(get: { settings[keyPath: path] }, set: { settings[keyPath: path] = $0; awake.update() })
    }

    private func scheduleBinding<Value>(_ path: WritableKeyPath<AwakeSchedule, Value>) -> Binding<Value> {
        Binding(get: { settings.schedule[keyPath: path] }, set: { settings.schedule[keyPath: path] = $0; awake.update() })
    }

    /// Minutes after midnight, shown as a time.
    private func timeBinding(_ path: WritableKeyPath<AwakeSchedule, Int>) -> Binding<Date> {
        Binding(get: {
            Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(settings.schedule[keyPath: path] * 60))
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            settings.schedule[keyPath: path] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            awake.update()
        })
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        panel.message = "Your Mac stays awake while any of these apps is open."
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let id = Bundle(url: url)?.bundleIdentifier, !settings.autoApps.contains(id) { settings.autoApps.append(id) }
        }
        awake.update()
    }

}

/// An app's icon and name, found from its bundle id.
struct AppLabel: View {
    let bundleID: String

    var body: some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        Label {
            Text(url.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? bundleID)
        } icon: {
            if let url { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 20, height: 20) }
        }
    }
}


/// Seven small buttons, one per weekday, in the order your Mac's calendar uses.
struct WeekdayPicker: View {
    @Binding var days: Set<Int>

    var body: some View {
        let calendar = Calendar.current
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        HStack(spacing: 4) {
            ForEach(order, id: \.self) { day in
                let on = days.contains(day)
                Button(calendar.veryShortWeekdaySymbols[day - 1]) {
                    if on { days.remove(day) } else { days.insert(day) }
                }
                .buttonStyle(.borderless)
                .frame(width: 26, height: 26)
                .background(on ? Color.accentColor : Color.secondary.opacity(0.15), in: .circle)
                .foregroundStyle(on ? .white : .primary)
                .accessibilityLabel(calendar.weekdaySymbols[day - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

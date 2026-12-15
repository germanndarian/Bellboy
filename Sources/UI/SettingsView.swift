import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, awake, mirror, displays, menuBar
    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: "General"
        case .awake: "Keep Awake"
        case .mirror: "Mirror"
        case .displays: "Displays"
        case .menuBar: "Menu Bar"
        }
    }
    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .awake: "cup.and.saucer.fill"
        case .mirror: "person.crop.square.fill"
        case .displays: "sun.max.fill"
        case .menuBar: "menubar.rectangle"
        }
    }
    var color: Color {
        switch self {
        case .general: .gray
        case .awake: .orange
        case .mirror: .blue
        case .displays: .indigo
        case .menuBar: .teal
        }
    }
}

/// Built like System Settings: a sidebar, and grouped rows with a short explanation under each group.
struct SettingsView: View {
    @Bindable var preferences: Preferences
    let awake: AwakeController
    let displays: DisplayController
    let cameras: CameraList
    let login: LoginItem
    @Bindable var navigation: SettingsNavigation

    var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: $navigation.tab) { tab in
                Label { Text(tab.title) } icon: { SidebarIcon(symbol: tab.symbol, color: tab.color) }
                    .tag(tab)
            }
            .navigationSplitViewColumnWidth(210)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Form {
                switch navigation.tab ?? .general {
                case .general: general
                case .awake: awakeTab
                case .mirror: mirror
                case .displays: displaysTab
                case .menuBar: menuBarTab
                }
            }
            .formStyle(.grouped)
            .navigationTitle((navigation.tab ?? .general).title)
        }
        .frame(minWidth: 760, minHeight: 560)
    }

    // MARK: General

    @ViewBuilder private var general: some View {
        Section {
            Toggle("Open Wink when you log in", isOn: Binding(get: { login.isOn }, set: login.set))
            Toggle("Show the time left next to the icon", isOn: $preferences.showTimeLeft)
        }
        Section {
            Picker("Click", selection: $preferences.click) { actionChoices }
            Picker("Right-click", selection: $preferences.rightClick) { actionChoices }
            Picker("Option-click", selection: $preferences.optionClick) { actionChoices }
        } header: {
            Text("Clicking the icon")
        } footer: {
            Text("Everything you don't put on a click is still in the menu. Control-click counts as a right-click.").foregroundStyle(.secondary)
        }
        Section {
            LabeledContent("Keep Awake on or off") { ShortcutField(label: "Keep Awake", shortcut: $preferences.awakeShortcut) }
            LabeledContent("Mirror") { ShortcutField(label: "Mirror", shortcut: $preferences.mirrorShortcut) }
            LabeledContent("Turn screens off") { ShortcutField(label: "Turn screens off", shortcut: $preferences.screensOffShortcut) }
            LabeledContent("Hidden menu bar icons") { ShortcutField(label: "Hidden menu bar icons", shortcut: $preferences.hiderShortcut) }
        } header: {
            Text("Shortcuts")
        } footer: {
            Text("They work in every app. Click one, then press the keys you want.").foregroundStyle(.secondary)
        }
        Section {
            LabeledContent("Keep Awake") { Text("wink://keep-awake/on, /off or /toggle").textSelection(.enabled).foregroundStyle(.secondary) }
            LabeledContent("For a while") { Text("wink://keep-awake?minutes=90 or ?until=18:30").textSelection(.enabled).foregroundStyle(.secondary) }
            LabeledContent("Mirror and screens") { Text("wink://mirror, wink://screens-off").textSelection(.enabled).foregroundStyle(.secondary) }
        } header: {
            Text("Links for Shortcuts")
        } footer: {
            Text("Use these in Shortcuts (Open URLs), Raycast or a script to control Wink.").foregroundStyle(.secondary)
        }
        Section {
            Button("Quit Wink") { NSApp.terminate(nil) }
        } footer: {
            Text("Quitting lets your Mac sleep as usual again.").foregroundStyle(.secondary)
        }
    }

    private var actionChoices: some View {
        ForEach(IconAction.allCases) { Text($0.title).tag($0) }
    }

    // MARK: Keep Awake

    @ViewBuilder private var awakeTab: some View {
        Section {
            Picker("Keep awake for", selection: $preferences.length) {
                ForEach(AwakeLength.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Also with the lid closed", isOn: live(\.lidToo))
            Toggle("Keep the screens on too", isOn: live(\.screensToo))
            Picker("When the time runs out", selection: $preferences.endAction) {
                ForEach(EndAction.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Tell me when it stops", isOn: Binding(get: { preferences.notifyWhenDone }, set: { on in
                preferences.notifyWhenDone = on
                if on { awake.askForNotifications() }
            }))
            Toggle("Turn it on when Wink opens", isOn: $preferences.startOnLaunch)
            Toggle("Let the Mac sleep when I lock the screen", isOn: live(\.sleepWhenLocked))
        } header: {
            Text("When you turn it on")
        } footer: {
            Text("The length is what the switch in the menu uses. Keep Awake For in the menu also has Until a Time, While an App Is Open, and Add Time while one is running. Locking the screen pauses Keep Awake instead of ending it.").foregroundStyle(.secondary)
        }

        Section {
            Toggle("While Claude is working", isOn: live(\.autoClaude))
            Toggle("While Xcode is building", isOn: live(\.autoXcode))
            Toggle("While a browser is downloading", isOn: live(\.autoDownloads))
            Toggle("While an external display is connected", isOn: live(\.autoDisplay))
            Toggle("While plugged in", isOn: live(\.autoPower))
            Toggle("On a schedule", isOn: live(\.autoSchedule))
            if preferences.autoSchedule {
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
            ForEach(preferences.autoApps, id: \.self) { id in
                HStack {
                    AppLabel(bundleID: id)
                    Spacer()
                    Button { preferences.autoApps.removeAll { $0 == id }; awake.update() } label: { Image(systemName: "minus.circle.fill") }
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
            if let problem = awake.lidSetup.problem {
                Text(problem).foregroundStyle(.red)
            }
            Toggle("Only when plugged in", isOn: live(\.lidOnlyPluggedIn))
            Toggle("Stop if the Mac gets too hot", isOn: live(\.stopWhenHot))
        } header: {
            Text("With the lid closed")
        } footer: {
            Text("Plugged in, closing the lid works straight away. On battery, macOS only allows it with admin rights: Set Up asks for your password once and lets Wink run exactly two commands, \"pmset -a disablesleep 1\" and \"0\", nothing else. If Wink quits or crashes, sleep is switched back on and a closed Mac goes to sleep. A closed Mac that stays awake can get warm, especially in a bag.").foregroundStyle(.secondary)
        }

        Section {
            Picker("Stop when the battery reaches", selection: live(\.batteryFloor)) {
                Text("10%").tag(10)
                Text("20%").tag(20)
                Text("30%").tag(30)
                Text("Never").tag(0)
            }
            Toggle("Stop when Low Power Mode is on", isOn: live(\.stopInLowPower))
        } header: {
            Text("Battery")
        } footer: {
            Text("Applies to everything above, so the Mac never runs flat. When you close the lid with nothing else connected, the MacBook's screen goes dark at once.").foregroundStyle(.secondary)
        }
    }

    // MARK: Mirror

    @ViewBuilder private var mirror: some View {
        Section {
            Picker("Camera", selection: $preferences.camera) {
                Text("Choose for me").tag("")
                ForEach(cameras.cameras) { Text($0.name).tag($0.id) }
                if !preferences.camera.isEmpty, !cameras.cameras.contains(where: { $0.id == preferences.camera }) {
                    Text("Not connected").tag(preferences.camera)
                }
            }
            Toggle("Flip like a mirror", isOn: $preferences.mirrorFlip)
            Picker("Zoom", selection: $preferences.mirrorZoom) {
                ForEach([1.0, 1.25, 1.5, 2.0], id: \.self) { Text(MirrorController.zoomTitle($0)).tag($0) }
            }
        } header: {
            Text("Camera")
        } footer: {
            Text("Choose for me uses the MacBook's camera, or an external one when the lid is closed. Turn off Flip to see yourself the way others see you on a call.").foregroundStyle(.secondary)
        }

        Section {
            Picker("Shape", selection: $preferences.mirrorShape) {
                ForEach(MirrorShape.allCases) { Text($0.title).tag($0) }
            }
            Picker("Size", selection: sizeBinding) {
                ForEach(MirrorController.presets, id: \.1) { Text($0.0).tag($0.1) }
                if !MirrorController.presets.contains(where: { $0.1 == preferences.mirrorWidth }) {
                    Text("Your size").tag(preferences.mirrorWidth)
                }
            }
            Picker("Light ring", selection: $preferences.mirrorLight) {
                ForEach(MirrorLight.allCases) { Text($0.title).tag($0) }
            }
        } header: {
            Text("Look")
        } footer: {
            Text("Drag the mirror's edges or pinch on it for any size in between. The light ring is a white glow that brightens your face in a dark room.").foregroundStyle(.secondary)
        }

        Section {
            Toggle("Close when I click somewhere else", isOn: $preferences.mirrorClosesOnClick)
            Picker("Close by itself after", selection: $preferences.mirrorAutoClose) {
                Text("Never").tag(0)
                Text("10 seconds").tag(10)
                Text("30 seconds").tag(30)
                Text("1 minute").tag(60)
            }
            Toggle("Keep it open as a window I can move", isOn: $preferences.mirrorFloats)
            Toggle("Save photos to Pictures › Wink", isOn: $preferences.savePhotos)
        } header: {
            Text("Opening and closing")
        } footer: {
            Text("As a window, the mirror stays on top until you close it, and you can drag it anywhere. Press Space while the mirror is open to take a photo of exactly what it shows. Photos always go to the clipboard. Right-click the mirror for all of this, and for Apple's Video Effects.").foregroundStyle(.secondary)
        }
    }

    // MARK: Displays

    @ViewBuilder private var displaysTab: some View {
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
            Toggle("Move all sliders together", isOn: $preferences.linkSliders)
            Toggle("Follow the MacBook's brightness", isOn: $preferences.followBuiltIn)
            Toggle("Switch to Day at sunrise", isOn: $preferences.dayAtSunrise)
            Toggle("Switch to Evening at sunset", isOn: $preferences.eveningAtSunset)
            Toggle("Show contrast sliders", isOn: $preferences.showContrast)
            Toggle("Show volume sliders", isOn: $preferences.showVolume)
        } header: {
            Text("Brightness")
        } footer: {
            Text("Following means that when the MacBook's screen gets brighter or darker, by the keys or by its light sensor, your other displays change by the same amount. \(sunsetNote) Contrast and volume only show for monitors that offer them.").foregroundStyle(.secondary)
        }

        Section {
            Toggle("Use the brightness keys for external displays", isOn: Binding(get: { preferences.brightnessKeys }, set: { on in
                preferences.brightnessKeys = on
                if on { displays.askForKeyAccess() }
            }))
            if preferences.brightnessKeys {
                Picker("The keys change", selection: $preferences.keyTarget) {
                    ForEach(KeyTarget.allCases) { Text($0.title).tag($0) }
                }
                if !displays.keysWork {
                    LabeledContent("Wink needs Accessibility access to see the keys.") {
                        Button("Open Settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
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

    // MARK: Menu Bar

    @ViewBuilder private var menuBarTab: some View {
        Section {
            Toggle("Hide menu bar icons I don't need all the time", isOn: $preferences.hiderOn)
        } footer: {
            Text("Wink adds a thin divider │ and a ‹ button to the menu bar. Hold ⌘ and drag the icons you rarely use to the left of the divider. Click ‹ to show or hide them. On a MacBook with a notch this also makes room, because macOS hides icons that don't fit behind the notch.").foregroundStyle(.secondary)
        }
        if preferences.hiderOn {
            Section {
                Toggle("Show the ‹ button", isOn: $preferences.hiderButton)
                Toggle("Show them when I rest the pointer on the menu bar", isOn: $preferences.hiderHover)
                Picker("Hide them again after", selection: $preferences.hiderAutoHide) {
                    Text("Never").tag(0)
                    Text("5 seconds").tag(5)
                    Text("10 seconds").tag(10)
                    Text("30 seconds").tag(30)
                    Text("1 minute").tag(60)
                }
            } header: {
                Text("Showing them")
            } footer: {
                Text("They never hide while the pointer is still in the menu bar. Without the ‹ button, use the shortcut in General, resting the pointer, or set a click on Wink's icon to do it.").foregroundStyle(.secondary)
            }
            Section {
                Toggle("Add an always hidden section", isOn: $preferences.hiderAlwaysHidden)
            } footer: {
                Text("A dashed divider appears further left. Icons to the left of it stay hidden even when the others show, until you Option-click or right-click ‹.").foregroundStyle(.secondary)
            }
        }
    }

    private var sunsetNote: String {
        guard let place = Sun.place(for: TimeZone.current.identifier), let sunrise = Sun.sunrise(on: .now, at: place),
              let sunset = Sun.sunset(on: .now, at: place) else { return "" }
        let time: (Date) -> String = { $0.formatted(date: .omitted, time: .shortened) }
        return "Today the sun rises at \(time(sunrise)) and sets at \(time(sunset)) where you are, worked out from your time zone."
    }

    // MARK: Helpers

    /// Keep Awake settings take effect at once instead of at the next check.
    private func live<Value>(_ path: ReferenceWritableKeyPath<Preferences, Value>) -> Binding<Value> {
        Binding(get: { preferences[keyPath: path] }, set: { preferences[keyPath: path] = $0; awake.update() })
    }

    private func scheduleBinding<Value>(_ path: WritableKeyPath<AwakeSchedule, Value>) -> Binding<Value> {
        Binding(get: { preferences.schedule[keyPath: path] }, set: { preferences.schedule[keyPath: path] = $0; awake.update() })
    }

    /// Minutes after midnight, shown as a time.
    private func timeBinding(_ path: WritableKeyPath<AwakeSchedule, Int>) -> Binding<Date> {
        Binding(get: {
            Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(preferences.schedule[keyPath: path] * 60))
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            preferences.schedule[keyPath: path] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            awake.update()
        })
    }

    private var sizeBinding: Binding<Double> {
        Binding(get: { preferences.mirrorWidth }, set: { preferences.mirrorWidth = $0 })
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
            if let id = Bundle(url: url)?.bundleIdentifier, !preferences.autoApps.contains(id) { preferences.autoApps.append(id) }
        }
        awake.update()
    }

    private func levels(of scene: DisplayScene) -> String {
        displays.items.map { "\(Int((displays.level(of: scene, for: $0) * 100).rounded()))%" }.joined(separator: " · ")
    }
}

/// Which page Settings shows. Kept outside the view so the menus can open a page directly.
@Observable
final class SettingsNavigation {
    var tab: SettingsTab? = .general
}

/// An app's icon and name, found from its bundle id.
private struct AppLabel: View {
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

extension BrightnessMethod {
    var explanation: String {
        switch self {
        case .apple: "Brightness like the keyboard keys"
        case .monitor: "Backlight over the cable"
        case .picture: "Darker picture"
        }
    }
}

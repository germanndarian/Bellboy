import AppKit
import SwiftUI
import WinkCore

/// Blink: hides the menu bar icons you don't need all the time.
public final class BlinkModule: NSObject, WinkModule {
    public let info = ModuleInfo(
        id: "blink", name: "Blink", role: "Menu Bar",
        summary: "Hides menu bar icons you don't need all the time, and shows them when you want them.",
        symbol: "eye.slash.fill", color: .teal, onByDefault: false
    )
    let settings: BlinkSettings
    let hider: MenuBarHider

    public init(context: ModuleContext) {
        settings = BlinkSettings(defaults: context.defaults)
        hider = MenuBarHider(settings: settings)
    }

    public var actions: [ModuleAction] {
        [ModuleAction(id: "hiddenIcons", title: "Show or hide menu bar icons", shortcut: { [settings] in settings.hiderShortcut }) { [hider] in hider.toggle() }]
    }

    public func start() { hider.start() }
    public func stop() { hider.stop() }

    public func menuItems() -> [NSMenuItem] {
        let title = hider.isShowing ? "Hide Menu Bar Icons" : "Show Hidden Icons"
        return [NSMenuItem(title, symbol: hider.isShowing ? "eye.slash" : "eye", shortcut: settings.hiderShortcut, target: self, action: #selector(toggle))]
    }

    @objc private func toggle() { hider.toggle() }

    public func settingsPage() -> AnyView { AnyView(BlinkPage(settings: settings, hider: hider)) }

    public func diagnostics() -> [String] {
        ["Blink:    " + (AssessmentMode.isAvailable ? "hides whole apps' icons the macOS 27 way" : "hides icons with dividers"),
         "Blink:    \(settings.hiddenApps.count) app(s) chosen to hide"]
    }
}

private struct BlinkPage: View {
    @Bindable var settings: BlinkSettings
    let hider: MenuBarHider

    var body: some View {
        if hider.usesAppList {
            Section {
                ForEach(Candidate.all(including: settings.hiddenApps)) { app in
                    Toggle(isOn: Binding(get: { settings.hiddenApps.contains(app.id) }, set: { hide in
                        if hide { settings.hiddenApps.append(app.id) } else { settings.hiddenApps.removeAll { $0 == app.id } }
                    })) {
                        Label {
                            Text(app.name)
                            if !app.isOpen { Text("Not open").foregroundStyle(.secondary) }
                        } icon: {
                            Image(nsImage: app.icon).resizable().frame(width: 20, height: 20)
                        }
                    }
                }
            } header: {
                Text("Hide the icons of these apps")
            } footer: {
                Text("On macOS 27 icons are hidden app by app. Apple's own icons, like the clock, battery, Wi-Fi and Control Center, always stay. While icons are hidden macOS also tucks away Focus, Now Playing and other live items, and the first click on the clock or battery shows everything first.").foregroundStyle(.secondary)
            }
        } else {
            Section {
                Toggle("Add an always hidden section", isOn: $settings.hiderAlwaysHidden)
            } header: {
                Text("Dividers")
            } footer: {
                Text("Blink adds a thin divider │ to the menu bar. Hold ⌘ and drag the icons you rarely use to the left of it. A dashed divider further left makes a section that only Option-click shows.").foregroundStyle(.secondary)
            }
        }
        Section {
            Toggle("Show the ‹ button", isOn: $settings.hiderButton)
            Toggle("Show them when I rest the pointer on the menu bar", isOn: $settings.hiderHover)
            Picker("Hide them again after", selection: $settings.hiderAutoHide) {
                Text("Never").tag(0)
                Text("5 seconds").tag(5)
                Text("10 seconds").tag(10)
                Text("30 seconds").tag(30)
                Text("1 minute").tag(60)
            }
            LabeledContent("Shortcut") { ShortcutField(label: "Hidden menu bar icons", shortcut: $settings.hiderShortcut) }
            if let problem = hider.problem { Text(problem).foregroundStyle(.red) }
        } header: {
            Text("Showing them")
        } footer: {
            Text("They never hide while the pointer is still in the menu bar. Blink only works while Wink runs from the Applications folder: if Wink quits, every icon comes back.").foregroundStyle(.secondary)
        }
    }
}

/// An app that may have menu bar icons: anything open that isn't part of macOS, plus the ones already chosen.
private struct Candidate: Identifiable {
    let id: String
    let name: String
    let icon: NSImage
    let isOpen: Bool

    static func all(including chosen: [String]) -> [Candidate] {
        let own = Bundle.main.bundleIdentifier
        var found: [String: Candidate] = [:]
        for app in NSWorkspace.shared.runningApplications {
            guard let id = app.bundleIdentifier, id != own, !id.hasPrefix("com.apple."), app.activationPolicy != .prohibited else { continue }
            found[id] = Candidate(id: id, name: app.localizedName ?? id, icon: app.icon ?? NSImage(), isOpen: true)
        }
        for id in chosen where found[id] == nil {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            let name = url.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? id
            found[id] = Candidate(id: id, name: name, icon: url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage(), isOpen: false)
        }
        return found.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

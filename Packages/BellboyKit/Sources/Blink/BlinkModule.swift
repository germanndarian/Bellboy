import AppKit
import Combine
import SwiftUI
import BellboyCore

/// Blink: hides the menu bar icons you don't need all the time.
public final class BlinkModule: NSObject, BellboyModule {
    public let info = ModuleInfo(
        id: "blink", name: "Blink", role: "Menu Bar",
        summary: "Hides menu bar icons you don't need all the time, and shows them when you want them.",
        tagline: "Hides menu bar icons you rarely need",
        symbol: "eye.slash.fill", color: .teal, onByDefault: false
    )
    let settings: BlinkSettings
    let hider: MenuBarHider

    public init(context: ModuleContext) {
        settings = BlinkSettings(defaults: context.defaults)
        hider = MenuBarHider(settings: settings)
        hider.anchor = context.anchor
        hider.iconClicked = context.clickIcon
        hider.bar.openSettings = { context.openSettings("blink") }
        // Clicking ‹ before Blink may look at the menu bar opens the setup, which walks you through allowing it.
        hider.needsSetup = { context.openSetup("blink") }
    }

    public var actions: [ModuleAction] {
        [ModuleAction(id: "hiddenIcons", title: "Show hidden menu bar icons", shortcut: { [settings] in settings.hiderShortcut }) { [hider] in hider.primary() }]
    }

    public func start() { hider.start() }
    public func stop() { hider.stop() }

    public func menuItems() -> [NSMenuItem] {
        var items: [NSMenuItem] = []
        if hider.usesAppList, !hider.isShowing {
            // The hidden apps, one click from their icon, right in Bellboy's menu.
            let hidden = NSMenuItem("Hidden Icons", symbol: "eye", target: nil, action: nil)
            let list = NSMenu()
            for app in hider.hiddenBarApps {
                let entry = NSMenuItem(app.name, target: self, action: #selector(reveal))
                entry.representedObject = app.id
                let small = app.icon.copy() as! NSImage
                small.size = NSSize(width: 16, height: 16)
                entry.image = small
                list.addItem(entry)
            }
            if !list.items.isEmpty { list.addItem(.separator()) }
            list.addItem(NSMenuItem("Show All in the Menu Bar", shortcut: settings.hiderShortcut, target: self, action: #selector(showAll)))
            hidden.submenu = list
            items.append(hidden)
        } else {
            let title = hider.isShowing ? "Hide Menu Bar Icons" : "Show Hidden Icons"
            items.append(NSMenuItem(title, symbol: hider.isShowing ? "eye.slash" : "eye", shortcut: settings.hiderShortcut, target: self, action: #selector(toggle)))
        }
        return items
    }

    @objc private func toggle() { hider.toggle() }
    @objc private func showAll() { hider.show(all: true) }
    @objc private func reveal(_ sender: NSMenuItem) { if let id = sender.representedObject as? String { hider.reveal(id) } }

    public func settingsPage() -> AnyView { AnyView(BlinkPage(settings: settings, hider: hider)) }

    public func setupSteps() -> [SetupStep] {
        guard hider.usesAppList else { return [] }
        return [
            SetupStep(
                id: "blink.accessibility", title: "Let Blink see your menu bar",
                explanation: "To hide the icons you drag aside, I have to see where your icons are. macOS calls this Accessibility, and only you can switch it on.",
                summary: "So I can see where your menu bar icons are.",
                symbol: "eye.slash.fill", doneSymbol: "eye.fill", color: info.color, button: "Allow Accessibility",
                instructions: {
                    ["Click “Open System Settings” in the box that appears.", "Switch on Bellboy in the list."]
                },
                fallback: .privacy("Privacy_Accessibility", title: "Nothing appeared? Open Accessibility Settings"),
                slowHint: "Is Bellboy already switched on in that list? Switch it off and on again.",
                isDone: { MenuExtras.allowed },
                perform: { MenuExtras.askForAccess() }
            ),
            SetupStep(
                id: "blink.drag", title: "Hide icons by dragging them",
                explanation: "Drag the icons you rarely need to the left of ‹ in your menu bar, and I tuck them away for you.",
                symbol: "hand.draw.fill",
                hints: [SetupHint("⌘", "Hold it and drag an icon to the left of ‹"),
                        SetupHint("‹", "Click it and those icons are hidden"),
                        SetupHint("›", "Click it and they're back")],
                color: info.color,
                picture: AnyView(DragDemo()),
                isDone: { [settings] in !settings.hiddenApps.isEmpty }
            ),
        ]
    }

    public func diagnostics() -> [String] {
        ["Blink:    " + (AssessmentMode.isAvailable ? "hides whole apps' icons the macOS 27 way" : "hides icons with dividers"),
         "Blink:    \(settings.hiddenApps.count) app(s) chosen to hide"] + MenuBarLayout.report()
    }
}

private struct BlinkPage: View {
    @Bindable var settings: BlinkSettings
    let hider: MenuBarHider
    @State private var allowed = MenuExtras.allowed
    private let recheck = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if hider.usesAppList { dragToHide } else { dividers }
            showing
        }
        // Accessibility is granted in System Settings, so look again now and then while this page is open.
        .onReceive(recheck) { _ in allowed = MenuExtras.allowed }
    }

    // MARK: macOS 27

    @ViewBuilder private var dragToHide: some View {
        Section {
            HowToPicture()
            if allowed {
                LabeledContent("Accessibility") { Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                if !hider.status.isEmpty { Text(hider.status).foregroundStyle(.secondary) }
            } else {
                LabeledContent("Blink needs Accessibility to see where your icons are.") {
                    Button("Allow…") { MenuExtras.askForAccess() }
                }
            }
        } header: {
            Text("Drag to hide")
        } footer: {
            Text("Hold ⌘ and drag the icons you rarely need to the left of ‹. Click ‹ and they disappear; click it again to bring them back and rearrange. macOS 27 hides whole apps, so an app with any icon left of ‹ hides completely, and Apple's own icons always stay. New menu bar apps put their icon at the far left, so they start out hidden.").foregroundStyle(.secondary)
        }

        if allowed {
            Section {
                if settings.hiddenApps.isEmpty {
                    Text("Nothing yet. Drag icons to the left of ‹, then click it.").foregroundStyle(.secondary)
                } else {
                    ForEach(Candidate.all(including: settings.hiddenApps).filter { settings.hiddenApps.contains($0.id) }) { app in
                        Label {
                            Text(app.name)
                            if !app.isOpen { Text("Not open").foregroundStyle(.secondary) }
                        } icon: {
                            Image(nsImage: app.icon).resizable().frame(width: 20, height: 20)
                        }
                    }
                }
            } header: {
                Text("Hidden now")
            } footer: {
                Text("This list follows where your icons are. To show an app again, drag its icon to the right of ‹.").foregroundStyle(.secondary)
            }
        } else {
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
                Text("Until then, pick apps here")
            } footer: {
                Text("Once Accessibility is allowed, dragging takes over from this list.").foregroundStyle(.secondary)
            }
        }

        Section {
            Picker("Clicking ›", selection: $settings.clickOpens) {
                ForEach(ClickOpens.allCases) { Text($0.title).tag($0) }
            }
        } header: {
            Text("The Blink bar")
        } footer: {
            Text("The Blink bar drops down under the menu bar with your hidden apps. Type to find one and press Return to open its icon. The shortcut always opens it while icons are hidden.").foregroundStyle(.secondary)
        }
    }

    // MARK: Older macOS

    @ViewBuilder private var dividers: some View {
        Section {
            Toggle("Add an always hidden section", isOn: $settings.hiderAlwaysHidden)
        } header: {
            Text("Dividers")
        } footer: {
            Text("Blink adds a thin divider │ to the menu bar. Hold ⌘ and drag the icons you rarely use to the left of it. A dashed divider further left makes a section that only Option-click shows.").foregroundStyle(.secondary)
        }
    }

    // MARK: Both

    private var showing: some View {
        Section {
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
            Text("They never hide while the pointer is still in the menu bar. If Bellboy quits, every icon comes back.").foregroundStyle(.secondary)
        }
    }
}

/// A tiny picture of the idea: icons left of ‹ go away.
struct HowToPicture: View {
    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 10) {
                ForEach(["cloud.fill", "key.fill", "shippingbox.fill"], id: \.self) { Image(systemName: $0) }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.secondary.opacity(0.12), in: .capsule)
            .overlay(alignment: .bottom) {
                Text("hidden").font(.caption2).foregroundStyle(.secondary).offset(y: 16)
            }
            Image(systemName: "chevron.left").fontWeight(.semibold)
                .overlay(alignment: .top) {
                    // The move itself: hold ⌘ and pull an icon across the arrow.
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.left")
                        Text("⌘ drag")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .fixedSize()
                    .offset(y: -22)
                }
            HStack(spacing: 10) {
                ForEach(["wifi", "battery.75percent", "clock"], id: \.self) { Image(systemName: $0) }
            }
            .overlay(alignment: .bottom) {
                Text("shown").font(.caption2).foregroundStyle(.secondary).offset(y: 16)
            }
        }
        .font(.system(size: 15))
        .frame(maxWidth: .infinity)
        .padding(.top, 22)
        .padding(.bottom, 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hold Command and drag icons to the left of the arrow to hide them. Icons right of it always show.")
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

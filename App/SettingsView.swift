import AppKit
import SwiftUI
import BellboyCore

/// Which page Settings shows: "general" or a part's id. Kept outside the view so menus can open a page directly.
@Observable
final class SettingsNavigation {
    var page: String? = "general"
}

/// Built like System Settings: a sidebar with General and one page per part, and grouped rows
/// with a short explanation under each group.
struct SettingsView: View {
    let app: AppDelegate
    @Bindable var general: GeneralSettings
    let login: LoginItem
    @Bindable var navigation: SettingsNavigation

    private var page: String { navigation.page ?? "general" }
    private var module: (any BellboyModule)? { app.modules.first { $0.info.id == page } }

    var body: some View {
        NavigationSplitView {
            List(selection: $navigation.page) {
                Label { Text("General") } icon: { SidebarIcon(symbol: "gearshape.fill", color: .gray) }
                    .tag("general")
                Section("Parts") {
                    // Every part is listed, on or off, so a part that starts off (like Blink) is easy to find.
                    ForEach(app.modules, id: \.info.id) { module in
                        let on = general.isOn(module.info)
                        Label {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(module.info.name)
                                Text(on ? module.info.role : "\(module.info.role) · Off").font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: {
                            SidebarIcon(symbol: module.info.symbol, color: on ? module.info.color : .gray)
                        }
                        .tag(module.info.id)
                    }
                }
            }
            .navigationSplitViewColumnWidth(220)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Form {
                if let module {
                    partSwitch(module)
                    if general.isOn(module.info) { module.settingsPage() }
                } else {
                    generalPage
                }
            }
            .formStyle(.grouped)
            .navigationTitle(module?.info.name ?? "General")
            .navigationSubtitle(module?.info.role ?? "")
        }
        .frame(minWidth: 760, minHeight: 560)
    }

    // MARK: General

    @ViewBuilder private var generalPage: some View {
        Section {
            ForEach(app.modules, id: \.info.id) { module in
                Toggle(isOn: Binding(get: { general.isOn(module.info) }, set: { app.set(module, on: $0) })) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(module.info.name) · \(module.info.role)")
                            Text(module.info.summary).font(.callout).foregroundStyle(.secondary)
                        }
                    } icon: {
                        SidebarIcon(symbol: module.info.symbol, color: module.info.color)
                    }
                }
            }
        } header: {
            Text("Parts")
        } footer: {
            Text("Bellboy is made of these parts. Switch off the ones you don't use: they leave the panel, Settings and your Mac alone.").foregroundStyle(.secondary)
        }

        Section {
            Toggle("Open Bellboy when you log in", isOn: Binding(get: { login.isOn }, set: login.set))
            Toggle("Show the time left next to the icon", isOn: $general.showTimeLeft)
        }

        UpdateSettings(updates: app.updates)

        Section {
            LabeledContent("Keep Awake") { Text("bellboy://keep-awake/on, /off or /toggle").textSelection(.enabled).foregroundStyle(.secondary) }
            LabeledContent("For a while") { Text("bellboy://keep-awake?minutes=90 or ?until=18:30").textSelection(.enabled).foregroundStyle(.secondary) }
            LabeledContent("Fans") { Text("bellboy://fans/auto, /max or /preset?name=quiet").textSelection(.enabled).foregroundStyle(.secondary) }
            LabeledContent("Mirror and screens") { Text("bellboy://mirror, bellboy://clean-screen").textSelection(.enabled).foregroundStyle(.secondary) }
        } header: {
            Text("Links for Shortcuts")
        } footer: {
            Text("Use these in Shortcuts (Open URLs), Raycast or a script to control Bellboy.").foregroundStyle(.secondary)
        }

        Section {
            Button("Set Up Bellboy Again…") { app.showSetup(again: true) }
        } footer: {
            Text("Walks you through every step again, one at a time, and shows what is already done.").foregroundStyle(.secondary)
        }

        Section {
            Button("Quit Bellboy") { NSApp.terminate(nil) }
        } footer: {
            Text("Quitting lets your Mac sleep as usual again, shows every menu bar icon and gives the fans back to macOS.").foregroundStyle(.secondary)
        }
    }

    /// The part's own on/off switch, at the top of its page.
    private func partSwitch(_ module: any BellboyModule) -> some View {
        Section {
            Toggle(isOn: Binding(get: { general.isOn(module.info) }, set: { app.set(module, on: $0) })) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Use \(module.info.name)")
                        Text(module.info.summary).font(.callout).foregroundStyle(.secondary)
                    }
                } icon: {
                    SidebarIcon(symbol: module.info.symbol, color: module.info.color)
                }
            }
        }
    }
}

/// The coloured rounded square in front of each sidebar item, like System Settings.
struct SidebarIcon: View {
    let symbol: String
    let color: Color
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(color.gradient, in: .rect(cornerRadius: 5, style: .continuous))
    }
}

import SwiftUI
import BellboyCore

/// The new version, at the top of the panel while there is one: one click, and Bellboy restarts into it.
struct UpdateCard: View {
    @Bindable var updates: Updates
    @Environment(\.closePanel) private var close
    @Environment(\.openURL) private var openURL

    /// Whether there is anything worth a card.
    static func shows(_ phase: Updates.Phase) -> Bool {
        switch phase {
        case .available, .downloading, .preparing, .ready, .installing, .failed: true
        case .idle, .checking, .upToDate: false
        }
    }

    var body: some View {
        if Self.shows(updates.phase) {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(PanelLook.quiet).frame(width: 26)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        detail.font(.system(size: 12)).foregroundStyle(PanelLook.quiet)
                    }
                    Spacer(minLength: 4)
                    action
                }
                if case .available = updates.phase {
                    Rectangle().fill(.primary.opacity(0.08)).frame(height: 1)
                    HStack {
                        Text("Update by itself from now on").font(.system(size: 12)).foregroundStyle(PanelLook.quiet)
                        Spacer(minLength: 4)
                        Toggle("Update by itself from now on", isOn: $updates.installsItself)
                            .toggleStyle(PanelSwitchStyle(tint: PanelLook.quiet.opacity(0.6), small: true))
                    }
                }
            }
            .panelCard()
        }
    }

    private var symbol: String {
        if case .failed = updates.phase { "exclamationmark.circle" } else { "arrow.down.circle" }
    }

    private var title: String {
        switch updates.phase {
        case .available(let version): "Bellboy \(version) is here"
        case .downloading: "Getting the update"
        case .preparing: "Checking the update"
        case .ready(let version): "Bellboy \(version) is ready"
        case .installing: "Back in a moment"
        case .failed: "No update yet"
        case .idle, .checking, .upToDate: ""
        }
    }

    @ViewBuilder private var detail: some View {
        switch updates.phase {
        case .available:
            Button("See what's new") { close(); openURL(updates.page) }.buttonStyle(.plain).underline()
        case .downloading(let share): progress(share)
        case .preparing, .installing: progress(nil)
        case .ready: Text("Restarts when you're away")
        case .failed(let problem):
            VStack(alignment: .leading, spacing: 2) {
                Text(problem).fixedSize(horizontal: false, vertical: true)
                Button("Download it yourself") { close(); openURL(Updates.releases) }.buttonStyle(.plain).underline()
            }
        case .idle, .checking, .upToDate: EmptyView()
        }
    }

    private func progress(_ share: Double?) -> some View {
        ProgressView(value: share).progressViewStyle(.linear).controlSize(.small).tint(.primary).frame(maxWidth: 150)
    }

    @ViewBuilder private var action: some View {
        switch updates.phase {
        case .available: Button("Update") { updates.install() }.buttonStyle(PanelStrongButtonStyle())
        case .ready: Button("Restart Now") { updates.install() }.buttonStyle(PanelStrongButtonStyle())
        case .downloading: Button("Cancel") { updates.cancel() }.buttonStyle(PanelQuietButtonStyle())
        case .failed: Button("Try Again") { updates.install() }.buttonStyle(PanelStrongButtonStyle())
        case .idle, .checking, .preparing, .installing, .upToDate: EmptyView()
        }
    }
}

/// Updates in Settings › General.
struct UpdateSettings: View {
    @Bindable var updates: Updates
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            LabeledContent {
                switch updates.phase {
                case .available(let version): Button("Update to \(version)") { updates.install() }
                case .ready: Button("Restart Now") { updates.install() }
                case .checking, .downloading, .preparing, .installing: ProgressView().controlSize(.small)
                case .idle, .upToDate, .failed: Button("Check Now") { updates.check() }
                }
            } label: {
                Text("Bellboy \(Updates.version)")
                Text(status)
            }
            Toggle("Look for new versions once a day", isOn: $updates.looks)
            Toggle("Install them by itself", isOn: $updates.installsItself).disabled(!updates.looks)
        } header: {
            Text("Updates")
        } footer: {
            Text("Bellboy asks GitHub for the newest version. GitHub sees your IP address and Bellboy's version, nothing else. By itself, it waits until you're away, and Keep Awake carries on afterwards.").foregroundStyle(.secondary)
        }
    }

    private var status: String {
        switch updates.phase {
        case .idle: "One click updates it, right from the panel."
        case .checking: "Looking for a new version…"
        case .upToDate: "This is the newest version."
        case .available(let version): "Bellboy \(version) is here."
        case .downloading: "Getting the update…"
        case .preparing: "Checking the update…"
        case .ready(let version): "Bellboy \(version) is ready. It restarts when you're away."
        case .installing: "Back in a moment…"
        case .failed(let problem): problem
        }
    }
}

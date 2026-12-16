import SwiftUI
import BellboyCore

/// Blink in the panel: the icons it hides, one click from each, or a button to hide them again.
struct BlinkCard: View {
    let hider: MenuBarHider
    let settings: BlinkSettings
    @Environment(\.closePanel) private var close
    /// How many icons fit next to each other. The Blink bar has the rest.
    private static let room = 5

    var body: some View {
        Group {
            if hider.usesAppList, !hider.isShowing { hidden } else { simple }
        }
        .panelCard()
    }

    /// One row: what it is, the icons, and the way to see them all.
    private var hidden: some View {
        let apps = hider.hiddenBarApps
        return HStack(spacing: 0) {
            Text("Hidden icons").font(.system(size: 11, weight: .semibold)).foregroundStyle(PanelLook.quiet).fixedSize()
                .accessibilityAddTraits(.isHeader)
            if apps.isEmpty {
                Text("None are open").font(.system(size: 11)).foregroundStyle(PanelLook.quiet).padding(.leading, 8)
            }
            HStack(spacing: 0) {
                ForEach(apps.prefix(apps.count > Self.room ? Self.room - 1 : Self.room)) { app in
                    Button { close(); hider.reveal(app.id) } label: {
                        Image(nsImage: app.icon).resizable().frame(width: 18, height: 18).padding(3)
                    }
                    .help(app.name)
                    .accessibilityLabel("Open \(app.name)'s menu bar icon")
                }
                if apps.count > Self.room {
                    Button { close(); hider.primary() } label: {
                        Text("+\(apps.count - Self.room + 1)").font(.system(size: 11, weight: .semibold)).foregroundStyle(PanelLook.quiet).frame(width: 24, height: 24)
                    }
                    .help("Find one of your hidden icons")
                }
            }
            .buttonStyle(PanelSurfaceButtonStyle(radius: 7))
            .padding(.leading, 6)
            Spacer(minLength: 4)
            Button("Show All") { close(); hider.show(all: true) }.buttonStyle(PanelQuietButtonStyle()).fixedSize().padding(.trailing, -5)
        }
        .frame(height: 18)
    }

    private var simple: some View {
        HStack(spacing: 7) {
            Image(systemName: hider.isShowing ? "eye" : "eye.slash").font(.system(size: 12)).foregroundStyle(PanelLook.quiet).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text("Menu bar icons").font(.system(size: 12))
                if hider.usesAppList, settings.hiddenApps.isEmpty {
                    Text("Hold ⌘ and drag icons left of ‹ to hide them").font(.system(size: 10)).foregroundStyle(PanelLook.quiet)
                }
            }
            Spacer(minLength: 4)
            Button(hider.isShowing ? "Hide" : "Show") { close(); hider.toggle() }.buttonStyle(PanelQuietButtonStyle(filled: true))
        }
    }
}

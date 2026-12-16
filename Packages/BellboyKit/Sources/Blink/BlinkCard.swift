import SwiftUI
import BellboyCore

/// Blink in the panel: the icons it hides, one click from each, or a button to hide them again.
struct BlinkCard: View {
    let hider: MenuBarHider
    let settings: BlinkSettings
    @Environment(\.closePanel) private var close
    /// How many icons fit next to each other. The Blink bar has the rest.
    private static let room = 8

    var body: some View {
        Group {
            if hider.usesAppList, !hider.isShowing { hidden } else { simple }
        }
        .panelCard()
    }

    private var hidden: some View {
        let apps = hider.hiddenBarApps
        return VStack(alignment: .leading, spacing: 6) {
            PanelHeading("Hidden icons") {
                Button("Show All") { close(); hider.show(all: true) }
                    .buttonStyle(PanelQuietButtonStyle()).padding(.trailing, -6)
            }
            if apps.isEmpty {
                Text("None of the apps you hide are open.").font(.system(size: 12)).foregroundStyle(PanelLook.quiet)
            } else {
                HStack(spacing: 2) {
                    ForEach(apps.prefix(apps.count > Self.room ? Self.room - 1 : Self.room)) { app in
                        Button { close(); hider.reveal(app.id) } label: {
                            Image(nsImage: app.icon).resizable().frame(width: 26, height: 26).padding(5)
                        }
                        .help(app.name)
                        .accessibilityLabel("Open \(app.name)'s menu bar icon")
                    }
                    if apps.count > Self.room {
                        Button { close(); hider.primary() } label: {
                            Text("+\(apps.count - Self.room + 1)").font(.system(size: 12, weight: .semibold)).foregroundStyle(PanelLook.quiet).frame(width: 36, height: 36)
                        }
                        .help("Find one of your hidden icons")
                    }
                }
                .buttonStyle(PanelSurfaceButtonStyle(radius: 10))
                .padding(.horizontal, -5)
                .padding(.bottom, -4)
            }
        }
    }

    private var simple: some View {
        HStack(spacing: 10) {
            Image(systemName: hider.isShowing ? "eye" : "eye.slash").font(.system(size: 14)).foregroundStyle(PanelLook.quiet).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text("Menu bar icons").font(.system(size: 13))
                if hider.usesAppList, settings.hiddenApps.isEmpty {
                    Text("Hold ⌘ and drag icons left of ‹ to hide them").font(.system(size: 11)).foregroundStyle(PanelLook.quiet)
                }
            }
            Spacer(minLength: 4)
            Button(hider.isShowing ? "Hide" : "Show") { close(); hider.toggle() }.buttonStyle(PanelQuietButtonStyle(filled: true))
        }
    }
}

import AppKit
import SwiftUI

/// The small brightness picture that appears when you press a brightness key for an external display,
/// in the same place and style as the one macOS shows for its own screen.
final class BrightnessHUD {
    private let panel: NSPanel
    private let model = HUDModel()
    private var hide: Task<Void, Never>?

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 58), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let host = NSHostingView(rootView: HUDView(model: model))
        host.frame = panel.contentLayoutRect
        panel.contentView = host
    }

    func show(level: Double, name: String, on display: CGDirectDisplayID?) {
        model.level = level
        model.name = name
        let screen = NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == display } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: area.maxX - panel.frame.width - 12, y: area.maxY - panel.frame.height - 8))
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hide?.cancel()
        hide = Task { [panel] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            await NSAnimationContext.runAnimationGroup { $0.duration = 0.3; panel.animator().alphaValue = 0 }
            panel.orderOut(nil)
        }
    }
}

@Observable
private final class HUDModel {
    var level = 0.5
    var name = ""
}

private struct HUDView: View {
    let model: HUDModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sun.max.fill").font(.system(size: 18)).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 6) {
                Text(model.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                ProgressView(value: model.level).progressViewStyle(.linear).tint(.primary)
            }
        }
        .padding(.horizontal, 16)
        .frame(width: 260, height: 58)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(model.name) brightness \(Int((model.level * 100).rounded())) percent")
    }
}

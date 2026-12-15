import AppKit
import SwiftUI
import BellboyCore

/// Vanity: a quick look at yourself, like Hand Mirror.
public final class VanityModule: NSObject, BellboyModule {
    public let info = ModuleInfo(
        id: "vanity", name: "Vanity", role: "Mirror",
        summary: "A small camera mirror under the menu bar, like Hand Mirror, for a quick look before a call.",
        symbol: "person.crop.square.fill", color: .blue
    )
    let settings: VanitySettings
    let cameras = CameraList()
    let mirror: MirrorController
    private let anchor: () -> NSRect

    public init(context: ModuleContext) {
        settings = VanitySettings(defaults: context.defaults)
        anchor = context.anchor
        mirror = MirrorController(preferences: settings, cameras: cameras) { context.openSettings("vanity") }
    }

    public var isOpen: Bool { mirror.isOpen }
    /// True right after a click outside closed the mirror, so the icon's own click doesn't open it again.
    public var justClosedByClick: Bool { mirror.justClosedByClick }
    public func toggle() { mirror.toggle(under: anchor()) }
    public func close() { mirror.close() }

    #if DEBUG
    /// For trying the window out without switching the camera on.
    public func openWithoutCamera() { mirror.open(under: anchor(), camera: false) }
    #endif

    public var actions: [ModuleAction] {
        [ModuleAction(id: "mirror", title: "Open the mirror", shortcut: { [settings] in settings.mirrorShortcut }) { [weak self] in self?.toggle() }]
    }

    public func start() {}
    public func stop() { mirror.close() }

    public func menuItems() -> [NSMenuItem] {
        [NSMenuItem("Mirror", symbol: "person.crop.square", shortcut: settings.mirrorShortcut, target: self, action: #selector(openFromMenu))]
    }

    @objc private func openFromMenu() { toggle() }

    public func settingsPage() -> AnyView {
        cameras.refresh()
        return AnyView(VanityPage(settings: settings, cameras: cameras))
    }

    public func diagnostics() -> [String] {
        CameraList().cameras.map { "Camera:   \($0.name) (\($0.kind))" }
    }
}

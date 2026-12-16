import AppKit
import AVFoundation
import SwiftUI
import BellboyCore

/// Vanity: a quick look at yourself, like Hand Mirror.
public final class VanityModule: NSObject, BellboyModule {
    public let info = ModuleInfo(
        id: "vanity", name: "Vanity", role: "Mirror",
        summary: "A small camera mirror under the menu bar, like Hand Mirror, for a quick look before a call.",
        tagline: "A quick mirror before a call",
        symbol: "person.crop.square.fill", color: .blue
    )
    let settings: VanitySettings
    let cameras = CameraList()
    let mirror: MirrorController
    private let anchor: () -> NSRect
    private let pretends: Bool
    private let returnFocus: () -> Void
    /// The setup's live look at the camera. Made when first needed, because it holds a camera session.
    private lazy var preview = CameraPreviewModel(settings: settings, cameras: cameras)

    public init(context: ModuleContext) {
        settings = VanitySettings(defaults: context.defaults)
        anchor = context.anchor
        pretends = context.pretends
        returnFocus = context.returnFocus
        mirror = MirrorController(preferences: settings, cameras: cameras) { context.openSettings("vanity") }
    }

    public var isOpen: Bool { mirror.isOpen }
    /// True right after a click outside closed the mirror, so the icon's own click doesn't open it again.
    public var justClosedByClick: Bool { mirror.justClosedByClick }
    public func toggle() {
        // A test run opens the window but leaves the camera off.
        if pretends, !mirror.isOpen { return mirror.open(under: anchor(), camera: false) }
        mirror.toggle(under: anchor())
    }
    public func close() { mirror.close() }

    #if DEBUG
    /// For trying the window out without switching the camera on.
    public func openWithoutCamera() { mirror.open(under: anchor(), camera: false) }
    #endif

    public var actions: [ModuleAction] {
        [ModuleAction(id: "mirror", title: "Open the mirror", shortcut: { [settings] in settings.mirrorShortcut }) { [weak self] in self?.toggle() }]
    }

    public func start() {}
    public func stop() {
        mirror.close()
        preview.stop()
    }

    public func panelTiles() -> [PanelTile] {
        [PanelTile(id: "mirror", title: "Mirror", symbol: "person.crop.square", shortcut: settings.mirrorShortcut) { [weak self] in self?.toggle() }]
    }

    public func settingsPage() -> AnyView {
        cameras.refresh()
        return AnyView(VanityPage(settings: settings, cameras: cameras))
    }

    public func setupSteps() -> [SetupStep] {
        let returnFocus = returnFocus, preview = preview
        return [SetupStep(
            id: "vanity.camera", title: "Let Vanity use the camera",
            explanation: "The mirror shows you your camera's picture. I only switch the camera on while the mirror is open, and I never record or send anything.",
            summary: "Only while the mirror is open. I never record anything.",
            symbol: "camera.fill", color: info.color, button: "Allow Camera",
            // Once allowed, show the picture right here, so you can see it works.
            doneView: AnyView(SetupCameraPreview(model: preview)),
            onLeave: { preview.stop() },
            // macOS only asks once. After a no, the switch is in System Settings.
            instructions: {
                AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined ? []
                    : ["Switch on Bellboy in the list that opens."]
            },
            fallback: .privacy("Privacy_Camera", title: "Open Camera Settings"),
            isDone: { AVCaptureDevice.authorizationStatus(for: .video) == .authorized },
            perform: {
                if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                    _ = await AVCaptureDevice.requestAccess(for: .video)
                    returnFocus()
                } else {
                    SetupFallback.privacy("Privacy_Camera", title: "").open()
                }
            }
        )]
    }

    public func diagnostics() -> [String] {
        CameraList().cameras.map { "Camera:   \($0.name) (\($0.kind))" }
    }
}

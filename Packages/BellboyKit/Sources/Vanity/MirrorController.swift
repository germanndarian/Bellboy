import AppKit
import AVFoundation
import Observation
import SwiftUI
import BellboyCore

/// The camera picture under the menu bar icon. Nothing on it and nothing recorded.
/// Everything you can change sits in its right-click menu and in Settings.
final class MirrorController: NSObject {
    nonisolated static let widths: ClosedRange<CGFloat> = 160...960
    /// Small, Medium and Large in the menus.
    nonisolated static let presets: [(String, CGFloat)] = [("Small", 220), ("Medium", 300), ("Large", 440)]

    /// The size for a width, kept inside the limits and true to the shape.
    nonisolated static func size(width: CGFloat, shape: MirrorShape = .rounded) -> NSSize {
        let width = min(max(width, widths.lowerBound), widths.upperBound).rounded()
        return NSSize(width: width, height: (width * shape.ratio).rounded())
    }

    private let preferences: VanitySettings
    private let cameras: CameraList
    private let openSettings: () -> Void
    private let feed = CameraFeed()
    private let popup = PopupWindow(size: MirrorController.size(width: 300))
    private let view = MirrorView(frame: NSRect(origin: .zero, size: MirrorController.size(width: 300)))
    /// True while macOS asks about the camera. Clicking Allow must not close the mirror.
    private var isAsking = false
    /// Goes up on every open and close, so a slow camera can't start a mirror that is already gone.
    private var turn = 0
    private var runningCamera: String?
    private var closeTimer: Timer?

    init(preferences: VanitySettings, cameras: CameraList, openSettings: @escaping () -> Void = {}) {
        self.preferences = preferences
        self.cameras = cameras
        self.openSettings = openSettings
        super.init()
        view.preview.session = feed.session
        popup.contentView = view
        popup.closesOnOutsideClick = { [weak self] in
            guard let self else { return true }
            return preferences.mirrorClosesOnClick && !preferences.mirrorFloats && !isAsking
        }
        popup.onClose = { [weak self] in self?.stop() }
        popup.onMove = { [weak self] in self?.remember() }
        view.currentWidth = { [weak self] in self?.view.bounds.width ?? 300 }
        view.resize = { [weak self] width in self?.resize(to: width) }
        view.resized = { [weak self] in self.map { $0.preferences.mirrorWidth = $0.view.bounds.width } }
        view.canMove = { preferences.mirrorFloats }
        view.contextMenu = { [weak self] in self?.makeMenu() ?? NSMenu() }
        view.takePhoto = { [weak self] in self?.takePhoto() }

        // Changes in Settings show at once on an open mirror.
        Task { [weak self, preferences] in
            let looks = Observations {
                MirrorLook(shape: preferences.mirrorShape, zoom: preferences.mirrorZoom, flip: preferences.mirrorFlip,
                           light: preferences.mirrorLight, camera: preferences.camera, floats: preferences.mirrorFloats)
            }
            for await _ in looks { self?.applyLook() }
        }
    }

    var isOpen: Bool { popup.isVisible }
    var justClosedByClick: Bool { popup.justClosedByClick }

    func toggle(under anchor: NSRect) { isOpen ? close() : open(under: anchor) }

    func close() { popup.dismiss() }

    func open(under anchor: NSRect, camera: Bool = true) {
        guard !isOpen else { return }
        turn += 1
        view.show(message: camera ? nil : "No camera, just testing.")
        let size = Self.size(width: preferences.mirrorWidth, shape: preferences.mirrorShape)
        popup.setContentSize(size)
        if preferences.mirrorFloats, let spot = preferences.mirrorSpot, Self.isOnScreen(spot) {
            popup.present(at: spot)
        } else {
            popup.present(under: anchor)
        }
        applyLook()
        startCloseTimer()
        if camera { Task { await start(turn: turn) } }
    }

    // MARK: Look

    private func applyLook() {
        view.style(shape: preferences.mirrorShape, zoom: preferences.mirrorZoom, flip: preferences.mirrorFlip, light: preferences.mirrorLight)
        guard isOpen else { return }
        resize(to: view.bounds.width, force: true)
        if let runningCamera, runningCamera != chosenCamera?.id { Task { await start(turn: turn) } }
    }

    private func resize(to width: CGFloat, force: Bool = false) {
        let size = Self.size(width: width, shape: preferences.mirrorShape)
        guard force || size != view.bounds.size else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if preferences.mirrorFloats {
            // A floating mirror keeps its top-left corner where you put it.
            let top = NSPoint(x: popup.frame.minX, y: popup.frame.maxY)
            popup.setFrame(NSRect(x: top.x, y: top.y - size.height, width: size.width, height: size.height), display: true)
            popup.invalidateShadow()
        } else {
            popup.place(size: size)
        }
        CATransaction.commit()
    }

    private func remember() {
        guard preferences.mirrorFloats else { return }
        preferences.mirrorSpot = CGPoint(x: popup.frame.minX, y: popup.frame.maxY)
    }

    nonisolated private static func isOnScreen(_ point: CGPoint) -> Bool {
        MainActor.assumeIsolated { NSScreen.screens.contains { $0.frame.insetBy(dx: -1, dy: -1).contains(point) } }
    }

    private func startCloseTimer() {
        closeTimer?.invalidate()
        closeTimer = nil
        guard preferences.mirrorAutoClose > 0, !preferences.mirrorFloats else { return }
        let timer = Timer(timeInterval: TimeInterval(preferences.mirrorAutoClose), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        RunLoop.main.add(timer, forMode: .common)
        closeTimer = timer
    }

    // MARK: Camera

    private var chosenCamera: Camera? {
        Camera.choose(from: cameras.cameras, preferred: preferences.camera, lidClosed: Mac.lidClosed)
    }

    private func start(turn: Int) async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            isAsking = true
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            isAsking = false
            guard allowed else { deny(); return }
        default: deny(); return
        }
        guard turn == self.turn, isOpen else { return }
        cameras.refresh()
        guard let camera = chosenCamera else {
            view.show(message: Mac.lidClosed ? "Open the lid or plug in a camera." : "No camera found.")
            return
        }
        runningCamera = camera.id
        feed.start(camera.id) { [weak self] running in
            guard let self, turn == self.turn, isOpen else { self?.feedIfClosed(); return }
            if running { view.showPicture(flip: preferences.mirrorFlip) } else { view.show(message: "\(camera.name) didn't start.") }
        }
    }

    private func deny() {
        view.show(message: "Bellboy isn't allowed to use the camera.", button: "Open Privacy Settings") {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
        }
    }

    private func feedIfClosed() { if !isOpen { feed.stop() } }

    private func stop() {
        turn += 1
        runningCamera = nil
        closeTimer?.invalidate()
        feed.stop()
        view.hidePicture()
    }

    // MARK: Photo

    /// Space, or Take Photo in the right-click menu.
    @objc func takePhoto() {
        guard runningCamera != nil else { NSSound.beep(); return }
        let size = view.bounds.size, zoom = preferences.mirrorZoom, flip = preferences.mirrorFlip, save = preferences.savePhotos
        view.flash()
        feed.grab { [weak self] frame in
            guard let self, let frame, let photo = Photo.make(from: frame, view: size, zoom: zoom, flip: flip) else { NSSound.beep(); return }
            let saved = Photo.deliver(photo, save: save)
            view.note(saved == nil ? "Copied" : "Copied and saved to Pictures › Bellboy")
        }
    }

    // MARK: Right-click menu

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let camera = NSMenu()
        camera.addItem(choice("Choose for Me", on: preferences.camera.isEmpty, #selector(pickCamera), "") )
        camera.addItem(.separator())
        for item in cameras.cameras { camera.addItem(choice(item.name, on: preferences.camera == item.id, #selector(pickCamera), item.id)) }
        menu.addItem(submenu("Camera", symbol: "camera", camera))

        let size = NSMenu()
        for (name, width) in Self.presets {
            size.addItem(choice(name, on: abs(view.bounds.width - Self.size(width: width, shape: preferences.mirrorShape).width) < 2, #selector(pickSize), width))
        }
        menu.addItem(submenu("Size", symbol: "arrow.up.left.and.arrow.down.right", size))

        let shape = NSMenu()
        for item in MirrorShape.allCases { shape.addItem(choice(item.menuTitle, on: preferences.mirrorShape == item, #selector(pickShape), item.rawValue)) }
        menu.addItem(submenu("Shape", symbol: "circle.square", shape))

        let zoom = NSMenu()
        for factor in [1.0, 1.25, 1.5, 2.0] { zoom.addItem(choice(Self.zoomTitle(factor), on: preferences.mirrorZoom == factor, #selector(pickZoom), factor)) }
        menu.addItem(submenu("Zoom", symbol: "plus.magnifyingglass", zoom))

        let light = NSMenu()
        for item in MirrorLight.allCases { light.addItem(choice(item.title, on: preferences.mirrorLight == item, #selector(pickLight), item.rawValue)) }
        menu.addItem(submenu("Light Ring", symbol: "lightbulb", light))

        menu.addItem(.separator())
        let photo = NSMenuItem(title: "Take Photo", action: #selector(takePhoto), keyEquivalent: " ")
        photo.keyEquivalentModifierMask = []
        photo.target = self
        photo.image = NSImage(systemSymbolName: "camera.shutter.button", accessibilityDescription: nil)
        photo.isEnabled = runningCamera != nil
        menu.addItem(photo)
        menu.addItem(toggle("Flip Like a Mirror", symbol: "arrow.left.and.right.righttriangle.left.righttriangle.right", on: preferences.mirrorFlip, #selector(flip)))
        menu.addItem(toggle("Keep Open as a Window", symbol: "pin", on: preferences.mirrorFloats, #selector(float)))
        let effects = NSMenuItem(title: "Video Effects…", action: #selector(videoEffects), keyEquivalent: "")
        effects.target = self
        effects.image = NSImage(systemSymbolName: "wand.and.stars", accessibilityDescription: nil)
        effects.isEnabled = runningCamera != nil
        menu.addItem(effects)

        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Mirror Settings…", action: #selector(showSettings), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)
        let close = NSMenuItem(title: "Close Mirror", action: #selector(closeFromMenu), keyEquivalent: "\u{1b}")
        close.keyEquivalentModifierMask = []
        close.target = self
        menu.addItem(close)
        return menu
    }

    nonisolated static func zoomTitle(_ factor: Double) -> String {
        factor == 1 ? "Actual Size" : String(format: "%g×", factor)
    }

    private func submenu(_ title: String, symbol: String, _ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        item.submenu = menu
        return item
    }

    private func choice(_ title: String, on: Bool, _ action: Selector, _ value: Any) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        item.representedObject = value
        return item
    }

    private func toggle(_ title: String, symbol: String, on: Bool, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }

    @objc private func pickCamera(_ sender: NSMenuItem) { preferences.camera = sender.representedObject as? String ?? "" }
    @objc private func pickShape(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let shape = MirrorShape(rawValue: raw) { preferences.mirrorShape = shape }
    }
    @objc private func pickZoom(_ sender: NSMenuItem) { preferences.mirrorZoom = sender.representedObject as? Double ?? 1 }
    @objc private func pickLight(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let light = MirrorLight(rawValue: raw) { preferences.mirrorLight = light }
    }
    @objc private func pickSize(_ sender: NSMenuItem) {
        guard let width = sender.representedObject as? CGFloat else { return }
        resize(to: width)
        preferences.mirrorWidth = view.bounds.width
    }
    @objc private func flip() { preferences.mirrorFlip.toggle() }
    @objc private func float() {
        preferences.mirrorFloats.toggle()
        if preferences.mirrorFloats { remember() }
    }
    /// Apple's own panel for Portrait, Studio Light, Center Stage and backgrounds. It works while a camera runs.
    @objc private func videoEffects() { AVCaptureDevice.showSystemUserInterface(.videoEffects) }
    @objc private func showSettings() { openSettings() }
    @objc private func closeFromMenu() { close() }
}

/// Everything about how the mirror looks, so a change to any of it redraws it.
private struct MirrorLook: Equatable, Sendable {
    var shape: MirrorShape, zoom: Double, flip: Bool, light: MirrorLight, camera: String, floats: Bool
}

extension MirrorShape {
    var menuTitle: String { self == .rounded ? "Rounded Rectangle" : "Circle" }
}

/// The picture itself, plus a short message for when there is no picture to show.
/// Drag an edge or corner, or pinch, to change its size. Floating mirrors move when you drag the middle.
final class MirrorView: NSView {
    let preview = AVCaptureVideoPreviewLayer()
    private var messageView: NSView?
    private var shape = MirrorShape.rounded
    private var zoom = 1.0
    var currentWidth: () -> CGFloat = { 300 }
    var resize: (CGFloat) -> Void = { _ in }
    var resized: () -> Void = {}
    var canMove: () -> Bool = { false }
    var contextMenu: () -> NSMenu = { NSMenu() }
    var takePhoto: () -> Void = {}
    private var drag: (start: NSPoint, width: CGFloat, edge: MirrorEdge)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor(Color(hex: 0x2A2C30)).cgColor
        layer?.borderColor = NSColor.white.cgColor
        preview.videoGravity = .resizeAspectFill
        preview.frame = bounds
        preview.opacity = 0
        layer?.addSublayer(preview)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Mirror")
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func style(shape: MirrorShape, zoom: Double, flip: Bool, light: MirrorLight) {
        self.shape = shape
        self.zoom = zoom
        layer?.borderWidth = light.width
        layer?.borderColor = NSColor.white.withAlphaComponent(light == .bright ? 1 : 0.85).cgColor
        mirror(flip)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.cornerRadius = shape == .circle ? bounds.height / 2 : 16
        preview.frame = bounds
        preview.setAffineTransform(CGAffineTransform(scaleX: zoom, y: zoom))
        CATransaction.commit()
        messageView?.frame = bounds
    }

    override func menu(for event: NSEvent) -> NSMenu? { contextMenu() }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 { takePhoto() } else { super.keyDown(with: event) }
    }

    /// A quick white flash, like a camera.
    func flash() {
        let light = CALayer()
        light.frame = bounds
        light.backgroundColor = NSColor.white.cgColor
        layer?.addSublayer(light)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.9
        fade.toValue = 0
        fade.duration = 0.35
        light.opacity = 0
        light.add(fade, forKey: "flash")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { light.removeFromSuperlayer() }
    }

    /// A short line at the bottom of the picture that fades away.
    func note(_ text: String) {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .white
        label.alignment = .center
        label.wantsLayer = true
        label.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.55).cgColor
        label.layer?.cornerRadius = 10
        label.sizeToFit()
        let width = min(bounds.width - 24, label.frame.width + 20)
        label.frame = NSRect(x: (bounds.width - width) / 2, y: 12, width: width, height: 22)
        addSubview(label)
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            await NSAnimationContext.runAnimationGroup { $0.duration = 0.3; label.animator().alphaValue = 0 }
            label.removeFromSuperview()
        }
    }

    // MARK: Resizing and moving

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        let edge = MirrorEdge(at: convert(event.locationInWindow, from: nil), in: bounds)
        (edge?.cursor ?? (canMove() ? .openHand : .arrow)).set()
    }

    override func mouseExited(with event: NSEvent) { if drag == nil { NSCursor.arrow.set() } }

    override func mouseDown(with event: NSEvent) {
        guard let edge = MirrorEdge(at: convert(event.locationInWindow, from: nil), in: bounds) else {
            if canMove() { window?.performDrag(with: event) }
            return
        }
        drag = (screenPoint(of: event), currentWidth(), edge)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag else { return }
        let now = screenPoint(of: event)
        resize(drag.edge.width(from: drag.width, moved: NSPoint(x: now.x - drag.start.x, y: now.y - drag.start.y)))
        drag.edge.cursor.set()
    }

    /// The window moves while it grows, so measure on the screen, not in the window.
    private func screenPoint(of event: NSEvent) -> NSPoint {
        event.window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
    }

    override func mouseUp(with event: NSEvent) {
        guard drag != nil else { return }
        drag = nil
        resized()
    }

    override func magnify(with event: NSEvent) {
        resize(currentWidth() * (1 + event.magnification))
        if event.phase == .ended || event.phase == .cancelled { resized() }
    }

    // MARK: Picture

    /// Fades the picture in once the camera runs.
    func showPicture(flip: Bool) {
        show(message: nil)
        mirror(flip)
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        preview.opacity = 1
        CATransaction.commit()
    }

    /// Flipped, it moves like a real mirror. Unflipped, you see what others see on a call.
    private func mirror(_ flip: Bool) {
        guard let connection = preview.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = flip
    }

    func hidePicture() { preview.opacity = 0 }

    func show(message: String?, button: String? = nil, action: @escaping () -> Void = {}) {
        messageView?.removeFromSuperview()
        messageView = nil
        guard let message else { return }
        let host = NSHostingView(rootView: VStack(spacing: 10) {
            Text(message).multilineTextAlignment(.center)
            if let button { Button(button, action: action) }
        }
        .font(.system(size: 13))
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark))
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        messageView = host
    }
}

/// Which edge or corner of the mirror the pointer is on.
nonisolated struct MirrorEdge: Equatable {
    var left = false, right = false, bottom = false
    /// How close to an edge counts as on it.
    static let reach: CGFloat = 12

    init?(at point: NSPoint, in bounds: NSRect) {
        left = point.x < bounds.minX + Self.reach
        right = point.x > bounds.maxX - Self.reach
        bottom = point.y < bounds.minY + Self.reach
        // The top edge hangs from the menu bar, so it never moves.
        guard left || right || bottom else { return nil }
    }

    init(left: Bool = false, right: Bool = false, bottom: Bool = false) {
        self.left = left
        self.right = right
        self.bottom = bottom
    }

    /// The mirror stays centred under the icon, so a side edge moves half as far as the width changes.
    func width(from start: CGFloat, moved: NSPoint) -> CGFloat {
        let sideways = right ? moved.x * 2 : left ? -moved.x * 2 : 0
        let downwards = bottom ? -moved.y * 16 / 9 : 0
        return start + (abs(sideways) >= abs(downwards) ? sideways : downwards)
    }

    @MainActor var cursor: NSCursor {
        let position: NSCursor.FrameResizePosition = switch (left, right, bottom) {
        case (true, _, true): .bottomLeft
        case (_, true, true): .bottomRight
        case (true, _, _): .left
        case (_, true, _): .right
        default: .bottom
        }
        return .frameResize(position: position, directions: .all)
    }
}

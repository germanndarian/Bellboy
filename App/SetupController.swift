import AppKit
import BellboyCore
import SwiftUI

/// Owns the setup window and the small card that floats beside System Settings.
final class SetupController: NSObject, NSWindowDelegate {
    static let windowTitle = "Set Up Bellboy"

    let model: SetupModel
    private let general: GeneralSettings
    private var window: NSWindow?
    private var helper: NSPanel?
    private var timer: Timer?

    init(app: AppDelegate, general: GeneralSettings, login: LoginItem) {
        self.general = general
        model = SetupModel(app: app, general: general, login: login)
        super.init()
        model.close = { [weak self] in self?.window?.close() }
        model.helperChanged = { [weak self] in self?.updateHelper() }
        model.cameBack = { [weak self] in self?.bringBack() }
    }

    var isVisible: Bool { window?.isVisible == true }
    /// Called after the window closed, however that happened.
    var closed: () -> Void = {}

    /// Opens the setup from the start, or only one part's open steps. `again` also shows what is already done.
    func show(part: String? = nil, again: Bool = false) {
        model.begin(focus: part, again: again)
        let window = self.window ?? makeWindow()
        self.window = window
        if !window.isVisible { window.center() }
        if timer == nil {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.model.poll() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        bringBack()
    }

    /// Puts the window in front again, after a prompt of macOS took the focus away.
    func bringBack() {
        guard let window else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // Bellboy has no Dock icon, so macOS may not hand it the focus. Show the window on top anyway.
        window.orderFrontRegardless()
    }

    private func makeWindow() -> NSWindow {
        let size = SetupView.size
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: true)
        window.title = Self.windowTitle
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        // The screen draws under the invisible title bar, so the window is exactly as big as the screen.
        let host = NSHostingView(rootView: SetupView(model: model))
        host.sizingOptions = []
        window.contentView = host
        window.setFrame(NSRect(origin: .zero, size: size), display: false)
        window.delegate = self
        return window
    }

    #if DEBUG
    var helperIsVisible: Bool { helper?.isVisible == true }
    #endif

    /// Closing the window at any point counts as "later": nothing is lost, and Settings can open it again.
    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        model.end()
        general.setupDone = true
        closed()
    }

    // MARK: The floating card

    private func updateHelper() {
        guard let step = model.helperStep, isVisible else {
            helper?.orderOut(nil)
            return
        }
        let panel = helper ?? makeHelper()
        helper = panel
        let host = NSHostingView(rootView: SetupHelperView(model: model, step: step))
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        // Top right, where notifications appear and where it doesn't cover the list in System Settings.
        if let area = (window?.screen ?? NSScreen.main)?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: area.maxX - panel.frame.width - 12, y: area.maxY - 12))
        }
        panel.orderFrontRegardless()
    }

    private func makeHelper() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }
}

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
    /// When the window last came up. Its first fitting happens without a visible jump.
    private var opened = Date.distantPast

    init(app: AppDelegate, general: GeneralSettings, login: LoginItem) {
        self.general = general
        model = SetupModel(app: app, general: general, login: login)
        super.init()
        model.close = { [weak self] in self?.window?.close() }
        model.helperChanged = { [weak self] in self?.updateHelper() }
        model.cameBack = { [weak self] in self?.bringBack() }
        model.heightChanged = { [weak self] in self?.fitWindow() }
    }

    var isVisible: Bool { window?.isVisible == true }
    /// Called after the window closed, however that happened.
    var closed: () -> Void = {}

    /// Opens the setup from the start, or only one part's open steps. `again` also shows what is already done.
    func show(part: String? = nil, again: Bool = false) {
        model.begin(focus: part, again: again)
        let window = self.window ?? makeWindow()
        self.window = window
        if !window.isVisible {
            fitWindow(animated: false)
            window.center()
            opened = .now
        }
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
        let size = CGSize(width: SetupView.width, height: SetupView.height(for: model.contentHeight))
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

    /// Makes the window as tall as the screen in it needs. The bottom edge stays where it is,
    /// so the buttons never move under the pointer.
    private func fitWindow(animated: Bool = true) {
        guard let window else { return }
        var frame = window.frame
        let height = SetupView.height(for: model.contentHeight)
        guard abs(frame.height - height) >= 1 else { return }
        frame.size.height = height
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if animated, window.isVisible, !calm, Date.now.timeIntervalSince(opened) > 0.5 {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                window.animator().setFrame(frame, display: true)
            }
        } else {
            window.setFrame(frame, display: true)
        }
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

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import IOKit.pwr_mgt
import Observation
import BellboyCore

/// What a Clean Screen cover shows, kept current while it is up.
@Observable public final class CleaningState {
    /// When the lock lets go by itself.
    public internal(set) var ends: Date
    /// True while another app (a password field) holds the keyboard, so the lock can't reach it.
    public internal(set) var keyboardHeld: Bool
    public let limit: TimeInterval = CleaningMode.limit
    @ObservationIgnored private let onFinish: () -> Void

    public init(ends: Date, keyboardHeld: Bool = false, finish: @escaping () -> Void = {}) {
        self.ends = ends
        self.keyboardHeld = keyboardHeld
        onFinish = finish
    }

    /// What the cover's button calls.
    public func finish() { onFinish() }
}

/// Clean Screen: a dark cover on every screen while you wipe it, with the keyboard and trackpad locked so nothing
/// gets typed or clicked by accident. The button in the middle ends it.
///
/// It must never leave the Mac locked. The lock is an event tap, which macOS drops when Bellboy ends, and it also
/// ends by itself after five minutes, or when the screen locks, sleeps or changes.
final class CleaningMode {
    static let limit: TimeInterval = 5 * 60

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var covers: [NSWindow] = []
    private var timer: Timer?
    private var ends = Date.now
    private var observers: [(NotificationCenter, any NSObjectProtocol)] = []
    private var presentation: NSApplication.PresentationOptions = []
    private let screenAwake = SleepAssertion(type: kIOPMAssertPreventUserIdleDisplaySleep)
    private var state: CleaningState?
    /// The Bellboy app draws the cover in the setup's look. Without it, a plain cover of this part's own.
    var makeCover: ((CleaningState) -> NSView)?
    private var fades: Bool { !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    var isOn: Bool { tap != nil }

    func start() {
        guard !isOn else { return }
        // Without the lock there is nothing to show, and macOS only allows it with Accessibility.
        guard AXIsProcessTrusted() else { return askForAccess() }
        guard lockInput() else { return }

        screenAwake.set(true)
        ends = .now.addingTimeInterval(Self.limit)
        state = CleaningState(ends: ends) { [weak self] in self?.end() }
        presentation = NSApp.presentationOptions
        NSApp.activate(ignoringOtherApps: true)
        NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching]
        covers = NSScreen.screens.filter { !($0.displayID.map(Mac.isBellboyScreen) ?? false) }.map(cover)
        // No cover means no button to get out with.
        guard !covers.isEmpty else { return end() }
        tick()

        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        watch()
    }

    func end() {
        // The lock goes first, so nothing below can keep the keyboard from coming back.
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        guard tap != nil else { return }
        tap = nil
        source = nil
        timer?.invalidate()
        timer = nil
        observers.forEach { $0.0.removeObserver($0.1) }
        observers = []
        // Input is already back, so fading the covers away holds nothing up.
        let leaving = covers
        covers = []
        state = nil
        if fades {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.22
                leaving.forEach { $0.animator().alphaValue = 0 }
            }, completionHandler: { MainActor.assumeIsolated { leaving.forEach { $0.orderOut(nil) } } })
        } else {
            leaving.forEach { $0.orderOut(nil) }
        }
        NSApp.presentationOptions = presentation
        screenAwake.set(false)
    }

    // MARK: The lock

    /// Everything that types, clicks or swipes, as event numbers: right and other mouse buttons (3, 4, 7, 25 to 27),
    /// keys (10, 12), media and brightness keys (14), scrolling (22), tablets (23, 24), trackpad gestures (18 to 20,
    /// 29 to 32) and force clicks (34). The pointer still moves and clicks, so you can reach the button: a click
    /// anywhere else lands on the cover.
    nonisolated static let blocked: [UInt32] = [3, 4, 7, 10, 12, 14, 18, 19, 20, 22, 23, 24, 25, 26, 27, 29, 30, 31, 32, 34]

    nonisolated static func swallows(_ type: UInt32, flags: CGEventFlags) -> Bool {
        // Letting go of ⌃ or ⌥ goes through, or macOS would think the shortcut that started this is still held.
        if type == CGEventType.flagsChanged.rawValue {
            return !flags.intersection([.maskShift, .maskControl, .maskAlternate, .maskCommand, .maskSecondaryFn]).isEmpty
        }
        return blocked.contains(type)
    }

    private func lockInput() -> Bool {
        let mask = Self.blocked.reduce(CGEventMask(0)) { $0 | CGEventMask(1) << $1 }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, info in
            // macOS switches a slow tap off. Switch it straight back on.
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let info {
                    // The tap runs on the main thread, where it was added.
                    nonisolated(unsafe) let owner = info
                    MainActor.assumeIsolated {
                        if let tap = Unmanaged<CleaningMode>.fromOpaque(owner).takeUnretainedValue().tap {
                            CGEvent.tapEnable(tap: tap, enable: true)
                        }
                    }
                }
                return Unmanaged.passUnretained(event)
            }
            return CleaningMode.swallows(type.rawValue, flags: event.flags) ? nil : Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.tap = tap
        self.source = source
        return true
    }

    // MARK: The cover

    private func cover(_ screen: NSScreen) -> NSWindow {
        let window = CoverWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        if let state, let makeCover {
            window.contentView = makeCover(state)
        } else {
            window.contentView = CleaningCover { [weak self] in self?.end() }
        }
        window.setFrame(screen.frame, display: true)
        window.alphaValue = fades ? 0 : 1
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        if fades {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.3
                window.animator().alphaValue = 1
            }
        }
        return window
    }

    private func tick() {
        let left = ends.timeIntervalSinceNow
        guard left > 0 else { return end() }
        // A password field elsewhere can hold the keyboard where no lock reaches it. Say so instead of pretending.
        let held = IsSecureEventInputEnabled()
        if state?.keyboardHeld != held { state?.keyboardHeld = held }
        covers.forEach { ($0.contentView as? CleaningCover)?.show(left: left, keyboardHeld: held) }
    }

    /// Ends the moment the screen is no longer the one that was covered.
    private func watch() {
        let finish: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.end() }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observers.append((workspace, workspace.addObserver(forName: name, object: nil, queue: .main, using: finish)))
        }
        let distributed = DistributedNotificationCenter.default()
        observers.append((distributed, distributed.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main, using: finish)))
        // Hiding the Dock reports a screen change too, so only a screen that really changed counts.
        let frames = NSScreen.screens.map(\.frame)
        let center = NotificationCenter.default
        observers.append((center, center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if NSScreen.screens.map(\.frame) != frames { self?.end() }
            }
        }))
    }

    private func askForAccess() {
        let alert = NSAlert()
        alert.messageText = "Clean Screen needs Accessibility"
        alert.informativeText = "That is what lets Bellboy lock the keyboard and trackpad while you wipe. Switch Bellboy on in System Settings, then choose Clean Screen again."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }
}

private final class CoverWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

private final class DoneButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The plain cover over one screen, for when the app draws none of its own, with the way out in its middle.
final class CleaningCover: NSView {
    private let done: () -> Void
    private let note = NSTextField(labelWithString: "")
    private let countdown = NSTextField(labelWithString: "")

    init(done: @escaping () -> Void) {
        self.done = done
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 500))
        appearance = NSAppearance(named: .darkAqua)

        // The one way out, so it is a solid white pill: a standard button fades to nearly nothing on the gray
        // whenever its window isn't the active one.
        let button = DoneButton(title: "", target: self, action: #selector(finish))
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.backgroundColor = NSColor.white.cgColor
        button.layer?.cornerRadius = 22
        button.attributedTitle = NSAttributedString(string: "Done Cleaning", attributes: [
            .font: NSFont.systemFont(ofSize: 15, weight: .semibold), .foregroundColor: NSColor(white: 0.1, alpha: 1),
        ])
        button.widthAnchor.constraint(equalToConstant: 180).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        note.font = .systemFont(ofSize: 15, weight: .medium)
        note.textColor = .white
        countdown.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        countdown.textColor = NSColor.white.withAlphaComponent(0.75)

        let stack = NSStackView(views: [button, note, countdown])
        stack.orientation = .vertical
        stack.spacing = 8
        stack.setCustomSpacing(18, after: button)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        show(left: CleaningMode.limit, keyboardHeld: false)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show(left: TimeInterval, keyboardHeld: Bool) {
        note.stringValue = keyboardHeld
            ? "Another app is holding the keyboard, so it isn't locked."
            : "Keyboard and trackpad are locked."
        let seconds = Int(left.rounded(.up))
        countdown.stringValue = "Unlocks by itself in \(seconds / 60):\(String(format: "%02d", seconds % 60))"
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.04, alpha: 0.78).setFill()
        dirtyRect.fill()
    }

    @objc private func finish() { done() }
}

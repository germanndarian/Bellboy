#if DEBUG
import AppKit
import SwiftUI
import BellboyCore
import Breeze
import Afterglow
import Sleepless

/// `Bellboy --snapshots <folder>` draws every Settings page to a PNG, with a throwaway settings file.
enum Snapshots {
    static func write(to folder: URL) {
        // Pictures go into the public README: nothing in them may hint at where this Mac is.
        AfterglowPictures.sunTimes = ("7:12", "19:48")
        BreezePictures.useSample()
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "bellboy-snapshots-\(UUID().uuidString)").path)!
        let delegate = AppDelegate(defaults: defaults)
        for page in ["general"] + delegate.modules.map(\.info.id) {
            let navigation = SettingsNavigation()
            navigation.page = page
            let view = SettingsView(app: delegate, general: delegate.general, login: LoginItem(), navigation: navigation)
            for look in [NSAppearance.Name.aqua, .darkAqua] {
                app.appearance = NSAppearance(named: look)
                // Breeze's page is worth seeing down to its curve.
                save(view.frame(width: 820, height: page == "breeze" ? 760 : 620), to: folder.appending(path: "settings-\(page)-\(look == .aqua ? "light" : "dark").png"))
            }
        }
        setupPictures(delegate, to: folder)
        panelPictures(to: folder)
        updatePictures(to: folder)
        // The icons are drawn black on white, so not in the dark look the pictures above end with.
        app.appearance = NSAppearance(named: .aqua)
        save(cleaningPicture(), to: folder.appending(path: "clean-screen.png"), settle: 0.6)
        for (name, state) in [("off", StatusIcon.State.off), ("awake", .awake), ("lid", .lidClosed)] {
            save(Image(nsImage: StatusIcon.image(state)).interpolation(.high).resizable().frame(width: 176, height: 128).padding(20).background(.white), to: folder.appending(path: "icon-\(name).png"))
        }
        save(Image(nsImage: StatusIcon.image(.awake, fan: 20)).interpolation(.high).resizable().frame(width: 320, height: 128).padding(20).background(.white), to: folder.appending(path: "icon-fan.png"))
    }

    /// The panel with every part on, from a test run's made-up displays and apps. No ground behind it: the README draws its own.
    private static func panelPictures(to folder: URL) {
        let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "bellboy-panel-\(UUID().uuidString)").path)!
        defaults.set(["blink": true], forKey: "parts")
        let delegate = AppDelegate(defaults: defaults)
        delegate.isSandbox = true
        delegate.sleepless.setOn(true)
        // An hour from the 9:41 in the README's menu bar.
        SleeplessPictures.until = "10:41"
        defer { SleeplessPictures.until = nil }
        for look in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: look)
            let parts = delegate.activeModules
            let view = PanelView(cards: parts.compactMap { part in part.panelCard().map { PanelView.Card(id: part.info.id, view: $0) } },
                                 tiles: parts.flatMap { $0.panelTiles() }, close: {}, settings: {}, resize: { _ in }, onGlass: false)
            save(view, to: folder.appending(path: "panel-\(look == .aqua ? "light" : "dark").png"))
        }
    }

    /// Clean Screen over a made-up desktop. The live glass blurs what is behind it, so the picture blurs its own.
    private static func cleaningPicture() -> some View {
        let desktop = ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.24, green: 0.36, blue: 0.62), Color(red: 0.62, green: 0.38, blue: 0.52), Color(red: 0.93, green: 0.62, blue: 0.42)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RoundedRectangle(cornerRadius: 14).fill(.white).frame(width: 560, height: 420).offset(x: 110, y: 150)
            RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.13)).frame(width: 480, height: 380).offset(x: 690, y: 230)
            Rectangle().fill(Color.white.opacity(0.85)).frame(height: 30)
        }
        .frame(width: 1440, height: 900)
        return ZStack {
            desktop.blur(radius: 28).drawingGroup()
            Color(white: 0.06).opacity(0.66)
            CleaningCoverView(state: CleaningState(ends: .now.addingTimeInterval(4 * 60 + 32)), glass: false)
        }
        .frame(width: 1440, height: 900)
        .clipped()
        .environment(\.setupStill, true)
    }

    /// The panel's card for a new version, for the README.
    private static func updatePictures(to folder: URL) {
        let updates = Updates()
        updates.show(.available("2.2"))
        for look in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: look)
            save(UpdateCard(updates: updates).frame(width: PanelLook.width - PanelLook.margin * 2), to: folder.appending(path: "update-\(look == .aqua ? "light" : "dark").png"))
        }
    }

    /// Every screen of the setup, plus the tiles while one waits and once all are on, and the floating card.
    private static func setupPictures(_ delegate: AppDelegate, to folder: URL) {
        let model = SetupModel(app: delegate, general: delegate.general, login: LoginItem())
        model.showsEverything = true
        model.begin()
        func screen() -> some View { SetupView(model: model).environment(\.setupStill, true) }
        for look in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: look)
            let mode = look == .aqua ? "light" : "dark"
            model.pretendDone = []
            for (position, page) in model.pages.enumerated() {
                model.show(page: position)
                save(screen(), to: folder.appending(path: "setup-\(position + 1)-\(page.id)-\(mode).png"))
            }
            guard let position = model.pages.firstIndex(where: { $0.id == "grants" }) else { continue }
            // One tile waits for System Settings, the ones before it are on already.
            if let step = model.grants.last(where: { !$0.instructions().isEmpty }) {
                model.pretendDone = Set(model.grants.prefix { $0.id != step.id }.map(\.id))
                model.show(page: position, waiting: step.id, since: .now.addingTimeInterval(-3))
                save(screen(), to: folder.appending(path: "setup-state-waiting-\(mode).png"))
                save(SetupHelperView(model: model, step: step).padding(20).environment(\.setupStill, true),
                     to: folder.appending(path: "setup-state-card-\(mode).png"))
            }
            model.pretendDone = Set(model.grants.map(\.id))
            model.show(page: position)
            save(screen(), to: folder.appending(path: "setup-state-done-\(mode).png"))
            model.pretendDone = []
        }
    }

    private static func save(_ view: some View, to file: URL, settle: TimeInterval = 0.3) {
        let host = NSHostingView(rootView: view.environment(\.controlActiveState, .key))
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 10, height: 10), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.orderFrontRegardless()
        // Screens that animate in need a moment before they look the way you'd see them.
        RunLoop.main.run(until: .now + settle)
        guard let picture = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: picture)
        try? picture.representation(using: .png, properties: [:])?.write(to: file)
        window.orderOut(nil)
    }
}

/// `Bellboy --tour <folder> "open panel" "click 100 66" "shot on"` uses the running app and takes pictures of its windows.
enum Tour {
    static func startIfAsked(_ app: AppDelegate) {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--tour"), index + 1 < arguments.count else { return }
        // What a tour says should be there right away, also when Bellboy restarts halfway.
        setlinebuf(stdout)
        let folder = URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        Task {
            try? await Task.sleep(for: .seconds(3))
            for step in arguments[(index + 2)...] {
                let words = step.split(separator: " ").map(String.init)
                if words[0] == "drag" { await drag(words); continue }
                run(words, app, folder)
                try? await Task.sleep(for: .milliseconds(600))
            }
        }
    }

    /// `drag right 100` grabs the middle of that edge of the open window and pulls it that far, like a person would.
    /// Edges: right, left, bottom, corner. Positive pulls outwards.
    private static func drag(_ words: [String]) async {
        guard let window, words.count == 3, let distance = Double(words[2]) else { print("drag: no window"); return }
        let frame = window.frame
        let start: NSPoint, step: NSPoint
        switch words[1] {
        case "left": start = NSPoint(x: frame.minX + 4, y: frame.midY); step = NSPoint(x: -1, y: 0)
        case "bottom": start = NSPoint(x: frame.midX, y: frame.minY + 4); step = NSPoint(x: 0, y: -1)
        case "corner": start = NSPoint(x: frame.maxX - 4, y: frame.minY + 4); step = NSPoint(x: 1, y: -1)
        default: start = NSPoint(x: frame.maxX - 4, y: frame.midY); step = NSPoint(x: 1, y: 0)
        }
        func send(_ type: NSEvent.EventType, at screen: NSPoint) {
            let point = NSPoint(x: screen.x - window.frame.minX, y: screen.y - window.frame.minY)
            if let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                NSApp.postEvent(event, atStart: false)
            }
        }
        send(.leftMouseDown, at: start)
        for part in 1...10 {
            try? await Task.sleep(for: .milliseconds(40))
            let moved = distance * Double(part) / 10
            send(.leftMouseDragged, at: NSPoint(x: start.x + step.x * moved, y: start.y + step.y * moved))
        }
        try? await Task.sleep(for: .milliseconds(40))
        send(.leftMouseUp, at: NSPoint(x: start.x + step.x * distance, y: start.y + step.y * distance))
        try? await Task.sleep(for: .milliseconds(300))
        print("after drag \(words[1]) \(Int(distance)): \(window.frame)")
    }

    private static let menus = MenuWatch()

    /// Tells when one of Bellboy's menus has opened. A menu holds the main thread while it is open, so this runs from a timer.
    private final class MenuWatch: NSObject {
        var opened: ((NSMenu) -> Void)?
        private var menu: NSMenu?

        override init() {
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(began), name: NSMenu.didBeginTrackingNotification, object: nil)
        }

        @objc private func began(_ note: Notification) {
            guard opened != nil else { return }
            menu = note.object as? NSMenu
            RunLoop.main.add(Timer(timeInterval: 0.8, target: self, selector: #selector(look), userInfo: nil, repeats: false), forMode: .common)
        }

        @objc private func look() {
            guard let menu, let opened else { return }
            self.opened = nil
            opened(menu)
        }
    }

    private static var window: NSWindow? {
        NSApp.windows.first { $0.isVisible && $0.title == SetupController.windowTitle }
            ?? NSApp.windows.first { $0.isVisible && $0.className.contains("PopupWindow") }
            ?? NSApp.windows.first { $0.isVisible && $0.title == "Bellboy Settings" }
    }

    private static func run(_ words: [String], _ app: AppDelegate, _ folder: URL) {
        switch words[0] {
        case "open":
            if words[1] == "settings" {
                app.showSettings(words.count > 2 ? words[2] : nil)
            } else if words[1] == "setup" {
                // "open setup all" shows every part's steps, done or not. "open setup blink" only one part's.
                app.setup.model.showsEverything = words.count > 2 && words[2] == "all"
                app.showSetup(part: words.count > 2 && words[2] != "all" ? words[2] : nil)
            } else {
                app.status?.perform(words[1])
            }
        case "setup":
            // The same calls the buttons make. "next" on an open step would really ask macOS, so use "skip" there.
            let model = app.setup.model
            switch words[1] {
            case "next": model.primary()
            case "skip": model.skip()
            case "back": model.back()
            case "status": break
            default: print("unknown setup step \(words[1])")
            }
            print("setup: page \(model.index + 1) of \(model.pages.count) (\(model.current.id)), button \"\(model.primaryTitle)\", skip \(model.canSkip), window \(app.setup.isVisible), card \(app.setup.helperIsVisible), done flag \(app.general.setupDone)")
        case "click":
            guard let window, let x = Double(words[1]), let y = Double(words[2]) else { print("click: no window"); return }
            let point = NSPoint(x: x, y: window.frame.height - y)
            // Held for a moment, like a person's click: SwiftUI's buttons ignore one that is over at once.
            for (type, delay) in [(NSEvent.EventType.leftMouseDown, 0.0), (.leftMouseUp, 0.09)] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)
                    if let event { NSApp.postEvent(event, atStart: false) }
                }
            }
        case "shot":
            guard let window, let view = window.contentView, let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { print("\(words[1]): no window"); return }
            view.cacheDisplay(in: view.bounds, to: picture)
            try? picture.representation(using: .png, properties: [:])?.write(to: folder.appending(path: words[1] + ".png"))
            print("\(words[1]): \(window.frame), key \(window.isKeyWindow)")
        case "busy":
            WindowPictures.isBusy = words[1] == "on"
        case "look":
            NSApp.appearance = NSAppearance(named: words[1] == "dark" ? .darkAqua : .aqua)
            if let panel = app.panelPreview { WindowPictures.showBackdrop(behind: panel.frame) }
        case "real":
            // The panel as it really looks, glass and all, over a plain ground.
            guard let panel = app.panelPreview else { print("real: needs --panel"); return }
            WindowPictures.showBackdrop(behind: panel.frame)
            RunLoop.main.run(until: .now + 0.5)
            WindowPictures.save([panel.picture], to: folder.appending(path: words[1] + ".png"))
        case "awake":
            // "awake off", "awake 72" for minutes.
            if let minutes = Int(words[1]) { app.sleepless.keepAwake(minutes: minutes) } else { app.sleepless.setOn(words[1] == "on") }
        case "battery":
            // "battery charging", "battery helping", "battery battery", "battery full", "battery resting".
            SleeplessPictures.showBattery(words[1])
            app.showPanelPreview()
            if let panel = app.panelPreview { WindowPictures.showBackdrop(behind: panel.frame) }
        case "update":
            // "update available", "update downloading 40", "update ready", "update failed", "update idle".
            let share = words.count > 2 ? Double(words[2]).map { $0 / 100 } : nil
            switch words[1] {
            case "available": app.updates.show(.available("2.2"))
            case "downloading": app.updates.show(.downloading(share))
            case "ready": app.updates.show(.ready("2.2"))
            case "failed": app.updates.show(.failed("I can't reach GitHub right now."))
            // These two are real, for trying an update.
            case "check": app.updates.check()
            case "state": print("update: \(app.updates.phase), by itself \(app.updates.installsItself)")
            default: app.updates.show(.idle)
            }
        case "part":
            // "part blink off": which cards show. Opens the panel again to show it.
            if let module = app.modules.first(where: { $0.info.id == words[1] }) { app.set(module, on: words[2] == "on") }
            app.showPanelPreview()
            if let panel = app.panelPreview { WindowPictures.showBackdrop(behind: panel.frame) }
        case "menu":
            // "menu 349 123 more 3": clicks there, photographs the menu that opens, and picks its fourth item if asked.
            guard words.count > 3, let panel = app.panelPreview else { print("menu: needs --panel, a place and a name"); return }
            menus.opened = { menu in
                print("menu: \(menu.items.map(\.title))")
                print(NSApp.windows.filter(\.isVisible).map { "\($0.className) \($0.frame)" })
                let open = NSApp.windows.filter { $0.isVisible && ($0.className.contains("Menu") || $0.className.contains("Glass")) }
                WindowPictures.save(open + [panel.picture], to: folder.appending(path: words[3] + ".png"))
                menu.cancelTrackingWithoutAnimation()
                if words.count > 4, let item = Int(words[4]) { menu.performActionForItem(at: item) }
            }
            WindowPictures.showBackdrop(behind: panel.frame)
            run(["click", words[1], words[2]], app, folder)
        case "press":
            // "press Return" or "press Esc" in the window that is open.
            let key: (String, UInt16) = words[1] == "Esc" ? ("\u{1b}", 53) : ("\r", 36)
            guard let window, let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: key.0, charactersIgnoringModifiers: key.0, isARepeat: false, keyCode: key.1) else { return }
            if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
        case "state":
            print("awake \(app.sleepless.isOn), \(app.sleepless.status); panel \(app.panelPreview?.isOpen ?? false) key \(app.panelPreview?.picture.isKeyWindow ?? false) active \(NSApp.isActive) \(app.panelPreview?.frame ?? .zero)")
        case "mirror": app.vanity.openWithoutCamera()
        case "quit": NSApp.terminate(nil)
        default: print("unknown step \(words)")
        }
    }
}
#endif

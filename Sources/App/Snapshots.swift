#if DEBUG
import AppKit
import SwiftUI

/// `Wink --snapshots <folder>` draws every screen to a PNG with made-up displays and cameras.
enum Snapshots {
    static func write(to folder: URL) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A throwaway settings file, so pictures never touch your real settings.
        let store = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "wink-snapshots-\(UUID().uuidString)").path)!
        let preferences = Preferences(store: store)
        preferences.autoClaude = false
        let awake = AwakeController(preferences: preferences)
        let displays = DisplayController(preferences: preferences, sample: [
            DisplayItem(id: 900, key: "a", name: "Mi Monitor", level: 0.8, method: .monitor),
            DisplayItem(id: 901, key: "b", name: "27G2G8", level: 0.7, method: .picture),
        ])
        let cameras = CameraList(sample: [Camera(id: "c", name: "C922 Pro Stream Webcam", kind: .external)])

        for look in [Appearance.light, .dark] {
            app.appearance = look.nsAppearance
            for tab in SettingsTab.allCases {
                let navigation = SettingsNavigation()
                navigation.tab = tab
                let view = SettingsView(preferences: preferences, awake: awake, displays: displays, cameras: cameras, login: LoginItem(), navigation: navigation)
                save(view.frame(width: 820, height: 620), to: folder.appending(path: "settings-\(tab.rawValue.lowercased())-\(look.rawValue).png"))
            }
        }
        for (name, state) in [("off", StatusIcon.State.off), ("awake", .awake), ("lid", .lidClosed)] {
            save(Image(nsImage: StatusIcon.image(state)).interpolation(.high).resizable().frame(width: 176, height: 128).padding(20).background(.white), to: folder.appending(path: "icon-\(name).png"))
        }
    }

    private static func save(_ view: some View, to file: URL) {
        let host = NSHostingView(rootView: view.environment(\.controlActiveState, .key))
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 10, height: 10), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.orderFrontRegardless()
        RunLoop.main.run(until: .now + 0.3)
        guard let picture = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: picture)
        try? picture.representation(using: .png, properties: [:])?.write(to: file)
        window.orderOut(nil)
    }
}

/// `Wink --tour <folder> "open panel" "click 100 66" "shot on"` uses the running app and takes pictures of its windows.
enum Tour {
    static func startIfAsked(_ app: AppDelegate) {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--tour"), index + 1 < arguments.count else { return }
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

    private static var window: NSWindow? {
        NSApp.windows.first { $0.isVisible && $0 is PopupWindow } ?? NSApp.windows.first { $0.isVisible && $0.title == "Wink Settings" }
    }

    private static func run(_ words: [String], _ app: AppDelegate, _ folder: URL) {
        switch words[0] {
        case "open":
            if words[1] == "settings" { app.showSettings() } else if let action = IconAction(rawValue: words[1]) { app.perform(action) }
        case "click":
            guard let window, let x = Double(words[1]), let y = Double(words[2]) else { print("click: no window"); return }
            let point = NSPoint(x: x, y: window.frame.height - y)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
                if let event { NSApp.postEvent(event, atStart: false) }
            }
        case "shot":
            guard let window, let view = window.contentView, let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { print("\(words[1]): no window"); return }
            view.cacheDisplay(in: view.bounds, to: picture)
            try? picture.representation(using: .png, properties: [:])?.write(to: folder.appending(path: words[1] + ".png"))
            print("\(words[1]): \(window.frame), key \(window.isKeyWindow)")
        case "menu":
            // The menu holds the main thread while it is open, so the picture is taken from a timer.
            let timer = Timer(timeInterval: 1.2, repeats: false) { _ in
                MainActor.assumeIsolated {
                    let open = NSApp.windows.filter { $0.isVisible && $0.className.contains("Menu") }
                    print("menu windows: \(open.map { "\($0.className) \($0.frame)" })")
                    if let view = open.last?.contentView, let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                        view.cacheDisplay(in: view.bounds, to: picture)
                        try? picture.representation(using: .png, properties: [:])?.write(to: folder.appending(path: words[1] + ".png"))
                    }
                    app.closeMenu()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            app.perform(.panel)
        case "mirror": app.openMirrorWithoutCamera()
        case "quit": NSApp.terminate(nil)
        default: print("unknown step \(words)")
        }
    }
}
#endif

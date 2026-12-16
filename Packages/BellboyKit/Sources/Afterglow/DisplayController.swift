import AppKit
import CoreGraphics
import Observation
import BellboyCore

struct DisplayItem: Identifiable, Equatable {
    let id: CGDirectDisplayID
    /// Stays the same when you unplug the display and plug it back in.
    let key: String
    let name: String
    var level: Double
    var method: BrightnessMethod
    /// Only monitors that answer over the cable have these.
    var contrast: Double? = nil
    var volume: Double? = nil
}

/// Finds the connected displays and sets their brightness.
@Observable
final class DisplayController {
    private let preferences: AfterglowSettings
    private(set) var items: [DisplayItem] = []

    @ObservationIgnored private let dimmer = PictureDimmer()
    @ObservationIgnored private let worker = MonitorWorker()
    @ObservationIgnored private var rebuild: Task<Void, Never>?
    @ObservationIgnored private var sunTimer: Timer?
    @ObservationIgnored private var followTimer: Timer?
    @ObservationIgnored private var lastBuiltIn: Double?
    @ObservationIgnored private let keys = BrightnessKeys()
    @ObservationIgnored private let hud = BrightnessHUD()

    init(preferences: AfterglowSettings) { self.preferences = preferences }

    /// True when the displays are made up, so nothing may reach the real ones.
    @ObservationIgnored private(set) var pretends = false

    /// For previews and screenshots, with no real displays behind it.
    init(preferences: AfterglowSettings, sample: [DisplayItem]) {
        self.preferences = preferences
        pretends = true
        items = sample
    }

    @ObservationIgnored private var running = false

    func start() {
        running = true
        let changed: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuildSoon() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: changed)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main, using: changed)
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkSunset() }
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        sunTimer = timer
        keys.onKey = { [weak self] up, fine in self?.brightnessKey(up: up, fine: fine) ?? false }
        Task { [weak self, preferences] in
            for await (follow, useKeys) in Observations({ (preferences.followBuiltIn, preferences.brightnessKeys) }) {
                guard self?.running == true else { return }
                self?.setFollowing(follow)
                if useKeys { self?.keys.start() } else { self?.keys.stop() }
            }
        }
        rebuildSoon(after: .zero)
    }

    /// Stops everything Afterglow runs and gives darkened screens their picture back.
    func stop() {
        sunTimer?.invalidate()
        sunTimer = nil
        setFollowing(false)
        keys.stop()
        rebuild?.cancel()
        dimmer.reset()
        running = false
    }

    /// True once macOS lets Bellboy see the brightness keys.
    var keysWork: Bool { keys.isRunning }

    /// Asks for Accessibility access, which the brightness keys need, and starts them if it was given.
    func askForKeyAccess() { keys.askForAccess() }

    // MARK: Following the MacBook

    private func setFollowing(_ on: Bool) {
        followTimer?.invalidate()
        followTimer = nil
        lastBuiltIn = nil
        guard on else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.followBuiltIn() }
        }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        followTimer = timer
    }

    /// When the MacBook's own brightness changes, by the keys or by the light sensor,
    /// the other displays move by the same amount.
    private func followBuiltIn() {
        guard let builtIn = items.first(where: { CGDisplayIsBuiltin($0.id) != 0 }), let now = AppleBrightness.read(builtIn.id) else { return }
        defer { lastBuiltIn = now }
        guard let last = lastBuiltIn, abs(now - last) > 0.004 else { return }
        show(now, for: builtIn.id)
        for other in items where other.id != builtIn.id { set(other.level + (now - last), for: other.id) }
    }

    // MARK: Brightness keys

    /// Returns true when Bellboy handled the key, so macOS doesn't also act on it.
    private func brightnessKey(up: Bool, fine: Bool) -> Bool {
        let step = (fine ? 1.0 / 64 : 1.0 / 16) * (up ? 1 : -1)
        let pointer = NSEvent.mouseLocation
        let under = NSScreen.screens.first { $0.frame.contains(pointer) }
            .flatMap { $0.displayID }
        let targets: [DisplayItem] = switch preferences.keyTarget {
        case .pointer: items.filter { $0.id == under }
        case .all: items
        }
        // macOS already handles its own screens, with its own picture.
        let others = targets.filter { $0.method != .apple }
        guard !others.isEmpty else { return false }
        for item in others { set(item.level + step, for: item.id) }
        if let shown = items.first(where: { $0.id == others[0].id }) {
            hud.show(level: shown.level, name: others.count > 1 ? "Displays" : shown.name, on: under)
        }
        // With "All displays", let the key through as well, so the MacBook changes too.
        return preferences.keyTarget == .pointer || !targets.contains { $0.method == .apple }
    }

    // MARK: Finding displays

    /// Plugging in a monitor sends several messages at once, so wait for things to settle.
    private func rebuildSoon(after delay: Duration = .seconds(1)) {
        rebuild?.cancel()
        rebuild = Task {
            try? await Task.sleep(for: delay)
            // A monitor that is still waking up may not answer yet, so ask silent ones again a little later.
            for pause in [Duration.seconds(5), .seconds(15), nil] {
                guard !Task.isCancelled else { return }
                await rebuildNow()
                guard let pause, items.contains(where: { $0.method == .picture }) else { return }
                try? await Task.sleep(for: pause)
            }
        }
    }

    private func rebuildNow() async {
        dimmer.reset()
        let screens = NSScreen.screens.compactMap { screen -> (CGDirectDisplayID, String)? in
            // Sleepless's invisible screen has no brightness worth showing.
            guard let id = screen.displayID, !Mac.isBellboyScreen(id) else { return nil }
            return (id, CGDisplayIsBuiltin(id) != 0 ? "MacBook" : screen.localizedName)
        }
        let others = screens.map(\.0).filter { !AppleBrightness.controls($0) }
        let answering = others.isEmpty ? [:] : await worker.connect(others)
        guard !Task.isCancelled else { return }

        items = screens.map { id, name in
            let key = Self.key(for: id)
            if AppleBrightness.controls(id) {
                return DisplayItem(id: id, key: key, name: name, level: AppleBrightness.read(id) ?? 1, method: .apple)
            }
            if let found = answering[id] {
                return DisplayItem(id: id, key: key, name: name, level: found.level, method: .monitor, contrast: found.contrast, volume: found.volume)
            }
            let saved = UserDefaults.standard.object(forKey: "picture." + key) as? Double ?? 1
            if saved < 1 { dimmer.apply(saved, to: id) }
            return DisplayItem(id: id, key: key, name: name, level: saved, method: .picture)
        }
        checkSunset()
    }

    nonisolated static func key(for display: CGDirectDisplayID) -> String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue() else { return "display-\(display)" }
        return CFUUIDCreateString(nil, uuid) as String
    }

    /// Picks up changes made with the keyboard or the monitor's own buttons.
    func refreshLevels() {
        guard !pretends else { return }
        for item in items {
            switch item.method {
            case .apple:
                if let level = AppleBrightness.read(item.id) { show(level, for: item.id) }
            case .monitor:
                Task { if let level = await worker.read(item.id) { show(level, for: item.id) } }
            case .picture: break
            }
        }
    }

    func setContrast(_ value: Double, for id: CGDirectDisplayID) {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].contrast != nil else { return }
        items[index].contrast = max(0, min(1, value))
        guard !pretends else { return }
        Task { await worker.write(value, to: id, code: DDC.contrast) }
    }

    func setVolume(_ value: Double, for id: CGDirectDisplayID) {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].volume != nil else { return }
        items[index].volume = max(0, min(1, value))
        guard !pretends else { return }
        Task { await worker.write(value, to: id, code: DDC.volume) }
    }

    private func show(_ level: Double, for id: CGDirectDisplayID) {
        guard let index = items.firstIndex(where: { $0.id == id }), abs(items[index].level - level) > 0.004 else { return }
        items[index].level = level
    }

    // MARK: Changing brightness

    /// What a slider does. With linked sliders, the others move by the same amount.
    func slide(_ id: CGDirectDisplayID, to level: Double) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        let change = level - item.level
        set(level, for: id)
        guard preferences.linkSliders else { return }
        for other in items where other.id != id { set(other.level + change, for: other.id) }
    }

    private func set(_ level: Double, for id: CGDirectDisplayID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let level = max(0, min(1, level)), item = items[index]
        items[index].level = level
        guard !pretends else { return }
        switch item.method {
        case .apple: AppleBrightness.write(id, level: level)
        case .monitor: Task { await worker.write(level, to: id) }
        case .picture:
            dimmer.apply(level, to: id)
            UserDefaults.standard.set(level, forKey: "picture." + item.key)
        }
    }

    // MARK: Scenes

    func level(of scene: DisplayScene, for item: DisplayItem) -> Double {
        preferences.sceneLevels[scene.rawValue]?[item.key] ?? scene.standardLevel
    }

    func isCurrent(_ scene: DisplayScene) -> Bool {
        !items.isEmpty && items.allSatisfy { abs($0.level - level(of: scene, for: $0)) < 0.015 }
    }

    func apply(_ scene: DisplayScene) {
        preferences.lastScene = scene.rawValue
        for item in items { set(level(of: scene, for: item), for: item.id) }
    }

    /// Remembers where the sliders are now as this scene. Displays that aren't connected keep their old level.
    func saveCurrentLevels(as scene: DisplayScene) {
        var levels = preferences.sceneLevels[scene.rawValue] ?? [:]
        for item in items { levels[item.key] = item.level }
        preferences.sceneLevels[scene.rawValue] = levels
    }

    /// Switches to Day after sunrise and to Evening after sunset, once each per day,
    /// so you can still change it back by hand.
    private func checkSunset(now: Date = .now) {
        guard preferences.eveningAtSunset || preferences.dayAtSunrise, !items.isEmpty,
              let place = Sun.place(for: TimeZone.current.identifier) else { return }
        let today = Calendar.current.startOfDay(for: now)
        let sunrise = Sun.sunrise(on: now, at: place), sunset = Sun.sunset(on: now, at: place)
        if preferences.eveningAtSunset, let sunset, now >= sunset, UserDefaults.standard.object(forKey: "lastEvening") as? Date != today {
            UserDefaults.standard.set(today, forKey: "lastEvening")
            apply(.evening)
        } else if preferences.dayAtSunrise, let sunrise, now >= sunrise, sunset.map({ now < $0 }) ?? true,
                  UserDefaults.standard.object(forKey: "lastDay") as? Date != today {
            UserDefaults.standard.set(today, forKey: "lastDay")
            apply(.day)
        }
    }
}

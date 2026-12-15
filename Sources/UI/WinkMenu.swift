import AppKit

/// The menu that opens from the icon. It is a real macOS menu, like the Wi-Fi and Bluetooth ones,
/// so it gets the system's glass, highlight, animation and keyboard handling for free.
/// Only the switches and sliders are drawn by Wink.
final class WinkMenu: NSObject, NSMenuDelegate {
    let menu = NSMenu()
    var onOpen: () -> Void = {}
    var onClose: () -> Void = {}
    private(set) var isOpen = false

    private let preferences: Preferences
    private let awake: AwakeController
    private let displays: DisplayController
    private let hider: MenuBarHider
    private let perform: (IconAction) -> Void
    private let openSettings: (SettingsTab?) -> Void

    private let header = MenuSwitchRow(title: "Keep Awake", prominent: true)
    private let lid = MenuSwitchRow(title: "Also with the Lid Closed", prominent: false)
    private var sliders: [MenuSliderRow] = []
    private var lengths: [AwakeLength: NSMenuItem] = [:]
    private var untilItem: NSMenuItem?
    private var scenes: [DisplayScene: NSMenuItem] = [:]
    private var ticker: Timer?

    init(preferences: Preferences, awake: AwakeController, displays: DisplayController, hider: MenuBarHider,
         perform: @escaping (IconAction) -> Void, openSettings: @escaping (SettingsTab?) -> Void) {
        self.preferences = preferences
        self.awake = awake
        self.displays = displays
        self.hider = hider
        self.perform = perform
        self.openSettings = openSettings
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        menu.minimumWidth = 300
        header.onChange = { [weak self] on in self?.awake.setOn(on); self?.refresh() }
        lid.onChange = { [weak self] on in self?.preferences.lidToo = on; self?.awake.update(); self?.refresh() }
    }

    // MARK: Opening and closing

    func menuNeedsUpdate(_ menu: NSMenu) { build() }

    func menuWillOpen(_ menu: NSMenu) {
        isOpen = true
        refresh()
        // Keeps "Until 22:53" and the switches true while the menu stays open.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        onOpen()
    }

    func menuDidClose(_ menu: NSMenu) {
        isOpen = false
        ticker?.invalidate()
        ticker = nil
        onClose()
    }

    // MARK: Contents

    private func build() {
        menu.removeAllItems()
        menu.addItem(holding: header)
        menu.addItem(lengthItem())
        menu.addItem(holding: lid)

        sliders = []
        scenes = [:]
        if !displays.items.isEmpty {
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: displays.items.count == 1 ? "Display" : "Displays"))
            for display in displays.items {
                addSlider(MenuSliderRow(display: display.id, name: display.name, kind: .brightness))
                if preferences.showContrast, display.contrast != nil { addSlider(MenuSliderRow(display: display.id, name: display.name, kind: .contrast)) }
                if preferences.showVolume, display.volume != nil { addSlider(MenuSliderRow(display: display.id, name: display.name, kind: .volume)) }
            }
            menu.addItem(scenePalette())
            if let resolution = modeItem("Resolution", symbol: "rectangle.expand.diagonal", list: DisplayModes.sizes, title: \.sizeTitle) { menu.addItem(resolution) }
            if let refresh = modeItem("Refresh Rate", symbol: "gauge.with.needle", list: DisplayModes.refreshRates, title: \.refreshTitle) { menu.addItem(refresh) }
        }

        menu.addItem(.separator())
        menu.addItem(item("Mirror", symbol: "person.crop.square", shortcut: preferences.mirrorShortcut, action: #selector(openMirror)))
        menu.addItem(item("Turn Screens Off", symbol: "moon.zzz", shortcut: preferences.screensOffShortcut, action: #selector(turnScreensOff)))
        if preferences.hiderOn {
            let title = hider.isShowing ? "Hide Menu Bar Icons" : "Show Hidden Icons"
            menu.addItem(item(title, symbol: hider.isShowing ? "eye.slash" : "eye", shortcut: preferences.hiderShortcut, action: #selector(toggleIcons)))
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Wink Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settings.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        settings.target = self
        menu.addItem(settings)
    }

    private func addSlider(_ row: MenuSliderRow) {
        row.onChange = { [weak self] id, kind, value in
            guard let self else { return }
            switch kind {
            case .brightness: displays.slide(id, to: value)
            case .contrast: displays.setContrast(value, for: id)
            case .volume: displays.setVolume(value, for: id)
            }
            refresh()
        }
        sliders.append(row)
        menu.addItem(holding: row)
    }

    /// Every way to keep the Mac awake for a while, in one submenu.
    private func lengthItem() -> NSMenuItem {
        let item = NSMenuItem(title: "Keep Awake For", action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "timer", accessibilityDescription: nil)
        let choices = NSMenu()
        if awake.end != nil {
            for (title, seconds) in [("Add 15 Minutes", 15.0 * 60), ("Add 1 Hour", 3600.0)] {
                let add = NSMenuItem(title: title, action: #selector(addTime), keyEquivalent: "")
                add.target = self
                add.representedObject = seconds
                add.image = NSImage(systemSymbolName: "plus.circle", accessibilityDescription: nil)
                choices.addItem(add)
            }
            choices.addItem(.separator())
        }
        lengths = [:]
        for choice in AwakeLength.allCases {
            if choice == .noLimit { choices.addItem(.separator()) }
            let entry = NSMenuItem(title: choice.menuTitle, action: #selector(pickLength), keyEquivalent: "")
            entry.target = self
            entry.representedObject = choice.rawValue
            choices.addItem(entry)
            lengths[choice] = entry
        }
        choices.addItem(.separator())
        let until = NSMenuItem(title: "Until a Time…", action: #selector(pickUntil), keyEquivalent: "")
        until.target = self
        choices.addItem(until)
        untilItem = until

        let apps = NSMenuItem(title: "While an App Is Open", action: nil, keyEquivalent: "")
        let list = NSMenu()
        for app in Self.openApps {
            let entry = NSMenuItem(title: app.localizedName ?? "App", action: #selector(pickApp), keyEquivalent: "")
            entry.target = self
            entry.representedObject = app
            entry.image = app.icon.map { icon in
                let small = icon.copy() as! NSImage
                small.size = NSSize(width: 16, height: 16)
                return small
            }
            if case .app(let id, _) = awake.sessionKind, id == app.bundleIdentifier { entry.state = .on }
            list.addItem(entry)
        }
        apps.submenu = list
        apps.isEnabled = !list.items.isEmpty
        choices.addItem(apps)
        item.submenu = choices
        return item
    }

    /// Open apps with a window or Dock icon, by name.
    private static var openApps: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
    }

    /// A Resolution or Refresh Rate submenu, with one section per display when there are several.
    private func modeItem(_ title: String, symbol: String, list: (CGDirectDisplayID) -> [DisplayModeChoice], title text: KeyPath<DisplayModeChoice, String>) -> NSMenuItem? {
        let submenu = NSMenu()
        for display in displays.items {
            let choices = list(display.id)
            guard !choices.isEmpty else { continue }
            if displays.items.count > 1 { submenu.addItem(.sectionHeader(title: display.name)) }
            let current = DisplayModes.current(display.id)
            for choice in choices {
                let entry = NSMenuItem(title: choice[keyPath: text], action: #selector(pickMode), keyEquivalent: "")
                entry.target = self
                entry.representedObject = ModeChoice(display: display.id, choice: choice)
                entry.state = choice == current ? .on : .off
                submenu.addItem(entry)
            }
        }
        guard !submenu.items.isEmpty else { return nil }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        item.submenu = submenu
        return item
    }

    /// Day, Evening and Night as one row of symbols, the way Finder shows its tag colours.
    private func scenePalette() -> NSMenuItem {
        let palette = NSMenu()
        palette.presentationStyle = .palette
        palette.selectionMode = .selectOne
        for scene in DisplayScene.allCases {
            let item = NSMenuItem(title: scene.title, action: #selector(pickScene), keyEquivalent: "")
            item.target = self
            item.representedObject = scene.rawValue
            item.image = NSImage(systemSymbolName: scene.symbol, accessibilityDescription: scene.title)
            item.toolTip = scene.title
            palette.addItem(item)
            scenes[scene] = item
        }
        let holder = NSMenuItem(title: "Brightness", action: nil, keyEquivalent: "")
        holder.submenu = palette
        return holder
    }

    private func item(_ title: String, symbol: String, shortcut: Shortcut, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: shortcut.menuKey)
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        item.keyEquivalentModifierMask = shortcut.flags
        item.target = self
        return item
    }

    /// Makes everything in the menu match what is true right now.
    private func refresh() {
        header.update(isOn: awake.isOn, detail: awake.status)
        lid.update(isOn: preferences.lidToo, detail: awake.lidNote ?? "")
        for (choice, item) in lengths { item.state = awake.sessionKind == .length(choice) ? .on : .off }
        if case .until = awake.sessionKind { untilItem?.state = .on } else { untilItem?.state = .off }
        for row in sliders {
            guard let display = displays.items.first(where: { $0.id == row.display }) else { continue }
            switch row.kind {
            case .brightness: row.update(level: display.level)
            case .contrast: row.update(level: display.contrast ?? 0)
            case .volume: row.update(level: display.volume ?? 0)
            }
        }
        for (scene, item) in scenes { item.state = displays.isCurrent(scene) ? .on : .off }
    }

    // MARK: Actions

    @objc private func pickLength(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let length = AwakeLength(rawValue: raw) else { return }
        awake.setLength(length)
    }

    @objc private func addTime(_ sender: NSMenuItem) {
        awake.addTime(sender.representedObject as? TimeInterval ?? 0)
    }

    @objc private func pickApp(_ sender: NSMenuItem) {
        guard let app = sender.representedObject as? NSRunningApplication else { return }
        awake.keepAwake(whileOpen: app)
    }

    /// Asks for a time with the standard clock control.
    @objc private func pickUntil() {
        let picker = NSDatePicker()
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .hourMinute
        picker.dateValue = awake.end ?? Self.roundedUp(Date.now.addingTimeInterval(2 * 3600))
        picker.sizeToFit()
        let alert = NSAlert()
        alert.messageText = "Keep your Mac awake until"
        alert.informativeText = "A time that has already passed today means tomorrow."
        alert.accessoryView = picker
        alert.addButton(withTitle: "Keep Awake")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = picker
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: picker.dateValue)
        awake.keepAwake(until: AwakeRules.next(hour: parts.hour ?? 0, minute: parts.minute ?? 0, after: .now))
    }

    nonisolated static func roundedUp(_ date: Date, to minutes: Int = 15) -> Date {
        let step = TimeInterval(minutes * 60)
        return Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / step).rounded(.up) * step)
    }

    @objc private func pickMode(_ sender: NSMenuItem) {
        guard let pick = sender.representedObject as? ModeChoice else { return }
        DisplayModes.use(pick.choice, on: pick.display)
    }

    @objc private func pickScene(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let scene = DisplayScene(rawValue: raw) else { return }
        displays.apply(scene)
        refresh()
    }

    @objc private func openMirror() { perform(.mirror) }
    @objc private func turnScreensOff() { perform(.screensOff) }
    @objc private func toggleIcons() { perform(.hiddenIcons) }
    @objc private func showSettings() { openSettings(nil) }
}

/// What a Resolution or Refresh Rate item carries.
private final class ModeChoice: NSObject {
    let display: CGDirectDisplayID
    let choice: DisplayModeChoice
    init(display: CGDirectDisplayID, choice: DisplayModeChoice) {
        self.display = display
        self.choice = choice
    }
}

private extension NSMenu {
    func addItem(holding view: NSView) {
        let item = NSMenuItem()
        item.view = view
        addItem(item)
    }
}

extension AwakeLength {
    /// Menus use title case, like the rest of macOS.
    var menuTitle: String {
        switch self {
        case .quarterHour: "15 Minutes"
        case .halfHour: "30 Minutes"
        case .hour: "1 Hour"
        case .twoHours: "2 Hours"
        case .fourHours: "4 Hours"
        case .eightHours: "8 Hours"
        case .noLimit: "No Limit"
        case .whileClaudeWorks: "While Claude Works"
        }
    }
}

extension DisplayScene {
    var symbol: String {
        switch self {
        case .day: "sun.max"
        case .evening: "sunset"
        case .night: "moon"
        }
    }
}

extension Shortcut {
    /// What NSMenuItem wants as its key: a lowercase letter, or a space.
    var menuKey: String { label == "Space" ? " " : label.lowercased() }
}

// MARK: - Rows

/// Where menu item titles start, so Wink's own rows line up with the standard ones.
private enum MenuMetrics {
    static let inset: CGFloat = 14
}

/// A title with a switch on the right, like the top row of the Wi-Fi menu. The whole row toggles it.
final class MenuSwitchRow: NSView {
    var onChange: (Bool) -> Void = { _ in }
    private let title: NSTextField
    private let detail = NSTextField(labelWithString: "")
    private let toggle = NSSwitch()
    private let prominent: Bool

    init(title text: String, prominent: Bool) {
        self.prominent = prominent
        title = NSTextField(labelWithString: text)
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: prominent ? 44 : 34))
        autoresizingMask = .width
        title.font = prominent ? .boldSystemFont(ofSize: NSFont.systemFontSize) : .menuFont(ofSize: 0)
        detail.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        detail.textColor = .secondaryLabelColor
        toggle.controlSize = prominent ? .small : .mini
        toggle.target = self
        toggle.action = #selector(flipped)
        toggle.setAccessibilityLabel(text)

        let labels = NSStackView(views: [title, detail])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 1
        for view in [labels, toggle] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            labels.leadingAnchor.constraint(equalTo: leadingAnchor, constant: MenuMetrics.inset),
            labels.centerYAnchor.constraint(equalTo: centerYAnchor),
            labels.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -12),
            toggle.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -MenuMetrics.inset),
            toggle.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(isOn: Bool, detail text: String?) {
        let state: NSControl.StateValue = isOn ? .on : .off
        if toggle.state != state { toggle.state = state }
        if let text, detail.stringValue != text {
            detail.stringValue = text
            // A plain row only shows its second line when there is something to say.
            detail.isHidden = text.isEmpty
        }
    }

    @objc private func flipped() { onChange(toggle.state == .on) }

    override func mouseUp(with event: NSEvent) {
        guard !toggle.frame.contains(convert(event.locationInWindow, from: nil)) else { return super.mouseUp(with: event) }
        toggle.state = toggle.state == .on ? .off : .on
        flipped()
    }
}

/// One slider for a display: brightness with its name, or contrast or volume with a symbol.
final class MenuSliderRow: NSView {
    enum Kind { case brightness, contrast, volume }
    let display: CGDirectDisplayID
    let kind: Kind
    var onChange: (CGDirectDisplayID, Kind, Double) -> Void = { _, _, _ in }
    private let slider = NSSlider(value: 1, minValue: 0, maxValue: 1, target: nil, action: nil)

    init(display: CGDirectDisplayID, name: String, kind: Kind) {
        self.display = display
        self.kind = kind
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: kind == .brightness ? 30 : 26))
        autoresizingMask = .width
        let label: NSView
        switch kind {
        case .brightness:
            let text = NSTextField(labelWithString: name)
            text.font = .menuFont(ofSize: 0)
            text.lineBreakMode = .byTruncatingTail
            label = text
            slider.setAccessibilityLabel("\(name) brightness")
        case .contrast, .volume:
            let symbol = kind == .contrast ? "circle.lefthalf.filled" : "speaker.wave.2.fill"
            let image = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
            image.contentTintColor = .secondaryLabelColor
            label = image
            slider.setAccessibilityLabel("\(name) \(kind == .contrast ? "contrast" : "volume")")
        }
        slider.controlSize = .small
        slider.isContinuous = true
        slider.target = self
        slider.action = #selector(moved)
        for view in [label, slider] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: MenuMetrics.inset + (kind == .brightness ? 0 : 76)),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.widthAnchor.constraint(equalToConstant: kind == .brightness ? 92 : 16),
            slider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: MenuMetrics.inset + 100),
            slider.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -MenuMetrics.inset),
            slider.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(level: Double) {
        // Don't fight the pointer while you drag.
        guard NSEvent.pressedMouseButtons == 0, abs(slider.doubleValue - level) > 0.001 else { return }
        slider.doubleValue = level
    }

    @objc private func moved() { onChange(display, kind, slider.doubleValue) }
}

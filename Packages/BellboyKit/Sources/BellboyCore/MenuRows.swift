import AppKit

/// Where menu item titles start, so rows drawn by Bellboy line up with the standard ones.
public enum MenuMetrics {
    public static let inset: CGFloat = 14
}

public extension NSMenu {
    /// Adds a row that is a view, like a switch or a slider.
    func addItem(holding view: NSView) {
        let item = NSMenuItem()
        item.view = view
        addItem(item)
    }
}

public extension NSMenuItem {
    /// A plain item with a symbol and an action, the way Bellboy's parts fill the menu.
    convenience init(_ title: String, symbol: String? = nil, shortcut: Shortcut? = nil, target: AnyObject?, action: Selector?) {
        self.init(title: title, action: action, keyEquivalent: shortcut?.menuKey ?? "")
        if let shortcut { keyEquivalentModifierMask = shortcut.flags }
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        self.target = target
    }
}

/// A title with a switch on the right, like the top row of the Wi-Fi menu. The whole row toggles it.
/// A second, smaller line below the title shows only when there is something to say.
public final class MenuSwitchRow: NSView {
    public var onChange: (Bool) -> Void = { _ in }
    private let title: NSTextField
    private let detail = NSTextField(labelWithString: "")
    private let toggle = NSSwitch()

    public init(title text: String, prominent: Bool) {
        title = NSTextField(labelWithString: text)
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: prominent ? 44 : 34))
        autoresizingMask = .width
        title.font = prominent ? .boldSystemFont(ofSize: NSFont.systemFontSize) : .menuFont(ofSize: 0)
        detail.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        detail.textColor = .secondaryLabelColor
        detail.isHidden = !prominent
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

    public func update(isOn: Bool, detail text: String?) {
        let state: NSControl.StateValue = isOn ? .on : .off
        if toggle.state != state { toggle.state = state }
        if let text, detail.stringValue != text {
            detail.stringValue = text
            detail.isHidden = text.isEmpty
        }
    }

    @objc private func flipped() { onChange(toggle.state == .on) }

    public override func mouseUp(with event: NSEvent) {
        guard !toggle.frame.contains(convert(event.locationInWindow, from: nil)) else { return super.mouseUp(with: event) }
        toggle.state = toggle.state == .on ? .off : .on
        flipped()
    }
}

/// A slider row: a name, or a small symbol for a second slider of the same display, then the slider.
public final class MenuSliderRow: NSView {
    public enum Label { case text(String), symbol(String) }
    public var onChange: (Double) -> Void = { _ in }
    private let slider = NSSlider(value: 1, minValue: 0, maxValue: 1, target: nil, action: nil)

    public init(label: Label, accessibilityLabel: String) {
        let isName: Bool
        if case .text = label { isName = true } else { isName = false }
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: isName ? 30 : 26))
        autoresizingMask = .width
        let view: NSView
        switch label {
        case .text(let name):
            let text = NSTextField(labelWithString: name)
            text.font = .menuFont(ofSize: 0)
            text.lineBreakMode = .byTruncatingTail
            view = text
        case .symbol(let symbol):
            let image = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
            image.contentTintColor = .secondaryLabelColor
            view = image
        }
        slider.controlSize = .small
        slider.isContinuous = true
        slider.target = self
        slider.action = #selector(moved)
        slider.setAccessibilityLabel(accessibilityLabel)
        for item in [view, slider] {
            item.translatesAutoresizingMaskIntoConstraints = false
            addSubview(item)
        }
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: leadingAnchor, constant: MenuMetrics.inset + (isName ? 0 : 76)),
            view.centerYAnchor.constraint(equalTo: centerYAnchor),
            view.widthAnchor.constraint(equalToConstant: isName ? 92 : 16),
            slider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: MenuMetrics.inset + 100),
            slider.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -MenuMetrics.inset),
            slider.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    public func update(_ value: Double) {
        // Don't fight the pointer while you drag.
        guard NSEvent.pressedMouseButtons == 0, abs(slider.doubleValue - value) > 0.001 else { return }
        slider.doubleValue = value
    }

    @objc private func moved() { onChange(slider.doubleValue) }
}

/// Buttons side by side across the menu, each with a symbol and its name. The one that applies stays pressed,
/// and none does when nothing applies.
public final class MenuButtonRow: NSView {
    public var onPick: (Int) -> Void = { _ in }
    private let buttons = NSSegmentedControl()

    public init(_ choices: [(title: String, symbol: String)], accessibilityLabel: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: 34))
        autoresizingMask = .width
        buttons.segmentCount = choices.count
        buttons.trackingMode = .selectOne
        buttons.segmentDistribution = .fillEqually
        for (index, choice) in choices.enumerated() {
            buttons.setLabel(choice.title, forSegment: index)
            buttons.setImage(NSImage(systemSymbolName: choice.symbol, accessibilityDescription: nil), forSegment: index)
        }
        buttons.target = self
        buttons.action = #selector(picked)
        buttons.setAccessibilityLabel(accessibilityLabel)
        buttons.translatesAutoresizingMaskIntoConstraints = false
        addSubview(buttons)
        NSLayoutConstraint.activate([
            buttons.leadingAnchor.constraint(equalTo: leadingAnchor, constant: MenuMetrics.inset),
            buttons.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -MenuMetrics.inset),
            buttons.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    public func select(_ index: Int?) { buttons.selectedSegment = index ?? -1 }

    @objc private func picked() { onPick(buttons.selectedSegment) }
}

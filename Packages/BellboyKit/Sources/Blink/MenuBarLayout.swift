import AppKit
import ApplicationServices

/// Where the menu bar icons are, read through Accessibility, so Blink knows which ones you dragged left of ‹.
///
/// Only read this while nothing is hidden: macOS keeps reporting old positions for hidden icons.
nonisolated enum MenuBarLayout {
    /// The identifier Blink's ‹ carries, so it can be found among the menu bar icons.
    static let arrowID = "BellboyBlinkArrow"
    /// The arrow's spoken label always starts with this, a second way to find it where macOS drops the identifier.
    static let arrowLabel = "Blink"

    struct Icon: Equatable, Sendable {
        let bundleID: String
        let frame: CGRect
    }

    /// Icons that sit left of the arrow on the same menu bar, grouped by app.
    /// Bellboy and Apple's own apps are never in it: macOS always shows Apple's icons, and Bellboy keeps its own.
    static func appsLeft(of arrow: CGRect, among icons: [Icon], own: String?) -> Set<String> {
        Set(icons.filter { icon in
            abs(icon.frame.midY - arrow.midY) < max(arrow.height, 8)
                && icon.frame.midX < arrow.minX
                && icon.bundleID != own
                && !icon.bundleID.hasPrefix("com.apple.")
        }.map(\.bundleID))
    }

    /// One of Bellboy's own icons: the main one or Blink's arrow.
    struct OwnIcon: Equatable, Sendable {
        let frame: CGRect
        let identifier: String?
        let label: String?
    }

    /// Finds the arrow among Bellboy's icons: by identifier, then by its label, then as the icon that isn't Bellboy's main one.
    static func findArrow(among icons: [OwnIcon]) -> CGRect? {
        if let byID = icons.first(where: { $0.identifier == arrowID }) { return byID.frame }
        if let byLabel = icons.first(where: { $0.label?.hasPrefix(arrowLabel) == true }) { return byLabel.frame }
        let others = icons.filter { !($0.label?.hasPrefix("Bellboy") ?? false) }
        return icons.count == 2 && others.count == 1 ? others[0].frame : nil
    }

    /// Finds Bellboy's main icon among its own: by its label, or as the one icon that isn't the arrow.
    static func findIcon(among icons: [OwnIcon], arrow: CGRect?) -> CGRect? {
        let others = icons.filter { $0.frame != arrow && !($0.label?.hasPrefix(arrowLabel) ?? false) && $0.identifier != arrowID }
        if let byLabel = others.first(where: { $0.label?.hasPrefix("Bellboy") == true }) { return byLabel.frame }
        return others.count == 1 ? others[0].frame : nil
    }

    struct Reading: Sendable {
        var arrow: CGRect?
        var icons: [Icon]
        /// Bellboy's main icon. A click on it belongs to Bellboy, not to the hidden icons.
        var icon: CGRect? = nil
    }

    /// Reads the menu bar, and waits for it to settle when Blink's arrow is missing from it.
    ///
    /// Right after Bellboy starts, macOS is still putting the menu bar together, and Accessibility can leave out the
    /// arrow and other icons. So a reading without the arrow is tried again, up to `tries` more times. Once the arrow
    /// turns up after a miss, it looks once more and keeps that reading, so a half-built menu bar never decides what hides.
    /// Also returns how many times it looked.
    static func settledRead(tries: Int = 4, pause: Duration = .milliseconds(500),
                            look: () async -> Reading = { await MenuBarLayout.read() }) async -> (reading: Reading, looks: Int) {
        var reading = await look()
        var looks = 1
        while reading.arrow == nil, looks <= tries {
            try? await Task.sleep(for: pause)
            reading = await look()
            looks += 1
        }
        guard looks > 1, reading.arrow != nil else { return (reading, looks) }
        try? await Task.sleep(for: pause)
        let again = await look()
        return (again.arrow == nil ? reading : again, looks + 1)
    }

    /// Reads every running app's menu bar icons and finds Blink's arrow among Bellboy's own.
    /// Runs off the main thread: Bellboy has to answer the question about its own icons on the main thread.
    @concurrent static func read() async -> Reading {
        guard AXIsProcessTrusted() else { return Reading(arrow: nil, icons: []) }
        let own = getpid()
        var reading = Reading(arrow: nil, icons: [])
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> (pid_t, String)? in
            app.bundleIdentifier.map { (app.processIdentifier, $0) }
        }
        for (pid, id) in apps {
            if pid == own {
                let icons = ownIcons()
                reading.arrow = findArrow(among: icons)
                reading.icon = findIcon(among: icons, arrow: reading.arrow)
                continue
            }
            for element in extras(of: pid) {
                guard let frame = frame(of: element) else { continue }
                reading.icons.append(Icon(bundleID: id, frame: frame))
            }
        }
        return reading
    }

    /// Where Bellboy's own icons are now: the arrow and the main icon. Their places stay true while icons are hidden,
    /// because Bellboy's own are never hidden. Runs off the main thread, like `read()`.
    @concurrent static func readOwn() async -> (arrow: CGRect?, icon: CGRect?) {
        guard AXIsProcessTrusted() else { return (nil, nil) }
        let icons = ownIcons()
        let arrow = findArrow(among: icons)
        return (arrow, findIcon(among: icons, arrow: arrow))
    }

    private static func ownIcons() -> [OwnIcon] {
        extras(of: getpid()).compactMap { element in
            frame(of: element).map { OwnIcon(frame: $0, identifier: identifier(of: element), label: text(element, kAXDescriptionAttribute) ?? text(element, kAXTitleAttribute)) }
        }
    }

    /// For `Bellboy --check`: what Accessibility reports about the menu bar icons. Changes nothing.
    static func report() -> [String] {
        // Run from a terminal, this is about the terminal's permission, not Bellboy's.
        guard AXIsProcessTrusted() else { return ["Blink:    this check can't see the menu bar: whatever ran it isn't allowed Accessibility"] }
        var lines: [String] = [], count = 0
        let own = Bundle.main.bundleIdentifier
        for app in NSWorkspace.shared.runningApplications {
            guard let id = app.bundleIdentifier else { continue }
            let icons = extras(of: app.processIdentifier)
            count += icons.count
            for element in icons {
                let frame = frame(of: element).map { "x \(Int($0.minX)) y \(Int($0.minY)) w \(Int($0.width))" } ?? "no frame"
                if id == own {
                    lines.append("Blink:    Bellboy icon: \(frame), id \(identifier(of: element) ?? "none"), description \(text(element, kAXDescriptionAttribute) ?? "none"), title \(text(element, kAXTitleAttribute) ?? "none")")
                } else {
                    lines.append("Blink:    \(id): \(frame)")
                }
            }
        }
        return ["Blink:    Accessibility allowed, \(count) menu bar icons read"] + lines
    }

    private static func text(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func extras(of pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        // An app that hangs must not hang Blink.
        AXUIElementSetMessagingTimeout(app, 0.25)
        var bar: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, "AXExtrasMenuBar" as CFString, &bar) == .success, let bar,
              CFGetTypeID(bar) == AXUIElementGetTypeID() else { return [] }
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &children) == .success,
              let list = children as? [AnyObject] else { return [] }
        return list.compactMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var position: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size,
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point), AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        guard extent.width > 0 else { return nil }
        return CGRect(origin: point, size: extent)
    }

    private static func identifier(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXIdentifierAttribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}

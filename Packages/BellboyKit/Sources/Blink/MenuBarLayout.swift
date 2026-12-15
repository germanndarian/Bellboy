import AppKit
import ApplicationServices

/// Where the menu bar icons are, read through Accessibility, so Blink knows which ones you dragged left of ‹.
///
/// Only read this while nothing is hidden: macOS keeps reporting old positions for hidden icons.
nonisolated enum MenuBarLayout {
    /// The identifier Blink's ‹ carries, so it can be found among the menu bar icons.
    static let arrowID = "BellboyBlinkArrow"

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

    struct Reading: Sendable {
        var arrow: CGRect?
        var icons: [Icon]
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
            for element in extras(of: pid) {
                guard let frame = frame(of: element) else { continue }
                if pid == own {
                    if identifier(of: element) == arrowID { reading.arrow = frame }
                } else {
                    reading.icons.append(Icon(bundleID: id, frame: frame))
                }
            }
        }
        return reading
    }

    private static func extras(of pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        // An app that hangs must not hang Blink.
        AXUIElementSetMessagingTimeout(app, 0.25)
        var bar: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, "AXExtrasMenuBar" as CFString, &bar) == .success, let bar else { return [] }
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &children) == .success else { return [] }
        return children as? [AXUIElement] ?? []
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var position: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size else { return nil }
        var point = CGPoint.zero, extent = CGSize.zero
        AXValueGetValue(position as! AXValue, .cgPoint, &point)
        AXValueGetValue(size as! AXValue, .cgSize, &extent)
        guard extent.width > 0 else { return nil }
        return CGRect(origin: point, size: extent)
    }

    private static func identifier(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXIdentifierAttribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}

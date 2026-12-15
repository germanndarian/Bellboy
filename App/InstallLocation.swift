import AppKit
import BellboyCore

/// A downloaded Bellboy has to run from Applications. From the disk image, or from the hidden copy macOS
/// makes of an app opened before it was moved, Blink can't hide icons and macOS may forget the
/// permissions you gave. So in such a place Bellboy says what to do and quits, before anything else.
enum InstallLocation {
    static var current: Mac.TemporaryPlace? {
        let url = Bundle.main.bundleURL
        let readOnly = (try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? false
        return Mac.temporaryPlace(of: url.path, readOnlyVolume: readOnly)
    }

    /// Shows how to fix it and quits. Returns false when Bellboy is where it should be.
    static func askToMove() -> Bool {
        guard let place = current else { return false }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Move Bellboy to Applications first"
        alert.informativeText = switch place {
        case .diskImage:
            "Bellboy is running from the disk image. Drag Bellboy onto the Applications folder next to it, then open it from Applications."
        case .translocated:
            "macOS is running Bellboy from a temporary copy. Drag Bellboy into your Applications folder, then open it from there."
        }
        alert.addButton(withTitle: "Open Applications Folder")
        alert.addButton(withTitle: "Quit")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications", isDirectory: true))
        }
        NSApp.terminate(nil)
        return true
    }
}

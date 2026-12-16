import AppKit
import CoreGraphics
import IOKit

/// Small facts about the Mac that several parts need.
public nonisolated enum Mac {
    public static var lidClosed: Bool { lidState ?? false }

    /// True for a MacBook, open or closed.
    public static var hasLid: Bool { lidState != nil }

    /// Nil on a Mac without a lid.
    private static var lidState: Bool? {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return nil }
        defer { IOObjectRelease(root) }
        return IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool
    }

    /// A real screen besides the MacBook's own. Bellboy's invisible screen doesn't count.
    public static var hasExternalDisplay: Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return false }
        return ids.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 && !isBellboyScreen($0) }
    }

    /// The invisible screen Sleepless adds to keep a closed Mac unlocked. Recognised by its made-up maker and model numbers.
    public static let bellboyScreenVendor: UInt32 = 0x5749
    public static let bellboyScreenModel: UInt32 = 0x4E4B

    public static func isBellboyScreen(_ display: CGDirectDisplayID) -> Bool {
        CGDisplayVendorNumber(display) == bellboyScreenVendor && CGDisplayModelNumber(display) == bellboyScreenModel
    }

    /// Where a downloaded app may be running from instead of a real home.
    public enum TemporaryPlace: Equatable {
        /// Straight from the disk image it came in.
        case diskImage
        /// A hidden copy macOS made because the app was opened before being moved out of its download
        /// (App Translocation).
        case translocated
    }

    /// Whether the app at `path` runs from a temporary place. There Blink can't hide icons and macOS
    /// may forget the permissions you gave, so Bellboy asks to be moved to Applications first.
    public static func temporaryPlace(of path: String, readOnlyVolume: Bool) -> TemporaryPlace? {
        if path.contains("/AppTranslocation/") { return .translocated }
        if readOnlyVolume, path.hasPrefix("/Volumes/") { return .diskImage }
        return nil
    }
}

public extension NSScreen {
    /// The display id Core Graphics uses for this screen.
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}

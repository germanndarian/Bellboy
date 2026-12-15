import CoreGraphics
import BellboyCore

/// One choice in the Resolution or Refresh Rate menus.
nonisolated struct DisplayModeChoice: Equatable {
    let mode: CGDisplayMode
    let width: Int
    let height: Int
    let hiDPI: Bool
    let refresh: Double
    let isDefault: Bool

    init(_ mode: CGDisplayMode) {
        self.mode = mode
        width = mode.width
        height = mode.height
        hiDPI = mode.pixelWidth > mode.width
        refresh = mode.refreshRate
        isDefault = mode.ioFlags & 0x4 != 0
    }

    static func == (a: Self, b: Self) -> Bool { a.mode.ioDisplayModeID == b.mode.ioDisplayModeID }

    var sizeTitle: String { "\(width) × \(height)" + (isDefault ? " (Default)" : "") }
    var refreshTitle: String { refresh.rounded() == refresh ? "\(Int(refresh)) Hz" : String(format: "%.2f Hz", refresh) }
}

/// Resolutions and refresh rates a display offers, the same list System Settings shows.
enum DisplayModes {
    static func current(_ display: CGDirectDisplayID) -> DisplayModeChoice? {
        CGDisplayCopyDisplayMode(display).map(DisplayModeChoice.init)
    }

    private static func all(_ display: CGDirectDisplayID) -> [DisplayModeChoice] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode] ?? []
        return modes.filter { $0.isUsableForDesktopGUI() }.map(DisplayModeChoice.init)
    }

    /// One entry per size, sharp (HiDPI) where possible, at the refresh rate in use now. Largest first.
    /// Like System Settings, it leaves out blurry sizes and ones that don't fit the screen's shape.
    static func sizes(_ display: CGDirectDisplayID) -> [DisplayModeChoice] {
        guard let current = current(display) else { return [] }
        var best: [String: DisplayModeChoice] = [:]
        for choice in sensible(all(display), current: current) {
            let key = "\(choice.width)x\(choice.height)"
            guard let kept = best[key] else { best[key] = choice; continue }
            if better(choice, than: kept, refresh: current.refresh) { best[key] = choice }
        }
        return best.values.sorted { $0.width == $1.width ? $0.height > $1.height : $0.width > $1.width }
    }

    nonisolated static func sensible(_ choices: [DisplayModeChoice], current: DisplayModeChoice) -> [DisplayModeChoice] {
        let sharp = choices.contains(where: \.hiDPI) ? choices.filter(\.hiDPI) : choices
        let shape = choices.first(where: \.isDefault) ?? current
        let ratio = Double(shape.width) / Double(shape.height)
        return sharp.filter { abs(Double($0.width) / Double($0.height) / ratio - 1) < 0.02 || $0 == current }
    }

    nonisolated static func better(_ a: DisplayModeChoice, than b: DisplayModeChoice, refresh: Double) -> Bool {
        if a.hiDPI != b.hiDPI { return a.hiDPI }
        if (a.refresh == refresh) != (b.refresh == refresh) { return a.refresh == refresh }
        return a.refresh > b.refresh
    }

    /// The refresh rates on offer at the current size. Empty when there is nothing to choose.
    static func refreshRates(_ display: CGDirectDisplayID) -> [DisplayModeChoice] {
        guard let current = current(display) else { return [] }
        var seen: [Double: DisplayModeChoice] = [:]
        for choice in all(display) where choice.width == current.width && choice.height == current.height && choice.hiDPI == current.hiDPI && choice.refresh > 0 {
            seen[choice.refresh] = seen[choice.refresh] ?? choice
        }
        return seen.count > 1 ? seen.values.sorted { $0.refresh > $1.refresh } : []
    }

    @discardableResult
    static func use(_ choice: DisplayModeChoice, on display: CGDirectDisplayID) -> Bool {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return false }
        CGConfigureDisplayWithDisplayMode(config, display, choice.mode, nil)
        return CGCompleteDisplayConfiguration(config, .permanently) == .success
    }
}

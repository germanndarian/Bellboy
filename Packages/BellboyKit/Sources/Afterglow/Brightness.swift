import CoreGraphics
import Foundation
import BellboyCore

/// How Bellboy changes a display's brightness.
nonisolated enum BrightnessMethod: String, Sendable {
    /// The Mac's own screen, or an Apple display.
    case apple
    /// The monitor's real backlight, over the cable.
    case monitor
    /// The monitor doesn't answer, so Bellboy darkens the picture instead.
    case picture
}

/// Brightness of the built-in screen and Apple displays, the same control the keyboard keys use.
nonisolated enum AppleBrightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias Can = @convention(c) (CGDirectDisplayID) -> Bool
    nonisolated(unsafe) private static let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static let getter = find("DisplayServicesGetBrightness", as: Get.self)
    private static let setter = find("DisplayServicesSetBrightness", as: Set.self)
    private static let checker = find("DisplayServicesCanChangeBrightness", as: Can.self)

    private static func find<T>(_ name: String, as type: T.Type) -> T? {
        library.flatMap { dlsym($0, name) }.map { unsafeBitCast($0, to: type) }
    }

    static func controls(_ display: CGDirectDisplayID) -> Bool { checker?(display) ?? false }

    static func read(_ display: CGDirectDisplayID) -> Double? {
        var value: Float = 0
        guard getter?(display, &value) == 0 else { return nil }
        return Double(value)
    }

    /// Zero would switch the backlight off and leave you with a black screen, so stop just above it.
    static func write(_ display: CGDirectDisplayID, level: Double) {
        _ = setter?(display, Float(max(0.02, min(1, level))))
    }
}

/// Darkens the picture itself. macOS undoes this when Bellboy quits.
final class PictureDimmer {
    private struct Curve { var red: [CGGammaValue], green: [CGGammaValue], blue: [CGGammaValue] }
    private var originals: [CGDirectDisplayID: Curve] = [:]

    /// Never goes fully black, so you can always see the slider to undo it.
    nonisolated static func factor(for level: Double) -> Double { 0.15 + 0.85 * max(0, min(1, level)) }

    func apply(_ level: Double, to display: CGDirectDisplayID) {
        guard let original = originals[display] ?? readCurve(of: display) else { return }
        originals[display] = original
        let factor = CGGammaValue(Self.factor(for: level))
        var red = original.red.map { $0 * factor }, green = original.green.map { $0 * factor }, blue = original.blue.map { $0 * factor }
        CGSetDisplayTransferByTable(display, UInt32(red.count), &red, &green, &blue)
    }

    /// Gives every display its own picture back, for when the displays changed or woke up.
    /// Puts back the exact curves read earlier instead of asking macOS to restore them,
    /// because that system call has been seen to leave a screen black.
    func reset() {
        for (display, curve) in originals {
            var red = curve.red, green = curve.green, blue = curve.blue
            CGSetDisplayTransferByTable(display, UInt32(red.count), &red, &green, &blue)
        }
        originals = [:]
    }

    private func readCurve(of display: CGDirectDisplayID) -> Curve? {
        let size = CGDisplayGammaTableCapacity(display)
        guard size > 0 else { return nil }
        var red = [CGGammaValue](repeating: 0, count: Int(size)), green = red, blue = red
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(display, size, &red, &green, &blue, &count) == .success, count > 0 else { return nil }
        return Curve(red: Array(red.prefix(Int(count))), green: Array(green.prefix(Int(count))), blue: Array(blue.prefix(Int(count))))
    }
}

/// Monitors are slow to answer, so all of that happens here, off the main thread.
/// While you drag a slider only the newest value is sent.
actor MonitorWorker {
    /// What one monitor told us. Contrast and volume are nil when it doesn't have them.
    struct Found: Sendable {
        var level: Double
        var contrast: Double?
        var volume: Double?
    }

    private struct Key: Hashable { var display: CGDirectDisplayID, code: UInt8 }

    private var lines: [CGDirectDisplayID: DDC.Line] = [:]
    private var maximums: [Key: Int] = [:]
    private var waiting: [Key: Double] = [:]
    private var sending = false

    /// Connects to every monitor that answers and returns what it can do.
    func connect(_ displays: [CGDirectDisplayID]) -> [CGDirectDisplayID: Found] {
        lines = DDC.lines(for: displays)
        maximums = [:]
        var found: [CGDirectDisplayID: Found] = [:]
        for (display, line) in lines {
            // A monitor that takes orders but never answers can't be trusted to have obeyed.
            guard let level = read(DDC.brightness, from: display, line: line) else { continue }
            found[display] = Found(level: level, contrast: read(DDC.contrast, from: display, line: line), volume: read(DDC.volume, from: display, line: line))
        }
        return found
    }

    private func read(_ code: UInt8, from display: CGDirectDisplayID, line: DDC.Line) -> Double? {
        guard let reading = line.read(code) else { return nil }
        maximums[Key(display: display, code: code)] = reading.max
        return min(1, Double(reading.current) / Double(reading.max))
    }

    func read(_ display: CGDirectDisplayID, code: UInt8 = DDC.brightness) -> Double? {
        let key = Key(display: display, code: code)
        guard waiting[key] == nil, maximums[key] != nil, let line = lines[display] else { return nil }
        return read(code, from: display, line: line)
    }

    func write(_ level: Double, to display: CGDirectDisplayID, code: UInt8 = DDC.brightness) async {
        waiting[Key(display: display, code: code)] = level
        guard !sending else { return }
        sending = true
        while let (key, level) = waiting.first {
            waiting[key] = nil
            if let line = lines[key.display], let maximum = maximums[key] {
                line.write(key.code, value: Int((max(0, min(1, level)) * Double(maximum)).rounded()))
            }
            // Let newer values from the slider replace this one before the next send.
            try? await Task.sleep(for: .milliseconds(40))
        }
        sending = false
    }
}

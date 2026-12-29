import Foundation
import IOKit

/// What the battery and the adapter are doing right now.
nonisolated struct BatteryReading: Equatable {
    var percent: Int
    var pluggedIn: Bool
    /// What macOS says: it is filling the battery.
    var isCharging = false
    var isFull = false
    /// The current at the battery. Positive goes in, negative comes out.
    var milliamps = 0
    var millivolts = 0
    /// What the adapter can give at most, as it says itself.
    var adapterWatts: Int?
    /// Until full while charging, until empty on battery. Nil while macOS is still working it out.
    var minutesLeft: Int?

    /// Positive goes into the battery, negative comes out of it.
    var watts: Double { Double(milliamps) * Double(millivolts) / 1_000_000 }

    /// From the battery's own entry in the registry. Nil when it doesn't say the few things everything else builds on.
    /// Apple documents none of these names, so every one of them may be missing.
    init?(registry values: [String: Any]) {
        func number(_ key: String, in values: [String: Any] = values) -> Int? { (values[key] as? NSNumber)?.intValue }
        guard let now = number("CurrentCapacity"), let full = number("MaxCapacity"), full > 0,
              let connected = values["ExternalConnected"] as? Bool else { return nil }
        percent = min(max(Int((Double(now) / Double(full) * 100).rounded()), 0), 100)
        pluggedIn = connected
        isCharging = values["IsCharging"] as? Bool ?? false
        isFull = values["FullyCharged"] as? Bool ?? false
        // A number far off the scale is a reading gone wrong, not a current.
        if let current = number("Amperage"), abs(current) < 50_000 { milliamps = current }
        if let voltage = number("Voltage"), (1...100_000).contains(voltage) { millivolts = voltage }
        if let adapter = values["AdapterDetails"] as? [String: Any], let watts = number("Watts", in: adapter), watts > 0 { adapterWatts = watts }
        // 65535 stands for "not known yet".
        if let minutes = number("TimeRemaining"), (1..<48 * 60).contains(minutes) { minutesLeft = minutes }
    }

    init(percent: Int, pluggedIn: Bool, isCharging: Bool = false, isFull: Bool = false, milliamps: Int = 0, millivolts: Int = 0,
         adapterWatts: Int? = nil, minutesLeft: Int? = nil) {
        self.percent = percent
        self.pluggedIn = pluggedIn
        self.isCharging = isCharging
        self.isFull = isFull
        self.milliamps = milliamps
        self.millivolts = millivolts
        self.adapterWatts = adapterWatts
        self.minutesLeft = minutesLeft
    }
}

/// Where the Mac's power comes from, and what that means for the battery.
nonisolated enum PowerFlow: Equatable {
    /// Unplugged: everything comes out of the battery.
    case onBattery
    /// Plugged in, and the battery is being filled.
    case charging
    /// Plugged in, and the battery is left alone: the Mac runs straight from the adapter.
    case resting
    /// Plugged in, but the adapter gives less than the Mac uses, so the battery makes up the rest.
    case helping
}

/// The decisions and the words, kept free of system calls so they can be tested.
nonisolated enum BatteryRules {
    /// Watts. Less than this out of the battery while plugged in is a wobble in the reading, not the adapter falling
    /// short. A battery that is really left alone reads nothing at all.
    static let shortfall = 0.25

    static func flow(_ battery: BatteryReading) -> PowerFlow {
        guard battery.pluggedIn else { return .onBattery }
        if battery.watts <= -shortfall { return .helping }
        return battery.isCharging && battery.milliamps > 0 ? .charging : .resting
    }

    static func title(_ battery: BatteryReading) -> String {
        switch flow(battery) {
        case .onBattery: "Running on the battery"
        case .charging: "Charging the battery"
        case .resting: "Running on the adapter"
        case .helping: "The adapter isn't enough"
        }
    }

    /// One short line under the title.
    static func detail(_ battery: BatteryReading) -> String {
        let power = watts(abs(battery.watts))
        switch flow(battery) {
        case .onBattery:
            // Right after unplugging, the current isn't there yet.
            let using = battery.watts < 0 ? "Using \(power)" : nil
            let words = [using, battery.minutesLeft.map { "about \(time($0)) left" }].compactMap(\.self).joined(separator: " · ")
            return words.isEmpty ? "Nothing is plugged in" : words.capitalizedFirst
        case .charging:
            return ["\(power) going in", battery.minutesLeft.map { "full in \(time($0))" }].compactMap(\.self).joined(separator: " · ")
        case .resting:
            // Why it isn't charging (a limit you set, a full battery, the heat) the Mac doesn't say in a way to rely on.
            return battery.isFull || battery.percent >= 100 ? "The battery is full and left alone" : "The battery is left alone"
        case .helping:
            return [battery.adapterWatts.map { "\($0) W adapter" }, "the battery adds \(power)"].compactMap(\.self).joined(separator: " · ").capitalizedFirst
        }
    }

    /// More for the tooltip: what is plugged in.
    static func hint(_ battery: BatteryReading) -> String {
        guard battery.pluggedIn else { return "Nothing is plugged in" }
        return battery.adapterWatts.map { "Plugged into a \($0) W adapter" } ?? "Plugged into an adapter"
    }

    static func symbol(_ battery: BatteryReading) -> String {
        switch flow(battery) {
        case .resting: "powerplug.fill"
        case .charging: "battery.100percent.bolt"
        case .onBattery, .helping:
            switch battery.percent {
            case ..<13: "battery.0percent"
            case ..<38: "battery.25percent"
            case ..<63: "battery.50percent"
            case ..<88: "battery.75percent"
            default: "battery.100percent"
            }
        }
    }

    /// "2.7 W" while it is small, "36 W" from ten up.
    static func watts(_ value: Double) -> String {
        value < 9.95 ? String(format: "%.1f W", value) : "\(Int(value.rounded())) W"
    }

    /// "45 min", "2 h", "2 h 40 min".
    static func time(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(minutes) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}

private nonisolated extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// Asks the battery itself. Reading only, and nothing here needs a permission.
nonisolated enum SystemBattery {
    /// Nil on a Mac without a battery, or one whose battery doesn't answer.
    static func read() -> BatteryReading? {
        let battery = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard battery != 0 else { return nil }
        defer { IOObjectRelease(battery) }
        var result: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(battery, &result, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let values = result?.takeRetainedValue() as? [String: Any] else { return nil }
        return BatteryReading(registry: values)
    }
}

nonisolated extension BatteryReading {
    /// Made-up readings for pictures and test runs, by name.
    static func sample(_ name: String) -> BatteryReading? {
        switch name {
        case "resting": BatteryReading(percent: 90, pluggedIn: true, millivolts: 12_600, adapterWatts: 96)
        case "full": BatteryReading(percent: 100, pluggedIn: true, isFull: true, millivolts: 13_000, adapterWatts: 96)
        case "charging": BatteryReading(percent: 62, pluggedIn: true, isCharging: true, milliamps: 2_900, millivolts: 12_400, adapterWatts: 96, minutesLeft: 55)
        case "helping": BatteryReading(percent: 71, pluggedIn: true, milliamps: -700, millivolts: 12_200, adapterWatts: 18)
        case "battery": BatteryReading(percent: 64, pluggedIn: false, milliamps: -1_150, millivolts: 12_000, minutesLeft: 312)
        default: nil
        }
    }
}

import Foundation
import BellboyCore

/// Who decides how fast the fans spin.
nonisolated enum FanMode: String, CaseIterable, Identifiable {
    case auto, quiet, balanced, cool, full, mine, byHand
    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: "Auto"
        case .quiet: "Quiet"
        case .balanced: "Balanced"
        case .cool: "Cool"
        case .full: "Full Speed"
        case .mine: "My Curve"
        case .byHand: "By Hand"
        }
    }

    var symbol: String {
        switch self {
        case .auto: "a.circle"
        case .quiet: "leaf"
        case .balanced: "circle.lefthalf.filled"
        case .cool: "snowflake"
        case .full: "wind"
        case .mine: "point.topleft.down.to.point.bottomright.curvepath"
        case .byHand: "slider.horizontal.3"
        }
    }

    /// The ones that follow a curve you can change.
    static let curves: [FanMode] = [.quiet, .balanced, .cool, .mine]

    /// The curve each one starts with.
    var standardCurve: FanCurve? {
        switch self {
        case .quiet: FanCurve([(70, 0.25), (82, 0.32), (90, 0.5), (98, 1)])
        case .balanced, .mine: FanCurve([(60, 0.25), (72, 0.4), (82, 0.6), (92, 1)])
        case .cool: FanCurve([(45, 0.3), (58, 0.5), (70, 0.75), (82, 1)])
        case .auto, .full, .byHand: nil
        }
    }

    /// What a link calls it: "quiet", "full-speed", "my curve".
    init?(link name: String) {
        let plain = name.lowercased().filter(\.isLetter)
        let names: [String: FanMode] = ["auto": .auto, "quiet": .quiet, "balanced": .balanced, "cool": .cool,
                                        "full": .full, "fullspeed": .full, "max": .full, "mine": .mine, "mycurve": .mine]
        guard let mode = names[plain] else { return nil }
        self = mode
    }
}

/// Something going on that may change the fans by itself.
nonisolated enum FanOccasion: String, CaseIterable {
    case lidClosed, building, night

    var mode: FanMode { self == .night ? .quiet : .cool }
    var reason: String {
        switch self {
        case .lidClosed: "lid closed"
        case .building: "Xcode is building"
        case .night: "Night"
        }
    }
}

nonisolated enum FanRules {
    /// What the fans do now: what you picked, unless something is going on that you asked Breeze to react to.
    /// Cooling wins over quiet, nothing slows down fans you put on Full Speed, and Night leaves a speed you set by hand alone.
    static func current(picked: FanMode, occasions: Set<FanOccasion>, ignored: Set<FanOccasion>) -> (mode: FanMode, because: FanOccasion?) {
        guard picked != .full else { return (picked, nil) }
        for occasion in FanOccasion.allCases where occasions.contains(occasion) && !ignored.contains(occasion) {
            if occasion == .night, picked == .byHand || picked == .cool { continue }
            return occasion.mode == picked ? (picked, nil) : (occasion.mode, occasion)
        }
        return (picked, nil)
    }
}

/// What the menu bar shows next to Bellboy's icon.
nonisolated enum MenuBarReadout: String, CaseIterable, Identifiable {
    case nothing, speed, temperature, fan
    var id: String { rawValue }
    var title: String {
        switch self {
        case .nothing: "Nothing"
        case .speed: "Fan speed"
        case .temperature: "Temperature"
        case .fan: "A small fan that spins along"
        }
    }
}

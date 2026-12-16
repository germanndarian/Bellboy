import Foundation

/// One fan as the Mac reports it, in revolutions per minute.
public struct FanReading: Identifiable, Equatable, Sendable {
    /// Its number, starting at 0.
    public let id: Int
    public var rpm: Double
    public var minimum: Double
    public var maximum: Double
    /// False while macOS runs it.
    public var isHeld: Bool

    public init(id: Int, rpm: Double, minimum: Double, maximum: Double, isHeld: Bool = false) {
        self.id = id
        self.rpm = rpm
        self.minimum = minimum
        self.maximum = maximum
        self.isHeld = isHeld
    }

    /// How fast it spins, from 0 to 1 of its top speed.
    public var share: Double { maximum > 0 ? min(max(rpm / maximum, 0), 1) : 0 }

    /// The speed for a share of the top speed. Never below the fan's own minimum.
    public func speed(for share: Double) -> Double { clamp(share * maximum) }

    public func clamp(_ speed: Double) -> Double { min(max(speed, minimum), maximum) }
}

/// Reads the fans, and sets them when it runs as root.
public struct Fans<Access: SMCAccess>: Sendable {
    public let smc: Access
    public let count: Int
    /// "F0md" on newer Apple chips, "F0Md" before.
    private let modeSuffix: String?

    public init(_ smc: Access) {
        self.smc = smc
        count = min(max(Int(smc.read("FNum")?.number ?? 0), 0), 10)
        modeSuffix = ["md", "Md"].first { smc.read("F0\($0)") != nil }
    }

    /// Whether this Mac has a switch between macOS's control and a speed of your own.
    public var canBeHeld: Bool { count > 0 && modeSuffix != nil }

    public func read(_ fan: Int) -> FanReading? {
        guard let rpm = number(fan, "Ac"), let minimum = number(fan, "Mn"), let maximum = number(fan, "Mx"),
              minimum >= 0, maximum > minimum, maximum < 30_000 else { return nil }
        return FanReading(id: fan, rpm: max(rpm, 0), minimum: minimum, maximum: maximum, isHeld: isHeld(fan))
    }

    public func readAll() -> [FanReading] { (0..<count).compactMap(read) }

    /// Takes a fan from macOS and sets its speed, never outside the fan's own range. True once both really took.
    public func hold(_ fan: Int, at speed: Double) -> Bool {
        guard let modeSuffix, let reading = read(fan) else { return false }
        let mode = "F\(fan)\(modeSuffix)", target = "F\(fan)Tg", goal = reading.clamp(speed)
        if !reading.isHeld {
            // M1 to M4 only let go of a fan while this switch is on. It can take a moment, so the caller tries again.
            if let unlock = smc.read("Ftst"), unlock.number == 0 { _ = smc.write("Ftst", [1]) }
            guard smc.write(mode, [1]), isHeld(fan) else { return false }
        }
        if let now = smc.read(target)?.number, abs(now - goal) < 1 { return true }
        guard let bytes = smc.read(target)?.encoding(goal), smc.write(target, bytes), let now = smc.read(target)?.number else { return false }
        return abs(now - goal) < 1
    }

    /// Gives every fan back to macOS. True once macOS really has them all.
    ///
    /// The last speed stays in place on purpose: macOS sets its own right after, and until then
    /// a fan that still spins is safer than one told to stop.
    public func release() -> Bool {
        guard let modeSuffix else { return true }
        for fan in 0..<count where isHeld(fan) { _ = smc.write("F\(fan)\(modeSuffix)", [0]) }
        if let unlock = smc.read("Ftst"), unlock.number != 0 { _ = smc.write("Ftst", [0]) }
        return (0..<count).allSatisfy { !isHeld($0) } && (smc.read("Ftst")?.number ?? 0) == 0
    }

    private func isHeld(_ fan: Int) -> Bool { modeSuffix.flatMap { smc.read("F\(fan)\($0)")?.number } == 1 }
    private func number(_ fan: Int, _ name: String) -> Double? { smc.read("F\(fan)\(name)")?.number }
}

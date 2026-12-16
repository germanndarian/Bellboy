import Foundation

/// What Bellboy and its fan helper say to each other: one short line each way.
public enum FanWords {
    /// Goes up when the helper changes, so Bellboy can ask for an update.
    public static let version = 1
    public static let auto = "auto"

    /// One speed per fan, in order: "hold 3000 3200". Holding only some of the fans isn't possible on purpose,
    /// because on some chips macOS then stops looking after the others too.
    public static func hold(_ speeds: [Double]) -> String { "hold " + speeds.map { String(Int($0.rounded())) }.joined(separator: " ") }

    enum Command: Equatable { case auto, hold([Double]) }

    static func parse(_ line: String, fans: Int) -> Command? {
        let words = line.split(separator: " ", omittingEmptySubsequences: true)
        if words == ["auto"] { return .auto }
        guard words.first == "hold", words.count == fans + 1, fans > 0 else { return nil }
        let speeds = words.dropFirst().compactMap { UInt16($0) }.map(Double.init)
        return speeds.count == fans ? .hold(speeds) : nil
    }
}

/// Who has the fans right now, as the helper tells Bellboy.
public enum FanState: String, Sendable {
    /// macOS runs them.
    case auto
    /// They keep the speed Bellboy asked for.
    case holding
    /// Bellboy asked for a speed, but the Mac is too hot for it, so macOS runs them until it cools down.
    case hot
    /// No temperature can be read, so only full speed is allowed.
    case blind
    /// macOS didn't let go of them.
    case refused
    /// macOS didn't take them back yet. They run at full speed until it does.
    case stuck
}

/// The helper's whole judgement: what to do with the fans each time Bellboy says something or time passes.
/// It trusts nobody: speeds stay in each fan's range, a Mac that gets hot goes back to macOS, and so do the
/// fans when Bellboy goes quiet. It runs as root, so it knows two commands and nothing else.
public struct FanKeeper<Access: SMCAccess> {
    /// From here on a speed that isn't full speed isn't good enough, in °C.
    public static var limit: Double { 95 }
    /// Cool enough again to carry on.
    public static var cooled: Double { 80 }
    /// Bellboy repeats itself every few seconds. After this long without a word it must be stuck.
    public static var patience: TimeInterval { 20 }

    private let fans: Fans<Access>
    private let hottest: () -> Double?
    private var wanted: [Double] = []
    private var lastWord: TimeInterval
    private var hotLooks = 0
    private var failures = 0
    private var isOut = false
    public private(set) var state = FanState.auto

    public init(fans: Fans<Access>, now: TimeInterval, hottest: @escaping () -> Double?) {
        self.fans = fans
        self.hottest = hottest
        lastWord = now
    }

    /// A line from Bellboy. Anything it doesn't understand is ignored, and doesn't count as a sign of life.
    public mutating func hear(_ line: String, now: TimeInterval) {
        guard let command = FanWords.parse(line, fans: fans.count) else { return }
        lastWord = now
        switch command {
        case .auto:
            wanted = []
        case .hold(let speeds):
            if speeds != wanted { failures = 0 }
            wanted = speeds
        }
        // A new wish takes effect at once, without waiting for the next look.
        act(look: false)
    }

    /// Looks at the Mac again. Called every two seconds.
    public mutating func look(now: TimeInterval) {
        if now - lastWord > Self.patience { wanted = [] }
        act(look: true)
    }

    /// Gives the fans back for good. True once macOS really has them.
    public mutating func letGo() -> Bool {
        wanted = []
        giveBack(.auto)
        return state == .auto
    }

    private mutating func act(look: Bool) {
        guard !wanted.isEmpty else {
            failures = 0
            return giveBack(.auto)
        }
        let full = isFullSpeed
        let heat = hottest()
        if let heat {
            if heat >= Self.limit { if look { hotLooks += 1 } } else { hotLooks = 0 }
            // One hot look can be a blip. Two in a row are not.
            if hotLooks >= 2 { isOut = true }
            if heat <= Self.cooled { isOut = false }
        }
        // Full speed is never less than what macOS would do, so it is always allowed.
        if !full {
            if heat == nil { return giveBack(.blind) }
            if isOut { return giveBack(.hot) }
        }
        guard failures < 5 else { return giveBack(.refused) }
        let held = wanted.enumerated().map { fans.hold($0.offset, at: $0.element) }
        if held.allSatisfy(\.self) {
            failures = 0
            state = .holding
        } else if look {
            failures += 1
        }
    }

    private mutating func giveBack(_ reason: FanState) {
        if fans.release() {
            state = reason
        } else {
            // Better loud than hot: a fan that can't go back must not stay slow.
            for fan in fans.readAll() where fan.isHeld { _ = fans.hold(fan.id, at: fan.maximum) }
            state = .stuck
        }
    }

    private var isFullSpeed: Bool {
        wanted.enumerated().allSatisfy { fan, speed in (fans.read(fan)?.maximum).map { speed >= $0 - 1 } ?? false }
    }
}

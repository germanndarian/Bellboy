import Foundation

/// What a bellboy:// link asks for, so Shortcuts, Raycast or a script can drive Bellboy.
///
///     bellboy://keep-awake/on        bellboy://keep-awake/off      bellboy://keep-awake/toggle
///     bellboy://keep-awake?minutes=90                           bellboy://keep-awake?until=18:30
///     bellboy://fans/auto            bellboy://fans/max            bellboy://fans/preset?name=quiet
///     bellboy://mirror               bellboy://clean-screen        bellboy://settings
public nonisolated enum LinkCommand: Equatable, Sendable {
    case awake(Bool?)
    case awakeFor(minutes: Int)
    case awakeUntil(hour: Int, minute: Int)
    /// "auto", "max" or a preset's name. Breeze knows which ones there are.
    case fans(String)
    case mirror
    case cleanScreen
    case settings

    public init?(_ url: URL) {
        // wink:// still works, from before the app was called Bellboy.
        guard let scheme = url.scheme?.lowercased(), scheme == "bellboy" || scheme == "wink" else { return nil }
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let query = Dictionary((parts?.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") }, uniquingKeysWith: { $1 })
        let verb = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        switch url.host?.lowercased() {
        case "keep-awake", "awake":
            if let minutes = query["minutes"].flatMap(Int.init), minutes > 0 {
                self = .awakeFor(minutes: minutes)
            } else if let until = query["until"] {
                let numbers = until.split(separator: ":").compactMap { Int($0) }
                guard numbers.count == 2, (0..<24).contains(numbers[0]), (0..<60).contains(numbers[1]) else { return nil }
                self = .awakeUntil(hour: numbers[0], minute: numbers[1])
            } else {
                switch verb {
                case "on": self = .awake(true)
                case "off": self = .awake(false)
                case "", "toggle": self = .awake(nil)
                default: return nil
                }
            }
        case "fans":
            switch verb {
            case "auto", "max": self = .fans(verb)
            case "preset":
                guard let name = query["name"], !name.isEmpty else { return nil }
                self = .fans(name)
            default: return nil
            }
        case "mirror": self = .mirror
        // screens-off is what this was before Clean Screen took its place.
        case "clean-screen", "screens-off": self = .cleanScreen
        case "settings": self = .settings
        default: return nil
        }
    }
}

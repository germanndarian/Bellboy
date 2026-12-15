import Foundation

/// What a wink:// link asks for, so Shortcuts, Raycast or a script can drive Wink.
///
///     wink://keep-awake/on        wink://keep-awake/off      wink://keep-awake/toggle
///     wink://keep-awake?minutes=90                           wink://keep-awake?until=18:30
///     wink://mirror               wink://screens-off         wink://settings
public nonisolated enum LinkCommand: Equatable, Sendable {
    case awake(Bool?)
    case awakeFor(minutes: Int)
    case awakeUntil(hour: Int, minute: Int)
    case mirror
    case screensOff
    case settings

    public init?(_ url: URL) {
        guard url.scheme?.lowercased() == "wink" else { return nil }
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
        case "mirror": self = .mirror
        case "screens-off": self = .screensOff
        case "settings": self = .settings
        default: return nil
        }
    }
}

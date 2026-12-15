import Foundation

/// Reads and writes one part's settings. Every key keeps the name it had before Bellboy was split into parts,
/// so nothing you set is lost.
public struct SettingsStore {
    public let defaults: UserDefaults

    public init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

    /// Also understands "YES" and "1", as given on the command line (`Bellboy -lidToo YES`).
    public func bool(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key) }
    public func int(_ key: String, _ fallback: Int) -> Int { defaults.object(forKey: key) as? Int ?? fallback }
    public func double(_ key: String, _ fallback: Double) -> Double { defaults.object(forKey: key) as? Double ?? fallback }
    public func string(_ key: String, _ fallback: String) -> String { defaults.string(forKey: key) ?? fallback }
    public func strings(_ key: String) -> [String] { defaults.stringArray(forKey: key) ?? [] }

    public func choice<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
        defaults.string(forKey: key).flatMap { T(rawValue: $0) } ?? fallback
    }

    public func decoded<T: Decodable>(_ key: String, _ fallback: T) -> T {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) } ?? fallback
    }

    public func set(_ value: Any?, _ key: String) { defaults.set(value, forKey: key) }

    public func encode<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }
}

import Foundation
import BellboyCore

/// One tap for every screen at once.
nonisolated enum DisplayScene: String, CaseIterable, Identifiable {
    case day, evening, night
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var standardLevel: Double {
        switch self {
        case .day: 0.8
        case .evening: 0.5
        case .night: 0.15
        }
    }
}

/// Works out sunset from the Mac's time zone, so Bellboy never has to ask where you are.
nonisolated enum Sun {
    struct Place: Equatable { var latitude: Double, longitude: Double }

    /// The main city of the time zone, from the list that ships with macOS.
    static func place(for zone: String, table: String? = nil) -> Place? {
        guard let table = table ?? (try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8)) else { return nil }
        for line in table.split(separator: "\n") where !line.hasPrefix("#") {
            let columns = line.split(separator: "\t")
            if columns.count >= 3, columns[2] == zone { return parse(String(columns[1])) }
        }
        return nil
    }

    /// "+4723+00832" is 47°23′ north, 8°32′ east.
    static func parse(_ text: String) -> Place? {
        guard let split = text.dropFirst().firstIndex(where: { $0 == "+" || $0 == "-" }),
              let latitude = degrees(text[..<split], digits: 2), let longitude = degrees(text[split...], digits: 3) else { return nil }
        return Place(latitude: latitude, longitude: longitude)
    }

    private static func degrees(_ text: Substring, digits: Int) -> Double? {
        let numbers = text.dropFirst()
        guard let whole = Double(numbers.prefix(digits)), let minutes = Double(numbers.dropFirst(digits).prefix(2)) else { return nil }
        let seconds = Double(numbers.dropFirst(digits + 2)) ?? 0
        return (whole + minutes / 60 + seconds / 3600) * (text.first == "-" ? -1 : 1)
    }

    /// Sunset on the day of `date`, or nil where the sun doesn't set that day. Good to a minute or two.
    static func sunset(on date: Date, at place: Place, calendar: Calendar = .current) -> Date? {
        sun(on: date, at: place, calendar: calendar, rising: false)
    }

    static func sunrise(on date: Date, at place: Place, calendar: Calendar = .current) -> Date? {
        sun(on: date, at: place, calendar: calendar, rising: true)
    }

    private static func sun(on date: Date, at place: Place, calendar: Calendar, rising: Bool) -> Date? {
        let noon = calendar.startOfDay(for: date).addingTimeInterval(12 * 3600)
        let days = (noon.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545.0 + 0.0008).rounded()
        let meanNoon = days - place.longitude / 360
        let anomaly = (357.5291 + 0.98560028 * meanNoon).truncatingRemainder(dividingBy: 360)
        let m = anomaly * .pi / 180
        let centre = 1.9148 * sin(m) + 0.02 * sin(2 * m) + 0.0003 * sin(3 * m)
        let longitude = (anomaly + centre + 180 + 102.9372).truncatingRemainder(dividingBy: 360) * .pi / 180
        let transit = 2451545.0 + meanNoon + 0.0053 * sin(m) - 0.0069 * sin(2 * longitude)
        let sinDeclination = sin(longitude) * sin(23.44 * .pi / 180)
        let latitude = place.latitude * .pi / 180
        let cosHour = (sin(-0.833 * .pi / 180) - sin(latitude) * sinDeclination) / (cos(latitude) * cos(asin(sinDeclination)))
        guard abs(cosHour) <= 1 else { return nil }
        let event = transit + (rising ? -1 : 1) * acos(cosHour) / (2 * .pi)
        return Date(timeIntervalSince1970: (event - 2440587.5) * 86400)
    }
}

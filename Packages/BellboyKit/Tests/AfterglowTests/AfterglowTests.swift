import AppKit
import Testing
@testable import Afterglow

struct DDCTests {
    /// A monitor's answer: brightness 70 of 100.
    private func answer(current: UInt8 = 70, result: UInt8 = 0) -> [UInt8] {
        let body: [UInt8] = [0x6E, 0x88, 0x02, result, 0x10, 0x00, 0x00, 100, 0x00, current]
        return body + [body.reduce(0x50, ^)]
    }

    @Test func messagesMatchTheStandard() {
        #expect(DDC.writeRequest(0x10, value: 50) == [0x84, 0x03, 0x10, 0x00, 0x32, 0x9A])
        #expect(DDC.readRequest(0x10, strict: true) == [0x82, 0x01, 0x10, 0xAC])
        #expect(DDC.readRequest(0x10, strict: false) == [0x82, 0x01, 0x10, 0xFD])
    }

    @Test func readsOnlyGoodAnswers() {
        #expect(DDC.parse(answer(), code: 0x10) == DDC.Reading(current: 70, max: 100))
        #expect(DDC.parse(answer(), code: 0x12) == nil)
        #expect(DDC.parse(answer(result: 1), code: 0x10) == nil)
        var damaged = answer()
        damaged[9] = 71
        #expect(DDC.parse(damaged, code: 0x10) == nil)
        #expect(DDC.parse([UInt8](repeating: 0, count: 11), code: 0x10) == nil)
    }

    @Test func pairsOutputsWithControlLines() {
        #expect(DDC.number(after: "dispext", in: "IOService:/AppleARMPE/arm-io/dispext1@70000000/IOMobileFramebufferShim") == 1)
        #expect(DDC.number(after: "dcpext", in: "IOService:/arm-io/dcpext12@B2E00000/x/DCPAVServiceProxy") == 12)
        #expect(DDC.number(after: "dispext", in: "IOService:/arm-io/disp0@30000000") == nil)
    }
}

struct SunTests {
    private let zurich = Sun.Place(latitude: 47 + 23.0 / 60, longitude: 8 + 32.0 / 60)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return calendar
    }
    private func sunset(_ year: Int, _ month: Int, _ day: Int) -> DateComponents? {
        let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 9))!
        return Sun.sunset(on: date, at: zurich, calendar: calendar).map { calendar.dateComponents([.day, .hour, .minute], from: $0) }
    }

    @Test func readsTheTimeZoneList() throws {
        let place = try #require(Sun.place(for: "Europe/Zurich", table: "# note\nCH\t+4723+00832\tEurope/Zurich\n"))
        #expect(abs(place.latitude - 47.383) < 0.01 && abs(place.longitude - 8.533) < 0.01)
        let south = try #require(Sun.parse("-345352+1511230"))
        #expect(south.latitude < -34.8 && south.longitude > 151.2)
        #expect(Sun.place(for: "Nowhere/City", table: "CH\t+4723+00832\tEurope/Zurich") == nil)
    }

    /// Zurich: about 16:35 in mid December and about 21:26 in late June.
    @Test func sunsetIsRightInWinterAndSummer() throws {
        let winter = try #require(sunset(2026, 12, 14)), summer = try #require(sunset(2026, 6, 21))
        #expect(winter.day == 14 && winter.hour == 16 && (32...38).contains(winter.minute!))
        #expect(summer.day == 21 && summer.hour == 21 && (23...29).contains(summer.minute!))
    }

    @Test func noSunsetInTheArcticSummer() {
        let date = calendar.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 9))!
        #expect(Sun.sunset(on: date, at: Sun.Place(latitude: 78, longitude: 15), calendar: calendar) == nil)
    }
}

struct AfterglowMoreTests {
    @Test func readsBrightnessKeys() {
        #expect(MediaKey(data: 2 << 16 | 0x0A00) == MediaKey(data: 0x0002_0A00))
        let up = MediaKey(data: 2 << 16 | 0x0A00), down = MediaKey(data: 3 << 16 | 0x0B00)
        #expect(up?.isUp == true && up?.isDown == true)
        #expect(down?.isUp == false && down?.isDown == false, "0x0B is the release")
        #expect(MediaKey(data: 16 << 16 | 0x0A00) == nil, "play/pause is left alone")
    }

    @Test func sunriseInZurich() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 12))!
        let place = Sun.Place(latitude: 47 + 23.0 / 60, longitude: 8 + 32.0 / 60)
        let rise = try #require(Sun.sunrise(on: date, at: place, calendar: calendar))
        let parts = calendar.dateComponents([.hour, .minute], from: rise)
        #expect(parts.hour == 8 && (3...12).contains(parts.minute!), "about 08:07")
    }
}

@MainActor struct AfterglowDisplayTests {
    /// A throwaway settings file, so tests never touch your real settings.
    private let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "bellboy-tests-\(UUID().uuidString)").path)!

    @Test func scenesRememberEachDisplay() {
        let preferences = AfterglowSettings(defaults: defaults)
        let displays = DisplayController(preferences: preferences, sample: [
            DisplayItem(id: 900, key: "a", name: "A", level: 0.6, method: .monitor),
            DisplayItem(id: 901, key: "b", name: "B", level: 0.3, method: .monitor),
        ])
        #expect(!displays.isCurrent(.night))
        displays.saveCurrentLevels(as: .night)
        #expect(displays.isCurrent(.night))
        displays.apply(.day)
        #expect(displays.items.map(\.level) == [0.8, 0.8])
        displays.apply(.night)
        #expect(displays.items.map(\.level) == [0.6, 0.3])
    }

    @Test func linkedSlidersMoveByTheSameAmount() {
        let preferences = AfterglowSettings(defaults: defaults)
        let displays = DisplayController(preferences: preferences, sample: [
            DisplayItem(id: 900, key: "a", name: "A", level: 0.5, method: .monitor),
            DisplayItem(id: 901, key: "b", name: "B", level: 0.1, method: .monitor),
        ])
        displays.slide(900, to: 0.6)
        #expect(displays.items[1].level == 0.1)
        preferences.linkSliders = true
        displays.slide(900, to: 0.7)
        #expect(abs(displays.items[1].level - 0.2) < 0.001)
        displays.slide(900, to: 0.2)
        #expect(displays.items[1].level == 0)
    }

    @Test func dimmingNeverGoesBlack() {
        #expect(PictureDimmer.factor(for: 0) == 0.15)
        #expect(PictureDimmer.factor(for: 1) == 1)
    }
}

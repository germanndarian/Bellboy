import Foundation
import Synchronization
import Testing
@testable import FanControl

/// A made-up Mac with two fans, like a MacBook Pro's. No test ever touches the real ones.
private final class FakeSMC: SMCAccess {
    struct Mac {
        var values: [String: SMCValue] = [:]
        /// Keys macOS won't let anyone write.
        var locked: Set<String> = []
        var writes: [String] = []
    }
    let mac: Mutex<Mac>

    init(mode: String? = "md", unlock: Bool = false) {
        var mac = Mac()
        mac.values["FNum"] = SMCValue(type: "ui8 ", bytes: [2])
        for (fan, top) in [(0, 8400.0), (1, 9072.0)] {
            mac.values["F\(fan)Ac"] = Self.float(0)
            mac.values["F\(fan)Mn"] = Self.float(2000)
            mac.values["F\(fan)Mx"] = Self.float(top)
            mac.values["F\(fan)Tg"] = Self.float(0)
            if let mode { mac.values["F\(fan)\(mode)"] = SMCValue(type: "ui8 ", bytes: [0]) }
        }
        if unlock { mac.values["Ftst"] = SMCValue(type: "ui8 ", bytes: [0]) }
        self.mac = Mutex(mac)
    }

    static func float(_ number: Double) -> SMCValue {
        SMCValue(type: "flt ", bytes: SMCValue(type: "flt ", bytes: []).encoding(number)!)
    }

    func read(_ key: String) -> SMCValue? { mac.withLock { $0.values[key] } }
    func write(_ key: String, _ bytes: [UInt8]) -> Bool {
        mac.withLock { mac in
            guard let old = mac.values[key], !mac.locked.contains(key) else { return false }
            mac.values[key] = SMCValue(type: old.type, bytes: bytes)
            mac.writes.append(key)
            return true
        }
    }
    func allKeys() -> [String] { mac.withLock { Array($0.values.keys) } }

    func number(_ key: String) -> Double? { read(key)?.number }
    func lock(_ keys: String...) { mac.withLock { $0.locked.formUnion(keys) } }
    func unlock() { mac.withLock { $0.locked = [] } }
    func set(_ key: String, _ value: SMCValue) { mac.withLock { $0.values[key] = value } }
    var writes: [String] { mac.withLock { $0.writes } }
}

private final class Heat: Sendable {
    private let value: Mutex<Double?>
    init(_ value: Double?) { self.value = Mutex(value) }
    var now: Double? {
        get { value.withLock { $0 } }
        set { value.withLock { $0 = newValue } }
    }
}

struct SMCValueTests {
    @Test func readsTheTypesFansAndSensorsUse() {
        #expect(SMCValue(type: "flt ", bytes: [0x00, 0x00, 0xFA, 0x44]).number == 2000)
        #expect(SMCValue(type: "ui8 ", bytes: [2]).number == 2)
        #expect(SMCValue(type: "fpe2", bytes: [0x1F, 0x40]).number == 2000)
        #expect(SMCValue(type: "sp78", bytes: [0x32, 0x80]).number == 50.5)
        #expect(SMCValue(type: "flt ", bytes: [0, 0, 0xC0, 0x7F]).number == nil, "not a number is no reading")
        #expect(SMCValue(type: "hex_", bytes: [1]).number == nil)
    }

    @Test func writesBackWhatItReads() {
        for type in ["flt ", "fpe2"] {
            let bytes = SMCValue(type: type, bytes: []).encoding(4321)!
            #expect(SMCValue(type: type, bytes: bytes).number == 4321)
        }
        #expect(SMCValue(type: "flt ", bytes: []).encoding(.nan) == nil)
        #expect(SMCValue(type: "ui8 ", bytes: []).encoding(256) == nil)
        #expect(SMCValue(type: "hex_", bytes: []).encoding(1) == nil)
    }
}

struct FansTests {
    @Test func staysInsideTheFansOwnRange() {
        let smc = FakeSMC(), fans = Fans(smc)
        #expect(fans.hold(0, at: 100))
        #expect(smc.number("F0Tg") == 2000)
        #expect(fans.hold(0, at: 60_000))
        #expect(smc.number("F0Tg") == 8400)
        #expect(smc.number("F0md") == 1)
    }

    @Test func givesEveryFanBack() {
        for (mode, unlock) in [("md", false), ("Md", true)] {
            let smc = FakeSMC(mode: mode, unlock: unlock), fans = Fans(smc)
            #expect(fans.hold(0, at: 3000) && fans.hold(1, at: 3000))
            if unlock { #expect(smc.number("Ftst") == 1) }
            #expect(fans.release())
            #expect(smc.number("F0\(mode)") == 0 && smc.number("F1\(mode)") == 0)
            if unlock { #expect(smc.number("Ftst") == 0) }
            #expect(smc.number("F0Tg") == 3000, "never told to stop, macOS sets its own speed")
        }
    }

    @Test func saysSoWhenMacOSKeepsThem() {
        let smc = FakeSMC()
        smc.lock("F1md")
        let fans = Fans(smc)
        #expect(fans.hold(0, at: 3000))
        #expect(!fans.hold(1, at: 3000))
        #expect(!Fans(FakeSMC(mode: nil)).canBeHeld)
    }

    @Test func sharesAreOfTheTopSpeed() {
        let fan = FanReading(id: 0, rpm: 4200, minimum: 2000, maximum: 8400)
        #expect(fan.share == 0.5)
        #expect(fan.speed(for: 0.5) == 4200)
        #expect(fan.speed(for: 0.1) == 2000)
    }
}

struct FanWordsTests {
    @Test func understandsTwoCommandsAndNothingElse() {
        #expect(FanWords.parse("auto", fans: 2) == .auto)
        #expect(FanWords.parse(FanWords.hold([3000.4, 3200]), fans: 2) == .hold([3000, 3200]))
        for line in ["", "hold", "hold 3000", "hold 1 2 3", "hold -5 3000", "hold nan 3000", "hold 3e3 3000", "hold 99999 3000",
                     "auto now", "AUTO", "hold 3000 3000; rm", "set 0 3000"] {
            #expect(FanWords.parse(line, fans: 2) == nil, "\(line)")
        }
        #expect(FanWords.parse("hold", fans: 0) == nil)
    }
}

struct FanKeeperTests {
    private func keeper(_ smc: FakeSMC = FakeSMC(), heat: Heat = Heat(50)) -> FanKeeper<FakeSMC> {
        FanKeeper(fans: Fans(smc), now: 0) { heat.now }
    }

    @Test func holdsAndGivesBack() {
        let smc = FakeSMC()
        var keeper = keeper(smc)
        keeper.hear("hold 3000 3200", now: 0)
        #expect(keeper.state == .holding)
        #expect(smc.number("F0Tg") == 3000 && smc.number("F1Tg") == 3200)
        keeper.hear("auto", now: 1)
        #expect(keeper.state == .auto)
        #expect(smc.number("F0md") == 0 && smc.number("F1md") == 0)
    }

    @Test func givesUpOnAQuietBellboy() {
        let smc = FakeSMC()
        var keeper = keeper(smc)
        keeper.hear("hold 3000 3200", now: 0)
        keeper.look(now: 19)
        #expect(keeper.state == .holding)
        keeper.hear("gibberish", now: 19)
        keeper.look(now: 21)
        #expect(keeper.state == .auto, "nonsense isn't a sign of life")
        #expect(smc.number("F0md") == 0)
    }

    @Test func handsAHotMacBackToMacOS() {
        let smc = FakeSMC(), heat = Heat(96)
        var keeper = keeper(smc, heat: heat)
        keeper.hear("hold 3000 3200", now: 0)
        keeper.look(now: 2)
        #expect(keeper.state == .holding, "one hot look can be a blip")
        keeper.look(now: 4)
        #expect(keeper.state == .hot)
        #expect(smc.number("F0md") == 0)
        heat.now = 85
        keeper.look(now: 6)
        #expect(keeper.state == .hot, "not back and forth around the limit")
        heat.now = 79
        keeper.look(now: 8)
        #expect(keeper.state == .holding)
    }

    @Test func fullSpeedIsAlwaysAllowed() {
        let smc = FakeSMC(), heat = Heat(105)
        var keeper = keeper(smc, heat: heat)
        keeper.hear("hold 8400 9072", now: 0)
        for time in stride(from: 2.0, through: 10, by: 2) { keeper.look(now: time) }
        #expect(keeper.state == .holding)
        heat.now = nil
        keeper.look(now: 12)
        #expect(keeper.state == .holding)
        keeper.hear("hold 8400 5000", now: 13)
        #expect(keeper.state == .blind, "without a temperature nothing slower is safe")
        #expect(smc.number("F1md") == 0)
    }

    @Test func takesThemAgainWhenMacOSTookThem() {
        let smc = FakeSMC()
        var keeper = keeper(smc)
        keeper.hear("hold 3000 3200", now: 0)
        smc.set("F0md", SMCValue(type: "ui8 ", bytes: [0]))
        smc.set("F1Tg", FakeSMC.float(5000))
        keeper.look(now: 2)
        #expect(smc.number("F0md") == 1 && smc.number("F1Tg") == 3200)
    }

    @Test func stopsTryingWhenRefused() {
        let smc = FakeSMC()
        smc.lock("F1md")
        var keeper = keeper(smc)
        keeper.hear("hold 3000 3200", now: 0)
        for time in 1...6 { keeper.look(now: Double(time) * 2) }
        #expect(keeper.state == .refused)
        #expect(smc.number("F0md") == 0, "never only some of the fans")
        let writes = smc.writes.count
        keeper.look(now: 14)
        #expect(smc.writes.count == writes)
    }

    @Test func goesToFullSpeedWhenMacOSWontTakeThemBack() {
        let smc = FakeSMC(), heat = Heat(96)
        var keeper = keeper(smc, heat: heat)
        keeper.hear("hold 3000 3200", now: 0)
        smc.lock("F0md", "F1md")
        keeper.look(now: 2)
        keeper.look(now: 4)
        #expect(keeper.state == .stuck, "never says macOS has them when it doesn't")
        #expect(smc.number("F0Tg") == 8400 && smc.number("F1Tg") == 9072)
        var gone = keeper.letGo()
        #expect(!gone)
        smc.unlock()
        gone = keeper.letGo()
        #expect(gone && keeper.state == .auto && smc.number("F0md") == 0)
    }

    @Test func staysCarefulAfterAShortAuto() {
        let heat = Heat(96)
        var keeper = keeper(heat: heat)
        keeper.hear("hold 3000 3200", now: 0)
        keeper.look(now: 2)
        keeper.look(now: 4)
        keeper.hear("auto", now: 5)
        heat.now = 88
        keeper.hear("hold 3000 3200", now: 6)
        #expect(keeper.state == .hot)
    }

    @Test func letsGoAtTheEnd() {
        let smc = FakeSMC(unlock: true)
        var keeper = keeper(smc)
        keeper.hear("hold 3000 3200", now: 0)
        let gone = keeper.letGo()
        #expect(gone)
        #expect(smc.number("F0md") == 0 && smc.number("F1md") == 0 && smc.number("Ftst") == 0)
    }
}

struct SensorTests {
    @Test func sortsTheKeysOfDifferentChips() {
        let m5 = SensorKeys(sorting: ["Tp00", "Tm00", "Tg08", "TB0T", "TB1T", "TG0B", "Ts0P"], superCores: true)
        #expect(m5 == SensorKeys(cpu: ["Tp00", "Tm00"], gpu: ["Tg08"], battery: ["TB0T", "TB1T"]))
        #expect(SensorKeys(sorting: ["Tp01", "Tm02", "Tg05"], superCores: false).cpu == ["Tp01"])
        let m3 = SensorKeys(sorting: ["Te05", "Tf04", "Tf44", "Tf14", "Tf24"], superCores: false)
        #expect(m3.cpu == ["Te05", "Tf04", "Tf44"] && m3.gpu == ["Tf14", "Tf24"])
        let intel = SensorKeys(sorting: ["TC0P", "TC1C", "TG0D", "TB0T", "TCGC"], superCores: false)
        #expect(intel.gpu == ["TG0D"] && intel.cpu.contains("TC0P"))
    }

    @Test func takesTheHottestAndSkipsDeadSensors() {
        let smc = FakeSMC()
        for (key, value) in [("Tp00", 61.0), ("Tp04", 72), ("Tp08", 0), ("Tg08", 55)] { smc.set(key, FakeSMC.float(value)) }
        let keys = SensorKeys(cpu: ["Tp00", "Tp04", "Tp08"], gpu: ["Tg08"], battery: ["TB0T"])
        #expect(keys.read(with: smc) == Temperatures(cpu: 72, gpu: 55, battery: nil))
        #expect(keys.read(with: smc).chip == 72)
    }
}

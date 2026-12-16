import Foundation
import Testing
import BellboyCore
import FanControl
@testable import Breeze

struct FanCurveTests {
    private let curve = FanCurve([(60, 0.3), (70, 0.5), (90, 1)])

    @Test func followsTheLineBetweenTheDots() {
        #expect(curve.speed(at: 59.9) == nil, "macOS decides below the first dot")
        #expect(curve.speed(at: 60) == 0.3)
        #expect(abs(curve.speed(at: 65)! - 0.4) < 0.0001)
        #expect(curve.speed(at: 80) == 0.75)
        #expect(curve.speed(at: 120) == 1)
    }

    @Test func speedsUpAtOnceAndSlowsDownLater() {
        var speed = curve.next(after: nil, at: 70)
        #expect(speed == 0.5)
        speed = curve.next(after: speed, at: 67)
        #expect(speed == 0.5, "three degrees cooler isn't cooler yet")
        speed = curve.next(after: speed, at: 61)
        #expect(abs(speed! - 0.4) < 0.0001, "as if it were four degrees warmer")
        speed = curve.next(after: speed, at: 57)
        #expect(speed != nil, "not off and on around the first dot")
        #expect(curve.next(after: speed, at: 55) == nil)
        #expect(curve.next(after: nil, at: 57) == nil)
    }

    @Test func neverSlowerWhenHotter() {
        var changed = curve
        changed.move(1, to: CurvePoint(heat: 95, speed: 0.1), slowest: 0.25)
        #expect(changed.points[1] == CurvePoint(heat: 88, speed: 0.3))
        changed.move(0, to: CurvePoint(heat: 0, speed: 0), slowest: 0.25)
        #expect(changed.points[0] == CurvePoint(heat: 40, speed: 0.25))
        changed.move(2, to: CurvePoint(heat: 200, speed: 3), slowest: 0.25)
        #expect(changed.points[2] == CurvePoint(heat: 100, speed: 1))
        #expect(changed.isSound)
        changed.move(9, to: CurvePoint(heat: 50, speed: 1), slowest: 0.25)
        #expect(changed.points.count == 3)
    }

    @Test func keepsItsShapeForAnotherSensor() {
        var changed = curve
        changed.follow(.battery)
        #expect(changed.points.map(\.heat) == [35, 40, 50])
        changed.follow(.gpu)
        #expect(changed == FanCurve([(60, 0.3), (70, 0.5), (90, 1)], sensor: .gpu))
    }

    @Test func presetsMakeSense() {
        for mode in FanMode.curves {
            let curve = mode.standardCurve!
            #expect(curve.isSound && curve.points.allSatisfy { curve.sensor.range.contains($0.heat) }, "\(mode)")
            #expect(curve.points.last?.speed == 1)
        }
        for heat in stride(from: 40.0, through: 100, by: 1) {
            let speeds = [FanMode.quiet, .balanced, .cool].map { $0.standardCurve!.speed(at: heat) ?? 0 }
            #expect(speeds == speeds.sorted(), "quiet is never louder than cool")
        }
        #expect(!FanCurve([(60, 0.5), (60, 0.6)]).isSound)
        #expect(!FanCurve([(60, 0.5), (70, 0.4)]).isSound)
        #expect(!FanCurve([(60, 0.5), (70, 7)]).isSound)
    }
}

struct FanRulesTests {
    private func current(_ picked: FanMode, _ occasions: Set<FanOccasion>, ignored: Set<FanOccasion> = []) -> FanMode {
        FanRules.current(picked: picked, occasions: occasions, ignored: ignored).mode
    }

    @Test func whatIsGoingOnChangesTheFans() {
        #expect(current(.auto, []) == .auto)
        #expect(current(.auto, [.building]) == .cool)
        #expect(current(.quiet, [.lidClosed]) == .cool)
        #expect(current(.balanced, [.night]) == .quiet)
        #expect(current(.auto, [.night, .building]) == .cool, "cooling wins")
    }

    @Test func yourOwnChoiceStays() {
        #expect(current(.full, [.night, .building]) == .full)
        #expect(current(.byHand, [.night]) == .byHand)
        #expect(current(.quiet, [.building], ignored: [.building]) == .quiet)
        #expect(current(.auto, [.building, .night], ignored: [.building]) == .quiet)
        #expect(FanRules.current(picked: .cool, occasions: [.building], ignored: []).because == nil)
    }

    @Test func linksNameThePresets() {
        #expect(FanMode(link: "quiet") == .quiet)
        #expect(FanMode(link: "Full Speed") == .full)
        #expect(FanMode(link: "max") == .full)
        #expect(FanMode(link: "my-curve") == .mine)
        #expect(FanMode(link: "off") == nil)
    }
}

struct FanHelperTests {
    @Test func theRuleAllowsOneProgramWithNoArguments() {
        #expect(FanHelper.rule(for: "alex") == "alex ALL=(root) NOPASSWD: /Library/PrivilegedHelperTools/com.germanndarian.bellboy.fans \"\"")
        #expect(FanHelper.rule(for: "ALL") == nil)
        #expect(FanHelper.rule(for: "x;rm") == nil)
    }

    @Test func theInstallScriptKeepsOddPathsInOnePiece() {
        let script = FanHelper.installScript(source: "/Users/x/It's here/$(id)/Bellboy.app/F", hash: "abc", rule: "alex rule")
        #expect(script.contains(#"/bin/cp '/Users/x/It'\''s here/$(id)/Bellboy.app/F' "$t""#))
        #expect(!script.contains("\n"))
    }
}

/// With a small shell script in the helper's place.
struct FanLineTests {
    private func line(_ script: String) -> FanLine { FanLine(command: ["/bin/sh", "-c", script]) }

    private func wait(_ what: String, until done: () -> Bool) async throws {
        for _ in 0..<100 where !done() { try await Task.sleep(for: .milliseconds(30)) }
        #expect(done(), "\(what)")
    }

    @Test func saysAndHears() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "bellboy-line-\(UUID().uuidString)")
        let line = line("while read -r words; do echo \"$words\" >> '\(file.path)'; echo holding; done; echo closed >> '\(file.path)'")
        var heard: [FanState] = [], dropped = false
        line.heard = { heard.append($0) }
        line.dropped = { dropped = true }
        line.say("hold 3000 3200")
        #expect(line.isOpen)
        try await wait("the helper answers") { heard == [.holding] }
        line.say("auto")
        line.hangUp()
        #expect(!line.isOpen)
        try await wait("hanging up ends the helper") { (try? String(contentsOf: file, encoding: .utf8)) == "hold 3000 3200\nauto\nclosed\n" }
        try await Task.sleep(for: .milliseconds(100))
        #expect(!dropped, "hanging up isn't being dropped")
    }

    @Test func survivesAHelperThatEnds() async throws {
        let line = line("exit 1")
        var dropped = 0
        line.dropped = { dropped += 1 }
        // Writing to a line nobody holds any more would normally end the whole app.
        for _ in 0..<20 { line.say("hold 3000 3200"); try await Task.sleep(for: .milliseconds(10)) }
        try await wait("it is noticed") { !line.isOpen }
        line.say("hold 3000 3200")
        #expect(!line.isOpen, "not started over and over")
        #expect(dropped <= 1)
    }

    @Test func saysWhetherTheFansWentBack() async throws {
        for (script, worked) in [("while read -r words; do :; done; exit 0", true), ("while read -r words; do :; done; exit 1", false)] {
            let line = line(script)
            var answers: [Bool] = []
            line.released = { answers.append($0) }
            line.say("hold 3000 3200")
            line.hangUp()
            #expect(line.isLeaving)
            try await wait("the helper ends") { answers == [worked] }
            #expect(!line.isLeaving)
            // Giving back what a killed helper left: start one and hang up.
            let started = line.release()
            #expect(started && !line.isOpen)
            try await wait("the second helper ends") { answers == [worked, worked] }
        }
    }
}

struct BreezeSettingsTests {
    private let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "bellboy-breeze-\(UUID().uuidString)").path)!

    @Test func remembersOnlyWhatYouChanged() {
        let settings = BreezeSettings(defaults: defaults)
        #expect(settings.mode == .auto && settings.menuBar == .nothing && !settings.coolWhileBuilding)
        #expect(!settings.isChanged(.quiet))
        var curve = settings.curve(of: .quiet)!
        curve.move(0, to: CurvePoint(heat: 60, speed: 0.3), slowest: 0.25)
        settings.set(curve, for: .quiet)
        settings.mode = .quiet
        let again = BreezeSettings(defaults: defaults)
        #expect(again.mode == .quiet && again.curve(of: .quiet) == curve && again.isChanged(.quiet))
        again.set(nil, for: .quiet)
        #expect(BreezeSettings(defaults: defaults).curve(of: .quiet) == FanMode.quiet.standardCurve)
    }

    @Test func oneSliderCountsForAllFans() {
        let settings = BreezeSettings(defaults: defaults)
        #expect(settings.byHand(1) == 0.5)
        settings.byHand = [0.4, 0.8]
        #expect(settings.byHand(1) == 0.4)
        settings.eachFan = true
        #expect(settings.byHand(1) == 0.8)
        #expect(settings.byHand(5) == 0.4)
    }
}

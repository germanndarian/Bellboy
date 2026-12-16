import AppKit
import Observation
import BellboyCore

/// Everything you can change about Breeze, saved as you change it.
@Observable
final class BreezeSettings {
    @ObservationIgnored private let store: SettingsStore

    var mode: FanMode { didSet { store.set(mode.rawValue, "fanMode") } }
    /// Set by hand: a share of the top speed per fan. With `eachFan` off, the first one counts for all.
    var byHand: [Double] { didSet { store.set(byHand, "fanByHand") } }
    var eachFan: Bool { didSet { store.set(eachFan, "fanEach") } }
    /// Only the curves you changed, by mode.
    private var curves: [String: FanCurve] { didSet { store.encode(curves, "fanCurves") } }
    var coolWhileBuilding: Bool { didSet { store.set(coolWhileBuilding, "fanCoolBuilding") } }
    var coolWithLidClosed: Bool { didSet { store.set(coolWithLidClosed, "fanCoolLid") } }
    var quietAtNight: Bool { didSet { store.set(quietAtNight, "fanQuietNight") } }
    var menuBar: MenuBarReadout { didSet { store.set(menuBar.rawValue, "fanMenuBar") } }
    var fullShortcut: Shortcut { didSet { store.encode(fullShortcut, "fanFullShortcut") } }

    init(defaults: UserDefaults = .standard) {
        store = SettingsStore(defaults)
        mode = store.choice("fanMode", FanMode.auto)
        byHand = defaults.array(forKey: "fanByHand") as? [Double] ?? []
        eachFan = store.bool("fanEach", false)
        curves = store.decoded("fanCurves", [String: FanCurve]()).filter(\.value.isSound)
        coolWhileBuilding = store.bool("fanCoolBuilding", false)
        coolWithLidClosed = store.bool("fanCoolLid", false)
        quietAtNight = store.bool("fanQuietNight", false)
        menuBar = store.choice("fanMenuBar", MenuBarReadout.nothing)
        fullShortcut = store.decoded("fanFullShortcut", Shortcut.controlOption(3, "F"))
    }

    func curve(of mode: FanMode) -> FanCurve? { curves[mode.rawValue] ?? mode.standardCurve }
    func isChanged(_ mode: FanMode) -> Bool { curves[mode.rawValue] != nil }

    func set(_ curve: FanCurve?, for mode: FanMode) {
        curves[mode.rawValue] = curve == mode.standardCurve ? nil : curve
    }

    /// The share of the top speed a fan was set to by hand, half of it before you ever moved the slider.
    func byHand(_ fan: Int) -> Double {
        let index = eachFan ? fan : 0
        return min(max(byHand.indices.contains(index) ? byHand[index] : byHand.first ?? 0.5, 0), 1)
    }
}

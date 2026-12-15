import AppKit
import Observation
import BellboyCore

/// Everything you can change about Vanity, saved as you change it.
@Observable
final class VanitySettings {
    @ObservationIgnored private let store: SettingsStore

    /// The camera's id, or empty to let Vanity choose.
    var camera: String { didSet { store.set(camera, "camera") } }
    var mirrorClosesOnClick: Bool { didSet { store.set(mirrorClosesOnClick, "mirrorClosesOnClick") } }
    /// How wide the mirror is, in points. Its height follows from the shape.
    var mirrorWidth: Double { didSet { store.set(mirrorWidth, "mirrorWidth") } }
    var mirrorShape: MirrorShape { didSet { store.set(mirrorShape.rawValue, "mirrorShape") } }
    var mirrorFlip: Bool { didSet { store.set(mirrorFlip, "mirrorFlip") } }
    var mirrorZoom: Double { didSet { store.set(mirrorZoom, "mirrorZoom") } }
    var mirrorLight: MirrorLight { didSet { store.set(mirrorLight.rawValue, "mirrorLight") } }
    /// Seconds until the mirror closes by itself, or 0 for never.
    var mirrorAutoClose: Int { didSet { store.set(mirrorAutoClose, "mirrorAutoClose") } }
    /// The mirror stays open as a window you can move anywhere.
    var mirrorFloats: Bool { didSet { store.set(mirrorFloats, "mirrorFloats") } }
    /// Where a floating mirror was left, as the window's top-left corner.
    var mirrorSpot: CGPoint? { didSet { store.set(mirrorSpot.map { [$0.x, $0.y] }, "mirrorSpot") } }
    var mirrorShortcut: Shortcut { didSet { store.encode(mirrorShortcut, "mirrorShortcut") } }
    /// Photos always go to the clipboard. This also keeps a copy in Pictures.
    var savePhotos: Bool { didSet { store.set(savePhotos, "savePhotos") } }

    init(defaults: UserDefaults = .standard) {
        store = SettingsStore(defaults)
        camera = store.string("camera", "")
        mirrorClosesOnClick = store.bool("mirrorClosesOnClick", true)
        mirrorWidth = store.double("mirrorWidth", 300)
        mirrorShape = store.choice("mirrorShape", MirrorShape.rounded)
        mirrorFlip = store.bool("mirrorFlip", true)
        mirrorZoom = store.double("mirrorZoom", 1)
        mirrorLight = store.choice("mirrorLight", MirrorLight.off)
        mirrorAutoClose = store.int("mirrorAutoClose", 0)
        mirrorFloats = store.bool("mirrorFloats", false)
        mirrorSpot = (store.defaults.array(forKey: "mirrorSpot") as? [Double]).flatMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
        mirrorShortcut = store.decoded("mirrorShortcut", Shortcut.controlOption(46, "M"))
        savePhotos = store.bool("savePhotos", true)
    }
}

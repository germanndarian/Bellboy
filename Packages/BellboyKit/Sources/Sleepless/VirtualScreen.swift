import AppKit
import CoreGraphics
import ObjectiveC
import BellboyCore

/// An invisible extra screen that stands in for the MacBook's own while the lid is closed.
///
/// macOS locks a Mac whose only screen goes dark when the lid closes. With this screen attached in time, closing the
/// lid works like closing a MacBook that is connected to a monitor: macOS keeps running and nothing locks.
/// It uses the same private Core Graphics classes as BetterDisplay's dummy screens, looked up by name.
///
/// While the lid is open it is only made ready: macOS doesn't list it anywhere, so there is no second screen to see.
/// The slow part is done by then, because macOS can lock a fraction of a second after the lid closes.
/// The screen disappears as soon as Bellboy lets go of it, or quits.
final class VirtualScreen {
    nonisolated enum Stage: Equatable {
        case away
        /// Made, but not attached: macOS shows no extra screen.
        case ready
        case attached
    }

    private(set) var stage = Stage.away
    private var display: AnyObject?
    private var settings: AnyObject?
    private var shape: Shape?

    /// Every private class and method the screen is made with. A macOS that renamed or dropped one of them
    /// makes the feature unavailable instead of crashing Bellboy: the calls below are not checked again.
    nonisolated private static let needs: [(String, [String])] = [
        ("CGVirtualDisplayDescriptor", ["setName:", "setMaxPixelsWide:", "setMaxPixelsHigh:", "setSizeInMillimeters:",
                                        "setVendorID:", "setProductID:", "setSerialNum:", "setQueue:"]),
        ("CGVirtualDisplaySettings", ["setHiDPI:", "setModes:"]),
        ("CGVirtualDisplayMode", ["initWithWidth:height:refreshRate:"]),
        ("CGVirtualDisplay", ["initWithDescriptor:", "applySettings:", "displayID"]),
    ]

    nonisolated static var isAvailable: Bool {
        needs.allSatisfy { name, selectors in
            guard let cls = NSClassFromString(name) else { return false }
            return selectors.allSatisfy { class_respondsToSelector(cls, NSSelectorFromString($0)) }
        }
    }

    /// Safe to call at any time: it only does what is missing.
    func set(_ wanted: Stage) {
        switch wanted {
        case .away:
            letGo()
        case .ready:
            // An attached screen can't go back to ready, and a made one can't change its size. Let go of it here;
            // the next check, a few seconds later at most, makes a new one.
            if stage == .attached || (stage == .ready && sizeChanged) { return letGo() }
            if stage == .away { prepare() }
        case .attached:
            if stage == .away { prepare() }
            if stage == .ready { attach() }
        }
    }

    /// Whether the MacBook's own screen is back on, so the invisible one is no longer needed.
    static var ownScreenIsOn: Bool { builtIn.map { CGDisplayIsAsleep($0) == 0 } ?? false }

    private var sizeChanged: Bool { Self.currentShape.map { $0 != shape } ?? false }

    private func letGo() {
        // Releasing the object takes the screen away.
        display = nil
        settings = nil
        shape = nil
        stage = .away
    }

    // MARK: Making it

    /// The size to give the screen: the MacBook screen's current size, so nothing on it moves when the lid closes.
    nonisolated struct Shape: Equatable {
        var points: CGSize
        var pixels: CGSize
        var hiDPI: Bool { pixels.width > points.width }
    }

    nonisolated static func shape(points: CGSize, pixels: CGSize) -> Shape {
        Shape(points: CGSize(width: max(points.width, 640), height: max(points.height, 400)),
              pixels: CGSize(width: max(pixels.width, points.width), height: max(pixels.height, points.height)))
    }

    private static var currentShape: Shape? {
        guard let builtIn, let mode = CGDisplayCopyDisplayMode(builtIn) else { return nil }
        return shape(points: CGSize(width: mode.width, height: mode.height), pixels: CGSize(width: mode.pixelWidth, height: mode.pixelHeight))
    }

    private static var builtIn: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    private typealias Alloc = @convention(c) (AnyClass, Selector) -> Unmanaged<AnyObject>?
    private typealias InitWith = @convention(c) (Unmanaged<AnyObject>, Selector, AnyObject) -> Unmanaged<AnyObject>?
    private typealias InitMode = @convention(c) (Unmanaged<AnyObject>, Selector, UInt32, UInt32, Double) -> Unmanaged<AnyObject>?
    private typealias Apply = @convention(c) (AnyObject, Selector, AnyObject) -> Bool

    /// Makes the screen without attaching it. Needs the MacBook's own screen, for its size.
    private func prepare() {
        guard Self.isAvailable, let builtIn = Self.builtIn, let shape = Self.currentShape,
              let descriptorClass = NSClassFromString("CGVirtualDisplayDescriptor") as? NSObject.Type,
              let settingsClass = NSClassFromString("CGVirtualDisplaySettings") as? NSObject.Type,
              let displayClass = NSClassFromString("CGVirtualDisplay"),
              let modeClass = NSClassFromString("CGVirtualDisplayMode") else { return }

        let descriptor = descriptorClass.init()
        descriptor.setValue("Bellboy", forKey: "name")
        descriptor.setValue(NSNumber(value: UInt32(shape.pixels.width)), forKey: "maxPixelsWide")
        descriptor.setValue(NSNumber(value: UInt32(shape.pixels.height)), forKey: "maxPixelsHigh")
        descriptor.setValue(NSValue(size: CGDisplayScreenSize(builtIn)), forKey: "sizeInMillimeters")
        descriptor.setValue(NSNumber(value: Mac.bellboyScreenVendor), forKey: "vendorID")
        descriptor.setValue(NSNumber(value: Mac.bellboyScreenModel), forKey: "productID")
        descriptor.setValue(NSNumber(value: UInt32(1)), forKey: "serialNum")
        descriptor.setValue(DispatchQueue.main, forKey: "queue")

        guard let screen = Self.make(displayClass, "initWithDescriptor:", descriptor) else { return }
        let modeSelector = NSSelectorFromString("initWithWidth:height:refreshRate:")
        guard let blank = Self.alloc(modeClass) else { return }
        let initMode = unsafeBitCast(class_getMethodImplementation(modeClass, modeSelector), to: InitMode.self)
        guard let screenMode = initMode(blank, modeSelector, UInt32(shape.points.width), UInt32(shape.points.height), 60)?.takeRetainedValue() else { return }

        let settings = settingsClass.init()
        settings.setValue(NSNumber(value: shape.hiDPI ? 1 : 0), forKey: "hiDPI")
        settings.setValue([screenMode], forKey: "modes")

        display = screen
        self.settings = settings
        self.shape = shape
        stage = .ready
    }

    /// Giving the screen its size is what makes macOS attach it.
    private func attach() {
        guard let display, let settings else { return }
        let selector = NSSelectorFromString("applySettings:")
        let apply = unsafeBitCast(class_getMethodImplementation(type(of: display), selector), to: Apply.self)
        if apply(display, selector, settings) { stage = .attached } else { letGo() }
    }

    private static func alloc(_ cls: AnyClass) -> Unmanaged<AnyObject>? {
        let selector = NSSelectorFromString("alloc")
        guard let meta = object_getClass(cls) else { return nil }
        return unsafeBitCast(class_getMethodImplementation(meta, selector), to: Alloc.self)(cls, selector)
    }

    private static func make(_ cls: AnyClass, _ initializer: String, _ argument: AnyObject) -> AnyObject? {
        guard let blank = alloc(cls) else { return nil }
        let selector = NSSelectorFromString(initializer)
        let call = unsafeBitCast(class_getMethodImplementation(cls, selector), to: InitWith.self)
        return call(blank, selector, argument)?.takeRetainedValue()
    }
}

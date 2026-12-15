import AppKit
import CoreGraphics
import ObjectiveC
import BellboyCore

/// An invisible extra screen that mirrors the MacBook's own at the same size.
///
/// macOS locks a Mac whose only screen goes dark when the lid closes. With this screen attached, closing the lid
/// works like closing a MacBook that is connected to a monitor: macOS keeps running and nothing locks.
/// It uses the same private Core Graphics classes as BetterDisplay's dummy screens, looked up by name.
/// The screen disappears as soon as Bellboy lets go of it, or quits.
final class VirtualScreen {
    private var display: AnyObject?
    private(set) var id: CGDirectDisplayID?

    var isOn: Bool { display != nil }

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

    func set(_ on: Bool) {
        if on, display == nil { create() } else if !on, display != nil { remove() }
    }

    /// The mirror can come apart when the lid opens and the MacBook's screen comes back, so put it together again.
    func keepMirrored() {
        guard let id, let builtIn = Self.builtIn, CGDisplayIsInMirrorSet(id) == 0 else { return }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return }
        CGConfigureDisplayMirrorOfDisplay(config, id, builtIn)
        CGCompleteDisplayConfiguration(config, .forSession)
    }

    private func remove() {
        // Releasing the object takes the screen away.
        display = nil
        id = nil
    }

    // MARK: Making it

    /// The size to give the screen: the MacBook screen's current size, so mirroring changes nothing you can see.
    nonisolated struct Shape: Equatable {
        var points: CGSize
        var pixels: CGSize
        var hiDPI: Bool { pixels.width > points.width }
    }

    nonisolated static func shape(points: CGSize, pixels: CGSize) -> Shape {
        Shape(points: CGSize(width: max(points.width, 640), height: max(points.height, 400)),
              pixels: CGSize(width: max(pixels.width, points.width), height: max(pixels.height, points.height)))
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

    private func create() {
        guard Self.isAvailable, let builtIn = Self.builtIn, let mode = CGDisplayCopyDisplayMode(builtIn),
              let descriptorClass = NSClassFromString("CGVirtualDisplayDescriptor") as? NSObject.Type,
              let settingsClass = NSClassFromString("CGVirtualDisplaySettings") as? NSObject.Type,
              let displayClass = NSClassFromString("CGVirtualDisplay"),
              let modeClass = NSClassFromString("CGVirtualDisplayMode") else { return }
        let shape = Self.shape(points: CGSize(width: mode.width, height: mode.height), pixels: CGSize(width: mode.pixelWidth, height: mode.pixelHeight))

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
        let applySelector = NSSelectorFromString("applySettings:")
        let apply = unsafeBitCast(class_getMethodImplementation(displayClass, applySelector), to: Apply.self)
        guard apply(screen, applySelector, settings) else { return }

        display = screen
        id = (screen.value(forKey: "displayID") as? NSNumber)?.uint32Value
        keepMirrored()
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

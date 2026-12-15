import AppKit
import ObjectiveC

/// macOS 27's own way to hide menu bar icons, borrowed from exam mode: while an "assessment" assertion is held,
/// the menu bar shows only the apps on its allow list (plus Apple's own icons) and reflows.
/// The assertion ends by itself if Bellboy quits or crashes, so nothing can stay hidden for good.
///
/// Apple doesn't publish this API, so everything is looked up by name and each call checks it exists.
/// Signatures as stored in MenuBarClientCore on macOS 27.2:
/// `-[MBAssessmentModeConfiguration initWithAllowedSystemItems:(NSArray<NSNumber *>) allowedBundleIdentifiers:(NSArray<NSString *>)]`,
/// `-[MBAssessmentModeAssertion activateWithConfiguration:completionHandler:(void (^)(NSError *))]` and `-invalidate`.
nonisolated enum AssessmentMode {
    /// Apple's own icons are numbered 0 to 8. Allowing all of them keeps the clock, battery, Wi-Fi and Control Center.
    static let allSystemItems: [Int] = Array(0...8)

    private static let loaded: Bool = dlopen("/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore", RTLD_NOW) != nil

    private static var configurationClass: AnyClass? { loaded ? NSClassFromString("MBAssessmentModeConfiguration") : nil }
    private static var assertionClass: AnyClass? { loaded ? NSClassFromString("MBAssessmentModeAssertion") : nil }

    private static let configure = NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:")
    private static let activate = NSSelectorFromString("activateWithConfiguration:completionHandler:")
    private static let invalidateSelector = NSSelectorFromString("invalidate")

    /// True on a Mac that has this (macOS 27 and later).
    static var isAvailable: Bool {
        guard let configurationClass, let assertionClass else { return false }
        return class_respondsToSelector(configurationClass, configure) && class_respondsToSelector(assertionClass, activate)
            && class_respondsToSelector(assertionClass, invalidateSelector)
    }

    private typealias Alloc = @convention(c) (AnyClass, Selector) -> Unmanaged<AnyObject>?
    private typealias Init = @convention(c) (Unmanaged<AnyObject>, Selector) -> Unmanaged<AnyObject>?
    private typealias Configure = @convention(c) (Unmanaged<AnyObject>, Selector, NSArray, NSArray) -> Unmanaged<AnyObject>?
    // macOS keeps the completion block and calls it later, so it must be marked escaping.
    // Without that, Swift stops the app the moment macOS holds on to it.
    private typealias Activate = @convention(c) (AnyObject, Selector, AnyObject, @escaping @convention(block) (NSError?) -> Void) -> Void
    private typealias Invalidate = @convention(c) (AnyObject, Selector) -> Void

    /// Hides every app's icons except `allowed`. Returns the assertion to keep, or nil if macOS doesn't offer this.
    /// `done` runs on the main thread with an error if macOS turned it down.
    static func hide(allowing allowed: [String], systemItems: [Int] = allSystemItems, done: @escaping @MainActor @Sendable (Error?) -> Void) -> AnyObject? {
        guard isAvailable, let configurationClass, let assertionClass,
              let config = make(configurationClass, using: configure, systemItems.map(NSNumber.init) as NSArray, allowed.sorted() as NSArray),
              let assertion = make(assertionClass) else { return nil }
        let call = unsafeBitCast(class_getMethodImplementation(assertionClass, activate), to: Activate.self)
        let finished: @convention(block) (NSError?) -> Void = { error in Task { @MainActor in done(error) } }
        call(assertion, activate, config, finished)
        return assertion
    }

    /// Shows everything again.
    static func invalidate(_ assertion: AnyObject) {
        guard let assertionClass, class_respondsToSelector(assertionClass, invalidateSelector) else { return }
        unsafeBitCast(class_getMethodImplementation(assertionClass, invalidateSelector), to: Invalidate.self)(assertion, invalidateSelector)
    }

    /// alloc, then init or the given initializer, with the ownership Objective-C expects.
    private static func make(_ cls: AnyClass, using initializer: Selector? = nil, _ first: NSArray? = nil, _ second: NSArray? = nil) -> AnyObject? {
        let allocSelector = NSSelectorFromString("alloc")
        guard let meta = object_getClass(cls) else { return nil }
        let alloc = unsafeBitCast(class_getMethodImplementation(meta, allocSelector), to: Alloc.self)
        guard let blank = alloc(cls, allocSelector) else { return nil }
        if let initializer, let first, let second {
            let call = unsafeBitCast(class_getMethodImplementation(cls, initializer), to: Configure.self)
            return call(blank, initializer, first, second)?.takeRetainedValue()
        }
        let initSelector = NSSelectorFromString("init")
        let call = unsafeBitCast(class_getMethodImplementation(cls, initSelector), to: Init.self)
        return call(blank, initSelector)?.takeRetainedValue()
    }

    /// What to allow: every running app except the hidden ones, and always Bellboy itself.
    static func allowList(running: [String], hidden: Set<String>, own: String?) -> [String] {
        var allowed = Set(running).subtracting(hidden)
        if let own { allowed.insert(own) }
        return allowed.sorted()
    }
}

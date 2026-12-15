// swift-tools-version: 6.2
import PackageDescription

// Wink's parts, one module each, bundled into the one Wink app.
// WinkCore holds what they share; each part only depends on WinkCore, never on another part.
let concurrency: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
    name: "WinkKit",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "WinkCore", targets: ["WinkCore"]),
        .library(name: "Sleepless", targets: ["Sleepless"]),
        .library(name: "Vanity", targets: ["Vanity"]),
        .library(name: "Afterglow", targets: ["Afterglow"]),
        .library(name: "Blink", targets: ["Blink"]),
    ],
    targets: [
        .target(name: "WinkCore", swiftSettings: concurrency),
        .target(name: "Sleepless", dependencies: ["WinkCore"], swiftSettings: concurrency),
        .target(name: "Vanity", dependencies: ["WinkCore"], swiftSettings: concurrency),
        .target(name: "Afterglow", dependencies: ["WinkCore"], swiftSettings: concurrency),
        .target(name: "Blink", dependencies: ["WinkCore"], swiftSettings: concurrency),
        .testTarget(name: "WinkCoreTests", dependencies: ["WinkCore"], swiftSettings: concurrency),
        .testTarget(name: "SleeplessTests", dependencies: ["Sleepless"], swiftSettings: concurrency),
        .testTarget(name: "VanityTests", dependencies: ["Vanity"], swiftSettings: concurrency),
        .testTarget(name: "AfterglowTests", dependencies: ["Afterglow"], swiftSettings: concurrency),
        .testTarget(name: "BlinkTests", dependencies: ["Blink"], swiftSettings: concurrency),
    ]
)

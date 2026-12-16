// swift-tools-version: 6.2
import PackageDescription

// Bellboy's parts, one module each, bundled into the one Bellboy app.
// BellboyCore holds what they share; each part only depends on BellboyCore, never on another part.
// FanControl is what Breeze and its small root helper (Helper/) have in common. It stays free of everything else,
// so the helper does too.
let concurrency: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
    name: "BellboyKit",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "BellboyCore", targets: ["BellboyCore"]),
        .library(name: "Sleepless", targets: ["Sleepless"]),
        .library(name: "Vanity", targets: ["Vanity"]),
        .library(name: "Afterglow", targets: ["Afterglow"]),
        .library(name: "Blink", targets: ["Blink"]),
        .library(name: "Breeze", targets: ["Breeze"]),
        .library(name: "FanControl", targets: ["FanControl"]),
    ],
    targets: [
        .target(name: "BellboyCore", swiftSettings: concurrency),
        .target(name: "Sleepless", dependencies: ["BellboyCore"], swiftSettings: concurrency),
        .target(name: "Vanity", dependencies: ["BellboyCore"], swiftSettings: concurrency),
        .target(name: "Afterglow", dependencies: ["BellboyCore"], swiftSettings: concurrency),
        .target(name: "Blink", dependencies: ["BellboyCore"], swiftSettings: concurrency),
        .target(name: "FanControl"),
        .target(name: "Breeze", dependencies: ["BellboyCore", "FanControl"], swiftSettings: concurrency),
        .testTarget(name: "BellboyCoreTests", dependencies: ["BellboyCore"], swiftSettings: concurrency),
        .testTarget(name: "SleeplessTests", dependencies: ["Sleepless"], swiftSettings: concurrency),
        .testTarget(name: "VanityTests", dependencies: ["Vanity"], swiftSettings: concurrency),
        .testTarget(name: "AfterglowTests", dependencies: ["Afterglow"], swiftSettings: concurrency),
        .testTarget(name: "BlinkTests", dependencies: ["Blink"], swiftSettings: concurrency),
        .testTarget(name: "FanControlTests", dependencies: ["FanControl"]),
        .testTarget(name: "BreezeTests", dependencies: ["Breeze", "FanControl"], swiftSettings: concurrency),
    ]
)

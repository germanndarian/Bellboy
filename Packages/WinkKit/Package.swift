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
        .library(name: "Owl", targets: ["Owl"]),
        .library(name: "Glance", targets: ["Glance"]),
        .library(name: "Iris", targets: ["Iris"]),
        .library(name: "Blink", targets: ["Blink"]),
    ],
    targets: [
        .target(name: "WinkCore", swiftSettings: concurrency),
        .target(name: "Owl", dependencies: ["WinkCore"], swiftSettings: concurrency),
        .target(name: "Glance", dependencies: ["WinkCore"], swiftSettings: concurrency),
        .target(name: "Iris", dependencies: ["WinkCore"], swiftSettings: concurrency),
        .target(name: "Blink", dependencies: ["WinkCore"], swiftSettings: concurrency),
        .testTarget(name: "WinkCoreTests", dependencies: ["WinkCore"], swiftSettings: concurrency),
        .testTarget(name: "OwlTests", dependencies: ["Owl"], swiftSettings: concurrency),
        .testTarget(name: "GlanceTests", dependencies: ["Glance"], swiftSettings: concurrency),
        .testTarget(name: "IrisTests", dependencies: ["Iris"], swiftSettings: concurrency),
        .testTarget(name: "BlinkTests", dependencies: ["Blink"], swiftSettings: concurrency),
    ]
)

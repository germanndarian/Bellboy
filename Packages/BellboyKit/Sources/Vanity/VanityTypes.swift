import SwiftUI
import BellboyCore

/// The mirror's outline.
nonisolated enum MirrorShape: String, CaseIterable, Identifiable {
    case rounded, circle
    var id: String { rawValue }
    var title: String { self == .rounded ? "Rounded rectangle" : "Circle" }
    /// Height for a given width.
    var ratio: Double { self == .rounded ? 9.0 / 16.0 : 1 }
}

/// A white glow around the mirror that lights your face in a dark room.
nonisolated enum MirrorLight: String, CaseIterable, Identifiable {
    case off, soft, bright
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var width: Double {
        switch self {
        case .off: 0
        case .soft: 10
        case .bright: 24
        }
    }
}

extension Color {
    nonisolated init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

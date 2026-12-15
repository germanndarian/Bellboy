import Foundation
import BellboyCore

/// Which display the brightness keys change.
nonisolated enum KeyTarget: String, CaseIterable, Identifiable {
    case pointer, all
    var id: String { rawValue }
    var title: String { self == .pointer ? "The display with the pointer" : "All displays" }
}

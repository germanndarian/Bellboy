import AppKit
import SwiftUI

extension Color {
    nonisolated init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    /// One colour for light mode, one for dark.
    nonisolated init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(Color(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light))
        })
    }
}

/// Every colour in Wink, from the design.
enum Theme {
    static let panel = Color(light: 0xF3F3F5, dark: 0x26282C)
    static let card = Color(light: 0xFFFFFF, dark: 0x313338)
    static let text = Color(light: 0x1D1D1F, dark: 0xF2F2F4)
    static let soft = Color(light: 0x65656B, dark: 0xA9ABB2)
    static let line = Color(light: 0xE3E3E7, dark: 0x42454B)
    static let control = Color(light: 0xECECEF, dark: 0x43464D)
    static let raised = Color(light: 0xFFFFFF, dark: 0x666A73)
    static let hover = Color(light: 0xE6E6EA, dark: 0x383B41)
}

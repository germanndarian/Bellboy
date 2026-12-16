// Draws the app icon: the bellboy from the setup on a dark tile, in every size the asset catalog needs, plus the
// README's copy. He comes from the app's own drawing, so it is built together with it:
//
//   swiftc -parse-as-library -default-isolation MainActor Tools/make-icon.swift App/Bellhop.swift \
//     App/SetupComponents.swift App/StatusIcon.swift -o /tmp/make-icon \
//     && /tmp/make-icon App/Assets.xcassets/AppIcon.appiconset .github/readme/icon.png
import AppKit
import SwiftUI

@main
struct MakeIcon {
    static func main() throws {
        let arguments = CommandLine.arguments
        guard arguments.count >= 2 else { print("usage: make-icon <AppIcon.appiconset> [readme-icon.png]"); return }
        let folder = URL(fileURLWithPath: arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let master = drawMaster() else { print("could not draw the icon"); return }

        var images: [[String: String]] = []
        for size in [16, 32, 128, 256, 512] {
            for factor in [1, 2] {
                let name = "icon-\(size)@\(factor)x.png"
                try scaled(master, to: size * factor).write(to: folder.appending(path: name))
                images.append(["idiom": "mac", "size": "\(size)x\(size)", "scale": "\(factor)x", "filename": name])
            }
        }
        let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
        try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: folder.appending(path: "Contents.json"))
        if arguments.count > 2 { try scaled(master, to: 256).write(to: URL(fileURLWithPath: arguments[2])) }
        print("drew the icon")
    }

    /// The icon at 1024 pixels, on the macOS icon grid: an 824-pixel tile with rounded corners, the rest clear.
    static func drawMaster() -> CGImage? {
        let side: CGFloat = 1024, tile: CGFloat = 824
        let shape = RoundedRectangle(cornerRadius: tile * 0.225, style: .continuous)
        let view = ZStack {
            ZStack {
                LinearGradient(colors: [Color(red: 0.24, green: 0.25, blue: 0.28), Color(red: 0.13, green: 0.14, blue: 0.16)],
                               startPoint: .top, endPoint: .bottom)
                // A soft red glow behind him, as in the setup.
                RadialGradient(colors: [SetupPalette.uniformDeep.opacity(0.3), .clear], center: UnitPoint(x: 0.5, y: 0.52),
                               startRadius: 0, endRadius: tile * 0.5)
                Bellhop(size: tile * 0.84, still: true).offset(y: tile * 0.012)
            }
            .frame(width: tile, height: tile)
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 3) }
        }
        .frame(width: side, height: side)
        // His eyes take the light ground's colour.
        .environment(\.colorScheme, .light)
        let appearance = NSAppearance(named: .aqua)!
        NSApplication.shared.appearance = appearance
        var image: CGImage?
        appearance.performAsCurrentDrawingAppearance {
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            image = renderer.cgImage
        }
        return image
    }

    /// The master, scaled down smoothly to `pixels` square, as a PNG.
    static func scaled(_ master: CGImage, to pixels: Int) -> Data {
        let picture = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                       hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: picture)!
        context.cgContext.interpolationQuality = .high
        context.cgContext.draw(master, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        return picture.representation(using: .png, properties: [:])!
    }
}

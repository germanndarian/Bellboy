// Draws the background of Bellboy's download disk image: the bellboy, and a red carpet that runs from
// Bellboy to the Applications folder, with one line on what to do next. Tools/release.sh puts the two
// icons at the ends of the carpet, at the spots in `DiskImageLayout`.
//
//   swiftc -parse-as-library -default-isolation MainActor Tools/DiskImageArt.swift App/Bellhop.swift \
//     App/SetupComponents.swift App/StatusIcon.swift -o /tmp/disk-image-art && /tmp/disk-image-art Tools/DiskImage
//
// Finder draws the icon names in black on a light background picture, also in dark mode, so the names sit on
// the light ground below the carpet.
import AppKit
import SwiftUI

/// The window and where its two icons go, in points from the top-left corner of the picture.
/// Tools/release.sh passes the same numbers to Finder; change them in both places.
enum DiskImageLayout {
    static let size = CGSize(width: 660, height: 420)
    static let iconSize: CGFloat = 112
    static let app = CGPoint(x: 170, y: 226)
    static let applications = CGPoint(x: 490, y: 226)
    /// The carpet runs from one icon to the other, under their ends.
    static let carpet = CGRect(x: 150, y: 196, width: 360, height: 60)
}

@main
struct DiskImageArt {
    static func main() {
        let arguments = CommandLine.arguments
        guard arguments.count == 2 else { print("usage: disk-image-art <folder>"); return }
        let folder = URL(fileURLWithPath: arguments[1], isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSApplication.shared.appearance = NSAppearance(named: .aqua)
        var files: [URL] = []
        for scale in [1, 2] {
            let file = folder.appending(path: scale == 1 ? "background.png" : "background@2x.png")
            NSAppearance(named: .aqua)!.performAsCurrentDrawingAppearance {
                let renderer = ImageRenderer(content: Background()
                    .environment(\.colorScheme, .light)
                    .environment(\.setupStill, true))
                renderer.scale = CGFloat(scale)
                guard let image = renderer.cgImage else { return }
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: file)
            }
            files.append(file)
        }
        // One picture with both sizes in it, so Finder stays sharp on Retina screens.
        let tiff = folder.appending(path: "background.tiff")
        let merge = Process()
        merge.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
        merge.arguments = ["-cathidpicheck", files[0].path, files[1].path, "-out", tiff.path]
        try? merge.run()
        merge.waitUntilExit()
        files.forEach { try? FileManager.default.removeItem(at: $0) }
        print(merge.terminationStatus == 0 ? "drew \(tiff.lastPathComponent)" : "could not merge the two sizes")
    }
}

private struct Background: View {
    private let size = DiskImageLayout.size
    private let bellhop = CGPoint(x: 330, y: 96)
    private let side: CGFloat = 104

    var body: some View {
        ZStack(alignment: .topLeading) {
            SetupBackdrop(light: CGPoint(x: bellhop.x, y: bellhop.y + 10), radius: 200,
                          floor: CGPoint(x: bellhop.x, y: bellhop.y + side * 0.465), floorWidth: side * 0.6)
            Bellhop(gaze: CGSize(width: 0.5, height: 0.8), size: side, still: true)
                .position(bellhop)
            SpeechBubble(line: BubbleLine(title: nil, text: "Drag Bellboy onto Applications."), tail: .leading, tailOffset: 28)
                .fixedSize()
                .offset(x: bellhop.x + side * 0.42 + 14, y: bellhop.y - 44)
            carpet
            arrow
            hint
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    /// A red carpet with a gold edge: the way to Applications.
    private var carpet: some View {
        let frame = DiskImageLayout.carpet
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return shape
            .fill(SetupPalette.uniform)
            .overlay { shape.inset(by: 4).strokeBorder(SetupPalette.gold.opacity(0.85), lineWidth: 1.5) }
            .shadow(color: .black.opacity(0.12), radius: 6, x: 0, y: 3)
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
    }

    /// Three gold chevrons on the carpet, fading towards Bellboy so they read as "this way".
    private var arrow: some View {
        HStack(spacing: 7) {
            ForEach(0..<3, id: \.self) { step in
                Image(systemName: "chevron.right")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(SetupPalette.gold.opacity(0.4 + 0.3 * Double(step)))
            }
        }
        .position(x: (DiskImageLayout.app.x + DiskImageLayout.applications.x) / 2, y: DiskImageLayout.carpet.midY)
    }

    private var hint: some View {
        VStack(spacing: 3) {
            Text("Then open Bellboy from Applications.")
                .font(.system(size: 12.5, weight: .semibold))
            Text("The first time, macOS asks you to allow it in System Settings › Privacy & Security.")
                .font(.system(size: 11.5))
        }
        .foregroundStyle(Color(white: 0.38))
        .multilineTextAlignment(.center)
        .frame(width: size.width)
        .position(x: size.width / 2, y: 366)
    }
}

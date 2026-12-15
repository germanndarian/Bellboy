import AppKit
import ImageIO
import UniformTypeIdentifiers
import BellboyCore

/// Turns a camera frame into exactly what the mirror showed: same crop, zoom and flip.
nonisolated enum Photo {
    /// The part of an image that a view of `shape` showed with aspect-fill and `zoom`, centred.
    static func crop(image: CGSize, view: CGSize, zoom: Double) -> CGRect {
        guard image.width > 0, image.height > 0, view.width > 0, view.height > 0 else { return .zero }
        let target = view.width / view.height
        var size = image.width / image.height > target
            ? CGSize(width: image.height * target, height: image.height)
            : CGSize(width: image.width, height: image.width / target)
        size = CGSize(width: size.width / max(zoom, 1), height: size.height / max(zoom, 1))
        return CGRect(x: ((image.width - size.width) / 2).rounded(), y: ((image.height - size.height) / 2).rounded(),
                      width: size.width.rounded(), height: size.height.rounded())
    }

    static func make(from frame: CGImage, view: CGSize, zoom: Double, flip: Bool) -> CGImage? {
        let area = crop(image: CGSize(width: frame.width, height: frame.height), view: view, zoom: zoom)
        guard let cropped = frame.cropping(to: area) else { return nil }
        guard flip else { return cropped }
        let space = cropped.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(data: nil, width: cropped.width, height: cropped.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return cropped }
        context.translateBy(x: CGFloat(cropped.width), y: 0)
        context.scaleBy(x: -1, y: 1)
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: cropped.width, height: cropped.height))
        return context.makeImage()
    }

    /// "Bellboy 2026-12-15 at 09.10.22.jpg", like macOS names screenshots.
    static func fileName(for date: Date, calendar: Calendar = .current) -> String {
        let p = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "Bellboy %04d-%02d-%02d at %02d.%02d.%02d.jpg", p.year ?? 0, p.month ?? 0, p.day ?? 0, p.hour ?? 0, p.minute ?? 0, p.second ?? 0)
    }

    /// Copies to the clipboard and, if asked, saves to Pictures › Bellboy. Returns where it saved.
    @MainActor static func deliver(_ image: CGImage, save: Bool) -> URL? {
        let picture = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([picture])
        guard save else { return nil }
        let folder = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0].appending(path: "Bellboy", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: fileName(for: .now))
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? file : nil
    }
}

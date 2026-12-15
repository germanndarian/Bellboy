// Draws the app icon: swift Tools/make-icon.swift Sources/Assets.xcassets/AppIcon.appiconset
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func draw(_ pixels: Int) -> Data {
    let picture = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: picture)
    let scale = CGFloat(pixels) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.23, green: 0.25, blue: 0.29, alpha: 1), ending: NSColor(srgbRed: 0.12, green: 0.13, blue: 0.15, alpha: 1))!.draw(in: tile, angle: -90)
    // The lid-closed mark, scaled up from the menu bar's 22 × 16 grid.
    let unit: CGFloat = 26
    func line(_ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), _ width: CGFloat) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 512 + (a.0 - 11) * unit, y: 512 - (a.1 - 9.4) * unit))
        path.line(to: NSPoint(x: 512 + (b.0 - 11) * unit, y: 512 - (b.1 - 9.4) * unit))
        path.lineWidth = width * unit
        path.lineCapStyle = .round
        path.stroke()
    }
    NSColor.white.set()
    line((3, 10.2), (18.2, 4.8), 2.5)
    line((1.5, 13.5), (20.5, 13.5), 1.7)
    return picture.representation(using: .png, properties: [:])!
}

var images: [[String: String]] = []
for size in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let name = "icon-\(size)@\(factor)x.png"
        try draw(size * factor).write(to: folder.appending(path: name))
        images.append(["idiom": "mac", "size": "\(size)x\(size)", "scale": "\(factor)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: folder.appending(path: "Contents.json"))

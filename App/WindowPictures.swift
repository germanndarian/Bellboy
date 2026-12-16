#if DEBUG
import AppKit
import SwiftUI

/// Real pictures of Bellboy's own windows, glass and shadows included, for tours. They are taken by the window
/// server from this process's windows only, over a plain backdrop, so nothing else on the screen is ever in them.
enum WindowPictures {
    private typealias Capture = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
    private static var backdrop: NSWindow?
    /// Bright blocks with dark bars, like a busy window, to see whether the words stay readable over one.
    static var isBusy = false

    /// Puts a calm ground behind `frame`, so the glass has something to show and nothing private shows through.
    static func showBackdrop(behind frame: NSRect, margin: CGFloat = 60) {
        let window = backdrop ?? Ground(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .modalPanel
        window.ignoresMouseEvents = true
        window.animationBehavior = .none
        window.contentView = NSHostingView(rootView: Backdrop())
        window.setFrame(frame.insetBy(dx: -margin, dy: -margin), display: true)
        window.orderFrontRegardless()
        backdrop = window
    }

    static func hideBackdrop() { backdrop?.orderOut(nil) }

    /// The backdrop and the windows above it, as they look on screen.
    static func save(_ windows: [NSWindow], to file: URL) {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray") else { return print("no window pictures on this macOS") }
        let capture = unsafeBitCast(symbol, to: Capture.self)
        // Exactly the backdrop, with the origin at the top left as the window server counts.
        let frame = backdrop?.frame ?? windows[0].frame
        let area = CGRect(x: frame.minX, y: NSScreen.screens[0].frame.maxY - frame.maxY, width: frame.width, height: frame.height)
        let ids = (windows + [backdrop].compactMap { $0 }).map { UnsafeRawPointer(bitPattern: UInt($0.windowNumber)) }
        var values = ids
        guard let list = CFArrayCreate(nil, &values, values.count, nil),
              let picture = capture(area, list, 0)?.takeRetainedValue() else { return print("no picture") }
        try? NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])?.write(to: file)
        print("\(file.lastPathComponent): \(picture.width) × \(picture.height)")
    }

    /// May sit under the menu bar too, where macOS would otherwise push a window down.
    private final class Ground: NSWindow {
        override func constrainFrameRect(_ frame: NSRect, to screen: NSScreen?) -> NSRect { frame }
    }

    private struct Backdrop: View {
        @Environment(\.colorScheme) private var scheme
        var body: some View {
            let dark = scheme == .dark
            if WindowPictures.isBusy {
                VStack(spacing: 14) {
                    ForEach(0..<9, id: \.self) { row in
                        RoundedRectangle(cornerRadius: 16).fill(Color(red: 0.93, green: 0.91, blue: 0.86))
                            .overlay { Capsule().fill(.black).frame(width: 130, height: 34).offset(x: row % 2 == 0 ? 40 : -60) }
                    }
                }
                .background(.black)
            } else {
            ZStack {
                Color(white: dark ? 0.16 : 0.86)
                Circle().fill(Color(white: dark ? 0.24 : 0.96)).frame(width: 420).offset(x: -160, y: -140)
                Circle().fill(Color(white: dark ? 0.10 : 0.76)).frame(width: 360).offset(x: 170, y: 190)
            }
            .clipped()
            }
        }
    }
}
#endif

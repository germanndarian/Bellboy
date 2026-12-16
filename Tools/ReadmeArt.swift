// Draws the README artwork in light and dark, in the look of the setup: calm grounds, one red light,
// white sheets with a hairline, and the bellboy himself. He and the setup's controls come straight from
// the app, so the README always shows the real ones.
//
//   swiftc -parse-as-library -default-isolation MainActor Tools/ReadmeArt.swift App/Bellhop.swift \
//     App/SetupComponents.swift App/StatusIcon.swift -o /tmp/readme-art && /tmp/readme-art <snapshots-folder> .github/readme
//
// The snapshots folder comes from a debug build: `Bellboy --snapshots <folder>`.
import AppKit
import SwiftUI

@main
struct ReadmeArt {
    static func main() {
        let arguments = CommandLine.arguments
        guard arguments.count == 3 else { print("usage: readme-art <snapshots> <out>"); return }
        let snapshots = URL(fileURLWithPath: arguments[1]), out = URL(fileURLWithPath: arguments[2])
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            if let panel = NSImage(contentsOf: snapshots.appending(path: "panel-\(mode).png")) {
                save(Banner(panel: panel), dark: dark, to: out.appending(path: "banner-\(mode).jpg"))
            }
            if let card = NSImage(contentsOf: snapshots.appending(path: "update-\(mode).png")) {
                save(UpdatePicture(card: card), dark: dark, to: out.appending(path: "update-\(mode).jpg"))
            }
            save(PartsGrid(), dark: dark, to: out.appending(path: "parts-\(mode).jpg"))
            save(BlinkSteps(), dark: dark, to: out.appending(path: "blink-\(mode).jpg"))
            save(BreezeCurve(), dark: dark, to: out.appending(path: "breeze-\(mode).jpg"))
        }
        // Two setup screens side by side, in each look.
        for mode in ["light", "dark"] {
            let shots = ["setup-1-welcome", "setup-3-grants"].compactMap { NSImage(contentsOf: snapshots.appending(path: "\($0)-\(mode).png")) }
            guard shots.count == 2 else { continue }
            save(Pair(shots: shots, dark: mode == "dark"), dark: mode == "dark", to: out.appending(path: "setup-\(mode).png"))
        }
        for page in ["general", "sleepless", "afterglow", "vanity", "breeze"] {
            guard let shot = NSImage(contentsOf: snapshots.appending(path: "settings-\(page)-light.png")) else { continue }
            save(Framed(shot: shot), dark: false, to: out.appending(path: "settings-\(page).png"))
        }
        // The buttons at the top, on a clear background: Download is the same in both looks, the quieter
        // Website button follows the page's look.
        save(DownloadButton().padding(14), dark: false, to: out.appending(path: "button-download.png"))
        for dark in [false, true] {
            save(WebsiteButton().padding(14), dark: dark, to: out.appending(path: "button-website-\(dark ? "dark" : "light").png"))
        }
        for mode in ["light", "dark"] {
            let shot = { (name: String) in NSImage(contentsOf: snapshots.appending(path: "\(name)-\(mode).png")) }
            // Settings' General page, from its list of parts down to the login switch: big enough to read.
            guard let settings = shot("settings-general").flatMap({ crop($0, to: CGRect(x: 146, y: 0, width: 674, height: 395), pointsWide: 820) }) else { continue }
            save(Gallery(settings: settings, dark: mode == "dark"), dark: mode == "dark", to: out.appending(path: "gallery-\(mode).jpg"))
        }
    }

    /// Part of a picture that is `pointsWide` points wide, with `rect` in those points.
    static func crop(_ image: NSImage, to rect: CGRect, pointsWide: CGFloat) -> NSImage? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let scale = CGFloat(cg.width) / pointsWide
        let pixels = CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
        return cg.cropping(to: pixels).map { NSImage(cgImage: $0, size: rect.size) }
    }

    static func save(_ view: some View, dark: Bool, to file: URL) {
        // The setup's colours follow the drawing appearance, so set it as well as the colour scheme.
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
        NSApplication.shared.appearance = appearance
        var data: Data?
        appearance.performAsCurrentDrawingAppearance {
            let renderer = ImageRenderer(content: view
                .environment(\.colorScheme, dark ? .dark : .light)
                .environment(\.setupStill, true))
            renderer.scale = 2
            guard let image = renderer.cgImage else { return }
            let rep = NSBitmapImageRep(cgImage: image)
            // The full-bleed artwork is a JPEG. Screenshots keep their clear shadow as PNG.
            data = file.pathExtension == "jpg" ? rep.representation(using: .jpeg, properties: [.compressionFactor: 0.88])
                                               : rep.representation(using: .png, properties: [:])
        }
        guard let data else { print("could not draw \(file.lastPathComponent)"); return }
        try? data.write(to: file)
        print("drew \(file.lastPathComponent)")
    }
}

// MARK: Shared pieces

struct Part {
    let name: String, role: String, symbol: String, color: Color, line: String, instead: String
    static let all = [
        Part(name: "Sleepless", role: "Keep Awake", symbol: "moon.stars.fill", color: .indigo,
             line: "Keeps your Mac awake as long as you like, also with the lid closed, and even unlocked.", instead: "Amphetamine"),
        Part(name: "Afterglow", role: "Displays", symbol: "sun.horizon.fill", color: .orange,
             line: "Brightness for every screen, monitors included, with Day, Evening and Night scenes.", instead: "BetterDisplay"),
        Part(name: "Vanity", role: "Mirror", symbol: "person.crop.square.fill", color: .blue,
             line: "A quick camera mirror under the menu bar. Resize it, flip it, light your face, take a photo.", instead: "Hand Mirror"),
        Part(name: "Blink", role: "Menu Bar", symbol: "eye.slash.fill", color: .teal,
             line: "Drag the icons you rarely need left of the arrow and they disappear until you want them.", instead: "Hidden Bar, Bartender"),
        Part(name: "Breeze", role: "Fans", symbol: "fan.fill", color: .mint,
             line: "See your fans and temperatures, pick Quiet or Cool, or draw a fan curve of your own.", instead: "Macs Fan Control, TG Pro"),
    ]
}

/// The calm ground of every picture, with the setup's one soft red light where the bellboy stands.
struct Ground: View {
    var light: CGPoint
    var radius: CGFloat = 0
    var floor: CGPoint = .zero
    var floorWidth: CGFloat = 0

    var body: some View {
        GeometryReader { _ in
            if radius > 0 {
                SetupBackdrop(light: light, radius: radius, floor: floor, floorWidth: floorWidth)
            } else {
                SetupPalette.canvas
            }
        }
    }
}

/// The bellboy standing at `center`, the size of `size`.
struct StandingBellhop: View {
    var center: CGPoint
    var size: CGFloat
    var gaze: CGSize = .zero

    var body: some View {
        Bellhop(gaze: gaze, size: size, still: true)
            .position(center)
    }
}

/// A menu bar in a capsule, as the setup draws it.
struct MenuBarStrip<Leading: View>: View {
    var highlight: Bool
    @ViewBuilder var leading: Leading

    var body: some View {
        HStack(spacing: 16) {
            leading
            Image(nsImage: StatusIcon.image(.awake))
                .renderingMode(.template)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(highlight ? Color.primary.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Text("Tue 9:41").font(.system(size: 13, weight: .medium))
        }
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(.primary.opacity(0.85))
        .padding(.horizontal, 18)
        .frame(height: 38)
        .background {
            Capsule().fill(SetupPalette.sheet).shadow(color: SetupPalette.shadow.opacity(0.6), radius: 10, x: 0, y: 4)
        }
        .overlay { Capsule().strokeBorder(SetupPalette.sheetStroke, lineWidth: 1) }
    }
}

// MARK: Banner

/// The bellboy introduces himself; his panel stands open beside him.
struct Banner: View {
    /// A picture of the app's own panel, from the snapshots.
    let panel: NSImage
    static let size = CGSize(width: 900, height: 660)
    private let bellhop = CGPoint(x: 122, y: 270)
    private let side: CGFloat = 156

    var body: some View {
        ZStack(alignment: .topLeading) {
            Ground(light: bellhop, radius: side * 1.6, floor: CGPoint(x: bellhop.x, y: bellhop.y + side * 0.465), floorWidth: side * 0.6)
            StandingBellhop(center: bellhop, size: side, gaze: CGSize(width: 0.7, height: -0.2))
            SpeechBubble(line: BubbleLine(title: "Hi, I'm Bellboy.", text: "I look after five small jobs on your Mac, all from one menu bar icon."),
                         tail: .leading, tailOffset: 88, titleSize: 32)
                .frame(width: 286, alignment: .topLeading)
                .offset(x: 218, y: 186)
            HStack(spacing: 8) {
                ForEach(Part.all, id: \.name) { part in
                    HStack(spacing: 6) {
                        SetupTile(symbol: part.symbol, color: part.color, size: 18)
                        Text(part.name)
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .padding(.leading, 5).padding(.trailing, 11).padding(.vertical, 5)
                    .background {
                        Capsule().fill(SetupPalette.sheet).shadow(color: SetupPalette.shadow.opacity(0.5), radius: 6, x: 0, y: 2)
                    }
                    .overlay { Capsule().strokeBorder(SetupPalette.sheetStroke, lineWidth: 1) }
                }
            }
            .offset(x: 44, y: 404)
            OpenPanel(picture: panel)
                .offset(x: Self.size.width - 40 - OpenPanel.width, y: 26)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .clipped()
    }
}

/// Bellboy's panel hanging from his icon. The panel is a real picture of the app's, on a calm sheet instead of glass.
struct OpenPanel: View {
    static let width: CGFloat = 284
    let picture: NSImage

    var body: some View {
        let scale = Self.width / picture.size.width
        VStack(alignment: .trailing, spacing: 10) {
            MenuBarStrip(highlight: true) { EmptyView() }
            Image(nsImage: picture).resizable().interpolation(.high)
                .frame(width: Self.width, height: picture.size.height * scale)
                .background {
                    RoundedRectangle(cornerRadius: 28 * scale, style: .continuous).fill(SetupPalette.canvas)
                        .shadow(color: SetupPalette.shadow, radius: 22, x: 0, y: 10)
                }
                .overlay { RoundedRectangle(cornerRadius: 28 * scale, style: .continuous).strokeBorder(SetupPalette.sheetStroke, lineWidth: 1) }
        }
        .frame(width: Self.width, alignment: .trailing)
    }
}

/// The card for a new version, a real picture of the app's, with the bellboy looking at it.
struct UpdatePicture: View {
    let card: NSImage
    private let bellhop = CGPoint(x: 200, y: 108)
    private let side: CGFloat = 138

    var body: some View {
        let scale: CGFloat = 1.22, size = CGSize(width: card.size.width * scale, height: card.size.height * scale)
        ZStack(alignment: .topLeading) {
            Ground(light: bellhop, radius: side * 1.6, floor: CGPoint(x: bellhop.x, y: bellhop.y + side * 0.465), floorWidth: side * 0.6)
            StandingBellhop(center: bellhop, size: side, gaze: CGSize(width: 0.9, height: 0))
            Image(nsImage: card).resizable().interpolation(.high)
                .frame(width: size.width, height: size.height)
                .background {
                    RoundedRectangle(cornerRadius: 18 * scale, style: .continuous).fill(SetupPalette.sheet)
                        .shadow(color: SetupPalette.shadow, radius: 18, x: 0, y: 8)
                }
                .position(x: 560, y: 110)
        }
        .frame(width: 900, height: 220, alignment: .topLeading)
        .clipped()
    }
}

// MARK: Parts

/// The five parts as the setup's tiles: a white sheet each, its own colour only on its icon.
/// Three above and two below, so none is left alone in a row.
struct PartsGrid: View {
    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) { ForEach(Part.all.prefix(3), id: \.name) { part in card(part) } }
            HStack(spacing: 16) { ForEach(Part.all.dropFirst(3), id: \.name) { part in card(part) } }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(28)
        .frame(width: 900)
        .background(Ground(light: .zero))
    }

    private func card(_ part: Part) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                SetupTile(symbol: part.symbol, color: part.color, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(part.name).font(.system(size: 20, weight: .bold, design: .rounded))
                    Text(part.role).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                }
            }
            Text(part.line)
                .font(.system(size: 14))
                .foregroundStyle(.primary.opacity(0.82))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
            Spacer(minLength: 14)
            Text("Instead of \(part.instead)")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.primary.opacity(0.06), in: Capsule())
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 184, alignment: .topLeading)
        .setupSheet()
    }
}

// MARK: Blink

/// The two moves of Blink, with the bellboy watching from the side.
struct BlinkSteps: View {
    private let bellhop = CGPoint(x: 640, y: 106)
    private let side: CGFloat = 108

    var body: some View {
        ZStack(alignment: .topLeading) {
            Ground(light: bellhop, radius: side * 1.7, floor: CGPoint(x: bellhop.x, y: bellhop.y + side * 0.465), floorWidth: side * 0.6)
            VStack(alignment: .leading, spacing: 20) {
                step(1) {
                    HStack(spacing: 7) {
                        Text("Hold")
                        KeyCap(label: "⌘", height: 26)
                        Text("and drag icons to the left of ‹")
                    }
                } bar: {
                    bar(hidden: true, open: true)
                }
                step(2) {
                    Text("Click ‹ and they're tucked away. Click › to bring them back.")
                } bar: {
                    bar(hidden: false, open: false)
                }
            }
            .padding(.leading, 30)
            .padding(.top, 26)
            StandingBellhop(center: bellhop, size: side, gaze: CGSize(width: -0.9, height: 0.2))
        }
        .frame(width: 900, height: 214, alignment: .topLeading)
    }

    private func step(_ number: Int, @ViewBuilder _ text: () -> some View, @ViewBuilder bar: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text("\(number)")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(SetupPalette.uniformDeep, in: .circle)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 10) {
                text().font(.system(size: 16, weight: .semibold))
                bar()
            }
        }
    }

    /// The menu bar: with the icons you dragged aside still showing, or tucked away.
    private func bar(hidden showing: Bool, open: Bool) -> some View {
        MenuBarStrip(highlight: false) {
            HStack(spacing: 16) {
                ForEach(["cloud.fill", "key.fill", "shippingbox.fill"], id: \.self) { symbol in
                    Image(systemName: symbol).opacity(showing ? 1 : 0)
                }
            }
            .padding(.horizontal, 11).padding(.vertical, 5)
            .background(showing ? SetupPalette.uniform.opacity(0.13) : .clear, in: Capsule())
            .overlay { if showing { Capsule().strokeBorder(SetupPalette.uniform.opacity(0.35), lineWidth: 1) } }
            Image(systemName: open ? "chevron.left" : "chevron.right").font(.system(size: 14, weight: .bold))
        }
    }
}

// MARK: Download button

/// The red button at the top of the README, drawn like the setup's main button.
struct DownloadButton: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "apple.logo").font(.system(size: 19, weight: .semibold)).offset(y: -1)
            Text("Download for macOS").font(.system(size: 17, weight: .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 26)
        .frame(height: 50)
        .background {
            Capsule(style: .continuous)
                .fill(SetupPalette.uniformDeep)
                .overlay { Capsule(style: .continuous).fill(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .top, endPoint: .center)) }
                .shadow(color: SetupPalette.uniformDeep.opacity(0.35), radius: 9, x: 0, y: 4)
        }
    }
}

/// The second button at the top: a white sheet with a hairline, like the setup's quiet buttons, so the
/// red one stays the only red thing.
struct WebsiteButton: View {
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "globe").font(.system(size: 18, weight: .semibold))
            Text("Visit the website").font(.system(size: 17, weight: .semibold))
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 26)
        .frame(height: 50)
        .background {
            Capsule(style: .continuous)
                .fill(SetupPalette.sheet)
                .overlay { Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 1) }
                .shadow(color: SetupPalette.shadow, radius: 9, x: 0, y: 4)
        }
    }
}

// MARK: Breeze

/// A fan curve on a sheet, the presets above it, and the bellboy enjoying the breeze.
struct BreezeCurve: View {
    private let bellhop = CGPoint(x: 770, y: 112)
    private let side: CGFloat = 124
    private let plot = CGRect(x: 78, y: 96, width: 500, height: 168)
    private let dots: [(heat: CGFloat, speed: CGFloat)] = [(60, 0.25), (72, 0.4), (82, 0.6), (92, 1)]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Ground(light: bellhop, radius: side * 1.7, floor: CGPoint(x: bellhop.x, y: bellhop.y + side * 0.465), floorWidth: side * 0.6)
            StandingBellhop(center: bellhop, size: side, gaze: CGSize(width: -0.9, height: -0.2))
            SpeechBubble(line: BubbleLine(title: nil, text: "Pull a dot and the fans follow. If I ever leave, macOS takes them back."), tail: .top, tailOffset: 104, titleSize: 18)
                .frame(width: 212, alignment: .topLeading)
                .offset(x: 666, y: 192)
            sheet.offset(x: 28, y: 28)
        }
        .frame(width: 900, height: 340, alignment: .topLeading)
        .clipped()
    }

    private var sheet: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 8) {
                ForEach([("a.circle", "Auto"), ("leaf", "Quiet"), ("circle.lefthalf.filled", "Balanced"), ("snowflake", "Cool"), ("wind", "Full Speed")], id: \.1) { symbol, name in
                    HStack(spacing: 5) {
                        Image(systemName: symbol).font(.system(size: 12, weight: .medium))
                        Text(name).font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundStyle(name == "Balanced" ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(Color.primary.opacity(name == "Balanced" ? 0.1 : 0.04), in: Capsule())
                }
            }
            .offset(x: 24, y: 20)
            chart
        }
        .frame(width: 612, height: 284, alignment: .topLeading)
        .setupSheet()
    }

    private func spot(_ heat: CGFloat, _ speed: CGFloat) -> CGPoint {
        CGPoint(x: plot.minX - 28 + (heat - 40) / 60 * plot.width, y: plot.maxY - 28 - speed * plot.height)
    }

    private var chart: some View {
        ZStack(alignment: .topLeading) {
            ForEach([0, 0.5, 1], id: \.self) { (speed: CGFloat) in
                Path { $0.move(to: spot(40, speed)); $0.addLine(to: spot(100, speed)) }.stroke(Color.primary.opacity(0.1), lineWidth: 1)
                Text("\(Int(speed * 100))%").frame(width: 40, alignment: .trailing).position(x: 22, y: spot(40, speed).y)
            }
            ForEach([40, 60, 80, 100], id: \.self) { (heat: CGFloat) in
                Text("\(Int(heat))°").position(x: spot(heat, 0).x, y: plot.maxY - 14)
            }
            Text("macOS decides").position(x: (spot(40, 0).x + spot(60, 0).x) / 2, y: spot(40, 0.25).y)
            line(closed: true).fill(LinearGradient(colors: [.mint.opacity(0.34), .mint.opacity(0.04)], startPoint: .top, endPoint: .bottom))
            line(closed: false).stroke(Color.mint, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            ForEach(dots, id: \.heat) { dot in
                Circle().fill(.white).overlay(Circle().strokeBorder(Color.mint, lineWidth: 3.5))
                    .frame(width: 16, height: 16)
                    .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                    .position(spot(dot.heat, dot.speed))
            }
            Text("82° · 60%").font(.system(size: 12, weight: .semibold)).foregroundStyle(.primary)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(SetupPalette.sheet, in: Capsule())
                .overlay(Capsule().strokeBorder(SetupPalette.sheetStroke, lineWidth: 1))
                .position(x: spot(82, 0.6).x - 52, y: spot(82, 0.6).y - 16)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
    }

    private func line(closed: Bool) -> Path {
        Path { path in
            if closed { path.move(to: spot(dots[0].heat, 0)) }
            for (index, dot) in dots.enumerated() {
                if index == 0, !closed { path.move(to: spot(dot.heat, dot.speed)) } else { path.addLine(to: spot(dot.heat, dot.speed)) }
            }
            path.addLine(to: spot(100, 1))
            if closed { path.addLine(to: spot(100, 0)); path.closeSubpath() }
        }
    }
}

// MARK: Gallery

/// Four more looks at Bellboy, each on a white sheet with a line under it.
struct Gallery: View {
    let settings: NSImage
    let dark: Bool

    var body: some View {
        let columns = [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)]
        LazyVGrid(columns: columns, spacing: 18) {
            tile("Settings, built like System Settings") {
                Image(nsImage: settings).resizable().scaledToFit()
                    .clipShape(.rect(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.primary.opacity(0.1), lineWidth: 0.5))
            }
            tile("The download, ready to drag") { DiskImageWindow(dark: dark) }
            tile("He waits with you in System Settings") { HelperCard() }
            tile("The icon says what's going on") { IconStates() }
        }
        .padding(28)
        .frame(width: 900)
        .background(Ground(light: .zero))
    }

    private func tile(_ caption: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 16) {
            content()
                .frame(maxWidth: .infinity)
                .frame(height: 226)
            Text(caption)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary.opacity(0.85))
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .frame(height: 300)
        .setupSheet()
    }
}

/// The disk image's window as Finder shows it: its background, the two icons on the carpet, the names.
struct DiskImageWindow: View {
    let dark: Bool

    var body: some View {
        let background = NSImage(contentsOfFile: "Tools/DiskImage/background.tiff") ?? NSImage()
        let icon = NSImage(contentsOfFile: "App/Assets.xcassets/AppIcon.appiconset/icon-256@2x.png") ?? NSImage()
        let folder = NSWorkspace.shared.icon(forFile: "/Applications")
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18), Color(red: 0.16, green: 0.79, blue: 0.25)], id: \.self) {
                    Circle().fill($0).frame(width: 12, height: 12)
                }
                Spacer()
            }
            .overlay { Text("Bellboy").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary) }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(dark ? Color(white: 0.17) : Color(white: 0.93))
            ZStack(alignment: .topLeading) {
                Image(nsImage: background).resizable().frame(width: 660, height: 420)
                item(icon, "Bellboy", at: CGPoint(x: 170, y: 226))
                item(folder, "Applications", at: CGPoint(x: 490, y: 226))
            }
            .frame(width: 660, height: 420, alignment: .topLeading)
            .environment(\.colorScheme, .light)
        }
        .frame(width: 660)
        .clipShape(.rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary.opacity(0.14), lineWidth: 1))
        .scaleEffect(0.5)
        .frame(width: 660 * 0.5, height: 452 * 0.5)
    }

    private func item(_ image: NSImage, _ name: String, at point: CGPoint) -> some View {
        VStack(spacing: 6) {
            Image(nsImage: image).resizable().frame(width: 112, height: 112)
            Text(name).font(.system(size: 13)).foregroundStyle(.black)
        }
        .position(x: point.x, y: point.y + 12)
    }
}

/// The small card that floats next to System Settings while the setup waits for a switch.
struct HelperCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Bellhop(size: 30, still: true)
                Text("Bellboy").font(.system(size: 14, weight: .semibold, design: .rounded))
            }
            ForEach(Array(["Click “Open System Settings” in the box that appears.", "Switch on Bellboy in the list."].enumerated()), id: \.offset) { position, line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(position + 1).").fontWeight(.semibold).foregroundStyle(.secondary)
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 13))
            }
            HStack(spacing: 7) {
                Circle().fill(SetupPalette.uniform).frame(width: 7, height: 7)
                Text("I'm waiting. I come back by myself.").font(.system(size: 13)).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 264, alignment: .leading)
        .background(SetupPalette.sheet, in: .rect(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.primary.opacity(0.12), lineWidth: 1))
        .shadow(color: SetupPalette.shadow, radius: 14, x: 0, y: 6)
    }
}

/// Bellboy's menu bar icon in its three states.
struct IconStates: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            row(.off, "Nothing is keeping your Mac awake")
            row(.awake, "Keep Awake is on")
            row(.lidClosed, "Awake with the lid closed")
        }
    }

    private func row(_ state: StatusIcon.State, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(nsImage: StatusIcon.image(state))
                .renderingMode(.template)
                .resizable()
                .frame(width: 33, height: 24)
                .foregroundStyle(.primary)
                .frame(width: 64, height: 42)
                .background(Color.primary.opacity(0.06), in: Capsule())
            Text(text).font(.system(size: 14)).foregroundStyle(.primary.opacity(0.85))
        }
    }
}

// MARK: Screenshots

/// A Settings screenshot in a window frame with a shadow, on a clear background.
struct Framed: View {
    let shot: NSImage
    var body: some View {
        let width: CGFloat = 820, height = width * shot.size.height / max(shot.size.width, 1)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18), Color(red: 0.16, green: 0.79, blue: 0.25)], id: \.self) {
                    Circle().fill($0).frame(width: 12, height: 12)
                }
                Spacer()
            }
            .padding(.horizontal, 14).frame(height: 32)
            .background(Color(white: 0.965))
            Image(nsImage: shot).resizable().frame(width: width, height: height)
        }
        .frame(width: width)
        .clipShape(.rect(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.black.opacity(0.12), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.18), radius: 22, y: 10)
        .padding(36)
    }
}

/// Two windows next to each other, each with a shadow, on a clear background.
struct Pair: View {
    let shots: [NSImage]
    let dark: Bool
    var body: some View {
        HStack(spacing: 28) {
            ForEach(Array(shots.enumerated()), id: \.offset) { _, shot in
                let width: CGFloat = 380, height = width * shot.size.height / max(shot.size.width, 1)
                Image(nsImage: shot).resizable().frame(width: width, height: height)
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke((dark ? Color.white : Color.black).opacity(0.14), lineWidth: 0.5))
                    .shadow(color: .black.opacity(dark ? 0.5 : 0.18), radius: 20, y: 9)
            }
        }
        .padding(36)
    }
}

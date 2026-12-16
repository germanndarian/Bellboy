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
            save(Banner(), dark: dark, to: out.appending(path: "banner-\(mode).jpg"))
            save(PartsGrid(), dark: dark, to: out.appending(path: "parts-\(mode).jpg"))
            save(BlinkSteps(), dark: dark, to: out.appending(path: "blink-\(mode).jpg"))
        }
        // Two setup screens side by side, in each look.
        for mode in ["light", "dark"] {
            let shots = ["setup-1-welcome", "setup-3-grants"].compactMap { NSImage(contentsOf: snapshots.appending(path: "\($0)-\(mode).png")) }
            guard shots.count == 2 else { continue }
            save(Pair(shots: shots, dark: mode == "dark"), dark: mode == "dark", to: out.appending(path: "setup-\(mode).png"))
        }
        for page in ["general", "sleepless", "afterglow", "vanity"] {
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
            guard let settings = shot("settings-general").flatMap({ crop($0, to: CGRect(x: 146, y: 0, width: 674, height: 420), pointsWide: 820) }) else { continue }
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
             line: "Brightness for every screen, monitors included, with Day, Evening and Night scenes.", instead: "BetterDisplay, MonitorControl"),
        Part(name: "Vanity", role: "Mirror", symbol: "person.crop.square.fill", color: .blue,
             line: "A quick camera mirror under the menu bar. Resize it, flip it, light your face, take a photo.", instead: "Hand Mirror"),
        Part(name: "Blink", role: "Menu Bar", symbol: "eye.slash.fill", color: .teal,
             line: "Drag the icons you rarely need left of the arrow and they disappear until you want them.", instead: "Hidden Bar, Bartender"),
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

/// The bellboy introduces himself; his menu stands open beside him.
struct Banner: View {
    static let size = CGSize(width: 900, height: 420)
    private let bellhop = CGPoint(x: 130, y: 196)
    private let side: CGFloat = 156

    var body: some View {
        ZStack(alignment: .topLeading) {
            Ground(light: bellhop, radius: side * 1.6, floor: CGPoint(x: bellhop.x, y: bellhop.y + side * 0.465), floorWidth: side * 0.6)
            StandingBellhop(center: bellhop, size: side, gaze: CGSize(width: 0.7, height: -0.2))
            SpeechBubble(line: BubbleLine(title: "Hi, I'm Bellboy.", text: "I look after four small jobs on your Mac, all from one menu bar icon."),
                         tail: .leading, tailOffset: 88, titleSize: 32)
                .frame(width: 292, alignment: .topLeading)
                .offset(x: 232, y: 112)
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
            .offset(x: 50, y: 316)
            MenuMock()
                .offset(x: Self.size.width - 48 - 300, y: 40)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .clipped()
    }
}

/// A drawing of Bellboy's menu, the way it opens from the icon.
struct MenuMock: View {
    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            MenuBarStrip(highlight: true) { EmptyView() }
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Keep Awake").font(.system(size: 13, weight: .bold))
                        Text("Until 11:30").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Switch(on: true)
                }
                .padding(.vertical, 6)
                row("timer", "Keep Awake For", trailing: "chevron.right")
                HStack { Text("Also with the Lid Closed").font(.system(size: 13)); Spacer(); Switch(on: true, small: true) }.padding(.vertical, 5)
                Hairline()
                Text("Display").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.bottom, 2)
                HStack(spacing: 10) {
                    Text("MacBook").font(.system(size: 13)).frame(width: 66, alignment: .leading)
                    Slider(value: 0.62)
                }
                .padding(.vertical, 5)
                HStack(spacing: 0) {
                    ForEach([("sun.max", "Day"), ("sunset", "Evening"), ("moon", "Night")], id: \.1) { symbol, title in
                        Label(title, systemImage: symbol).font(.system(size: 13)).frame(maxWidth: .infinity, minHeight: 24)
                            .background(title == "Evening" ? Color.primary.opacity(0.11) : .clear, in: .rect(cornerRadius: 6, style: .continuous))
                    }
                }
                .background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 6, style: .continuous))
                .padding(.vertical, 4)
                Hairline()
                row("person.crop.square", "Mirror", keys: "⌃⌥M")
                row("eye", "Hidden Icons", trailing: "chevron.right")
                Hairline()
                row("gearshape", "Bellboy Settings…", keys: "⌘,")
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(width: 300)
            .setupSheet(radius: 16)
        }
        .frame(width: 300, alignment: .trailing)
    }

    private func row(_ symbol: String, _ title: String, keys: String? = nil, trailing: String? = nil) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).frame(width: 18).foregroundStyle(.secondary)
            Text(title)
            Spacer()
            if let keys { Text(keys).foregroundStyle(.secondary) }
            if let trailing { Image(systemName: trailing).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary) }
        }
        .font(.system(size: 13))
        .padding(.vertical, 5)
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle().fill(SetupPalette.sheetStroke).frame(height: 1).padding(.vertical, 5)
    }
}

/// The menu's own switches, in the Mac's accent colour as they really are.
struct Switch: View {
    let on: Bool
    var small = false
    var body: some View {
        let width: CGFloat = small ? 28 : 36, height: CGFloat = small ? 17 : 22
        Capsule().fill(on ? Color.accentColor : Color.primary.opacity(0.2))
            .frame(width: width, height: height)
            .overlay(alignment: on ? .trailing : .leading) {
                Circle().fill(.white).padding(2).shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
            }
    }
}

struct Slider: View {
    let value: CGFloat
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.12)).frame(height: 4)
                Capsule().fill(Color.accentColor).frame(width: geometry.size.width * value, height: 4)
                Circle().fill(.white).frame(width: 14, height: 14).shadow(color: .black.opacity(0.25), radius: 1.5)
                    .offset(x: geometry.size.width * value - 7)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 16)
    }
}

// MARK: Parts

/// The four parts as the setup's tiles: a white sheet each, its own colour only on its icon.
struct PartsGrid: View {
    var body: some View {
        let columns = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(Part.all, id: \.name) { part in card(part) }
        }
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

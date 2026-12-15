// Draws the README artwork in light and dark.
//
//   swiftc -parse-as-library Tools/ReadmeArt.swift -o /tmp/readme-art && /tmp/readme-art <settings-snapshots-folder> .github/readme
//
// The snapshots folder comes from a debug build: `Bellboy --snapshots <folder>`.
import AppKit
import SwiftUI

@main
struct ReadmeArt {
    @MainActor static func main() {
        let arguments = CommandLine.arguments
        guard arguments.count == 3 else { print("usage: readme-art <snapshots> <out>"); return }
        let snapshots = URL(fileURLWithPath: arguments[1]), out = URL(fileURLWithPath: arguments[2])
        let icon = NSImage(contentsOfFile: "App/Assets.xcassets/AppIcon.appiconset/icon-512@2x.png") ?? NSImage()
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            save(Banner(icon: icon), dark: dark, to: out.appending(path: "banner-\(mode).jpg"))
            save(PartsGrid(), dark: dark, to: out.appending(path: "parts-\(mode).jpg"))
            save(BlinkSteps(), dark: dark, to: out.appending(path: "blink-\(mode).jpg"))
        }
        // Two setup screens side by side, in each look.
        for mode in ["light", "dark"] {
            let shots = ["setup-1-welcome", "setup-5-blink.accessibility"].compactMap { NSImage(contentsOf: snapshots.appending(path: "\($0)-\(mode).png")) }
            guard shots.count == 2 else { continue }
            save(Pair(shots: shots, dark: mode == "dark"), dark: mode == "dark", to: out.appending(path: "setup-\(mode).png"))
        }
        for page in ["general", "sleepless", "afterglow", "vanity"] {
            guard let shot = NSImage(contentsOf: snapshots.appending(path: "settings-\(page)-light.png")) else { continue }
            save(Framed(shot: shot), dark: false, to: out.appending(path: "settings-\(page).png"))
        }
    }

    @MainActor static func save(_ view: some View, dark: Bool, to file: URL) {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, dark ? .dark : .light))
        renderer.scale = 2
        guard let image = renderer.cgImage else { print("could not draw \(file.lastPathComponent)"); return }
        let rep = NSBitmapImageRep(cgImage: image)
        // The soft backgrounds are heavy as PNG, so the full-bleed artwork is a JPEG. Screenshots keep their clear shadow as PNG.
        let data = file.pathExtension == "jpg" ? rep.representation(using: .jpeg, properties: [.compressionFactor: 0.86])
                                               : rep.representation(using: .png, properties: [:])
        try? data?.write(to: file)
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

struct Tile: View {
    let symbol: String, color: Color, size: CGFloat
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: .rect(cornerRadius: size * 0.24, style: .continuous))
    }
}

/// Bellboy's menu bar mark: a laptop with its screen lit.
struct LaptopMark: View {
    var body: some View {
        Canvas { context, size in
            let unit = size.width / 22
            context.fill(Path(roundedRect: CGRect(x: 3.3 * unit, y: 1.3 * unit, width: 15.4 * unit, height: 10.2 * unit), cornerRadius: 2 * unit), with: .foreground)
            var base = Path()
            base.move(to: CGPoint(x: 1.5 * unit, y: 13.5 * unit))
            base.addLine(to: CGPoint(x: 20.5 * unit, y: 13.5 * unit))
            context.stroke(base, with: .foreground, style: StrokeStyle(lineWidth: 1.7 * unit, lineCap: .round))
        }
        .frame(width: 22, height: 16)
    }
}

struct Backdrop: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        ZStack {
            LinearGradient(colors: dark ? [Color(red: 0.05, green: 0.06, blue: 0.11), Color(red: 0.11, green: 0.08, blue: 0.22)]
                                        : [Color(red: 0.97, green: 0.97, blue: 1), Color(red: 0.91, green: 0.92, blue: 0.98)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Color.indigo.opacity(dark ? 0.45 : 0.18)).frame(width: 420).blur(radius: 90).offset(x: 260, y: -120)
            Circle().fill(Color.orange.opacity(dark ? 0.25 : 0.14)).frame(width: 320).blur(radius: 90).offset(x: -300, y: 140)
            Circle().fill(Color.teal.opacity(dark ? 0.2 : 0.12)).frame(width: 260).blur(radius: 80).offset(x: 40, y: 170)
        }
    }
}

// MARK: Banner

struct Banner: View {
    let icon: NSImage
    var body: some View {
        HStack(spacing: 40) {
            VStack(alignment: .leading, spacing: 14) {
                Image(nsImage: icon).resizable().frame(width: 92, height: 92)
                    .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
                Text("Bellboy").font(.system(size: 54, weight: .bold, design: .rounded))
                Text("Four small Mac tools\nin one menu bar icon.").font(.system(size: 19, weight: .medium)).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(Part.all, id: \.name) { part in
                        HStack(spacing: 5) {
                            Image(systemName: part.symbol).foregroundStyle(part.color)
                            Text(part.name)
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(.primary.opacity(0.07), in: .capsule)
                    }
                }
            }
            Spacer(minLength: 0)
            MenuMock()
        }
        .padding(.horizontal, 48)
        .frame(width: 900, height: 420)
        .background(Backdrop())
    }
}

/// A drawing of Bellboy's menu, the way it opens from the icon.
struct MenuMock: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 14) {
                LaptopMark().padding(.horizontal, 6).padding(.vertical, 3).background(.primary.opacity(0.14), in: .rect(cornerRadius: 5))
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text("Tue 9:41").font(.system(size: 13, weight: .medium))
            }
            .font(.system(size: 14))
            .padding(.horizontal, 12).frame(height: 30)
            .background(.primary.opacity(dark ? 0.08 : 0.06), in: .rect(cornerRadius: 9))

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
                Divider().padding(.vertical, 4)
                Text("Display").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.bottom, 2)
                HStack(spacing: 10) {
                    Text("MacBook").font(.system(size: 13)).frame(width: 66, alignment: .leading)
                    Slider(value: 0.62)
                }
                .padding(.vertical, 5)
                HStack(spacing: 0) {
                    ForEach(["sun.max", "sunset", "moon"], id: \.self) { symbol in
                        Image(systemName: symbol).font(.system(size: 14)).frame(maxWidth: .infinity, minHeight: 26)
                            .background(symbol == "sunset" ? Color.primary.opacity(0.12) : .clear, in: .rect(cornerRadius: 6))
                    }
                }
                Divider().padding(.vertical, 4)
                row("person.crop.square", "Mirror", keys: "⌃⌥M")
                row("eye", "Hidden Icons", trailing: "chevron.right")
                Divider().padding(.vertical, 4)
                row("gearshape", "Bellboy Settings…", keys: "⌘,")
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(width: 290)
            .background(dark ? Color(white: 0.16).opacity(0.92) : Color.white.opacity(0.9), in: .rect(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.primary.opacity(0.1), lineWidth: 0.5))
            .shadow(color: .black.opacity(dark ? 0.5 : 0.15), radius: 24, y: 12)
        }
        .frame(width: 330)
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

struct Switch: View {
    let on: Bool
    var small = false
    var body: some View {
        let width: CGFloat = small ? 28 : 36, height: CGFloat = small ? 17 : 22
        Capsule().fill(on ? Color.accentColor : Color.primary.opacity(0.2))
            .frame(width: width, height: height)
            .overlay(alignment: on ? .trailing : .leading) {
                Circle().fill(.white).padding(2).shadow(radius: 1)
            }
    }
}

struct Slider: View {
    let value: CGFloat
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.15)).frame(height: 4)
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

struct PartsGrid: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let columns = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(Part.all, id: \.name) { part in card(part) }
        }
        .padding(20)
        .frame(width: 900)
        .background(Backdrop())
    }

    private func card(_ part: Part) -> some View {
        let dark = scheme == .dark
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Tile(symbol: part.symbol, color: part.color, size: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(part.name).font(.system(size: 22, weight: .bold, design: .rounded))
                    Text(part.role).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                }
            }
            Text(part.line).font(.system(size: 14)).foregroundStyle(.primary.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text("Instead of \(part.instead)").font(.system(size: 11, weight: .semibold)).foregroundStyle(part.color)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(part.color.opacity(0.13), in: .capsule)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 176, alignment: .topLeading)
        .background(dark ? Color(white: 0.13).opacity(0.85) : Color.white.opacity(0.85), in: .rect(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(.primary.opacity(0.08), lineWidth: 0.5))
    }
}

// MARK: Blink

struct BlinkSteps: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            step("1", "Hold ⌘ and drag icons to the left of ‹") {
                bar(hidden: ["cloud.fill", "key.fill", "shippingbox.fill"], ghost: false, dragging: true)
            }
            step("2", "Click ‹ and they're gone. Click › to bring them back") {
                bar(hidden: ["cloud.fill", "key.fill", "shippingbox.fill"], ghost: true, dragging: false)
            }
        }
        .padding(26)
        .frame(width: 900, alignment: .leading)
        .background(Backdrop())
    }

    private func step(_ number: String, _ text: String, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 18) {
            Text(number).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white)
                .frame(width: 30, height: 30).background(Color.teal.gradient, in: .circle)
            VStack(alignment: .leading, spacing: 8) {
                Text(text).font(.system(size: 16, weight: .semibold))
                content()
            }
        }
    }

    private func bar(hidden: [String], ghost: Bool, dragging: Bool) -> some View {
        HStack(spacing: 16) {
            HStack(spacing: 16) {
                ForEach(hidden, id: \.self) { symbol in
                    Image(systemName: symbol).opacity(ghost ? 0 : 1)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(ghost ? Color.clear : Color.teal.opacity(0.15), in: .capsule)
            Image(systemName: ghost ? "chevron.right" : "chevron.left").font(.system(size: 14, weight: .bold))
            LaptopMark()
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Text("Tue 9:41").font(.system(size: 13, weight: .medium))
        }
        .font(.system(size: 15))
        .padding(.horizontal, 14).frame(height: 34)
        .background(.primary.opacity(0.07), in: .rect(cornerRadius: 10))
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

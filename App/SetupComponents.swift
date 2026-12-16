import AppKit
import SwiftUI

// The setup's own controls: buttons, the speech bubble, tiles with live switches, the step dots and the
// ground everything stands on. Their design follows the welcome tour of Tabbit
// (https://github.com/platret/tabbit, © 2026 Alex Platret, MIT License), and several pieces here are
// adapted from its OnboardingComponents.swift, OnboardingMotion.swift and OnboardingView.swift.
// The full notice is in ACKNOWLEDGEMENTS.md.
//
// The rule of the look: one colour, the bellboy's red, on calm neutral grounds. Everything else is
// white, grey and a hairline.

extension Color {
    /// A colour with one value for the light look and one for the dark look.
    init(light: NSColor, dark: NSColor) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        })
    }
}

enum SetupPalette {
    /// The bellboy's uniform.
    static let uniform = Color(red: 0.84, green: 0.25, blue: 0.20)
    /// A deeper red for filled buttons, so white labels stay easy to read.
    static let uniformDeep = Color(red: 0.74, green: 0.19, blue: 0.16)
    /// Red for small text: deeper on light grounds, lighter on dark.
    static let uniformText = Color(light: NSColor(srgbRed: 0.68, green: 0.16, blue: 0.13, alpha: 1),
                                   dark: NSColor(srgbRed: 1, green: 0.54, blue: 0.47, alpha: 1))
    /// His buttons and the band of his cap.
    static let gold = Color(red: 0.96, green: 0.76, blue: 0.29)
    /// His eyes: the colour of the ground he stands on, so they read as cut out of the red.
    static let eye = Color(light: NSColor(white: 0.975, alpha: 1), dark: NSColor(white: 0.09, alpha: 1))
    static let canvas = Color(light: NSColor(white: 0.955, alpha: 1), dark: NSColor(white: 0.085, alpha: 1))
    static let sheet = Color(light: .white, dark: NSColor(white: 0.155, alpha: 1))
    static let sheetStroke = Color(light: NSColor(white: 0, alpha: 0.06), dark: NSColor(white: 1, alpha: 0.08))
    static let bubble = Color(light: .white, dark: NSColor(white: 0.19, alpha: 1))
    static let keyFace = Color(light: .white, dark: NSColor(white: 0.24, alpha: 1))
    static let keySide = Color(light: NSColor(white: 0.80, alpha: 1), dark: NSColor(white: 0.08, alpha: 1))
    static let shadow = Color(light: NSColor(white: 0, alpha: 0.08), dark: NSColor(white: 0, alpha: 0.45))
    static let control = Color(light: NSColor(white: 0, alpha: 0.06), dark: NSColor(white: 1, alpha: 0.09))
    static let controlPressed = Color(light: NSColor(white: 0, alpha: 0.11), dark: NSColor(white: 1, alpha: 0.15))
    static let positive = Color(light: NSColor(srgbRed: 0.16, green: 0.65, blue: 0.29, alpha: 1),
                                dark: NSColor(srgbRed: 0.25, green: 0.80, blue: 0.40, alpha: 1))
}

/// The setup's motion in one place. Everything falls back to a plain fade, or to nothing, with Reduce Motion.
enum SetupMotion {
    /// Moving between screens: quick to answer, a little give at the end.
    static let page = Animation.spring(response: 0.5, dampingFraction: 0.84)
    /// The bellboy walking to his next spot: a touch bouncier, so he lands rather than slides.
    static let travel = Animation.spring(response: 0.62, dampingFraction: 0.72)
    /// A part of a screen rising into place.
    static let rise = Animation.spring(response: 0.46, dampingFraction: 0.8)
    /// Small controls answering the pointer.
    static let hover = Animation.spring(response: 0.24, dampingFraction: 0.7)

    /// How long after a screen starts its part number `order` begins to rise.
    static func entranceDelay(_ order: Int) -> Double { 0.07 + 0.055 * Double(max(order, 0)) }
}

/// Tells setup views they are drawn for a still picture: no typing, no rising, nothing half-way.
private struct SetupStillKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var setupStill: Bool {
        get { self[SetupStillKey.self] }
        set { self[SetupStillKey.self] = newValue }
    }
}

// MARK: - Buttons

/// The filled red button that moves the setup forward. It brightens and lifts a hair under the pointer
/// and presses in on click.
struct SetupPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrimaryButton(configuration: configuration)
    }

    private struct PrimaryButton: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovering = false

        var body: some View {
            let pressed = configuration.isPressed
            let lit = hovering && isEnabled && !pressed
            configuration.label
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isEnabled ? AnyShapeStyle(Color.white) : AnyShapeStyle(.tertiary))
                .padding(.horizontal, 18)
                .frame(minHeight: 34)
                .background {
                    Capsule(style: .continuous)
                        .fill(isEnabled ? SetupPalette.uniformDeep : Color.primary.opacity(0.07))
                        .overlay {
                            Capsule(style: .continuous)
                                .fill(pressed ? Color.black.opacity(0.14) : Color.white.opacity(lit ? 0.12 : 0))
                        }
                        .shadow(color: SetupPalette.uniformDeep.opacity(isEnabled ? (lit ? 0.38 : 0.18) : 0),
                                radius: lit ? 10 : 4, x: 0, y: lit ? 4 : 2)
                }
                .scaleEffect(pressed ? 0.96 : (lit && !reduceMotion ? 1.03 : 1))
                .animation(.spring(response: 0.2, dampingFraction: 0.7), value: pressed)
                .animation(reduceMotion ? nil : SetupMotion.hover, value: lit)
                .animation(.easeOut(duration: 0.15), value: isEnabled)
                .contentShape(Capsule(style: .continuous))
                .onHover { hovering = $0 }
        }
    }
}

/// What a button looks like when its whole tile is the button: filled red for the one next thing to do,
/// a soft neutral capsule otherwise.
struct SetupActionLabel: View {
    var title: String
    var prominent: Bool
    var small = false

    var body: some View {
        Text(title)
            .font(.system(size: small ? 12 : 14, weight: .semibold))
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .lineLimit(1)
            .padding(.horizontal, small ? 12 : 18)
            .frame(minHeight: small ? 26 : 34)
            .background(prominent ? SetupPalette.uniformDeep : Color.primary.opacity(0.07), in: Capsule())
            .overlay {
                if !prominent { Capsule().strokeBorder(Color.primary.opacity(0.1), lineWidth: 1) }
            }
    }
}

/// A quiet text button (Back, Skip): a soft capsule appears under the pointer and darkens on click.
struct SetupQuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuietButton(configuration: configuration)
    }

    private struct QuietButton: View {
        let configuration: Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .padding(.horizontal, 12)
                .frame(minHeight: 30)
                .background(configuration.isPressed ? SetupPalette.controlPressed : (hovering ? SetupPalette.control : .clear),
                            in: Capsule(style: .continuous))
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.12), value: hovering)
                .contentShape(Capsule(style: .continuous))
                .onHover { hovering = $0 }
        }
    }
}

/// Lifts a whole tile a hair under the pointer and presses it in on click. A tile that is switched off
/// as a button (already allowed) stays as it is.
struct SetupTileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Tile(configuration: configuration)
    }

    private struct Tile: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovering = false

        var body: some View {
            let lifted = hovering && isEnabled && !configuration.isPressed
            configuration.label
                .shadow(color: SetupPalette.shadow.opacity(lifted ? 0.9 : 0), radius: 14, x: 0, y: 8)
                .offset(y: lifted && !reduceMotion ? -2 : 0)
                .scaleEffect(configuration.isPressed ? 0.985 : 1)
                .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
                .animation(reduceMotion ? nil : SetupMotion.hover, value: lifted)
                .onHover { hovering = $0 }
        }
    }
}

/// The white card every tile stands on, with a hairline that turns green once its switch is on.
struct SetupSheet: ViewModifier {
    var isOn = false
    var radius: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(SetupPalette.sheet)
                    .shadow(color: SetupPalette.shadow.opacity(0.6), radius: 10, x: 0, y: 4)
            }
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(isOn ? SetupPalette.positive.opacity(0.45) : SetupPalette.sheetStroke, lineWidth: isOn ? 1.5 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension View {
    func setupSheet(isOn: Bool = false, radius: CGFloat = 18) -> some View { modifier(SetupSheet(isOn: isOn, radius: radius)) }
}

/// A small copy of a System Settings switch with no action of its own: it is part of its tile's button.
/// On a tile that asks macOS for something it flips on by itself, with a spring, once that is really allowed.
struct LiveSwitch: View {
    var isOn: Bool

    var body: some View {
        Capsule(style: .continuous)
            .fill(isOn ? SetupPalette.positive : Color.primary.opacity(0.22))
            .overlay {
                if !isOn { Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5) }
            }
            .frame(width: 40, height: 23)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.22), radius: 1.5, x: 0, y: 1)
                    .padding(2.5)
            }
            .animation(.spring(response: 0.34, dampingFraction: 0.62), value: isOn)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isOn ? "On" : "Off")
    }
}

/// A part's or a step's icon on a small coloured square.
struct SetupTile: View {
    let symbol: String
    let color: Color
    let size: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .background(color.gradient, in: .rect(cornerRadius: size * 0.26, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - The speech bubble

/// Which edge of the bubble the tail sits on, pointing at the bellboy.
enum BubbleTail: Equatable {
    case leading, top
}

/// What the bellboy says: a big first line, then a sentence that types itself out.
struct BubbleLine: Hashable {
    var title: String?
    var text: String
}

struct SpeechBubble: View {
    var line: BubbleLine
    var tail: BubbleTail = .leading
    /// Where along its edge the tail sits, from the top (leading) or the left (top).
    var tailOffset: CGFloat = 30
    var titleSize: CGFloat = 22

    var body: some View {
        // No full-width frame: the bubble hugs its words, up to the width it is offered.
        VStack(alignment: .leading, spacing: 6) {
            if let title = line.title {
                TypewriterText(text: title)
                    .font(.system(size: titleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            TypewriterText(text: line.text, delay: titleDelay)
                .font(.system(size: 15))
                .foregroundStyle(.primary.opacity(0.82))
                .lineSpacing(2.5)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background {
            // Strokes first, fills on top: only the outer half of the hairline shows, so the body and the
            // tail read as one shape.
            ZStack {
                BubbleShape(part: .body, tail: tail, tailOffset: tailOffset).stroke(SetupPalette.sheetStroke, lineWidth: 2)
                BubbleShape(part: .tail, tail: tail, tailOffset: tailOffset).stroke(SetupPalette.sheetStroke, lineWidth: 2)
                BubbleShape(part: .body, tail: tail, tailOffset: tailOffset).fill(SetupPalette.bubble)
                BubbleShape(part: .tail, tail: tail, tailOffset: tailOffset).fill(SetupPalette.bubble)
            }
            .compositingGroup()
            .shadow(color: SetupPalette.shadow, radius: 14, x: 0, y: 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([line.title, line.text].compactMap { $0 }.joined(separator: " "))
    }

    private var titleDelay: Double { Double(line.title?.count ?? 0) / 48 }
}

/// The two parts of a speech bubble: a rounded rectangle and a small rounded tail on one edge.
nonisolated struct BubbleShape: Shape {
    enum Part { case body, tail }

    var part: Part
    var tail: BubbleTail
    var tailOffset: CGFloat

    var animatableData: CGFloat {
        get { tailOffset }
        set { tailOffset = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius: CGFloat = 18
        if part == .body { return Path(roundedRect: rect, cornerRadius: radius, style: .continuous) }
        var tailPath = Path()
        switch tail {
        case .leading:
            let y = min(max(rect.minY + tailOffset, rect.minY + radius + 4), rect.maxY - radius - 4)
            let edge = rect.minX
            let out: CGFloat = -11
            tailPath.move(to: CGPoint(x: edge - out * 0.3, y: y - 10))
            tailPath.addQuadCurve(to: CGPoint(x: edge + out, y: y + 2), control: CGPoint(x: edge + out * 0.25, y: y - 3))
            tailPath.addQuadCurve(to: CGPoint(x: edge - out * 0.3, y: y + 10), control: CGPoint(x: edge + out * 0.25, y: y + 7))
        case .top:
            let x = min(max(rect.minX + tailOffset, rect.minX + radius + 4), rect.maxX - radius - 4)
            tailPath.move(to: CGPoint(x: x - 10, y: rect.minY + 3))
            tailPath.addQuadCurve(to: CGPoint(x: x - 2, y: rect.minY - 11), control: CGPoint(x: x - 3, y: rect.minY - 2))
            tailPath.addQuadCurve(to: CGPoint(x: x + 10, y: rect.minY + 3), control: CGPoint(x: x + 5, y: rect.minY - 1))
        }
        tailPath.closeSubpath()
        return tailPath
    }
}

/// Text that types itself out. The full text is laid out from the start (the rest is clear), so the
/// bubble never changes size while typing. Reduce Motion and still pictures show it at once.
struct TypewriterText: View {
    var text: String
    /// Seconds before typing starts, so a sentence waits for its title.
    var delay: Double = 0
    var charactersPerSecond: Double = 56

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.setupStill) private var still
    @State private var shown = 0

    var body: some View {
        let characters = Array(text)
        let count = reduceMotion || still ? characters.count : min(shown, characters.count)
        Text(Self.partly(characters, shown: count))
            .task(id: text) {
                guard !(reduceMotion || still) else { return }
                shown = 0
                try? await Task.sleep(for: .seconds(delay))
                let start = Date()
                while shown < characters.count, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(16))
                    shown = Int(Date().timeIntervalSince(start) * charactersPerSecond)
                }
                shown = characters.count
            }
    }

    private static func partly(_ characters: [Character], shown: Int) -> AttributedString {
        var hidden = AttributedString(String(characters.dropFirst(shown)))
        hidden.foregroundColor = .clear
        return AttributedString(String(characters.prefix(shown))) + hidden
    }
}

// MARK: - Dots

/// One dot per screen. The red capsule slides and stretches to the current one; screens you have already
/// reached are darker and can be clicked to jump to them.
struct StepDots: View {
    var count: Int
    var current: Int
    var furthest: Int
    var canJump: Bool
    var select: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var dots
    @State private var hovered: Int?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { step in
                dot(step)
            }
        }
        .overlay {
            Capsule()
                .fill(SetupPalette.uniform)
                .matchedGeometryEffect(id: current, in: dots, properties: .frame, isSource: false)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.72), value: current)
        .animation(reduceMotion ? nil : SetupMotion.hover, value: hovered)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current + 1) of \(count)")
    }

    private func dot(_ step: Int) -> some View {
        let reachable = canJump && step != current && step <= furthest
        let isHovered = hovered == step && reachable
        return Button { select(step) } label: {
            Capsule()
                .fill(fill(for: step, hovered: isHovered))
                .matchedGeometryEffect(id: step, in: dots, isSource: true)
                .frame(width: step == current ? 22 : 7, height: 7)
                .scaleEffect(isHovered ? 1.3 : 1)
                // A comfortable target around a small dot.
                .padding(.horizontal, 3)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!reachable)
        .onHover { inside in
            if inside { hovered = step } else if hovered == step { hovered = nil }
        }
    }

    private func fill(for step: Int, hovered: Bool) -> Color {
        if step == current { return SetupPalette.uniform.opacity(0.25) }
        if step <= furthest { return Color.primary.opacity(hovered ? 0.7 : 0.42) }
        return Color.primary.opacity(0.14)
    }
}

// MARK: - Ground

/// The window's own material behind the setup. Not drawn in still pictures, where AppKit views do not draw.
private struct SetupMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// The ground of the setup: the window material under a calm neutral wash, one soft red light that sits
/// behind the bellboy and travels with him, and a contact shadow under his feet.
struct SetupBackdrop: View {
    /// Centre of the light: the bellboy's centre.
    var light: CGPoint
    var radius: CGFloat
    /// Where his feet are and how wide his shadow is.
    var floor: CGPoint
    var floorWidth: CGFloat

    @Environment(\.setupStill) private var still
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack(alignment: .topLeading) {
            if still {
                SetupPalette.canvas
            } else {
                SetupMaterial()
                SetupPalette.canvas.opacity(0.82)
            }
            Circle()
                .fill(RadialGradient(colors: [SetupPalette.uniform.opacity(scheme == .dark ? 0.24 : 0.15),
                                              SetupPalette.uniform.opacity(scheme == .dark ? 0.08 : 0.05),
                                              SetupPalette.uniform.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: radius))
                .frame(width: radius * 2, height: radius * 2)
                .position(light)
            Ellipse()
                .fill(Color.black.opacity(scheme == .dark ? 0.40 : 0.11))
                .frame(width: floorWidth, height: max(floorWidth * 0.13, 5))
                .blur(radius: floorWidth * 0.06)
                .position(floor)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Motion

/// One state of the slide between screens. `progress` 0 is the screen at rest, 1 fully away toward `side`.
/// An entering screen comes from further out; a leaving one travels less and fades sooner.
struct StepSlideModifier: ViewModifier {
    enum Role { case entering, leaving }

    var progress: CGFloat
    var side: CGFloat
    var role: Role

    private var distance: CGFloat { role == .entering ? 64 : 44 }
    private var shrink: CGFloat { role == .entering ? 0.035 : 0.02 }
    private var blur: CGFloat { role == .entering ? 5 : 3 }
    private var opacity: Double {
        let p = Double(min(max(progress, 0), 1))
        return role == .leaving ? max(0, 1 - p * 1.7) : 1 - p
    }

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .scaleEffect(1 - shrink * progress, anchor: side > 0 ? .leading : .trailing)
            .offset(x: side * distance * progress)
            .blur(radius: blur * progress)
    }
}

extension AnyTransition {
    /// Screens slide in from the side you are heading to and leave toward the other.
    /// Reduce Motion is a plain crossfade.
    static func setupStep(forward: Bool, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let side: CGFloat = forward ? 1 : -1
        return .asymmetric(
            insertion: .modifier(active: StepSlideModifier(progress: 1, side: side, role: .entering),
                                 identity: StepSlideModifier(progress: 0, side: side, role: .entering)),
            removal: .modifier(active: StepSlideModifier(progress: 1, side: -side, role: .leaving),
                               identity: StepSlideModifier(progress: 0, side: -side, role: .leaving)))
    }
}

/// A part of a screen that rises into place a moment after the screen arrives.
private struct SetupEntrance: ViewModifier {
    var order: Int

    @Environment(\.setupStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        let visible = shown || still
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible || reduceMotion ? 0 : 14)
            .scaleEffect(visible || reduceMotion ? 1 : 0.985, anchor: .top)
            .onAppear {
                guard !still, !shown else { return }
                let animation = reduceMotion ? Animation.easeOut(duration: 0.2) : SetupMotion.rise.delay(SetupMotion.entranceDelay(order))
                withAnimation(animation) { shown = true }
            }
    }
}

extension View {
    /// Rises into place `order` beats after its screen appears.
    func setupEntrance(_ order: Int) -> some View { modifier(SetupEntrance(order: order)) }
}

// MARK: - Keys and the menu bar

/// A physical keycap: a face over a darker side.
struct KeyCap: View {
    var label: String
    var height: CGFloat = 34

    private var depth: CGFloat { height * 0.1 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: height * 0.22, style: .continuous)
        Text(label)
            .font(.system(size: height * 0.4, weight: .semibold, design: .rounded))
            .foregroundStyle(.primary)
            .padding(.horizontal, height * 0.3)
            .frame(minWidth: height * 1.05, minHeight: height - depth)
            .background { shape.fill(SetupPalette.keyFace) }
            .overlay { shape.strokeBorder(SetupPalette.sheetStroke, lineWidth: 1) }
            .background(alignment: .bottom) {
                shape.fill(SetupPalette.keySide)
                    .frame(height: height - depth)
                    .offset(y: depth)
            }
            .padding(.bottom, depth)
            .accessibilityLabel(label)
    }
}

/// A small menu bar with Bellboy's icon pointed out: a ring swells out of it twice.
struct MiniMenuBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.setupStill) private var still
    @State private var ping: CGFloat = 0

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Image(nsImage: StatusIcon.image(.awake))
                .renderingMode(.template)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(SetupPalette.uniform.opacity(0.18), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(SetupPalette.uniform.opacity(0.7), lineWidth: 1.2)
                }
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(SetupPalette.uniform, lineWidth: 1.5)
                        .scaleEffect(1 + 0.9 * ping)
                        .opacity(ping > 0 && ping < 1 ? Double(1 - ping) * 0.7 : 0)
                }
                .task {
                    guard !reduceMotion, !still else { return }
                    for wait in [0.9, 1.0] {
                        try? await Task.sleep(for: .seconds(wait))
                        guard !Task.isCancelled else { return }
                        ping = 0
                        withAnimation(.easeOut(duration: 0.9)) { ping = 1 }
                    }
                }
            Text("Mon 9:41")
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.primary.opacity(0.85))
        .padding(.horizontal, 18)
        .frame(height: 36)
        .background {
            Capsule()
                .fill(SetupPalette.sheet)
                .shadow(color: SetupPalette.shadow.opacity(0.6), radius: 10, x: 0, y: 4)
        }
        .overlay { Capsule().strokeBorder(SetupPalette.sheetStroke, lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bellboy's icon is a small bellboy in the menu bar.")
    }
}

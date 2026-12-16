import AppKit
import SwiftUI

// What the parts build their cards in Bellboy's panel from, so the panel reads as one thing.
//
// The rule of the look: calm neutral cards on the system's glass, and one colour, the bellboy's red, which only
// ever means that he is keeping your Mac awake.

public enum PanelLook {
    public static let width: CGFloat = 296
    /// Between the panel's edge and its cards, and how round each is, so their corners run parallel.
    public static let margin: CGFloat = 7
    public static let radius: CGFloat = 21
    public static let cardRadius: CGFloat = 14
    /// The red of his uniform, a little deeper, so white labels on it stay easy to read. `SetupPalette` in the app has the same one.
    public static let red = Color(red: 0.80, green: 0.22, blue: 0.18)

    /// Under the glass, to calm what is behind it.
    public static let ground = adaptive(light: NSColor(white: 1, alpha: 0.35), dark: NSColor(white: 0.1, alpha: 0.5))
    /// A card lifts off the glass: whiter in the light look, a touch brighter in the dark one.
    static let card = adaptive(light: NSColor(white: 1, alpha: 0.42), dark: NSColor(white: 1, alpha: 0.07))
    /// What bars and rows of choices are cut into.
    static let track = adaptive(light: NSColor(white: 0, alpha: 0.085), dark: NSColor(white: 0, alpha: 0.22))
    /// Words that stand back: details, shortcuts, small buttons. Stronger than the system's secondary, which is hard to read on glass.
    public static let quiet = Color.primary.opacity(0.62)
    /// The part of a bar that is filled, and the pill under a choice.
    static let fill = adaptive(light: .white, dark: NSColor(white: 1, alpha: 0.26))

    /// Words on a button filled with the text colour.
    static let onStrong = adaptive(light: .white, dark: .black)

    private static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }

    /// Between cards, and between the rows inside one.
    public static let gap: CGFloat = 6
    /// How tall bars and rows of choices are.
    static let bar: CGFloat = 27
    static let choice: CGFloat = 21

    static let press = Animation.spring(response: 0.2, dampingFraction: 0.7)
    static let slide = Animation.spring(response: 0.32, dampingFraction: 0.82)
}

/// A one-press job, shown as a tile under the cards.
public struct PanelTile: Identifiable {
    public let id: String
    public let title: String
    public let symbol: String
    public let shortcut: Shortcut?
    /// Runs once the panel is out of the way.
    public let perform: () -> Void

    public init(id: String, title: String, symbol: String, shortcut: Shortcut? = nil, perform: @escaping () -> Void) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.shortcut = shortcut
        self.perform = perform
    }
}

// MARK: - What the app lends to the cards

public enum BellboyMood: Sendable { case asleep, awake }

/// Draws the bellboy at a size. He lives in the app, so a part asks for him here.
private struct BellboyFigureKey: EnvironmentKey {
    static let defaultValue: @MainActor (BellboyMood, CGFloat) -> AnyView = { _, _ in AnyView(EmptyView()) }
}

/// Puts the panel away, for buttons whose result is somewhere else on the screen.
private struct ClosePanelKey: EnvironmentKey {
    static let defaultValue: @MainActor () -> Void = {}
}

public extension EnvironmentValues {
    var bellboyFigure: @MainActor (BellboyMood, CGFloat) -> AnyView {
        get { self[BellboyFigureKey.self] }
        set { self[BellboyFigureKey.self] = newValue }
    }
    var closePanel: @MainActor () -> Void {
        get { self[ClosePanelKey.self] }
        set { self[ClosePanelKey.self] = newValue }
    }
}

// MARK: - Cards

public extension View {
    /// One part's card: a quiet lighter ground with a hairline.
    func panelCard(padding: CGFloat = 10) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PanelLook.card, in: .rect(cornerRadius: PanelLook.cardRadius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: PanelLook.cardRadius, style: .continuous).strokeBorder(.primary.opacity(0.05), lineWidth: 1) }
    }
}

/// A card's small title, with room for one quiet control on the right.
public struct PanelHeading<Trailing: View>: View {
    let title: String
    let trailing: Trailing

    public init(_ title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(PanelLook.quiet)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
        .frame(height: 15)
    }
}

// MARK: - Buttons

/// Small words that act like a button: a soft capsule that answers the pointer.
public struct PanelQuietButtonStyle: ButtonStyle {
    let filled: Bool
    public init(filled: Bool = false) { self.filled = filled }

    public func makeBody(configuration: Configuration) -> some View { Quiet(configuration: configuration, filled: filled) }

    private struct Quiet: View {
        let configuration: Configuration
        let filled: Bool
        @State private var hovered = false

        var body: some View {
            configuration.label
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(hovered || filled ? .primary : PanelLook.quiet)
                .padding(.horizontal, 7)
                .frame(minHeight: 19)
                .background(.primary.opacity(configuration.isPressed ? 0.16 : hovered ? 0.11 : filled ? 0.07 : 0), in: .capsule)
                .contentShape(.capsule)
                .animation(.easeOut(duration: 0.12), value: hovered)
                .onHover { hovered = $0 }
        }
    }
}

/// The one thing to press on a card: filled with the text colour, so it stands out without using his red.
public struct PanelStrongButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View { Strong(configuration: configuration) }

    private struct Strong: View {
        let configuration: Configuration
        @State private var hovered = false

        var body: some View {
            configuration.label
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PanelLook.onStrong)
                .padding(.horizontal, 10)
                .frame(minHeight: 22)
                .lineLimit(1).fixedSize()
                // The colour itself: plain `.primary` would mean the label's colour here.
                .background(Color.primary.opacity(configuration.isPressed ? 0.6 : hovered ? 0.78 : 0.88), in: .capsule)
                .contentShape(.capsule)
                .animation(.easeOut(duration: 0.12), value: hovered)
                .onHover { hovered = $0 }
        }
    }
}

/// A whole surface that lights up under the pointer and presses in on click.
public struct PanelSurfaceButtonStyle: ButtonStyle {
    let radius: CGFloat
    public init(radius: CGFloat = PanelLook.cardRadius) { self.radius = radius }

    public func makeBody(configuration: Configuration) -> some View { Surface(configuration: configuration, radius: radius) }

    private struct Surface: View {
        let configuration: Configuration
        let radius: CGFloat
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovered = false

        var body: some View {
            configuration.label
                .background(.primary.opacity(configuration.isPressed ? 0.12 : hovered ? 0.07 : 0), in: .rect(cornerRadius: radius, style: .continuous))
                .contentShape(.rect(cornerRadius: radius, style: .continuous))
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
                .animation(PanelLook.press, value: configuration.isPressed)
                .animation(.easeOut(duration: 0.12), value: hovered)
                .onHover { hovered = $0 }
        }
    }
}

/// The panel's switch, shaped like the system's. The system's own turns grey whenever the panel doesn't have the
/// keyboard, and here the colour says whether the bellboy is at work, so it has to stay true.
public struct PanelSwitchStyle: ToggleStyle {
    let tint: Color
    let small: Bool
    public init(tint: Color, small: Bool = false) {
        self.tint = tint
        self.small = small
    }

    public func makeBody(configuration: Configuration) -> some View { Switch(configuration: configuration, tint: tint, small: small) }

    private struct Switch: View {
        let configuration: Configuration
        let tint: Color
        let small: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let size = small ? CGSize(width: 30, height: 14) : CGSize(width: 42, height: 20)
            Button { configuration.isOn.toggle() } label: {
                Capsule()
                    .fill(configuration.isOn ? AnyShapeStyle(tint) : AnyShapeStyle(PanelLook.track))
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Capsule().fill(.white)
                            .shadow(color: .black.opacity(0.2), radius: 1.5, y: 0.5)
                            .frame(width: size.width * 0.6)
                            .padding(2)
                    }
                    .frame(width: size.width, height: size.height)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .animation(reduceMotion ? nil : PanelLook.slide, value: configuration.isOn)
            .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
        }
    }
}

/// One choice in a row of them.
public struct PanelChoice<Value: Hashable>: Identifiable {
    public let value: Value
    public let title: String
    /// Its full name, for the tooltip and VoiceOver.
    public let name: String
    public let symbol: String?
    public var id: Value { value }

    public init(_ value: Value, title: String, name: String? = nil, symbol: String? = nil) {
        self.value = value
        self.title = title
        self.name = name ?? title
        self.symbol = symbol
    }
}

/// Choices side by side, every one a single click away. The current one sits on a pill that slides between them;
/// there is no pill while none applies. `trailing` is one more place at the end, for a menu with the rest.
public struct PanelChoices<Value: Hashable, Trailing: View>: View {
    let choices: [PanelChoice<Value>]
    let selected: Value?
    let tint: Color?
    let pick: (Value) -> Void
    let trailing: Trailing?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pill

    /// `tint` fills the pill with a colour. Without one it is a plain light pill.
    public init(_ choices: [PanelChoice<Value>], selected: Value?, tint: Color? = nil, pick: @escaping (Value) -> Void,
                @ViewBuilder trailing: () -> Trailing) {
        self.choices = choices
        self.selected = selected
        self.tint = tint
        self.pick = pick
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(choices) { choice in
                Button { pick(choice.value) } label: { PanelChoiceLabel(choice: choice, isOn: choice.value == selected, tint: tint) }
                    .buttonStyle(PanelSurfaceButtonStyle(radius: 13))
                    .background {
                        if choice.value == selected {
                            PanelPill(tint: tint).matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .help(choice.name)
                    .accessibilityLabel(choice.name)
                    .accessibilityAddTraits(choice.value == selected ? .isSelected : [])
            }
            if let trailing { trailing.frame(maxWidth: .infinity) }
        }
        .padding(2)
        .background(PanelLook.track, in: .capsule)
        .animation(reduceMotion ? nil : PanelLook.slide, value: selected)
    }
}

public extension PanelChoices where Trailing == EmptyView {
    init(_ choices: [PanelChoice<Value>], selected: Value?, tint: Color? = nil, pick: @escaping (Value) -> Void) {
        self.choices = choices
        self.selected = selected
        self.tint = tint
        self.pick = pick
        trailing = nil
    }
}

private struct PanelChoiceLabel<Value: Hashable>: View {
    let choice: PanelChoice<Value>
    let isOn: Bool
    let tint: Color?

    var body: some View {
        HStack(spacing: 4) {
            if let symbol = choice.symbol { Image(systemName: symbol).font(.system(size: 10, weight: .medium)) }
            if !choice.title.isEmpty { Text(choice.title).lineLimit(1) }
        }
        .font(.system(size: 11, weight: isOn ? .semibold : .medium))
        .foregroundStyle(isOn && tint != nil ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(isOn ? 1 : 0.8)))
        // A long name takes its room from the shorter ones next to it.
        .fixedSize()
        .padding(.horizontal, 5)
        .frame(maxWidth: .infinity, minHeight: PanelLook.choice)
    }
}

/// The pill under the current choice.
public struct PanelPill: View {
    let tint: Color?
    public init(tint: Color?) { self.tint = tint }

    public var body: some View {
        Capsule().fill(tint ?? PanelLook.fill).shadow(color: .black.opacity(0.14), radius: 1.5, y: 0.5)
    }
}

// MARK: - Slider

/// A thick bar you can grab anywhere, with its name and level written inside it.
public struct PanelSlider: View {
    let name: String
    let symbol: String
    let value: Double
    /// What stands at the end of the bar instead of a percentage.
    let reading: String?
    let accessibilityName: String
    let change: @MainActor (Double) -> Void
    @State private var hovered = false

    public init(_ name: String, symbol: String, value: Double, reading: String? = nil, accessibilityName: String, change: @escaping @MainActor (Double) -> Void) {
        self.name = name
        self.symbol = symbol
        self.value = value
        self.reading = reading
        self.accessibilityName = accessibilityName
        self.change = change
    }

    public var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Rectangle().fill(PanelLook.track)
                Rectangle().fill(.primary.opacity(hovered ? 0.03 : 0))
                // At zero a small round stub stays, so there is always something to grab.
                RoundedRectangle(cornerRadius: Self.radius, style: .continuous).fill(PanelLook.fill)
                    .frame(width: Self.stub + (space.size.width - Self.stub) * min(max(value, 0), 1))
                    .shadow(color: .black.opacity(0.14), radius: 1.5)
                HStack(spacing: 6) {
                    Image(systemName: symbol).font(.system(size: 11, weight: .medium)).frame(width: 15)
                    Text(name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(reading ?? value.formatted(.percent.precision(.fractionLength(0))))
                        .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(PanelLook.quiet)
                }
                .padding(.horizontal, 9)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                guard space.size.width > 0 else { return }
                change(Self.level(at: drag.location.x, width: space.size.width))
            })
        }
        .frame(height: PanelLook.bar)
        .clipShape(.rect(cornerRadius: Self.radius, style: .continuous))
        .onHover { hovered = $0 }
        .focusable(interactions: .activate)
        .onMoveCommand { direction in
            switch direction {
            case .left, .down: change(max(0, value - 1.0 / 16))
            case .right, .up: change(min(1, value + 1.0 / 16))
            @unknown default: break
            }
        }
        .accessibilityRepresentation {
            Slider(value: Binding(get: { value }, set: change), in: 0...1) { Text(accessibilityName) }
        }
    }

    nonisolated private static let radius: CGFloat = 9
    nonisolated private static let stub: CGFloat = 18

    /// Where along the bar the pointer is, from 0 to 1. The ends reach a little inwards, so nothing and full are easy to hit.
    public nonisolated static func level(at x: CGFloat, width: CGFloat) -> Double {
        guard width > stub else { return 0 }
        return Double(min(max((x - stub / 2) / (width - stub), 0), 1))
    }
}

import AppKit
import SwiftUI
import Sleepless

/// Clean Screen's cover, in the setup's look: dark glass over whatever is on screen, so smudges show up,
/// the bellboy keeping watch beside what he has to say, and the one way out in his red.
/// He looks wherever the pointer goes, and smiles when it reaches the button.
struct CleaningCoverView: View {
    let state: CleaningState
    /// Live, the glass blurs what is behind it. Pictures can't show that, so they pass their own ground.
    var glass = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.setupStill) private var still
    @State private var pointer: CGPoint?
    @State private var him: CGRect = .zero
    @State private var overButton = false
    @State private var hop = 0
    @State private var shown = false

    private var calm: Bool { reduceMotion || still }

    var body: some View {
        ZStack {
            if glass { CoverGlass() }
            // Dark enough for every smudge to show, light enough to see your windows through it.
            Color.black.opacity(glass ? 0.42 : 0)
            // One soft red light behind him, as in the setup.
            RadialGradient(colors: [SetupPalette.uniform.opacity(0.2), SetupPalette.uniform.opacity(0.06), .clear],
                           center: .center, startRadius: 0, endRadius: 460)
                .offset(x: -120, y: -40)
                .allowsHitTesting(false)

            VStack(spacing: 40) {
                HStack(alignment: .top, spacing: 26) {
                    VStack(spacing: -6) {
                        Bellhop(gaze: gaze, happy: overButton, hop: hop, size: 150, still: calm)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("cover")) } action: { him = $0 }
                        Ellipse()
                            .fill(Color.black.opacity(0.35))
                            .frame(width: 92, height: 10)
                            .blur(radius: 5)
                    }
                    SpeechBubble(line: line, tail: .leading, tailOffset: 40, titleSize: 26)
                        .frame(width: 310, alignment: .leading)
                        .padding(.top, 22)
                }
                VStack(spacing: 16) {
                    Button("Done Cleaning") { state.finish() }
                        .buttonStyle(CoverButtonStyle())
                        .onHover { overButton = $0 }
                    countdown
                }
            }
            .opacity(shown ? 1 : 0)
            .offset(y: shown || calm ? 0 : 14)
        }
        .coordinateSpace(.named("cover"))
        .onContinuousHover(coordinateSpace: .named("cover")) { phase in
            switch phase {
            case .active(let location): pointer = location
            case .ended: pointer = nil
            }
        }
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .onAppear {
            guard !calm else { shown = true; return }
            withAnimation(SetupMotion.rise.delay(0.08)) { shown = true }
            // He hops once as he arrives.
            Task {
                try? await Task.sleep(for: .milliseconds(320))
                hop += 1
            }
        }
    }

    private var line: BubbleLine {
        state.keyboardHeld
            ? BubbleLine(title: "Wipe away.", text: "Another app is holding the keyboard, so I can't lock it. The trackpad is locked.")
            : BubbleLine(title: "Wipe away.", text: "I'm holding your keyboard and trackpad, so nothing gets pressed.")
    }

    /// Towards the pointer, or down at the button while there is none.
    private var gaze: CGSize {
        guard let pointer, him != .zero else { return CGSize(width: 0.35, height: 0.8) }
        let dx = pointer.x - him.midX, dy = pointer.y - him.midY
        return CGSize(width: max(-1, min(1, dx / 260)), height: max(-1, min(1, dy / 220)))
    }

    /// How long until the lock lets go by itself, as words and a line that shortens.
    private var countdown: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, state.ends.timeIntervalSince(context.date))
            let seconds = Int(left.rounded(.up))
            VStack(spacing: 9) {
                Capsule()
                    .fill(Color.white.opacity(0.14))
                    .frame(width: 150, height: 3)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.55)).frame(width: 150 * left / state.limit, height: 3)
                    }
                Text("Unlocks by itself in \(seconds / 60):\(String(format: "%02d", seconds % 60))")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.6))
            }
            .animation(calm ? nil : .linear(duration: 1), value: seconds)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The setup's red capsule, made bigger: across a whole screen it is the one thing to aim for.
private struct CoverButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Pill(configuration: configuration) }

    private struct Pill: View {
        let configuration: Configuration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovering = false

        var body: some View {
            let pressed = configuration.isPressed
            let lit = hovering && !pressed
            configuration.label
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 210, height: 50)
                .background {
                    SwiftUI.Capsule(style: .continuous)
                        .fill(SetupPalette.uniformDeep)
                        .overlay {
                            SwiftUI.Capsule(style: .continuous)
                                .fill(pressed ? Color.black.opacity(0.16) : Color.white.opacity(lit ? 0.13 : 0))
                        }
                        // A soft light along the top edge, like the setup's sheets.
                        .overlay {
                            SwiftUI.Capsule(style: .continuous)
                                .fill(LinearGradient(colors: [Color.white.opacity(0.16), .clear], startPoint: .top, endPoint: .center))
                        }
                        .shadow(color: SetupPalette.uniform.opacity(lit ? 0.55 : 0.32), radius: lit ? 22 : 14, y: lit ? 6 : 4)
                }
                .scaleEffect(pressed ? 0.96 : (lit && !reduceMotion ? 1.04 : 1))
                .animation(.spring(response: 0.2, dampingFraction: 0.7), value: pressed)
                .animation(reduceMotion ? nil : SetupMotion.hover, value: lit)
                .contentShape(SwiftUI.Capsule(style: .continuous))
                .onHover { hovering = $0 }
        }
    }
}

/// Frosted dark glass over everything behind the window.
private struct CoverGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// Hosts the cover. It takes the first click, so the button works even before its window is the key one.
final class CleaningCoverHost: NSHostingView<CleaningCoverView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

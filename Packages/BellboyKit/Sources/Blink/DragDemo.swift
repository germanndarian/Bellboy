import SwiftUI

/// A small looping film of how Blink works: two icons are dragged left of ‹ with ⌘ held, ‹ is clicked,
/// and they're gone. Shown in the setup. With Reduce Motion on, it is a still picture instead.
struct DragDemo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = Phase.rest

    enum Phase { case rest, dragged, clicked, gone }

    var body: some View {
        Group {
            if reduceMotion {
                HowToPicture()
            } else {
                film(phase)
                    // The film runs for as long as it is on screen, and each scene rests a moment before the next.
                    .task {
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .seconds(1.1))
                            withAnimation(.spring(duration: 0.9, bounce: 0.18)) { phase = .dragged }
                            try? await Task.sleep(for: .seconds(1.7))
                            withAnimation(.spring(duration: 0.35, bounce: 0.4)) { phase = .clicked }
                            try? await Task.sleep(for: .seconds(0.6))
                            withAnimation(.easeInOut(duration: 0.4)) { phase = .gone }
                            try? await Task.sleep(for: .seconds(2))
                            withAnimation(.easeInOut(duration: 0.45)) { phase = .rest }
                        }
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hold Command and drag icons to the left of the arrow, then click the arrow to hide them.")
    }

    private func film(_ phase: Phase) -> some View {
        let moved = phase != .rest
        let hidden = phase == .clicked || phase == .gone
        return VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.quaternary.opacity(0.8))
                // Where hidden icons wait.
                Capsule()
                    .fill(Color.teal.opacity(moved && !hidden ? 0.2 : 0))
                    .frame(width: 76, height: 26)
                    .position(x: 56, y: 18)
                icon("cloud.fill", x: moved ? 40 : 150, tinted: moved, hidden: hidden)
                icon("key.fill", x: moved ? 72 : 182, tinted: moved, hidden: hidden)
                Image(systemName: hidden ? "chevron.right" : "chevron.left")
                    .fontWeight(.bold)
                    .contentTransition(.symbolEffect(.replace))
                    .scaleEffect(phase == .clicked ? 1.35 : 1)
                    .foregroundStyle(phase == .clicked ? Color.teal : Color.primary)
                    .position(x: 112, y: 18)
                ForEach(Array(["wifi", "battery.75percent", "clock"].enumerated()), id: \.offset) { position, symbol in
                    Image(systemName: symbol).position(x: 216 + CGFloat(position) * 32, y: 18)
                }
                // The pointer: it carries the icons across, then presses the arrow.
                pointer(phase)
            }
            .font(.system(size: 15))
            .frame(width: 300, height: 36)
            Text(caption(phase))
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
                .animation(nil, value: phase)
        }
        .padding(.top, 4)
    }

    private func icon(_ symbol: String, x: CGFloat, tinted: Bool, hidden: Bool) -> some View {
        Image(systemName: symbol)
            .foregroundStyle(tinted ? Color.teal : Color.primary)
            .opacity(hidden ? 0 : 1)
            .scaleEffect(hidden ? 0.4 : 1)
            .position(x: x, y: 18)
    }

    private func pointer(_ phase: Phase) -> some View {
        let spot: CGPoint = switch phase {
        case .rest: CGPoint(x: 176, y: 30)
        case .dragged: CGPoint(x: 66, y: 30)
        case .clicked, .gone: CGPoint(x: 118, y: 30)
        }
        return HStack(spacing: 3) {
            Image(systemName: "cursorarrow").font(.system(size: 14, weight: .semibold))
            Text("⌘")
                .font(.system(size: 10, weight: .bold))
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(Color.teal, in: .rect(cornerRadius: 4))
                .foregroundStyle(.white)
                .opacity(phase == .rest || phase == .dragged ? 1 : 0)
        }
        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        .scaleEffect(phase == .clicked ? 0.85 : 1)
        .opacity(phase == .gone ? 0 : 1)
        .position(x: spot.x + 14, y: spot.y)
    }

    private func caption(_ phase: Phase) -> String {
        switch phase {
        case .rest, .dragged: "Hold ⌘ and drag icons left of ‹"
        case .clicked: "Click ‹"
        case .gone: "Hidden. Click › to bring them back."
        }
    }
}

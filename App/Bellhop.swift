import SwiftUI

/// The bellboy who walks you through the setup, drawn as a mark rather than a picture: one red figure,
/// a pillbox cap with a gold band, two gold buttons, and two eyes in the colour of the ground behind him. Everything he
/// feels shows in his eyes, his cap and how he moves. With `still`, he holds his pose.
struct Bellhop: View {
    /// Where he looks, from -1 to 1 each way. Zero is straight ahead.
    var gaze: CGSize = .zero
    /// Eyes closed in a smile.
    var happy = false
    /// Eyes shut and breathing slowly, until someone needs him.
    var asleep = false
    /// Change it and he tips his cap.
    var tip = 0
    /// Change it and he hops.
    var hop = 0
    var size: CGFloat = 170
    var still = false

    /// He is drawn on a grid of 120 by 120 and scaled to `size`.
    private var unit: CGFloat { size / 120 }

    var body: some View {
        let unit = unit
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
            let time = still ? 0 : context.date.timeIntervalSinceReferenceDate
            figure(blinking: asleep || !still && (time + 1.3).truncatingRemainder(dividingBy: 4.3) < 0.13,
                   breath: still ? 0 : sin(time * (asleep ? 1 : 1.6)))
        }
        .frame(width: size, height: size)
        .keyframeAnimator(initialValue: Jump(), trigger: still ? 0 : hop) { view, jump in
            view
                .scaleEffect(x: 2 - jump.squash, y: jump.squash, anchor: UnitPoint(x: 0.5, y: 0.96))
                .offset(y: jump.lift * unit)
        } keyframes: { _ in
            KeyframeTrack(\.lift) {
                SpringKeyframe(-11, duration: 0.16, spring: .snappy)
                SpringKeyframe(0, duration: 0.5, spring: .bouncy(extraBounce: 0.12))
            }
            KeyframeTrack(\.squash) {
                LinearKeyframe(1.05, duration: 0.14)
                SpringKeyframe(0.94, duration: 0.16, spring: .snappy)
                SpringKeyframe(1, duration: 0.36, spring: .bouncy)
            }
        }
        .accessibilityHidden(true)
    }

    private func figure(blinking: Bool, breath: Double) -> some View {
        let unit = unit
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }
        let look = CGSize(width: min(max(gaze.width, -1), 1) * 3.2 * unit, height: min(max(gaze.height, -1), 1) * 2.6 * unit)
        let move = still ? nil : Animation.spring(response: 0.32, dampingFraction: 0.7)

        return ZStack {
            // Feet and body in one red.
            ZStack {
                Capsule().frame(width: 22 * unit, height: 11 * unit).position(at(44, 110.5))
                Capsule().frame(width: 22 * unit, height: 11 * unit).position(at(76, 110.5))
                RoundedRectangle(cornerRadius: 31 * unit, style: .continuous)
                    .frame(width: 74 * unit, height: 78 * unit)
                    .position(at(60, 72))
            }
            .foregroundStyle(SetupPalette.uniform)
            // His eyes read as cut out of the red: they take the colour of the ground.
            ForEach([47.0, 73.0], id: \.self) { x in
                Eye(happy: happy, closed: blinking, asleep: asleep, unit: unit)
                    .foregroundStyle(SetupPalette.eye)
                    .offset(look)
                    .position(at(x, 64))
            }
            // Two gold buttons down his jacket.
            Circle().fill(SetupPalette.gold).frame(width: 6.6 * unit, height: 6.6 * unit).position(at(60, 87))
            Circle().fill(SetupPalette.gold).frame(width: 6.6 * unit, height: 6.6 * unit).position(at(60, 98.5))
        }
        // He breathes: a hair taller and back, from his feet.
        .scaleEffect(x: 1, y: 1 + 0.012 * breath, anchor: UnitPoint(x: 0.5, y: 0.96))
        .overlay {
            cap
                .keyframeAnimator(initialValue: CapTip(), trigger: still ? 0 : tip) { view, tipped in
                    view
                        .rotationEffect(.degrees(tipped.turn), anchor: UnitPoint(x: 0.9, y: 1))
                        .offset(y: -tipped.lift * unit)
                } keyframes: { _ in
                    KeyframeTrack(\.lift) {
                        SpringKeyframe(15, duration: 0.2, spring: .snappy)
                        SpringKeyframe(15, duration: 0.3)
                        SpringKeyframe(0, duration: 0.5, spring: .bouncy(extraBounce: 0.18))
                    }
                    KeyframeTrack(\.turn) {
                        SpringKeyframe(22, duration: 0.22, spring: .snappy)
                        SpringKeyframe(22, duration: 0.28)
                        SpringKeyframe(0, duration: 0.5, spring: .bouncy)
                    }
                }
                .rotationEffect(.degrees(-7))
                .position(at(60, 26.5 - 0.5 * breath))
        }
        .animation(move, value: gaze)
        .animation(move, value: happy)
    }

    /// A pillbox cap that sits on his head: red, with a gold band along its edge and a gold button on top.
    private var cap: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 8 * unit, bottomLeadingRadius: 3 * unit,
                                           bottomTrailingRadius: 3 * unit, topTrailingRadius: 8 * unit, style: .continuous)
        return ZStack(alignment: .bottom) {
            shape.fill(SetupPalette.uniform)
            Rectangle().fill(SetupPalette.gold).frame(height: 5.4 * unit)
        }
        .frame(width: 50 * unit, height: 22 * unit)
        .clipShape(shape)
        .overlay(alignment: .top) {
            Circle().fill(SetupPalette.gold).frame(width: 6 * unit, height: 6 * unit).offset(y: -3 * unit)
        }
    }
}

/// One hop: up, then down with a little squash as he lands.
private struct Jump {
    var lift: CGFloat = 0
    var squash: CGFloat = 1
}

/// Tipping the cap: it lifts and turns, holds a beat and drops back.
private struct CapTip {
    var lift: CGFloat = 0
    var turn: Double = 0
}

/// One eye: a tall pill, a line while he blinks, an arch when he's pleased.
private struct Eye: View {
    let happy: Bool
    let closed: Bool
    let asleep: Bool
    let unit: CGFloat

    var body: some View {
        ZStack {
            Capsule()
                .frame(width: 9.5 * unit, height: 18 * unit)
                .scaleEffect(y: asleep ? 0.2 : closed ? 0.12 : 1)
                .opacity(happy ? 0 : 1)
            Circle()
                .trim(from: 0.5, to: 1)
                .stroke(style: StrokeStyle(lineWidth: 4 * unit, lineCap: .round))
                .frame(width: 12 * unit, height: 12 * unit)
                .offset(y: 3.5 * unit)
                .opacity(happy ? 1 : 0)
        }
    }
}

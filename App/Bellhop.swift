import SwiftUI

/// What the bellboy is doing right now.
enum BellhopPose: Equatable {
    /// Waving, on the first screen.
    case hello
    /// One hand out, talking you through a step.
    case explain
    /// A hand over his eyes like a visor, looking out.
    case look
    /// Straightening his cap.
    case preen
    /// Hands folded, looking over to the window macOS opened.
    case wait
    /// Tipping his cap: a step is done.
    case done
    /// A salute, on the last screen.
    case salute
}

/// The bellboy who walks you through the setup: a round head, a red pillbox cap and two white gloves
/// that float beside him, looking out of a round window in the screen's colour. He is drawn from plain shapes, so he is sharp
/// at any size and every part of him can move. With `still`, he holds his pose and nothing else moves.
struct Bellhop: View {
    let pose: BellhopPose
    /// The colour of the round window behind him.
    let color: Color
    var size: CGFloat = 108
    var still = false
    @State private var arrived = false
    /// When he came on screen. His first blink waits a few seconds from then.
    @State private var born = Date.now.timeIntervalSinceReferenceDate

    /// He is drawn on a grid this big and scaled to `size`.
    private static let grid = CGSize(width: 120, height: 124)

    var body: some View {
        let unit = size / Self.grid.width
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
            figure(unit: unit, time: still ? 0 : context.date.timeIntervalSinceReferenceDate)
        }
        .frame(width: size, height: Self.grid.height * unit)
        // A little jump whenever he changes what he's doing.
        .keyframeAnimator(initialValue: CGFloat(0), trigger: still ? nil : pose) { view, lift in
            view.offset(y: lift)
        } keyframes: { _ in
            KeyframeTrack {
                SpringKeyframe(-7 * unit, duration: 0.14, spring: .snappy)
                SpringKeyframe(0, duration: 0.5, spring: .bouncy(extraBounce: 0.15))
            }
        }
        .scaleEffect(arrived || still ? 1 : 0.7, anchor: .bottom)
        .opacity(arrived || still ? 1 : 0)
        .onAppear {
            guard !still else { return }
            withAnimation(.spring(duration: 0.5, bounce: 0.45)) { arrived = true }
        }
        .accessibilityHidden(true)
    }

    // MARK: Drawing

    private func figure(unit: CGFloat, time: Double) -> some View {
        let stance = Stance(pose)
        // What moves by itself: breathing, a blink now and then, and the wave.
        let breath = sin(time * 1.7) * 1.1
        let blinking = !still && (time - born + 1.3).truncatingRemainder(dividingBy: 4.3) < 0.14
        let wave = pose == .hello && !still ? sin(time * 8) * 6 : 0
        let move = still ? nil : Animation.spring(duration: 0.5, bounce: 0.3)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }

        return ZStack {
            // The round window he looks out of.
            Circle()
                .fill(color.opacity(0.22))
                .overlay(Circle().stroke(color.opacity(0.45), lineWidth: 1.5 * unit))
                .frame(width: 100 * unit, height: 100 * unit)
                .position(at(60, 72))

            // Jacket, collar and buttons, cut off by the window's edge.
            ZStack {
                UnevenRoundedRectangle(topLeadingRadius: 24 * unit, topTrailingRadius: 24 * unit, style: .continuous)
                    .fill(Paint.jacket)
                    .frame(width: 72 * unit, height: 46 * unit)
                    .position(at(60, 107))
                Capsule().fill(Paint.gold).frame(width: 22 * unit, height: 4.5 * unit).position(at(60, 89.5))
                ForEach(Array([(54.0, 99.0), (66.0, 99.0), (55.0, 109.0), (65.0, 109.0)].enumerated()), id: \.offset) { _, spot in
                    Circle().fill(Paint.gold).frame(width: 4.8 * unit, height: 4.8 * unit).position(at(spot.0, spot.1))
                }
            }
            .mask(Circle().frame(width: 100 * unit, height: 100 * unit).position(at(60, 72)))

            head(stance, unit: unit, blinking: blinking, move: move, at: at)
                .rotationEffect(.degrees(stance.headTilt), anchor: UnitPoint(x: 0.5, y: 88 / Self.grid.height))
                .animation(move, value: pose)
                .offset(y: breath * unit)

            glove(at: at(stance.left.x, stance.left.y), unit: unit)
                .animation(move, value: pose)

            // Waving swings the right glove around his shoulder.
            glove(at: at(stance.right.x, stance.right.y), unit: unit)
                .animation(move, value: pose)
                .rotationEffect(.degrees(wave), anchor: UnitPoint(x: 83 / Self.grid.width, y: 98 / Self.grid.height))
        }
        .frame(width: Self.grid.width * unit, height: Self.grid.height * unit)
    }

    private func head(_ stance: Stance, unit: CGFloat, blinking: Bool, move: Animation?, at: @escaping (CGFloat, CGFloat) -> CGPoint) -> some View {
        ZStack {
            // Ears, then the face over them.
            Circle().fill(Paint.skin).frame(width: 10 * unit, height: 10 * unit).position(at(34.5, 64))
            Circle().fill(Paint.skin).frame(width: 10 * unit, height: 10 * unit).position(at(85.5, 64))
            Circle().fill(Paint.skin).frame(width: 52 * unit, height: 52 * unit).position(at(60, 62))
            // A fringe of hair that shows under the cap.
            Circle()
                .fill(Paint.hair)
                .frame(width: 52 * unit, height: 52 * unit)
                .position(at(60, 62))
                .mask(Rectangle().frame(width: 60 * unit, height: 14 * unit).position(at(60, 41)))
            Circle().fill(Paint.blush).opacity(0.5).frame(width: 8.4 * unit, height: 8.4 * unit).position(at(43.5, 71.5))
            Circle().fill(Paint.blush).opacity(0.5).frame(width: 8.4 * unit, height: 8.4 * unit).position(at(76.5, 71.5))
            ForEach([51.0, 69.0], id: \.self) { x in
                Eye(happy: stance.happy, closed: blinking, unit: unit)
                    .offset(x: stance.look.width * unit, y: stance.look.height * unit)
                    .position(at(x, 63))
            }
            Smile(depth: stance.smile)
                .stroke(Paint.ink, style: StrokeStyle(lineWidth: 2.2 * unit, lineCap: .round))
                .frame(width: 12 * unit, height: 6 * unit)
                .position(at(60, 76))
            cap(unit: unit)
                .rotationEffect(.degrees(stance.capTilt))
                .position(at(60, 34.5 - stance.capLift))
        }
    }

    /// A pillbox cap: red, with a gold band and a gold button on top.
    private func cap(unit: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5.5 * unit, style: .continuous)
        return ZStack(alignment: .bottom) {
            shape.fill(Paint.jacket)
            Rectangle().fill(Paint.gold).frame(height: 4.6 * unit).padding(.bottom, 2.6 * unit)
        }
        .frame(width: 38 * unit, height: 18 * unit)
        .clipShape(shape)
        .overlay(alignment: .top) {
            Circle().fill(Paint.gold).frame(width: 5.4 * unit, height: 5.4 * unit).offset(y: -2.7 * unit)
        }
    }

    private func glove(at hand: CGPoint, unit: CGFloat) -> some View {
        ZStack {
            Glove(at: hand, radius: 8.5 * unit)
                .fill(.white)
                .shadow(color: .black.opacity(0.18), radius: 1.5 * unit, y: 1 * unit)
            Glove(at: hand, radius: 8.5 * unit)
                .stroke(.black.opacity(0.12), lineWidth: 0.8 * unit)
        }
    }
}

/// Where everything is for one pose, on the drawing grid.
private struct Stance {
    var left = CGPoint(x: 27, y: 104)
    var right = CGPoint(x: 93, y: 104)
    var capLift: CGFloat = 0
    var capTilt: Double = -9
    /// Where the eyes look, in grid points from straight ahead.
    var look = CGSize.zero
    /// Eyes closed in a smile.
    var happy = false
    /// How wide the smile is, from 0 to 1.
    var smile: CGFloat = 0.5
    var headTilt: Double = 0

    init(_ pose: BellhopPose) {
        switch pose {
        case .hello:
            right = CGPoint(x: 106, y: 54)
            smile = 0.9
            headTilt = 4
        case .explain:
            right = CGPoint(x: 100, y: 82)
            look = CGSize(width: 1.6, height: 0)
            smile = 0.6
        case .look:
            right = CGPoint(x: 76, y: 50)
            look = CGSize(width: 2.4, height: 0)
            smile = 0.4
            headTilt = 3
        case .preen:
            right = CGPoint(x: 81, y: 31)
            capTilt = -2
            look = CGSize(width: 0, height: -2)
            smile = 0.6
        case .wait:
            left = CGPoint(x: 51, y: 106)
            right = CGPoint(x: 69, y: 106)
            look = CGSize(width: 2.2, height: -2.4)
            smile = 0.3
        case .done:
            right = CGPoint(x: 80, y: 27)
            capLift = 8
            capTilt = 12
            happy = true
            smile = 1
            headTilt = -3
        case .salute:
            right = CGPoint(x: 87, y: 45)
            smile = 0.85
            headTilt = -2
        }
    }
}

private enum Paint {
    static let jacket = Color(red: 0.85, green: 0.26, blue: 0.23)
    static let gold = Color(red: 0.97, green: 0.77, blue: 0.30)
    static let skin = Color(red: 1.0, green: 0.86, blue: 0.73)
    static let ink = Color(red: 0.17, green: 0.13, blue: 0.13)
    static let hair = Color(red: 0.33, green: 0.22, blue: 0.16)
    static let blush = Color(red: 1.0, green: 0.52, blue: 0.48)
}

/// One eye: a dark pill, a line while he blinks, an arch when he's pleased.
private struct Eye: View {
    let happy: Bool
    let closed: Bool
    let unit: CGFloat

    var body: some View {
        ZStack {
            Capsule()
                .fill(Paint.ink)
                .frame(width: 5.4 * unit, height: 11.5 * unit)
                .scaleEffect(y: closed ? 0.12 : 1)
                .opacity(happy ? 0 : 1)
            Circle()
                .trim(from: 0.5, to: 1)
                .stroke(Paint.ink, style: StrokeStyle(lineWidth: 2.6 * unit, lineCap: .round))
                .frame(width: 8.5 * unit, height: 8.5 * unit)
                .offset(y: 2 * unit)
                .opacity(happy ? 1 : 0)
        }
    }
}

/// A white glove: a circle that follows the hand's place as it animates.
nonisolated private struct Glove: Shape {
    var at: CGPoint
    var radius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(at.x, at.y) }
        set { at = CGPoint(x: newValue.first, y: newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2))
    }
}

/// The mouth: a curve that gets deeper the happier he is.
nonisolated private struct Smile: Shape {
    var depth: CGFloat

    var animatableData: CGFloat {
        get { depth }
        set { depth = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.minY + rect.height * (0.5 + depth * 1.3)))
        return path
    }
}

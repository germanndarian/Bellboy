import SwiftUI

/// The line from temperature to fan speed, with dots to drag and a mark where the Mac is now.
struct CurveEditor: View {
    let curve: FanCurve
    /// The slowest share of the top speed the fans can do.
    let slowest: Double
    /// Where the Mac is right now, if known.
    let heat: Double?
    let speed: Double?
    let change: (FanCurve) -> Void

    @State private var dragged: Int?
    @State private var hovered: Int?
    private static let space = "curve"
    private let inset = EdgeInsets(top: 10, leading: 40, bottom: 24, trailing: 14)

    var body: some View {
        GeometryReader { geometry in
            let plot = CGRect(x: inset.leading, y: inset.top, width: geometry.size.width - inset.leading - inset.trailing,
                              height: geometry.size.height - inset.top - inset.bottom)
            ZStack(alignment: .topLeading) {
                grid(plot)
                macOSZone(plot)
                shape(plot, closed: true).fill(LinearGradient(colors: [.mint.opacity(0.32), .mint.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                shape(plot, closed: false).stroke(Color.mint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                marker(plot)
                ForEach(curve.points.indices, id: \.self) { dot($0, plot) }
            }
            .coordinateSpace(.named(Self.space))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Fan curve")
    }

    // MARK: Places

    private func place(_ heat: Double, _ speed: Double, _ plot: CGRect) -> CGPoint {
        let range = curve.sensor.range
        let x = (heat - range.lowerBound) / (range.upperBound - range.lowerBound)
        return CGPoint(x: plot.minX + min(max(x, 0), 1) * plot.width, y: plot.maxY - min(max(speed, 0), 1) * plot.height)
    }

    private func point(at place: CGPoint, _ plot: CGRect) -> CurvePoint {
        let range = curve.sensor.range
        let heat = range.lowerBound + (place.x - plot.minX) / plot.width * (range.upperBound - range.lowerBound)
        return CurvePoint(heat: heat.rounded(), speed: ((plot.maxY - place.y) / plot.height * 100).rounded() / 100)
    }

    // MARK: Drawing

    private func grid(_ plot: CGRect) -> some View {
        let range = curve.sensor.range
        let heats = Array(stride(from: range.lowerBound, through: range.upperBound, by: curve.sensor == .battery ? 5 : 10))
        return ZStack(alignment: .topLeading) {
            Path { path in
                for speed in [0, 0.25, 0.5, 0.75, 1] {
                    path.move(to: place(range.lowerBound, speed, plot))
                    path.addLine(to: place(range.upperBound, speed, plot))
                }
            }
            .stroke(.quaternary, lineWidth: 1)
            ForEach([0, 0.5, 1], id: \.self) { speed in
                Text(FanController.percent(speed))
                    .frame(width: inset.leading - 8, alignment: .trailing)
                    .position(x: (inset.leading - 8) / 2, y: place(0, speed, plot).y)
            }
            ForEach(heats, id: \.self) { heat in
                Text(FanController.degrees(heat)).position(x: place(heat, 0, plot).x, y: plot.maxY + 13)
            }
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }

    /// Left of the first dot macOS decides.
    @ViewBuilder private func macOSZone(_ plot: CGRect) -> some View {
        if let first = curve.points.first {
            let width = place(first.heat, 0, plot).x - plot.minX
            if width > 4 {
                Rectangle().fill(.primary.opacity(0.04))
                    .frame(width: width, height: plot.height)
                    // Between two grid lines, so none runs through the words.
                    .overlay { if width > 90 { Text("macOS decides").font(.caption).foregroundStyle(.secondary).offset(y: -plot.height / 8) } }
                    .offset(x: plot.minX, y: plot.minY)
                    .allowsHitTesting(false)
            }
        }
    }

    private func shape(_ plot: CGRect, closed: Bool) -> Path {
        Path { path in
            guard let first = curve.points.first, let last = curve.points.last else { return }
            let end = curve.sensor.range.upperBound
            if closed { path.move(to: place(first.heat, 0, plot)) }
            for (index, point) in curve.points.enumerated() {
                let spot = place(point.heat, point.speed, plot)
                if index == 0, !closed { path.move(to: spot) } else { path.addLine(to: spot) }
            }
            path.addLine(to: place(end, last.speed, plot))
            if closed {
                path.addLine(to: place(end, 0, plot))
                path.closeSubpath()
            }
        }
    }

    /// Where the Mac is now: its temperature, and how fast the fans really spin.
    @ViewBuilder private func marker(_ plot: CGRect) -> some View {
        if let heat, curve.sensor.range.contains(heat) {
            let spot = place(heat, speed ?? 0, plot)
            Path { path in
                path.move(to: CGPoint(x: spot.x, y: plot.minY))
                path.addLine(to: CGPoint(x: spot.x, y: plot.maxY))
            }
            .stroke(.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            Circle().fill(.primary).frame(width: 6, height: 6).position(spot)
            Text("Now \(FanController.degrees(heat))")
                .font(.caption2.weight(.medium))
                .monospacedDigit()
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(.background.secondary, in: .capsule)
                .position(x: min(max(spot.x, plot.minX + 26), plot.maxX - 26), y: plot.minY + 2)
                .accessibilityHidden(true)
        }
    }

    // MARK: Dots

    private func dot(_ index: Int, _ plot: CGRect) -> some View {
        let point = curve.points[index]
        let spot = place(point.heat, point.speed, plot)
        let active = dragged == index || (dragged == nil && hovered == index)
        return ZStack {
            Circle().fill(.white).shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            Circle().strokeBorder(Color.mint, lineWidth: 3)
        }
        .frame(width: active ? 18 : 14, height: active ? 18 : 14)
        .overlay(alignment: .bottom) {
            if active {
                Text("\(FanController.degrees(point.heat)) · \(FanController.percent(point.speed))")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .fixedSize()
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(.regularMaterial, in: .capsule)
                    // Above the dot, or below it near the top edge.
                    .offset(y: spot.y - plot.minY < 34 ? 28 : -24)
                    .allowsHitTesting(false)
            }
        }
        // A bigger target than what you see.
        .frame(width: 30, height: 30)
        .contentShape(.circle)
        .onHover { inside in
            if inside { hovered = index } else if hovered == index { hovered = nil }
        }
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { drag in
                dragged = index
                move(index, to: self.point(at: drag.location, plot))
            }
            .onEnded { _ in dragged = nil })
        .position(spot)
        .zIndex(active ? 1 : 0)
        .accessibilityElement()
        .accessibilityLabel("Dot \(index + 1), at \(Int(point.heat)) degrees")
        .accessibilityValue(FanController.percent(point.speed))
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 0.05 : -0.05
            move(index, to: CurvePoint(heat: point.heat, speed: point.speed + step))
        }
    }

    private func move(_ index: Int, to point: CurvePoint) {
        var changed = curve
        changed.move(index, to: point, slowest: (slowest * 100).rounded(.up) / 100)
        if changed != curve { change(changed) }
    }
}

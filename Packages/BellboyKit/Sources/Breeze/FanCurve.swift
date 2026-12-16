import Foundation

/// Which temperature a curve follows.
nonisolated enum CurveSensor: String, Codable, CaseIterable, Identifiable {
    case chip, cpu, gpu, battery
    var id: String { rawValue }
    var title: String {
        switch self {
        case .chip: "CPU or GPU, whichever is hotter"
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .battery: "Battery"
        }
    }
    /// The temperatures worth drawing for it, in °C.
    var range: ClosedRange<Double> { self == .battery ? 25...55 : 40...100 }
}

/// One dot of a curve: at this temperature, this share of the fan's top speed.
nonisolated struct CurvePoint: Codable, Equatable {
    var heat: Double
    var speed: Double
}

/// A line from temperature to fan speed. Below its first dot macOS decides, and usually keeps the fans off.
nonisolated struct FanCurve: Codable, Equatable {
    var points: [CurvePoint]
    var sensor = CurveSensor.chip

    /// How much cooler it has to get before the fans slow down, so they don't go up and down all the time.
    static let slack = 4.0
    /// Dots can't sit on top of each other.
    static let gap = 2.0

    init(_ points: [(Double, Double)], sensor: CurveSensor = .chip) {
        self.points = points.map { CurvePoint(heat: $0.0, speed: $0.1) }
        self.sensor = sensor
    }

    /// The speed at a temperature, or nil where macOS decides.
    func speed(at heat: Double) -> Double? {
        guard let first = points.first, let last = points.last, heat >= first.heat else { return nil }
        guard heat < last.heat else { return last.speed }
        for (low, high) in zip(points, points.dropFirst()) where heat < high.heat {
            let part = (heat - low.heat) / max(high.heat - low.heat, 0.001)
            return low.speed + (high.speed - low.speed) * part
        }
        return last.speed
    }

    /// The speed to go to from `current`: up at once, down only once it is clearly cooler.
    func next(after current: Double?, at heat: Double) -> Double? {
        let now = speed(at: heat) ?? -1, held = current ?? -1
        if now >= held { return now < 0 ? nil : now }
        let later = speed(at: heat + Self.slack) ?? -1
        let next = min(held, later)
        return next < 0 ? nil : next
    }

    /// Moves one dot, never past its neighbours: hotter never means slower.
    mutating func move(_ index: Int, to point: CurvePoint, slowest: Double) {
        guard points.indices.contains(index) else { return }
        let range = sensor.range
        let left = index > 0 ? points[index - 1].heat + Self.gap : range.lowerBound
        let right = index < points.count - 1 ? points[index + 1].heat - Self.gap : range.upperBound
        let bottom = index > 0 ? points[index - 1].speed : slowest
        let top = index < points.count - 1 ? points[index + 1].speed : 1
        points[index] = CurvePoint(heat: min(max(point.heat, left), max(left, right)), speed: min(max(point.speed, bottom), max(bottom, top)))
    }

    /// Follows another sensor. The dots keep their place in the drawing, because a warm battery is far cooler than a warm CPU.
    mutating func follow(_ other: CurveSensor) {
        let old = sensor.range, new = other.range
        sensor = other
        guard old != new else { return }
        let scale = (new.upperBound - new.lowerBound) / (old.upperBound - old.lowerBound)
        for index in points.indices { points[index].heat = (new.lowerBound + (points[index].heat - old.lowerBound) * scale).rounded() }
    }

    /// False for saved settings that make no sense, which are then ignored.
    var isSound: Bool {
        points.count >= 2 && points.allSatisfy { $0.heat.isFinite && (0...1).contains($0.speed) }
            && zip(points, points.dropFirst()).allSatisfy { $0.heat < $1.heat && $0.speed <= $1.speed }
    }
}

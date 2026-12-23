import Foundation

/// A mancha de cada dedo sobre a grade do sensor. Encostar dá uma brasa; pressionar achata o dedo no vidro,
/// e a mancha cresce e esquenta.
public struct Heat {
    public struct Finger: Equatable {
        public var position: Point
        public var radiusX, radiusY, angle: Double
        public var pressed = false
        var presence = 0.0
        var force = 0.0

        public init(_ position: Point, radiusX: Double = 6.2, radiusY: Double = 7.4, angle: Double = 0) {
            self.position = position
            self.radiusX = radiusX
            self.radiusY = radiusY
            self.angle = angle
        }
    }

    struct Ripple { let center: Point; let power: Double; var age = 0.0 }

    public private(set) var fingers: [Int: Finger] = [:]
    var ripples: [Ripple] = []
    private var field = [Double](repeating: 0, count: Pad.columns * Pad.rows)

    public init() {}

    /// O dedo que continua na tela mantém o quanto já tinha aparecido e pressionado.
    public mutating func setFingers(_ new: [Int: Finger]) {
        fingers = new.reduce(into: [:]) { result, item in
            var finger = item.value
            if let old = fingers[item.key] { (finger.pressed, finger.presence, finger.force) = (old.pressed, old.presence, old.force) }
            result[item.key] = finger
        }
    }
    public mutating func press(_ id: Int?, _ down: Bool) {
        for key in fingers.keys { fingers[key]?.pressed = down && key == id }
    }

    private func fingerHeat(_ p: Point) -> Double {
        fingers.values.reduce(0) { most, finger in
            let dx = p.x - finger.position.x, dy = p.y - finger.position.y, wide = mix(1, 1.26, finger.force)
            let u = (dx * cos(finger.angle) + dy * sin(finger.angle)) / finger.radiusX / wide
            let v = (dy * cos(finger.angle) - dx * sin(finger.angle)) / finger.radiusY / wide
            return max(most, finger.presence * mix(0.62, 1.2, finger.force) * exp(-(u * u + v * v) * 0.9))
        }
    }

    public func at(column: Int, row: Int) -> Double { field[row * Pad.columns + column] }

    public func at(_ p: Point) -> Double {
        let cx = (p.x / Pad.width * Double(Pad.columns) - 0.5).clamped(0, Double(Pad.columns) - 1.001)
        let cy = (p.y / Pad.height * Double(Pad.rows) - 0.5).clamped(0, Double(Pad.rows) - 1.001)
        let i = Int(cx), j = Int(cy), fx = cx - Double(i), fy = cy - Double(j)
        let left = mix(mix(at(column: i, row: j), at(column: i + 1, row: j), fx), mix(at(column: i, row: j + 1), at(column: i + 1, row: j + 1), fx), fy)
        return max(fingerHeat(p), left)
    }

    /// A onda que cada vibração espalha pelo trackpad.
    public func ripple(_ p: Point) -> Double {
        ripples.reduce(0) { sum, ripple in
            let front = p.distance(to: ripple.center) - ripple.age * 150
            return sum + ripple.power * exp(-front * front / 26) * exp(-ripple.age * 5.5)
        }
    }

    mutating func step(_ elapsed: Double) -> Bool {
        let keep = exp(-elapsed / 0.34)
        var peak = 0.0
        for key in fingers.keys {
            fingers[key]!.presence = min(1, fingers[key]!.presence + elapsed * 14)
            fingers[key]!.force += ((fingers[key]!.pressed ? 1 : 0) - fingers[key]!.force) * (1 - exp(-elapsed / 0.04))
        }
        for row in 0..<Pad.rows {
            for column in 0..<Pad.columns {
                let i = row * Pad.columns + column
                field[i] = max(field[i] * keep, fingerHeat(Pad.center(column: column, row: row)))
                peak = max(peak, field[i])
            }
        }
        for i in ripples.indices { ripples[i].age += elapsed }
        ripples.removeAll { $0.age > 0.9 }
        return peak > 0.012 || !ripples.isEmpty || !fingers.isEmpty
    }
}

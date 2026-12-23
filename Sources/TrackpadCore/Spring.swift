import Foundation

public nonisolated struct Spring: Sendable {
    public var value: Double
    public var target: Double
    var speed = 0.0
    let stiffness, damping: Double

    public init(_ value: Double, _ stiffness: Double, _ damping: Double) {
        self.value = value
        target = value
        self.stiffness = stiffness
        self.damping = damping
    }

    public mutating func jump(to value: Double) { (self.value, target, speed) = (value, value, 0) }

    /// Devolve `false` quando já assentou.
    mutating func step(_ elapsed: Double, calm: Bool) -> Bool {
        if calm { jump(to: target) }
        var left = elapsed
        while left > 0 {
            let slice = min(left, 0.004)
            speed += (stiffness * (target - value) - damping * speed) * slice
            value += speed * slice
            left -= slice
        }
        guard abs(target - value) < 0.0004 * (1 + abs(target)), abs(speed) < 0.01 else { return true }
        jump(to: target)
        return false
    }
}

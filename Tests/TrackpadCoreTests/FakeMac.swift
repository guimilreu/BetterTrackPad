import Foundation
@testable import TrackpadCore

/// Um Mac de mentira: guarda o que foi pedido, sem mexer em nada.
final class FakeMac: GestureHost {
    let engine = GestureEngine()
    lazy var tracker = TouchTracker(engine: engine)
    var config = Config()
    var key = Config.browsers
    var levels: [Action.ID: Double] = [.volume: 0.5, .brightness: 0.8]
    var moved = 0.0
    var ran: [Action.ID] = []
    var chosen: [Int] = []
    var placed: [Region] = []
    var changes = 0
    var items: Int? = 5
    var time = 10.0
    var finger = Point(0, 0)
    /// Desligado, os quadros só passam pelo motor: animar cada um deixaria os testes longos lentos.
    var animates = true

    var zones: [Zone] { config.zones(for: key) }
    func level(of action: Action) -> Double? { levels[action.id] }
    func setLevel(_ value: Double, of action: Action) { levels[action.id] = value; changes += 1 }
    func moveLevel(by step: Double, of action: Action) { moved += step; changes += 1 }
    func itemCount(of action: Action) -> Int? { items }
    func choose(_ index: Int, of action: Action) { chosen.append(index); changes += 1 }
    func run(_ action: Action) { ran.append(action.id); changes += 1 }
    func placeWindow(in region: Region) { placed.append(region); changes += 1 }
    func tick(_ strength: Double) {}

    init() { engine.host = self }

    var volume: Double { levels[.volume]! }

    /// Quadros a 125 por segundo, como os do sensor.
    func rest(_ seconds: Double) {
        var left = seconds
        while left > 0 { time += 0.008; left -= 0.008; frame([finger]) }
    }
    func down(_ x: Double, _ y: Double, rest seconds: Double = 0.3) {
        finger = Point(x, y)
        frame([finger])
        rest(seconds)
    }
    func slide(_ x: Double, _ y: Double, steps: Int = 20) {
        let from = finger
        for i in 1...steps {
            finger = Point(mix(from.x, x, Double(i) / Double(steps)), mix(from.y, y, Double(i) / Double(steps)))
            time += 0.008
            frame([finger])
        }
    }
    func up() { time += 0.008; frame([]) }
    func frame(_ points: [Point], major: Double = 9, typing: Bool = false) {
        tracker.frame(points.enumerated().map { Contact(id: $0.offset, position: $0.element, major: major) }, at: time, typing: typing)
        if animates { _ = engine.stage.step(0.008) }
    }
    @discardableResult func press() -> Bool { tracker.press(at: time) }
    func release() { tracker.release() }
    func click() { press(); release() }
}

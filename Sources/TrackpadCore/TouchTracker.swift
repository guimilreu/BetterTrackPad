import Foundation

/// Um dedo no sensor, já na escala do trackpad de referência.
public nonisolated struct Contact: Equatable, Sendable {
    public var id: Int
    public var position: Point
    /// Eixos da mancha, em milímetros.
    public var major, minor, angle: Double

    public init(id: Int, position: Point, major: Double = 9, minor: Double = 7.5, angle: Double = 0) {
        self.id = id
        self.position = position
        self.major = major
        self.minor = minor
        self.angle = angle
    }
}

/// Transforma os quadros do sensor em toques: escolhe o dedo que vale e descarta a palma.
public final class TouchTracker {
    private let engine: GestureEngine
    private var finger: Int?
    private var before = 0
    private var ignoresClicksUntil = -1.0

    public init(engine: GestureEngine) { self.engine = engine }

    public func frame(_ contacts: [Contact], at time: Double, typing: Bool = false) {
        engine.stage.heat.setFingers(contacts.reduce(into: [:]) {
            $0[$1.id] = Heat.Finger($1.position, radiusX: ($1.major * 0.72).clamped(4, 15), radiusY: ($1.minor * 0.72).clamped(4, 15), angle: $1.angle)
        })
        defer { before = contacts.count }
        let limit = engine.host?.config.palm.limit ?? .infinity
        guard let finger else {
            // Só vale o primeiro dedo a encostar no trackpad vazio.
            guard before == 0, let first = contacts.first else { return }
            self.finger = first.id
            engine.touchDown(first.position, at: time, quiet: contacts.count > 1 || first.major > limit || typing)
            return
        }
        guard let mine = contacts.first(where: { $0.id == finger }) else {
            // Com o toque para clicar ligado, o macOS manda um clique depois de o dedo levantar.
            // Se havia um controle na tela, ele não vale.
            if engine.isShowing { ignoresClicksUntil = time + 0.38 }
            lift()
            return
        }
        // Com um dedo só de novo, a janela volta a seguir um dedo só.
        engine.otherFinger = nil
        if let other = contacts.first(where: { $0.id != finger }) { engine.secondFinger(other.position) }
        // A palma chega pela beirada: a mancha começa do tamanho de um dedo e só depois cresce.
        if mine.major > limit { engine.dismiss() }
        engine.touchMove(mine.position, at: time)
    }

    public func lift() {
        finger = nil
        engine.touchUp()
    }

    /// Devolve `true` quando o clique foi de um controle e não deve chegar aos apps.
    @discardableResult public func press(at time: Double) -> Bool {
        engine.stage.heat.press(finger, true)
        if finger == nil { return time < ignoresClicksUntil }
        return engine.press()
    }

    public func release() {
        engine.stage.heat.press(finger, false)
        engine.release()
    }
}

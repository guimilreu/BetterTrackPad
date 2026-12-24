import Foundation

/// Um pedaço da tela, de 0 a 1, com a origem em cima à esquerda.
public nonisolated struct UnitRect: Hashable, Sendable {
    public var x, y, width, height: Double
    public init(_ x: Double, _ y: Double, _ width: Double, _ height: Double) {
        (self.x, self.y, self.width, self.height) = (x, y, width, height)
    }
    public static let whole = UnitRect(0, 0, 1, 1)
}

/// Para onde a janela vai.
public nonisolated struct Region: Hashable, Sendable {
    public let name: String
    public let frame: UnitRect

    @MainActor private static var grid: [Region] {
        [
            Region(say("Top left corner", "Canto de cima, à esquerda", "Esquina superior izquierda"), 0, 0, 0.5, 0.5),
            Region(say("Top half", "Metade de cima", "Mitad superior"), 0, 0, 1, 0.5),
            Region(say("Top right corner", "Canto de cima, à direita", "Esquina superior derecha"), 0.5, 0, 0.5, 0.5),
            Region(say("Left half", "Metade esquerda", "Mitad izquierda"), 0, 0, 0.5, 1),
            Region(say("Full screen", "Tela inteira", "Pantalla completa"), 0, 0, 1, 1),
            Region(say("Right half", "Metade direita", "Mitad derecha"), 0.5, 0, 0.5, 1),
            Region(say("Bottom left corner", "Canto de baixo, à esquerda", "Esquina inferior izquierda"), 0, 0.5, 0.5, 0.5),
            Region(say("Bottom half", "Metade de baixo", "Mitad inferior"), 0, 0.5, 1, 0.5),
            Region(say("Bottom right corner", "Canto de baixo, à direita", "Esquina inferior derecha"), 0.5, 0.5, 0.5, 0.5)
        ]
    }

    private init(_ name: String, _ x: Double, _ y: Double, _ width: Double, _ height: Double) {
        self.name = name
        frame = UnitRect(x, y, width, height)
    }

    @MainActor static func under(_ p: Point, other: Point?, zone: Zone) -> Region? {
        if let other {
            // Dois dedos: a janela ocupa o espaço entre eles, presa a uma grade de 12 × 8.
            func snap(_ value: Double, _ count: Double) -> Double { (value * count).rounded() / count }
            let x0 = snap(min(p.x, other.x) / Pad.width, 12), x1 = snap(max(p.x, other.x) / Pad.width, 12)
            let y0 = snap(min(p.y, other.y) / Pad.height, 8), y1 = snap(max(p.y, other.y) / Pad.height, 8)
            if x1 - x0 >= 0.16, y1 - y0 >= 0.2 { return Region(say("Between your fingers", "Entre os seus dedos", "Entre tus dedos"), x0, y0, x1 - x0, y1 - y0) }
        }
        if zone.contains(p, slack: 2) || p.distance(to: zone.center) < 13 { return nil }
        let column = p.x < 42 ? 0 : p.x > 80 ? 2 : 1, row = p.y < 25 ? 0 : p.y > 49 ? 2 : 1
        return grid[row * 3 + column]
    }
}

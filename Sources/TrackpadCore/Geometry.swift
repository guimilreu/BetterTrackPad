import Foundation

/// Tudo é medido em milímetros sobre um trackpad de referência, o do MacBook Air de 13".
/// Em outros tamanhos a posição do dedo é convertida para esta escala, então a mesma montagem serve em todos.
public nonisolated enum Pad {
    public static let width = 122.0
    public static let height = 74.0
    /// O sensor tem 26 colunas por 18 linhas de eletrodos. A linguagem visual inteira usa essa grade.
    public static let columns = 26
    public static let rows = 18

    public static func center(column: Int, row: Int) -> Point {
        Point((Double(column) + 0.5) / Double(columns) * width, (Double(row) + 0.5) / Double(rows) * height)
    }
}

public nonisolated struct Point: Hashable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    public func distance(to other: Point) -> Double { hypot(x - other.x, y - other.y) }
    public var clampedToPad: Point { Point(x.clamped(0, Pad.width), y.clamped(0, Pad.height)) }
}

public nonisolated enum Side: String, Codable, CaseIterable, Sendable {
    case left, right, top, bottom, topLeft, topRight, bottomLeft, bottomRight, free

    public static let corners: [Side] = [.topLeft, .topRight, .bottomLeft, .bottomRight]
    public var isCorner: Bool { Side.corners.contains(self) }
    public var isEdge: Bool { !isCorner && self != .free }
    /// Só para bordas: a faixa corre de cima para baixo.
    public var isVertical: Bool { self == .left || self == .right }
    public var isRight: Bool { self == .right || self == .topRight || self == .bottomRight }
    public var isBottom: Bool { self == .bottom || self == .bottomLeft || self == .bottomRight }

    @MainActor public var name: String {
        switch self {
        case .left: say("Left edge", "Borda esquerda", "Borde izquierdo")
        case .right: say("Right edge", "Borda direita", "Borde derecho")
        case .top: say("Top edge", "Borda de cima", "Borde superior")
        case .bottom: say("Bottom edge", "Borda de baixo", "Borde inferior")
        case .topLeft: say("Top left corner", "Canto de cima, à esquerda", "Esquina superior izquierda")
        case .topRight: say("Top right corner", "Canto de cima, à direita", "Esquina superior derecha")
        case .bottomLeft: say("Bottom left corner", "Canto de baixo, à esquerda", "Esquina inferior izquierda")
        case .bottomRight: say("Bottom right corner", "Canto de baixo, à direita", "Esquina inferior derecha")
        case .free: say("Middle", "Meio", "Centro")
        }
    }
}

public nonisolated extension Double {
    func clamped(_ low: Double = 0, _ high: Double = 1) -> Double { Swift.min(high, Swift.max(low, self)) }
}

public nonisolated func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

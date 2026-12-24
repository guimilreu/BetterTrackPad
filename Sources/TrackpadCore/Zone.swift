import Foundation

/// Um controle no trackpad: o que ele faz e onde fica.
public nonisolated struct Zone: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var action: Action
    public var side: Side
    public var x, y, width, height: Double
    /// Só o leque usa: os atalhos, do que fica deitado ao que fica em pé.
    public var items: [Action]

    public init(id: UUID = UUID(), _ action: Action, side: Side, x: Double, y: Double, width: Double, height: Double, items: [Action] = []) {
        self.id = id
        self.action = action
        self.side = side
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.items = items
    }

    public static let edgeThickness = 10.0
    public static let cornerSize = (width: 16.0, height: 12.0)
    public static let fanItems: [Action] = [Action(.missionControl), Action(.focus), Action(.darkMode), Action(.showDesktop)]

    public static func strip(_ action: Action, _ side: Side, from start: Double, length: Double) -> Zone {
        let thick = edgeThickness
        return side.isVertical
            ? Zone(action, side: side, x: side == .right ? Pad.width - thick : 0, y: start, width: thick, height: length)
            : Zone(action, side: side, x: start, y: side == .bottom ? Pad.height - thick : 0, width: length, height: thick)
    }

    public static func corner(_ action: Action, _ side: Side) -> Zone {
        Zone(
            action, side: side,
            x: side.isRight ? Pad.width - cornerSize.width : 0, y: side.isBottom ? Pad.height - cornerSize.height : 0,
            width: cornerSize.width, height: cornerSize.height,
            items: action.id == .fan ? fanItems : []
        )
    }

    public var kind: Kind { action.kind }
    public var center: Point { Point(x + width / 2, y + height / 2) }

    /// O trecho que a faixa ocupa ao longo da borda.
    public var span: ClosedRange<Double> {
        get { side.isVertical ? y...(y + height) : x...(x + width) }
        set {
            if side.isVertical { (y, height) = (newValue.lowerBound, newValue.length) } else { (x, width) = (newValue.lowerBound, newValue.length) }
        }
    }

    public func contains(_ p: Point, slack: Double = 0) -> Bool {
        if side == .free { return p.distance(to: center) <= width / 2 + slack }
        return p.x >= x - slack && p.x <= x + width + slack && p.y >= y - slack && p.y <= y + height + slack
    }

    /// Posição do dedo ao longo da faixa, de 0 a 1. Nas bordas em pé, 1 fica em cima.
    public func along(_ p: Point) -> Double {
        (side.isVertical ? 1 - (p.y - y) / height : (p.x - x) / width).clamped()
    }

    /// O centro do dedo não alcança a ponta da faixa: o curso termina 2,5 mm antes dela e segue valendo além.
    public func travel(_ p: Point) -> Double {
        ((side.isVertical ? y + height - p.y : p.x - x) - 2.5) / ((side.isVertical ? height : width) - 5)
    }

    /// Quanto o dedo se afastou da faixa para dentro do trackpad.
    public func inward(_ p: Point) -> Double {
        switch side {
        case .left: p.x - x - width
        case .right: x - p.x
        case .top: p.y - y - height
        case .bottom: y - p.y
        default: 0
        }
    }

    @MainActor public var place: String {
        switch side {
        case .free: "\(side.name), \(Int(width.rounded())) mm"
        case _ where side.isEdge: "\(side.name), \(Int(span.length.rounded())) mm"
        default: side.name
        }
    }
}

public nonisolated extension ClosedRange where Bound == Double {
    var length: Double { upperBound - lowerBound }
    var middle: Double { (lowerBound + upperBound) / 2 }
}

nonisolated extension Zone: Codable {
    private enum Key: String, CodingKey { case id, action, side, x, y, width, height, items }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        self.init(
            id: try box.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            try box.decode(Action.self, forKey: .action), side: try box.decode(Side.self, forKey: .side),
            x: try box.decode(Double.self, forKey: .x), y: try box.decode(Double.self, forKey: .y),
            width: try box.decode(Double.self, forKey: .width), height: try box.decode(Double.self, forKey: .height),
            items: try box.decodeIfPresent([Action].self, forKey: .items) ?? []
        )
        // Um arquivo editado à mão não pode derrubar o app nem criar um controle impossível de tocar.
        guard width >= 4, height >= 4, x >= -1, y >= -1, x + width <= Pad.width + 1, y + height <= Pad.height + 1 else {
            throw DecodingError.dataCorruptedError(forKey: .x, in: box, debugDescription: "controle fora do trackpad")
        }
        guard kind != .fan || (1...6).contains(items.count) else {
            throw DecodingError.dataCorruptedError(forKey: .items, in: box, debugDescription: "leque sem atalhos")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: Key.self)
        try box.encode(id, forKey: .id)
        try box.encode(action, forKey: .action)
        try box.encode(side, forKey: .side)
        try box.encode(x, forKey: .x)
        try box.encode(y, forKey: .y)
        try box.encode(width, forKey: .width)
        try box.encode(height, forKey: .height)
        if !items.isEmpty { try box.encode(items, forKey: .items) }
    }
}

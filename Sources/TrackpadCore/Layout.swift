import Foundation

/// As contas da montagem: o lugar decide o formato, e o vizinho abre espaço.
public nonisolated enum Layout {
    static let gap = 2.0

    static func least(_ kind: Kind) -> Double {
        switch kind {
        case .level: 14
        case .pick: 44
        default: 10
        }
    }

    /// Onde um controle deste tipo encaixa quando solto em `p`.
    public static func slot(for kind: Kind, at p: Point) -> Side {
        let nearX = min(p.x, Pad.width - p.x), nearY = min(p.y, Pad.height - p.y)
        let up = p.y < Pad.height / 2, west = p.x < Pad.width / 2
        let corner: Side = up ? (west ? .topLeft : .topRight) : (west ? .bottomLeft : .bottomRight)
        switch kind {
        case .pick: return up ? .top : .bottom
        case .fan, .window: return corner
        case .button where nearX < 21 && nearY < 17: return corner
        default: break
        }
        if min(nearX, nearY) < 15 { return nearX < nearY ? (west ? .left : .right) : (up ? .top : .bottom) }
        return .free
    }

    /// O trecho da borda que os cantos deixam livre. As bordas deitadas param antes das laterais, então nunca se cruzam.
    static func room(_ zones: [Zone], _ side: Side) -> ClosedRange<Double> {
        func has(_ corner: Side) -> Bool { zones.contains { $0.side == corner } }
        switch side {
        case .left: return (has(.topLeft) ? 14 : 1)...(has(.bottomLeft) ? 60 : 73)
        case .right: return (has(.topRight) ? 14 : 1)...(has(.bottomRight) ? 60 : 73)
        case .top: return (has(.topLeft) ? 18 : 11)...(has(.topRight) ? 104 : 111)
        default: return (has(.bottomLeft) ? 18 : 11)...(has(.bottomRight) ? 104 : 111)
        }
    }

    static func freeSpot(_ others: [Zone], size: Double, near p: Point) -> Point? {
        for radius in stride(from: 0.0, to: 110, by: 2) {
            for turn in 0..<(radius == 0 ? 1 : 24) {
                let angle = Double(turn) * .pi / 12
                let x = (p.x - size / 2 + cos(angle) * radius).clamped(11, 111 - size)
                let y = (p.y - size / 2 + sin(angle) * radius).clamped(13, 61 - size)
                let center = Point(x + size / 2, y + size / 2)
                if others.allSatisfy({ center.distance(to: $0.center) >= (size + $0.width) / 2 + 1.5 }) { return Point(x, y) }
            }
        }
        return nil
    }

    /// A montagem como ficaria com `zone` solta em `p`. Não altera a original, então serve também de prévia.
    /// `zone` pode ser um controle novo ou um que já está em `zones`.
    public static func arrange(_ zones: [Zone], _ zone: Zone, at p: Point) -> [Zone] {
        let kind = zone.kind, side = slot(for: kind, at: p)
        let current = zones.contains { $0.id == zone.id } ? zone.side : nil
        var rest = zones.filter { $0.id != zone.id }
        func made(_ z: Zone) -> Zone {
            var z = z
            z.id = zone.id
            if !zone.items.isEmpty { z.items = zone.items }
            return z
        }

        if side.isCorner {
            if let taken = rest.firstIndex(where: { $0.side == side }) {
                if let current, current.isCorner {
                    let swapped = Zone.corner(rest[taken].action, current)
                    (rest[taken].side, rest[taken].x, rest[taken].y) = (current, swapped.x, swapped.y)
                } else {
                    rest.remove(at: taken)
                }
            }
            let all = rest + [made(.corner(zone.action, side))]
            return all.compactMap { z in
                guard z.side.isEdge else { return z }
                let free = room(all, z.side), from = max(z.span.lowerBound, free.lowerBound), to = min(z.span.upperBound, free.upperBound)
                guard to - from >= least(z.kind) else { return nil }
                var z = z
                z.span = from...to
                return z
            }
        }

        if side == .free {
            let size = current == .free ? zone.width : kind == .button ? 18 : 28
            guard let spot = freeSpot(rest.filter { $0.side == .free }, size: size, near: p) else { return zones }
            return rest + [made(Zone(zone.action, side: .free, x: spot.x, y: spot.y, width: size, height: size))]
        }

        let minimum = least(kind), free = room(rest, side)
        let at = (side.isVertical ? p.y : p.x).clamped(free.lowerBound, free.upperBound)
        let mates = rest.indices.filter { rest[$0].side == side }
        let want = current == side ? zone.span.length : kind == .button ? 16 : side.isVertical ? 46 : 78
        var from = free.lowerBound, to = free.upperBound
        var under = mates.first { rest[$0].span.contains(at) }
        if under == nil {
            for mate in mates {
                let span = rest[mate].span
                if span.upperBound <= at { from = max(from, span.upperBound + gap) } else { to = min(to, span.lowerBound - gap) }
            }
            if to - from < minimum { under = mates.min { abs(rest[$0].span.middle - at) < abs(rest[$1].span.middle - at) } }
        }
        if let under {
            let span = rest[under].span, whole = span.length - gap
            let give = min(want, whole - least(rest[under].kind), max(minimum, whole / 2))
            if give < minimum {
                rest.remove(at: under)
                (from, to) = (span.lowerBound, span.upperBound)
                if to - from < minimum { return zones }
            } else if at < span.middle {
                rest[under].span = (span.lowerBound + give + gap)...span.upperBound
                (from, to) = (span.lowerBound, span.lowerBound + give)
            } else {
                rest[under].span = span.lowerBound...(span.upperBound - give - gap)
                (from, to) = (span.upperBound - give, span.upperBound)
            }
        }
        let length = min(want, to - from), start = (at - length / 2).clamped(from, to - length)
        return rest + [made(.strip(zone.action, side, from: start, length: length))]
    }

    public enum Grip: Sendable { case start, end }

    /// Estica ou encolhe um controle puxando uma das pontas até `p`.
    public static func resize(_ zones: [Zone], _ id: UUID, _ grip: Grip, to p: Point) -> [Zone] {
        guard let index = zones.firstIndex(where: { $0.id == id }) else { return zones }
        var result = zones, zone = zones[index]
        let others = zones.filter { $0.id != id && $0.side == zone.side }
        if zone.side == .free {
            let size = max(p.x - zone.x, p.y - zone.y).clamped(14, min(44, 111 - zone.x, 61 - zone.y))
            let center = Point(zone.x + size / 2, zone.y + size / 2)
            guard others.allSatisfy({ center.distance(to: $0.center) >= (size + $0.width) / 2 + 1 }) else { return zones }
            (zone.width, zone.height) = (size, size)
        } else if zone.side.isEdge {
            let free = room(zones, zone.side), at = zone.side.isVertical ? p.y : p.x, minimum = least(zone.kind)
            var low = free.lowerBound, high = free.upperBound, span = zone.span
            for other in others.map(\.span) {
                if other.upperBound <= span.lowerBound { low = max(low, other.upperBound + gap) } else { high = min(high, other.lowerBound - gap) }
            }
            span = grip == .start
                ? at.clamped(low, span.upperBound - minimum)...span.upperBound
                : span.lowerBound...at.clamped(span.lowerBound + minimum, high)
            zone.span = span
        }
        result[index] = zone
        return result
    }

    /// Acrescenta um controle no primeiro lugar bom que estiver vago.
    public static func add(_ action: Action, to zones: [Zone]) -> [Zone] {
        let choices: [Side] = switch action.kind {
        case .level: [.right, .left, .free]
        case .pick: [.bottom, .top]
        case .button: [.topRight, .topLeft, .bottomRight, .bottomLeft, .free]
        case .fan: [.bottomLeft, .bottomRight, .topLeft, .topRight]
        case .window: [.bottomRight, .bottomLeft, .topRight, .topLeft]
        }
        let side = choices.first { side in side == .free || !zones.contains { $0.side == side } } ?? choices[0]
        return arrange(zones, fresh(action), at: spot(side))
    }

    public static func fresh(_ action: Action) -> Zone {
        Zone(action, side: .free, x: 0, y: 0, width: 18, height: 18, items: action.id == .fan ? Zone.fanItems : [])
    }

    static func spot(_ side: Side) -> Point {
        switch side {
        case .topLeft: Point(6, 5)
        case .topRight: Point(116, 5)
        case .bottomLeft: Point(6, 69)
        case .bottomRight: Point(116, 69)
        case .left: Point(4, 37)
        case .right: Point(118, 37)
        case .top: Point(61, 4)
        case .bottom: Point(61, 70)
        case .free: Point(61, 37)
        }
    }
}

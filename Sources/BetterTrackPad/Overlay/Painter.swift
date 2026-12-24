import AppKit
import TrackpadCore

/// O que o desenho precisa saber do Mac.
protocol Scenery: AnyObject {
    var zones: [Zone] { get }
    func text(for action: Action, value: Double, fine: Double) -> String
    func symbol(for action: Action) -> String
    /// O preenchimento de um nível no mapa.
    func mapLevel(of action: Action) -> Double?
    func items(of action: Action) -> [PickItem]
    /// Por que não há o que ajustar ou escolher agora.
    func absence(of action: Action) -> String
}

struct PickItem {
    let title: String
    var icon: (key: String, image: NSImage)?
}

/// Desenha os controles tocados. Encostar é um anel vazio e pontos em brasa; pressionar enche o anel e esquenta.
struct Painter {
    var canvas: Canvas
    let stage: Stage
    unowned let scenery: any Scenery

    private var U: Double { canvas.unit }
    private var W: Double { canvas.width }
    private var H: Double { canvas.height }

    static func paint(_ stage: Stage, focus: Zone?, hint: String?, scenery: any Scenery, on canvas: Canvas) -> Canvas {
        var painter = Painter(canvas: canvas, stage: stage, scenery: scenery)
        for presence in stage.presences where presence.open.value > 0.005 { painter.draw(presence) }
        painter.map(focus: focus, hint: hint)
        return painter.canvas
    }

    private mutating func draw(_ me: Presence) {
        if me.missing, me.zone.kind == .level { button(me); return }
        switch me.zone.kind {
        case .level: me.zone.side == .free ? disc(me) : strip(me)
        case .button: button(me)
        case .fan: fan(me)
        case .pick: shelf(me)
        case .window: window(me)
        }
    }

    // MARK: Medidas

    private func toScreen(_ p: Point) -> (x: Double, y: Double) { (p.x / Pad.width * W, p.y / Pad.height * H) }

    /// Coordenadas de borda: `s` corre ao longo dela, `n` entra na tela.
    private func at(_ side: Side, _ s: Double, _ n: Double) -> (x: Double, y: Double) {
        switch side {
        case .left: (n, s)
        case .right: (W - n, s)
        case .top: (s, n)
        default: (s, H - n)
        }
    }
    private mutating func edgeBlob(_ side: Side, _ s0: Double, _ s1: Double, _ n0: Double, _ n1: Double, radius: Double, melt: Double = 26) {
        let a = at(side, s0, n0), b = at(side, s1, n1)
        canvas.blob(from: min(a.x, b.x), min(a.y, b.y), to: max(a.x, b.x), max(a.y, b.y), radius: radius, melt: melt)
    }
    private func range(_ zone: Zone) -> ClosedRange<Double> {
        let scale = zone.side.isVertical ? H / Pad.height : W / Pad.width
        return (zone.span.lowerBound * scale)...(zone.span.upperBound * scale)
    }

    private mutating func heatDot(_ x: Double, _ y: Double, _ radius: Double, heat: Double, cold: Double, alpha: Double = 1) {
        canvas.dot(x, y, radius, heat > 0.07 ? .heat(heat) : .ice, alpha: (heat > 0.07 ? 1 : cold) * alpha)
    }

    /// A tecla de cada controle: um anel enquanto o dedo só encosta, cheia quando ele pressiona.
    private mutating func keycap(_ symbol: String, _ x: Double, _ y: Double, radius: Double, size: Double, press: Double, show: Double) {
        guard show > 0.02 else { return }
        let on = press.clamped()
        canvas.rect(x, y, radius, radius, radius: radius, stroke: 1.6 * U, .ice, alpha: show * 0.46 * (1 - on))
        canvas.dot(x, y, radius * mix(0.6, 1.06, press), .hot, alpha: show * on)
        canvas.symbol(symbol, x, y, size, on > 0.5 ? .onHot : .ice, alpha: show)
    }

    // MARK: Nível

    private func isLit(_ t: Double, _ me: Presence) -> Bool {
        if me.zone.action.id.isRelative { return t >= min(0.5, 0.5 + me.value) - 0.02 && t <= max(0.5, 0.5 + me.value) + 0.02 }
        return me.value > 0 && t <= me.value + 0.001
    }

    private mutating func disc(_ me: Presence) {
        let zone = me.zone, open = max(0, me.open.value), press = max(0, me.press.value), c = toScreen(zone.center), radius = (66 + 8 * press) * U * open
        canvas.blob(c.x, c.y, radius, radius, radius: radius)
        for i in 0..<28 {
            let t = Double(i) / 27, angle = (135 + 270 * t) * .pi / 180
            let heat = stage.heat.at(Point(zone.center.x + cos(angle) * zone.width * 0.38, zone.center.y + sin(angle) * zone.height * 0.38)), lit = isLit(t, me)
            heatDot(c.x + cos(angle) * radius * 0.82, c.y + sin(angle) * radius * 0.82, ((lit ? 3.1 : 1.7) + heat * 2.6) * U * open, heat: heat, cold: lit ? 1 : 0.34, alpha: open)
        }
        keycap(scenery.symbol(for: zone.action), c.x, c.y - 16 * U, radius: 17 * U, size: 20 * U, press: press, show: open)
        canvas.text(scenery.text(for: zone.action, value: me.value, fine: me.fine), c.x, c.y + 19 * U, 20 * U, alpha: open)
    }

    private mutating func strip(_ me: Presence) {
        let zone = me.zone, side = zone.side, vertical = side.isVertical, span = range(zone)
        let open = max(0, me.open.value), press = max(0, me.press.value), text = scenery.text(for: zone.action, value: me.value, fine: me.fine), size = 19 * U
        let bar = ((open - 0.36) / 0.64).clamped(), thick = (31 + 5 * press) * U * bar
        let finger = toScreen(Point(me.x.value, me.y.value)), pull = max(0, me.pull.value) * (vertical ? W / Pad.width : H / Pad.height)
        let s = (vertical ? finger.y : finger.x).clamped(span.lowerBound + 18 * U, max(span.lowerBound + 18 * U, span.upperBound - 18 * U))
        if bar > 0 { edgeBlob(side, span.lowerBound, span.upperBound, -40, thick, radius: 17 * U) }
        let radius = (43 + 7 * press) * U * open, half = vertical ? radius : max(radius, (canvas.widthOf(text, size) / 2 + 20 * U) * open)
        let n = thick * 0.62 + radius * 0.84 + pull, deep = radius * (vertical ? 1 : 0.86)
        edgeBlob(side, s - half, s + half, n - deep, n + deep, radius: radius, melt: 34)
        if pull > 8 {
            let neck = mix(24, 6, (pull / (230 * U)).clamped()) * U
            edgeBlob(side, s - neck, s + neck, thick * 0.4, n, radius: neck, melt: 30)
        }
        let step = 12 * U, rows = max(1, Int((span.length - 14 * U) / step)), lead = (span.length - Double(rows - 1) * step) / 2
        for i in 0..<rows {
            let along = span.lowerBound + lead + Double(i) * step, ratio = (along - span.lowerBound) / span.length, lit = isLit(vertical ? 1 - ratio : ratio, me)
            for j in 0..<2 {
                let across = (Double(j) + 0.5) / 2, near = side == .left || side == .top
                let point = vertical
                    ? Point(zone.x + zone.width * (near ? across : 1 - across), along / H * Pad.height)
                    : Point(along / W * Pad.width, zone.y + zone.height * (near ? across : 1 - across))
                let heat = pull > 30 ? 0 : stage.heat.at(point), p = at(side, along, (11 + Double(j) * 12) * U * bar)
                heatDot(p.x, p.y, ((lit ? 3.2 : 1.6) + heat * 2.3) * U * bar, heat: heat, cold: lit ? 1 : 0.32, alpha: bar)
            }
        }
        let c = at(side, s, n + 3 * U), show = ((open - 0.55) / 0.45).clamped()
        keycap(scenery.symbol(for: zone.action), c.x, c.y - 13 * U, radius: 15 * U, size: 17 * U, press: press, show: show)
        canvas.text(text, c.x, c.y + 17 * U, size, alpha: show)
    }

    // MARK: Botão

    private mutating func button(_ me: Presence) {
        let zone = me.zone, side = zone.side, open = max(0, me.open.value), press = max(0, me.press.value), label = max(0, me.label.value)
        let text = me.missing ? scenery.absence(of: zone.action) : me.nudged ? say("Slide to a spot", "Deslize até o lugar", "Desliza hasta un lugar") : zone.action.name
        let long = (canvas.widthOf(text, 16 * U) + 24 * U) * label, show = ((open - 0.5) * 2).clamped()
        var x, y, toward: Double
        if side.isCorner {
            let right = side.isRight, low = side.isBottom, reach = (56 + 6 * press) * U * open, wide = (66 + 6 * press) * U * open + long
            canvas.blob(from: right ? W - wide : -40, low ? H - reach : -40, to: right ? W + 40 : wide, low ? H + 40 : reach, radius: 28 * U, melt: 40)
            (x, y, toward) = (right ? W - 33 * U : 33 * U, low ? H - 28 * U : 28 * U, right ? -1 : 1)
        } else if side.isEdge {
            let s = range(zone).middle
            if side.isVertical {
                edgeBlob(side, s - 28 * U * open, s + 28 * U * open, -40, 60 * U * open + long, radius: 28 * U, melt: 40)
                (x, y) = at(side, s, 32 * U)
                toward = side == .left ? 1 : -1
            } else {
                edgeBlob(side, s - 32 * U * open - long / 2, s + 32 * U * open + long / 2, -40, 56 * U * open, radius: 28 * U, melt: 40)
                (x, y) = at(side, s, 28 * U)
                (x, toward) = (x - long / 2, 1)
            }
        } else {
            let c = toScreen(zone.center), radius = 34 * U * open
            canvas.blob(c.x, c.y, radius + long / 2, radius, radius: radius)
            (x, y, toward) = (c.x - long / 2, c.y, 1)
        }
        let symbol = scenery.symbol(for: zone.action)
        if zone.kind == .button { keycap(symbol, x, y, radius: 19 * U, size: 22 * U, press: press, show: show) } else { canvas.symbol(symbol, x, y, 25 * U, .ice, alpha: show) }
        canvas.text(text, x + toward * 28 * U, y, 16 * U, alpha: ((label - 0.45) * 2).clamped() * show, align: toward > 0 ? .left : .right)
    }

    // MARK: Leque

    private mutating func fan(_ me: Presence) {
        let side = me.zone.side, items = me.zone.items, open = max(0, me.open.value), press = max(0, me.press.value), radius = (190 + 8 * press) * U * open
        let cx = side.isRight ? W : 0, cy = side.isBottom ? H : 0, sx = side.isRight ? -1.0 : 1, sy = side.isBottom ? -1.0 : 1
        canvas.blob(cx, cy, radius, radius, radius: radius, melt: 40)
        let show = ((open - 0.5) * 2).clamped()
        let icons = items.indices.map { i -> (x: Double, y: Double) in
            let angle = (Double(i) + 0.5) / Double(items.count) * .pi / 2
            return (cx + sx * cos(angle) * 134 * U, cy + sy * sin(angle) * 134 * U)
        }
        for r in stride(from: 26 * U, to: radius - 10 * U, by: 13 * U) {
            let count = max(2, Int((r * .pi / 2 / (13 * U)).rounded()))
            for i in 0..<count {
                let angle = (Double(i) + 0.5) / Double(count) * .pi / 2, x = cx + sx * cos(angle) * r, y = cy + sy * sin(angle) * r
                if icons.contains(where: { hypot(x - $0.x, y - $0.y) < 23 * U }) { continue }
                let heat = stage.heat.at(Point(x / W * Pad.width, y / H * Pad.height))
                heatDot(x, y, (1.4 + heat * 3.4) * U, heat: heat, cold: 0.22, alpha: show)
            }
        }
        if me.index != nil || me.nudged {
            let angle = me.index == nil ? .pi / 4 : me.pick.value, reach = 216 * U * open, x = cx + sx * cos(angle) * reach, y = cy + sy * sin(angle) * reach
            let text = me.index.map { items[$0].name } ?? say("Slide to a shortcut", "Deslize até um atalho", "Desliza hasta un atajo"), long = canvas.widthOf(text, 17 * U) + 44 * U
            canvas.blob(from: sx > 0 ? x - 26 * U : x - long, y - 25 * U, to: sx > 0 ? x + long : x + 26 * U, y + 25 * U, radius: 25 * U, melt: 30)
            canvas.text(text, x + sx * 8 * U, y, 17 * U, alpha: show, align: sx > 0 ? .left : .right)
        }
        for (i, item) in items.enumerated() {
            let symbol = scenery.symbol(for: item)
            if i == me.index { keycap(symbol, icons[i].x, icons[i].y, radius: 22 * U, size: 25 * U, press: press, show: show) }
            else { canvas.symbol(symbol, icons[i].x, icons[i].y, 24 * U, .ice, alpha: show * (me.index == nil ? 1 : 0.6)) }
        }
    }

    // MARK: Lista

    private mutating func shelf(_ me: Presence) {
        let zone = me.zone, side = zone.side, low = side == .bottom, items = scenery.items(of: zone.action), withIcons = items.contains { $0.icon != nil }
        let open = max(0, me.open.value), press = max(0, me.press.value), full = ((open - 0.36) / 0.64).clamped(), s = me.x.value / Pad.width * W
        let card = (withIcons ? 104 : 158) * U, tall = (withIcons ? 112 : 104) * U, count = Double(items.count)
        let message = me.missing ? scenery.absence(of: zone.action) : nil
        let content = message.map { canvas.widthOf($0, 16 * U) + 40 * U } ?? max(card, card * count), wide = min(content + 36 * U, W - 40), middle = range(zone).middle.clamped(wide / 2 + 20, W - wide / 2 - 20)
        if full > 0 { edgeBlob(side, middle - wide / 2, middle + wide / 2, -40, (tall + 6 * U * press) * full, radius: 26 * U) }
        let radius = 34 * U * open
        edgeBlob(side, s - radius, s + radius, -40, tall * 0.35 * full + radius * 0.5, radius: radius, melt: 34)
        for x in stride(from: middle - wide / 2 + 16 * U, to: middle + wide / 2 - 10 * U, by: 12 * U) {
            let heat = stage.heat.at(Point(x / W * Pad.width, low ? Pad.height - 4 : 4)), p = at(side, x, 12 * U)
            heatDot(p.x, p.y, (1.5 + heat * 3.2) * U * full, heat: heat, cold: 0.3, alpha: full)
        }
        let show = ((full - 0.4) * 1.8).clamped(), center = at(side, middle, (24 * U + tall) / 2 - (1 - full) * 60 * U)
        if let message { canvas.text(message, center.x, center.y, 16 * U, alpha: show); return }
        // Lista maior que a tela: ela corre junto com o dedo, e o que está saindo some aos poucos.
        let hidden = max(0, content - (wide - 36 * U)), start = middle - (wide - 36 * U) / 2 - hidden * zone.along(Point(me.x.value, zone.center.y))
        for (i, item) in items.enumerated() {
            let x = start + (Double(i) + 0.5) * card, margin = min(x - (middle - wide / 2), middle + wide / 2 - x), alpha = show * (margin / (card * 0.6)).clamped()
            guard alpha > 0.02 else { continue }
            let chosen = i == me.index, hot = chosen && press > 0.4, grow = chosen ? 1 + 0.06 * press : 1
            if let icon = item.icon {
                if chosen { canvas.rect(x, center.y - 9 * U, 36 * U * grow, 36 * U * grow, radius: 18 * U, stroke: (hot ? 3.4 : 2) * U, hot ? .hot : .ice, alpha: alpha) }
                canvas.image(icon.image, key: icon.key, x, center.y - 9 * U, (chosen ? 62 : 54) * U * grow, alpha: alpha * (chosen ? 1 : 0.66))
                canvas.paragraph(item.title.count > 15 ? String(item.title.prefix(14)) + "…" : item.title, x, center.y + 38 * U, width: card - 6, 12 * U, alpha: alpha * (chosen ? 1 : 0.66))
            } else {
                let halfWidth = (card / 2 - 6 * U) * grow, halfHeight = 31 * U * grow
                canvas.rect(x, center.y, halfWidth, halfHeight, radius: 13 * U, .ice, alpha: alpha * (chosen ? 0.2 : 0.08))
                if chosen { canvas.rect(x, center.y, halfWidth, halfHeight, radius: 13 * U, stroke: (hot ? 3.4 : 2) * U, hot ? .hot : .ice, alpha: alpha) }
                canvas.paragraph(item.title, x, center.y, width: card - 30 * U, 13 * U, alpha: alpha * (chosen ? 1 : 0.7))
            }
        }
    }

    // MARK: Janela

    private mutating func window(_ me: Presence) {
        if me.region == nil, !me.placed { button(me) }
        guard let rect = me.rect?.map(\.value) else { return }
        // Deixa ver o que está embaixo enquanto a pessoa escolhe.
        canvas.solid = 0.9
        let open = me.open.value.clamped(), x0 = rect[0] * W, y0 = rect[1] * H, x1 = rect[2] * W, y1 = rect[3] * H, out = 40.0
        guard x1 - x0 >= 60, y1 - y0 >= 60 else { return }
        canvas.blob(from: x0 <= 14 ? -out : x0, y0 <= 14 ? -out : y0, to: x1 >= W - 14 ? W + out : x1, y1 >= H - 14 ? H + out : y1, radius: 30, melt: 40)
        let cx = (x0 + x1) / 2, cy = (y0 + y1) / 2
        for row in 0..<Pad.rows {
            for column in 0..<Pad.columns {
                let p = toScreen(Pad.center(column: column, row: row))
                if p.x < x0 + 8 || p.x > x1 - 8 || p.y < y0 + 8 || p.y > y1 - 8 { continue }
                if me.region != nil, abs(p.x - cx) < 134 * U, abs(p.y - cy + 10 * U) < 62 * U { continue }
                let heat = stage.heat.at(column: column, row: row)
                heatDot(p.x, p.y, 2.5 + heat * 9, heat: heat, cold: 0.5, alpha: open)
            }
        }
        guard let name = me.region?.name else { return }
        let k = min(1, (x1 - x0 - 40) / canvas.widthOf(name, 24 * U)) * U
        keycap("macwindow", cx, cy - 40 * k, radius: 21 * k, size: 24 * k, press: me.press.value, show: open)
        canvas.text(name, cx, cy + 4 * k, 24 * k, alpha: open)
        canvas.text(say("Press to snap", "Pressione para encaixar", "Presiona para encajar"), cx, cy + 32 * k, 14 * k, alpha: open * 0.75, weight: .medium, wide: false)
    }

    // MARK: Mapa

    /// O trackpad inteiro sobe da borda de baixo.
    private mutating func map(focus: Zone?, hint: String?) {
        let open = stage.map.value, zones = scenery.zones
        guard open > 0.01 else { return }
        let unit = 4 * U, wide = Pad.width * unit, padding = 24 * U, head = 50 * U, tall = Pad.height * unit + padding + head
        let left = (W - wide) / 2, top = H - tall * open + head, show = ((open - 0.55) * 2.2).clamped()
        canvas.blob(from: left - padding, H - tall * open, to: left + wide + padding, H + 60, radius: 38 * U, melt: 30)
        guard show > 0 else { return }
        func X(_ mm: Double) -> Double { left + mm * unit }
        func Y(_ mm: Double) -> Double { top + mm * unit }
        canvas.rect(X(Pad.width / 2), Y(Pad.height / 2), wide / 2 + 3, Pad.height * unit / 2 + 3, radius: 15 * U, stroke: 1, .ice, alpha: show * 0.16)

        let names = zones.map { zone -> (zone: Zone, x: Double, y: Double, align: Canvas.Alignment, from: Double, to: Double) in
            let c = zone.center, long = canvas.widthOf(zone.action.name, 12.5 * U, weight: .medium, wide: false) / unit
            let (x, y, align): (Double, Double, Canvas.Alignment) = switch zone.side {
            case .left, .topLeft, .bottomLeft: (zone.x + zone.width + 3, c.y, .left)
            case .right, .topRight, .bottomRight: (zone.x - 3, c.y, .right)
            case .bottom: (c.x, zone.y - 5, .center)
            default: (c.x, zone.y + zone.height + 5, .center)
            }
            let start = align == .left ? x : align == .right ? x - long : x - long / 2
            return (zone, x, y, align, start - 1.5, start + long + 1.5)
        }
        let levels = Dictionary(uniqueKeysWithValues: zones.filter { $0.kind == .level && $0.side.isEdge }.compactMap { zone in scenery.mapLevel(of: zone.action).map { (zone.id, $0) } })
        for row in 0..<Pad.rows {
            for column in 0..<Pad.columns {
                let p = Pad.center(column: column, row: row), heat = stage.heat.at(column: column, row: row), zone = zones.first { $0.contains(p) }
                let covered = zone.map { p.distance(to: $0.center) < 4.6 } ?? false || names.contains { p.x > $0.from && p.x < $0.to && abs(p.y - $0.y) < 3 }
                if heat < 0.2, covered { continue }
                var lit = zone == nil ? 0.13 : 0.5, size = zone == nil ? 1.2 : 1.9
                if let zone {
                    if zone.id == focus?.id { (lit, size) = (0.95, 2.5) }
                    if let level = levels[zone.id], zone.along(p) > level { (lit, size) = (lit * 0.45, size * 0.7) }
                }
                heatDot(X(p.x), Y(p.y), (size + heat * 4.6) * U, heat: heat, cold: lit, alpha: show)
            }
        }
        for name in names {
            // Com o dedo em cima, os pontos quentes cortariam o ícone.
            let on = name.zone.id == focus?.id, c = name.zone.center, free = 1 - (stage.heat.at(c) * 4).clamped()
            canvas.symbol(scenery.symbol(for: name.zone.action), X(c.x), Y(c.y), (on ? 23 : 19) * U, .ice, alpha: show * free * (on ? 1 : 0.7))
            canvas.text(name.zone.action.name, X(name.x), Y(name.y), 12.5 * U, alpha: show * (on ? 1 : 0.62), weight: on ? .bold : .medium, align: name.align, wide: false)
        }
        canvas.text(focus?.action.name ?? say("Slide to a control", "Escorregue até um controle", "Desliza hasta un control"), left, top - 26 * U, 18 * U, alpha: show, align: .left)
        if let hint { canvas.text(hint, left + wide, top - 26 * U, 13.5 * U, alpha: show * 0.72, weight: .medium, align: .right, wide: false) }
    }
}

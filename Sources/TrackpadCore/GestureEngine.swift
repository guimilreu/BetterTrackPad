import Foundation

/// O que o motor pede ao Mac. No app são as ações de verdade; nos testes, um Mac de mentira.
public protocol GestureHost: AnyObject {
    var zones: [Zone] { get }
    var config: Config { get }
    /// `nil` quando não há o que ajustar: uma saída de som sem volume, um monitor sem brilho.
    func level(of action: Action) -> Double?
    func setLevel(_ value: Double, of action: Action)
    /// Para níveis sem valor atual, como zoom e rolagem.
    func moveLevel(by step: Double, of action: Action)
    /// `nil` enquanto a lista carrega.
    func itemCount(of action: Action) -> Int?
    func choose(_ index: Int, of action: Action)
    func run(_ action: Action)
    func placeWindow(in region: Region)
    func tick(_ strength: Double)
}

/// Encostar mostra, pressionar usa, levantar o dedo nunca faz nada.
public final class GestureEngine {
    enum Phase {
        /// O dedo chegou a um controle, mas ainda não parou nele.
        case maybe
        /// O controle está na tela: o próximo clique é dele.
        case shown
        /// Clicou numa faixa ou num disco e está ajustando.
        case held
        /// Toque comum. Só um toque novo volta a procurar controles.
        case cursor
    }

    private enum Rest { case show, openMap, settle }

    private struct Touch {
        var zone: Zone?
        var presence: Presence?
        var phase: Phase
        var start, point: Point
        var moved = 0.0
        var mapped = false
        var pressed = false
        /// Já deslizou depois do clique.
        var slid = false
        var waiting: (for: Rest, delay: Double, anchor: Point, since: Double)?
    }

    static let extraOnBottom = 0.09, settleAfter = 0.17, mapAfter = 0.9

    public let stage: Stage
    public weak var host: (any GestureHost)?
    /// A parte da tela entre a barra de menus e o Dock, onde as janelas cabem.
    public var visible = UnitRect.whole
    /// O segundo dedo, que só o controle de janela usa.
    public var otherFinger: Point?

    private var touch: Touch?
    private var now = 0.0

    public init(stage: Stage = Stage()) { self.stage = stage }

    // MARK: Estado

    var phase: Phase? { touch?.phase }
    public var isTouching: Bool { touch != nil }
    public var isMapped: Bool { touch?.mapped ?? false }
    public var focus: Zone? { touch?.zone }
    /// Há um controle na tela, e o próximo clique é dele.
    public var isShowing: Bool { touch?.phase == .shown || touch?.phase == .held }
    /// O cursor espera enquanto o dedo escolhe ou ajusta alguma coisa.
    public var ownsFinger: Bool {
        guard let touch else { return false }
        return touch.phase == .held || touch.phase == .shown && (touch.mapped || touch.zone?.kind.choosesBySliding == true)
    }

    public var hint: String? {
        guard let kind = touch?.zone?.kind else { return nil }
        return kind.choosesBySliding ? say("rest here to open", "pare aqui para abrir", "detente aquí para abrir") : kind == .level ? say("press and slide", "pressione e deslize", "presiona y desliza") : say("press to use", "pressione para usar", "presiona para usar")
    }

    // MARK: Toque

    /// `quiet` é um toque que não pode virar controle: a palma, ou alguém digitando.
    public func touchDown(_ p: Point, at time: Double, quiet: Bool = false) {
        touchUp()
        now = time
        let zone = quiet ? nil : host?.zones.first { $0.contains(p) }
        touch = Touch(zone: zone, phase: zone == nil ? .cursor : .maybe, start: p, point: p)
        // Embaixo é onde o polegar descansa, então a borda espera um pouco mais.
        if let zone, let host { wait(for: .show, host.config.reveal.seconds + (zone.side == .bottom ? Self.extraOnBottom : 0)) }
    }

    public func touchMove(_ p: Point, at time: Double) {
        guard touch != nil else { return }
        let from = touch!.point
        touch!.point = p
        touch!.moved = max(touch!.moved, p.distance(to: touch!.start))
        advance(to: time)
        if touch!.phase == .maybe, touch!.moved > 1.7 { becomeCursor() }
        if touch!.mapped { browse(p) }
        guard let presence = touch!.presence, let zone = touch!.zone else { return }
        presence.follow(p)
        if !touch!.mapped { slide(zone, presence, from: from, to: p) }
    }

    /// Levantar o dedo nunca faz nada: só recolhe o que estava na tela.
    public func touchUp() {
        guard let touch else { return }
        becomeCursor(after: touch.presence?.used == true ? 0.48 : 0)
        self.touch = nil
        otherFinger = nil
    }

    /// O toque era sem querer. O que já foi pressionado foi de propósito e continua.
    public func dismiss() {
        guard let touch, touch.phase == .maybe || touch.phase == .shown else { return }
        becomeCursor(after: touch.presence?.used == true ? 0.48 : 0)
    }

    /// Um segundo dedo é rolagem, zoom ou o polegar indo clicar. Só a janela usa dois.
    public func secondFinger(_ p: Point) {
        guard let touch, touch.phase != .cursor, touch.phase != .held else { return }
        if touch.phase == .shown, touch.zone?.kind == .window { otherFinger = p } else { becomeCursor() }
    }

    /// Conta o tempo do dedo parado. Tremor de até 0,8 mm não é movimento.
    public func advance(to time: Double) {
        now = max(now, time)
        guard let touch, let waiting = touch.waiting else { return }
        if touch.point.distance(to: waiting.anchor) >= 0.8 {
            self.touch!.waiting = (waiting.for, waiting.delay, touch.point, now)
        } else if now - waiting.since >= waiting.delay {
            self.touch!.waiting = nil
            switch waiting.for {
            case .show: show()
            case .openMap: openMap()
            case .settle: closeMap(); reveal()
            }
        }
    }

    private func wait(for rest: Rest, _ delay: Double) {
        guard let anchor = touch?.point else { return }
        touch!.waiting = (rest, delay, anchor, now)
    }

    // MARK: Clique

    /// Devolve `false` quando o clique é do cursor.
    public func press() -> Bool {
        guard touch != nil else { return false }
        touch!.pressed = true
        // Quem já sabe o lugar pode clicar sem esperar o controle aparecer. Embaixo não: é onde o polegar costuma clicar.
        if touch!.phase == .maybe {
            if let zone = touch!.zone, !zone.kind.choosesBySliding, !zone.side.isBottom { show() } else { becomeCursor() }
        }
        if touch!.phase == .cursor { return false }
        touch!.waiting = nil
        if touch!.mapped {
            guard let zone = touch!.zone else { return true }
            closeMap()
            if touch!.presence == nil { reveal(); return true }
            if !zone.kind.choosesBySliding { touch!.presence!.label.target = 1 }
        }
        guard let zone = touch!.zone, let presence = touch!.presence else { return true }
        presence.press.target = 1
        presence.used = true
        use(zone, presence)
        if presence.nudged { (presence.press.target, presence.used) = (0, false) }
        return true
    }

    public func release() {
        guard touch != nil else { return }
        touch!.pressed = false
        // Quem ajusta com o clique seguro larga ao soltar. Quem só clicou segue ajustando até levantar o dedo.
        if touch!.phase == .held {
            guard touch!.slid, let zone = touch!.zone, let presence = touch!.presence else { return }
            touch!.phase = .shown
            (presence.pull.target, presence.fine) = (0, 0)
            if !zone.contains(touch!.point, slack: 2) { becomeCursor(after: 0.48) }
        }
        touch?.presence?.press.target = 0
    }

    // MARK: Mostrar e recolher

    private func show() {
        guard let zone = touch?.zone else { return }
        touch!.phase = .shown
        if host?.config.map == .always, !zone.kind.choosesBySliding { openMap() }
        reveal()
    }

    private func reveal() {
        guard let zone = touch?.zone, let p = touch?.point else { return }
        let presence = stage.open(zone, at: p)
        (touch!.presence, touch!.start, touch!.moved) = (presence, p, 0)
        (presence.fine, presence.nudged, presence.missing, presence.used, presence.value) = (0, false, false, false, 0)
        (presence.pull.target, presence.press.target, presence.label.target) = (0, 0, touch!.mapped ? 0 : 1)
        switch zone.kind {
        case .level:
            guard !zone.action.id.isRelative else { break }
            let value = host?.level(of: zone.action)
            (presence.value, presence.missing) = (value ?? 0, value == nil)
        case .pick: presence.index = nil; refreshItems()
        case .fan: presence.index = nil
        case .window: (presence.region, presence.placed, presence.rect, otherFinger) = (nil, false, nil, nil)
        case .button: break
        }
        tick(0.35)
        touch!.waiting = nil
        if !touch!.mapped, !zone.kind.choosesBySliding, host?.config.map != .never { wait(for: .openMap, Self.mapAfter) }
    }

    /// A lista de abas chega um pouco depois do toque; o destaque se ajusta quando ela chega.
    public func refreshItems() {
        guard let presence = touch?.presence, let zone = touch?.zone, zone.kind == .pick else { return }
        // `nil` é a lista que ainda está carregando.
        let items = host?.itemCount(of: zone.action)
        presence.missing = items == 0
        guard let count = items, count > 0 else { presence.index = nil; return }
        if let index = presence.index, index < count { return }
        presence.index = min(count - 1, Int(zone.along(touch!.point) * Double(count)))
    }

    /// O mapa já diz o nome do controle, então o rótulo dele recolhe.
    private func openMap() {
        touch!.mapped = true
        stage.map.target = 1
        touch!.presence?.label.target = 0
    }

    private func closeMap() {
        touch!.mapped = false
        stage.map.target = 0
    }

    /// Com o mapa aberto, o dedo passeia pelos controles sem levantar. Nos que abrem algo grande na tela, ele precisa parar.
    private func browse(_ p: Point) {
        if let zone = touch!.zone, zone.contains(p, slack: 1.5) { return }
        let zone = host?.zones.first { $0.contains(p) }
        touch!.presence?.close()
        (touch!.presence, touch!.waiting, touch!.zone) = (nil, nil, zone)
        guard let zone else { return }
        if zone.kind.choosesBySliding { wait(for: .settle, Self.settleAfter) } else { reveal() }
    }

    private func becomeCursor(after delay: Double = 0) {
        guard let touch else { return }
        touch.presence?.close(after: delay)
        if touch.mapped { closeMap() }
        self.touch = Touch(phase: .cursor, start: touch.point, point: touch.point, pressed: touch.pressed)
    }

    // MARK: Deslizar

    private func slide(_ zone: Zone, _ presence: Presence, from: Point, to p: Point) {
        switch zone.kind {
        case .button: if !zone.contains(p, slack: 2) { becomeCursor(after: presence.used ? 0.42 : 0) }
        case .level: slideLevel(zone, presence, from: from, to: p)
        case .pick: slidePick(zone, presence, p)
        case .fan: slideFan(zone, presence, p)
        case .window: slideWindow(zone, presence, p)
        }
    }

    private func slideLevel(_ zone: Zone, _ presence: Presence, from: Point, to p: Point) {
        guard touch!.phase == .held else {
            if !zone.contains(p, slack: 2) { becomeCursor() }
            return
        }
        // O próprio clique empurra o dedo um pouco: os primeiros 0,8 mm não ajustam nada.
        guard touch!.slid || touch!.moved >= 0.8 else { return }
        touch!.slid = true
        let relative = zone.action.id.isRelative

        if zone.side == .free {
            let c = zone.center
            if !touch!.pressed, p.distance(to: c) > zone.width / 2 + 20 { becomeCursor(after: 0.42); return }
            var turn = atan2(p.y - c.y, p.x - c.x) - atan2(from.y - c.y, from.x - c.x)
            if turn > .pi { turn -= 2 * .pi }
            if turn < -.pi { turn += 2 * .pi }
            change(zone, presence, by: turn / (1.5 * .pi))
            return
        }

        let inward = zone.inward(p), fine = ((inward - 5) / 26).clamped()
        if !touch!.pressed, inward > 45 { becomeCursor(after: 0.42); return }
        presence.fine = fine
        presence.pull.target = (inward - 3).clamped(0, 60) * 0.55
        let was = zone.travel(from), step = zone.travel(p) - was
        if relative { change(zone, presence, by: step * mix(1, 0.16, fine)); return }
        if host?.config.follow == .jump, fine == 0 { change(zone, presence, by: zone.travel(p) - presence.value); return }
        // O ganho faz o valor chegar ao fim junto com o dedo: nunca falta trackpad e nunca há salto ao começar.
        let value = presence.value
        let gain = max(1, step > 0 ? (1 - value) / max(0.08, 1 - was) : value / max(0.08, was))
        change(zone, presence, by: step * mix(gain, 0.16, fine))
    }

    private func change(_ zone: Zone, _ presence: Presence, by step: Double) {
        guard step != 0 else { return }
        let before = presence.value
        if zone.action.id.isRelative {
            presence.value += step
            host?.moveLevel(by: step, of: zone.action)
        } else {
            presence.value = (before + step).clamped()
            guard presence.value != before else { return }
            host?.setLevel(presence.value, of: zone.action)
        }
        let after = presence.value, end = !zone.action.id.isRelative && (after <= 0 || after >= 1)
        if end || floor(before * 20) != floor(after * 20) { tick(end ? 1 : 0.3) }
    }

    private func slidePick(_ zone: Zone, _ presence: Presence, _ p: Point) {
        if zone.inward(p) > 15 { becomeCursor(); return }
        let count = host?.itemCount(of: zone.action) ?? 0
        guard count > 0, let index = presence.index else { refreshItems(); return }
        // Trocar de item pede um pouco além da divisa, senão ele treme entre dois.
        let place = zone.along(p) * Double(count), next = Int(place).clamped(to: 0...(count - 1))
        if next != index, abs(place - Double(index) - 0.5) > 0.58 {
            presence.index = next
            tick(0.45)
        }
    }

    private func slideFan(_ zone: Zone, _ presence: Presence, _ p: Point) {
        let dx = zone.side.isRight ? Pad.width - p.x : p.x, dy = zone.side.isBottom ? Pad.height - p.y : p.y, far = hypot(dx, dy)
        if far > 46 { becomeCursor(); return }
        let count = zone.items.count
        let index = far < 14 ? nil : Int(atan2(dy, dx) / (.pi / 2) * Double(count)).clamped(to: 0...(count - 1))
        guard index != presence.index else { return }
        if let index {
            let angle = (Double(index) + 0.5) / Double(count) * .pi / 2
            if presence.index == nil { presence.pick.jump(to: angle) } else { presence.pick.target = angle }
        }
        (presence.index, presence.nudged) = (index, false)
        tick(index == nil ? 0.2 : 0.45)
    }

    private func slideWindow(_ zone: Zone, _ presence: Presence, _ p: Point) {
        let region = Region.under(p, other: otherFinger, zone: zone)
        guard region != presence.region else { return }
        (presence.region, presence.nudged, presence.label.target) = (region, false, region == nil ? 1 : 0)
        tick(0.4)
        var to = [zone.side.isRight ? 1.0 : 0, zone.side.isBottom ? 1.0 : 0]
        to += to
        if let frame = region?.frame {
            // Encostada no limite da área útil, a região vai até a moldura.
            func reach(_ value: Double, _ start: Double, _ length: Double) -> Double { value < 0.001 ? 0 : value > 0.999 ? 1 : start + value * length }
            to = [
                reach(frame.x, visible.x, visible.width), reach(frame.y, visible.y, visible.height),
                reach(frame.x + frame.width, visible.x, visible.width), reach(frame.y + frame.height, visible.y, visible.height)
            ]
        }
        if presence.rect == nil {
            let x = p.x / Pad.width, y = p.y / Pad.height
            presence.rect = [x, y, x, y].map { Spring($0, 300, 27) }
        }
        for i in 0..<4 { presence.rect![i].target = to[i] }
    }

    private func tick(_ strength: Double) {
        if let p = touch?.point { stage.heat.ripples.append(Heat.Ripple(center: p, power: 0.35 + strength * 0.8)) }
        host?.tick(strength)
    }

    // MARK: Usar

    private func use(_ zone: Zone, _ presence: Presence) {
        switch zone.kind {
        case .button:
            host?.run(zone.action)
        case .level:
            if presence.missing { presence.nudged = true; return }
            (touch!.phase, touch!.slid, touch!.start, touch!.moved) = (.held, false, touch!.point, 0)
            if host?.config.follow == .jump, zone.side.isEdge, !zone.action.id.isRelative {
                change(zone, presence, by: zone.travel(touch!.point) - presence.value)
            }
        case .pick:
            guard let index = presence.index else { presence.nudged = true; return }
            host?.choose(index, of: zone.action)
            becomeCursor(after: 0.16)
            presence.press.target = 1
        case .fan:
            guard let index = presence.index else { presence.nudged = true; return }
            host?.run(zone.items[index])
            becomeCursor(after: 0.2)
            presence.press.target = 1
        case .window:
            guard let region = presence.region else { presence.nudged = true; return }
            host?.placeWindow(in: region)
            presence.drainsIn = 0.19
            becomeCursor(after: 0.74)
            presence.press.target = 1
        }
    }
}

nonisolated extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int { Swift.min(range.upperBound, Swift.max(range.lowerBound, self)) }
}

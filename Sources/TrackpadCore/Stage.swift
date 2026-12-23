import Foundation

/// O que a tela mostra de um controle tocado. O motor muda os alvos; as molas fazem o caminho.
public final class Presence {
    public let zone: Zone
    public internal(set) var open = Spring(0, 380, 24)
    public internal(set) var x: Spring
    public internal(set) var y: Spring
    /// Quanto o dedo puxou a faixa para dentro, em milímetros.
    public internal(set) var pull = Spring(0, 460, 30)
    public internal(set) var label = Spring(0, 300, 28)
    public internal(set) var pick = Spring(0, 700, 44)
    public internal(set) var press = Spring(0, 1000, 38)
    /// Esquerda, cima, direita e baixo da região escolhida, de 0 a 1 da tela.
    public internal(set) var rect: [Spring]?

    /// O valor do nível. Nos relativos, quanto andou desde que o dedo pegou.
    public internal(set) var value = 0.0
    /// De 0 a 1, o quanto o ajuste está fino.
    public internal(set) var fine = 0.0
    /// Não há o que ajustar ou escolher aqui agora.
    public internal(set) var missing = false
    public internal(set) var index: Int?
    public internal(set) var region: Region?
    public internal(set) var placed = false
    /// A pessoa pressionou antes de escolher: a tela diz o que falta.
    public internal(set) var nudged = false
    var used = false
    var gone = false
    var closesIn: Double?
    var drainsIn: Double?

    init(_ zone: Zone, at p: Point) {
        self.zone = zone
        x = Spring(p.x, 900, 52)
        y = Spring(p.y, 900, 52)
    }

    func follow(_ p: Point) { (x.target, y.target) = (p.x, p.y) }

    func close(after delay: Double = 0) {
        press.target = 0
        guard delay <= 0 else { closesIn = delay; return }
        (closesIn, gone, open.target, label.target) = (nil, true, 0, 0)
    }

    /// A janela encaixou: o líquido escorre para a borda de onde ela encostou e descobre o que ficou embaixo.
    private func drain() {
        guard let frame = region?.frame, rect != nil else { return }
        (region, placed) = (nil, true)
        if frame.width < 1 {
            if frame.x <= 0 { rect![2].target = -0.06 } else { rect![0].target = 1.06 }
        } else if frame.height < 1, frame.y <= 0 {
            rect![3].target = -0.09
        } else {
            rect![1].target = 1.09
        }
    }

    func step(_ elapsed: Double, calm: Bool) -> Bool {
        var busy = false
        if let left = closesIn {
            busy = true
            closesIn = left - elapsed
            if left <= elapsed { close() }
        }
        if let left = drainsIn {
            busy = true
            drainsIn = left - elapsed
            if left <= elapsed { drainsIn = nil; drain() }
        }
        for path in [\Presence.open, \.x, \.y, \.pull, \.label, \.pick, \.press] where self[keyPath: path].step(elapsed, calm: calm) { busy = true }
        for i in (rect ?? []).indices where rect![i].step(elapsed, calm: calm) { busy = true }
        return busy
    }
}

/// Tudo o que está na tela num instante. Quem desenha só lê daqui.
public final class Stage {
    public internal(set) var presences: [Presence] = []
    public internal(set) var map = Spring(0, 360, 31)
    public var heat = Heat()
    /// Movimento reduzido: tudo vai direto ao destino.
    public var calm = false

    public init() {}

    public var isEmpty: Bool { presences.isEmpty && map.value < 0.01 && map.target == 0 }

    func open(_ zone: Zone, at p: Point) -> Presence {
        let presence = presences.first { $0.zone.id == zone.id && !$0.gone } ?? Presence(zone, at: p)
        if !presences.contains(where: { $0 === presence }) { presences.append(presence) }
        presence.closesIn = nil
        presence.open.target = 1
        return presence
    }

    /// Avança a animação. Devolve `false` quando não há mais nada se mexendo.
    public func step(_ elapsed: Double) -> Bool {
        var busy = heat.step(elapsed)
        // Depois de uma pausa o calor já esfriou, mas as molas seguem de onde estavam.
        let elapsed = min(elapsed, 0.05)
        for presence in presences where presence.step(elapsed, calm: calm) { busy = true }
        if map.step(elapsed, calm: calm) { busy = true }
        presences.removeAll { $0.gone && $0.open.value < 0.012 }
        return busy
    }
}

import Foundation
import Testing
@testable import TrackpadCore

@Suite("Montagem")
struct LayoutTests {
    let zones = Config().zones(for: Config.everyApp)

    func find(_ zones: [Zone], _ id: Action.ID) -> Zone? { zones.first { $0.action.id == id } }

    func isSound(_ zones: [Zone]) -> Bool {
        for (i, a) in zones.enumerated() {
            guard a.x >= 0, a.y >= 0, a.x + a.width <= Pad.width, a.y + a.height <= Pad.height else { return false }
            guard !a.side.isEdge || a.span.length >= Layout.least(a.kind) - 0.001 else { return false }
            for b in zones[(i + 1)...] {
                let apart = a.side == .free && b.side == .free
                    ? a.center.distance(to: b.center) >= (a.width + b.width) / 2
                    : a.x + a.width <= b.x || b.x + b.width <= a.x || a.y + a.height <= b.y || b.y + b.height <= a.y
                if !apart, a.side != .free, b.side != .free || a.side == b.side { return false }
            }
        }
        return Set(zones.map(\.id)).count == zones.count
    }

    @Test func `a montagem padrão é válida`() { #expect(isSound(zones)) }

    @Test func `cantos ocupados trocam de lugar`() {
        let result = Layout.arrange(zones, find(zones, .screenshot)!, at: Point(116, 5))
        #expect(find(result, .screenshot)?.side == .topRight)
        #expect(find(result, .playPause)?.side == .topLeft)
    }

    @Test func `quem chega de fora divide a borda`() {
        let result = Layout.arrange(zones, Layout.fresh(Action(.zoom)), at: Point(119, 20))
        #expect(find(result, .zoom)!.span.upperBound < find(result, .volume)!.span.lowerBound)
        #expect(isSound(result))
    }

    @Test func `no meio vira disco`() {
        let result = Layout.arrange(zones, find(zones, .volume)!, at: Point(61, 37))
        #expect(find(result, .volume)?.side == .free)
    }

    @Test func `a alça respeita o mínimo e o vizinho`() {
        let volume = find(zones, .volume)!
        #expect(find(Layout.resize(zones, volume.id, .end, to: Point(118, 0)), .volume)!.span.length == 14)
        #expect(find(Layout.resize(zones, volume.id, .end, to: Point(118, 74)), .volume)!.span.upperBound == 60)
    }

    @Test func `arrastar ao acaso nunca sobrepõe nem perde o controle`() {
        var random = Seeded(7), current = zones
        let extras = Action.ID.allCases.map { Action($0) }
        for _ in 0..<3000 {
            let p = Point(.random(in: 0...122, using: &random), .random(in: 0...74, using: &random))
            let zone = Bool.random(using: &random) && !current.isEmpty ? current.randomElement(using: &random)! : Layout.fresh(extras.randomElement(using: &random)!)
            current = Layout.arrange(current, zone, at: p)
            if let any = current.randomElement(using: &random) { current = Layout.resize(current, any.id, Bool.random(using: &random) ? .start : .end, to: p) }
            #expect(isSound(current))
            if current.count > 12 { current = zones }
        }
    }

    @Test func `todo controle novo encontra lugar`() {
        for id in Action.ID.allCases { #expect(find(Layout.add(Action(id), to: []), id) != nil) }
    }
}

@Suite("Configuração")
struct ConfigTests {
    @Test func `salvar e abrir devolve o mesmo`() throws {
        let config = Config()
        #expect(try JSONDecoder().decode(Config.self, from: config.json) == config)
    }

    @Test func `um controle desconhecido some e o resto fica`() throws {
        let json = String(decoding: Config().json, as: UTF8.self).replacingOccurrences(of: "\"brightness\"", with: "\"teleporte\"")
        let config = try JSONDecoder().decode(Config.self, from: Data(json.utf8))
        #expect(config.zones(for: Config.everyApp).count == 7)
    }

    @Test func `arquivo incompleto fica com o padrão`() throws {
        let config = try JSONDecoder().decode(Config.self, from: Data(#"{"map":"never","haptic":9}"#.utf8))
        #expect(config.map == .never)
        #expect(config.haptic == .strong)
        #expect(config.zones(for: "qualquer.app").count == 8)
    }

    @Test func `navegador usa a montagem de navegadores até ter a sua`() {
        var config = Config()
        #expect(config.zones(for: "com.apple.Safari").contains { $0.action.id == .tabs })
        #expect(!config.zones(for: "com.apple.finder").contains { $0.action.id == .tabs })
        config.layouts["com.apple.Safari"] = []
        #expect(config.zones(for: "com.apple.Safari").isEmpty)
    }
}

import Foundation
import Testing
@testable import TrackpadCore

@Suite("Encostar mostra, pressionar usa, levantar nunca faz nada")
struct GestureTests {
    let mac = FakeMac()

    @Test func `encostar e levantar no canto não faz nada`() {
        mac.down(114, 5)
        #expect(mac.engine.isShowing)
        mac.up()
        #expect(mac.changes == 0)
    }

    @Test func `pressionar no canto usa, e de novo a cada clique`() {
        mac.down(114, 5)
        #expect(mac.press())
        mac.release()
        mac.click()
        #expect(mac.ran == [.playPause, .playPause])
    }

    @Test func `em cima, clicar antes de o controle aparecer já vale`() {
        mac.down(114, 5, rest: 0.02)
        #expect(mac.press())
        #expect(mac.ran == [.playPause])
    }

    @Test func `embaixo, o clique rápido do polegar é do cursor`() {
        mac.down(60, 70, rest: 0.05)
        #expect(!mac.press())
        #expect(mac.changes == 0)
    }

    @Test func `clique no meio é do cursor`() {
        mac.down(60, 40)
        #expect(!mac.press())
    }

    @Test func `passar pela borda sem parar é cursor`() {
        mac.down(118, 40, rest: 0)
        mac.slide(90, 44)
        #expect(mac.engine.phase == .cursor)
        #expect(mac.engine.stage.presences.isEmpty)
    }

    /// Milhares de toques ao acaso, com e sem parada, por todo o trackpad.
    @Test(arguments: [1, 2, 3, 4]) func `nenhum toque sem clique muda alguma coisa`(seed: UInt64) {
        var random = Seeded(seed)
        var shown = 0
        mac.animates = false
        mac.config.map = seed == 4 ? .always : .hesitate
        for _ in 0..<1500 {
            let edge = Double.random(in: 0...1, using: &random) < 0.8
            var x = Double.random(in: 0...122, using: &random), y = Double.random(in: 0...74, using: &random)
            if edge { if Bool.random(using: &random) { x = x < 61 ? x / 7 : 122 - (122 - x) / 7 } else { y = y < 37 ? y / 4 : 74 - (74 - y) / 4 } }
            mac.down(x, y, rest: Double.random(in: 0...1.3, using: &random))
            for _ in 0..<Int.random(in: 0...4, using: &random) {
                if mac.engine.isShowing { shown += 1 }
                mac.slide(.random(in: 0...122, using: &random), .random(in: 0...74, using: &random), steps: .random(in: 2...20, using: &random))
                mac.rest(.random(in: 0...0.5, using: &random))
            }
            mac.up()
            _ = mac.engine.stage.step(0.5)
        }
        #expect(shown > 500)
        #expect(mac.changes == 0)
    }

    // MARK: Níveis

    @Test func `deslizar sem pressionar não muda o volume`() {
        mac.down(117, 50)
        mac.slide(117, 20)
        mac.up()
        #expect(mac.volume == 0.5)
    }

    @Test func `segurar o clique e deslizar ajusta, e soltar larga`() {
        mac.down(117, 50)
        mac.press()
        mac.slide(117, 14)
        #expect(mac.volume == 1)
        mac.release()
        #expect(mac.engine.phase == .shown)
        mac.slide(117, 40)
        #expect(mac.volume == 1)
    }

    @Test func `clicar, soltar e deslizar ajusta até levantar`() {
        mac.down(117, 20)
        mac.click()
        mac.slide(117, 60)
        mac.up()
        #expect(mac.volume == 0)
    }

    @Test func `o tremor do próprio clique não muda nada`() {
        mac.down(117, 40)
        mac.press()
        mac.slide(117, 39.4, steps: 4)
        mac.release()
        #expect(mac.volume == 0.5)
    }

    @Test func `longe da borda o ajuste fica fino`() {
        mac.down(117, 40)
        mac.press()
        mac.slide(117, 38)
        mac.slide(80, 38)
        let before = mac.volume
        mac.slide(80, 28)
        #expect(abs(mac.volume - before - 0.04) < 0.01)
    }

    @Test func `com a opção ligada, o volume vai até o dedo`() {
        mac.config.follow = .jump
        mac.down(117, 37)
        mac.press()
        #expect(abs(mac.volume - 0.5) < 0.01)
        mac.slide(117, 25)
        #expect(abs(mac.volume - (60 - 25 - 2.5) / 41) < 0.01)
    }

    @Test func `no meio o nível vira um disco`() {
        let disc = Zone(Action(.volume), side: .free, x: 47, y: 23, width: 28, height: 28)
        mac.config.layouts[Config.browsers] = [disc]
        mac.down(61, 28)
        mac.press()
        for i in 0...20 {
            let angle = -Double.pi / 2 + Double(i) / 20 * 1.2
            mac.slide(61 + 9 * cos(angle), 37 + 9 * sin(angle), steps: 1)
        }
        #expect(mac.volume > 0.7 && mac.volume < 0.8)
    }

    @Test func `nível sem valor atual só anda, e volta ao mesmo lugar`() {
        mac.key = Config.everyApp
        mac.down(40, 4)
        mac.press()
        mac.slide(80, 4)
        #expect(mac.moved > 0.4)
        mac.slide(40, 4)
        #expect(abs(mac.moved) < 0.02)
    }

    // MARK: Listas, leque e janela

    @Test func `apps: levantar não troca, pressionar troca uma vez só`() {
        mac.down(40, 70)
        mac.slide(80, 70)
        mac.up()
        #expect(mac.chosen.isEmpty)
        mac.down(40, 70)
        mac.slide(80, 70)
        mac.click()
        #expect(mac.chosen == [3])
        #expect(mac.engine.phase == .cursor)
        #expect(!mac.press())
    }

    @Test func `abas que chegam depois do toque ganham o destaque`() {
        mac.items = nil
        mac.down(92, 4)
        #expect(mac.engine.stage.presences.first?.index == nil)
        #expect(mac.engine.stage.presences.first?.missing == false)
        mac.press()
        mac.release()
        #expect(mac.chosen.isEmpty)
        mac.items = 5
        mac.engine.refreshItems()
        #expect(mac.engine.stage.presences.first?.index == 4)
    }

    @Test func `sem o que ajustar ou escolher, o controle avisa e nada muda`() {
        mac.levels = [:]
        mac.down(117, 40)
        #expect(mac.press())
        mac.slide(117, 20)
        mac.up()
        mac.items = 0
        mac.down(40, 4)
        #expect(mac.engine.stage.presences.last?.missing == true)
        #expect(mac.press())
        #expect(mac.changes == 0)
    }

    @Test func `leque: só pressionar sobre um atalho roda`() {
        mac.down(6, 68)
        #expect(mac.press())
        mac.release()
        #expect(mac.ran.isEmpty)
        mac.slide(20, 46)
        mac.click()
        #expect(mac.ran == [.darkMode])
    }

    @Test func `janela: levantar não move, pressionar encaixa`() {
        mac.down(116, 69)
        mac.slide(30, 36)
        mac.up()
        #expect(mac.placed.isEmpty)
        mac.down(116, 69)
        mac.slide(30, 36)
        mac.click()
        #expect(mac.placed.map(\.frame) == [UnitRect(0, 0, 0.5, 1)])
    }

    @Test func `janela: dois dedos marcam o espaço`() {
        mac.down(116, 69)
        mac.slide(82, 60)
        for _ in 0..<4 { mac.time += 0.008; mac.frame([mac.finger, Point(30, 12)]) }
        mac.click()
        #expect(mac.placed.first?.name == say("Between your fingers", "Entre os seus dedos", "Entre tus dedos"))
    }

    // MARK: Mapa

    @Test func `o mapa sobe com o dedo parado, e pressionar pega o que está embaixo`() {
        mac.down(8, 6, rest: 1.2)
        #expect(mac.engine.isMapped)
        mac.slide(5, 40)
        #expect(mac.changes == 0)
        #expect(mac.engine.focus?.action.id == .brightness)
        mac.press()
        #expect(!mac.engine.isMapped)
        mac.slide(5, 55)
        #expect(mac.levels[.brightness]! < 0.8)
    }

    @Test func `parar numa lista dentro do mapa a abre`() {
        mac.down(8, 6, rest: 1.2)
        mac.slide(30, 40)
        mac.slide(60, 70)
        #expect(mac.engine.isMapped)
        mac.rest(0.3)
        #expect(!mac.engine.isMapped)
        #expect(mac.engine.stage.presences.last?.zone.action.id == .apps)
    }

    @Test func `o mapa respeita o ajuste`() {
        mac.config.map = .never
        mac.down(114, 5, rest: 2)
        #expect(!mac.engine.isMapped)
        mac.up()
        mac.config.map = .always
        mac.down(114, 5)
        #expect(mac.engine.isMapped)
    }

    // MARK: O que não é gesto

    @Test func `a palma e quem está digitando não acionam nada`() {
        mac.finger = Point(117, 40)
        for _ in 0..<60 { mac.time += 0.008; mac.frame([mac.finger], major: 26) }
        #expect(!mac.engine.isShowing)
        mac.up()
        for _ in 0..<60 { mac.time += 0.008; mac.frame([mac.finger], typing: true) }
        #expect(!mac.engine.isShowing)
    }

    @Test func `a palma que começa pequena e cresce recolhe o controle`() {
        mac.down(117, 40)
        #expect(mac.engine.isShowing)
        mac.time += 0.008
        mac.frame([mac.finger], major: 22)
        #expect(!mac.engine.isShowing)
        mac.rest(1)
        #expect(!mac.engine.isShowing, "o mesmo toque não volta a valer")
        #expect(!mac.press())
        #expect(mac.volume == 0.5)
    }

    @Test func `começar a digitar com a mão encostada recolhe o controle`() {
        mac.down(117, 40)
        mac.engine.dismiss()
        mac.rest(1)
        #expect(!mac.engine.isShowing)
        #expect(!mac.press())
    }

    @Test func `quem está ajustando não perde o controle por uma tecla nem por apertar forte`() {
        mac.down(117, 40)
        mac.press()
        mac.time += 0.008
        mac.frame([mac.finger], major: 26)
        mac.engine.dismiss()
        #expect(mac.engine.phase == .held)
    }

    @Test func `o rigor com a palma e a espera para aparecer seguem os ajustes`() {
        func shows(major: Double, after seconds: Double) -> Bool {
            mac.finger = Point(117, 40)
            for _ in 0..<Int(seconds / 0.008) { mac.time += 0.008; mac.frame([mac.finger], major: major) }
            defer { mac.up() }
            return mac.engine.isShowing
        }
        #expect(shows(major: 16, after: 0.3))
        mac.config.palm = .strict
        #expect(!shows(major: 16, after: 0.3))
        mac.config.palm = .allow
        #expect(shows(major: 26, after: 0.3))
        mac.config.reveal = .slow
        #expect(!shows(major: 9, after: 0.3))
        #expect(shows(major: 9, after: 0.6))
    }

    @Test func `uma montagem de versão anterior ganha os ajustes novos no padrão`() throws {
        let old = try JSONDecoder().decode(Config.self, from: Data(#"{"follow":"jump","haptic":1,"map":"never"}"#.utf8))
        #expect(old.follow == .jump && old.typing == .medium && old.palm == .ignore && old.reveal == .fast)
        var changed = Config()
        (changed.typing, changed.palm, changed.reveal) = (.off, .strict, .slow)
        #expect(try JSONDecoder().decode(Config.self, from: changed.json) == changed)
    }

    @Test func `um segundo dedo recolhe o controle`() {
        mac.down(117, 40)
        #expect(mac.engine.isShowing)
        mac.time += 0.008
        mac.frame([mac.finger, Point(60, 66)])
        #expect(!mac.press())
        #expect(mac.volume == 0.5)
    }

    @Test func `quem já pegou o volume não perde por encostar outro dedo`() {
        mac.down(117, 40)
        mac.press()
        mac.time += 0.008
        mac.frame([mac.finger, Point(60, 66)])
        #expect(mac.engine.phase == .held)
    }

    @Test func `o toque para clicar não usa o controle que estava na tela`() {
        mac.down(114, 5)
        mac.up()
        mac.time += 0.1
        #expect(mac.press())
        #expect(mac.changes == 0)
        mac.time += 1
        #expect(!mac.press())
    }

    @Test func `tudo some depois de levantar`() {
        mac.down(117, 40)
        mac.click()
        mac.up()
        for _ in 0..<400 { _ = mac.engine.stage.step(0.008) }
        #expect(mac.engine.stage.isEmpty)
        #expect(!mac.engine.stage.step(0.008))
    }
}

struct Seeded: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

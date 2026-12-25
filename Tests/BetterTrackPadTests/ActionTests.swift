import AppKit
import Testing
import TrackpadCore
@testable import BetterTrackPad

@Suite("Ações")
struct ActionTests {
    @Test func `combinação de teclas volta igual da configuração`() {
        let combo = Keys.Combo(40, [.maskCommand, .maskShift])
        #expect(Keys.Combo(stored: combo.stored) == combo)
        #expect(combo.name("k") == "⇧⌘K")
        #expect(Keys.Combo(stored: "lixo") == nil)
        #expect(Keys.Combo(stored: "999:0") == nil)
    }

    @Test func `a janela encaixa na área livre, com folga igual entre vizinhas`() {
        let area = CGRect(x: 0, y: 33, width: 1470, height: 840)
        let left = Windows.frame(for: UnitRect(0, 0, 0.5, 1), in: area), right = Windows.frame(for: UnitRect(0.5, 0, 0.5, 1), in: area)
        #expect(area.contains(left) && area.contains(right))
        #expect(abs(right.minX - left.maxX - Windows.gap) <= 1)
    }

    @Test func `o verbo de abrir segue o idioma, também no que a versão 1.0 guardou`() throws {
        defer { Speech.shared.language = .english }
        let old = try JSONDecoder().decode(Action.self, from: Data(#"{"id":"openApp","value":"/Applications/Safari.app","title":"Abrir Safari"}"#.utf8))
        #expect(old.name == "Open Safari")
        Speech.shared.language = .portuguese
        #expect(old.name == "Abrir Safari")
        #expect(try JSONDecoder().decode(Action.self, from: JSONEncoder().encode(old)) == old)
    }

    /// O Spotify aceita o pedido na hora, mas por um tempo ainda informa a posição de antes.
    private nonisolated final class SlowPlayer: @unchecked Sendable {
        private let lock = NSLock()
        private var writes: [(position: Double, time: Double)]
        init(at position: Double) { writes = [(position, 0)] }

        var last: Double { lock.withLock { writes.last!.position } }
        var remote: Player.Remote {
            Player.Remote(
                read: { _ in
                    let now = ProcessInfo.processInfo.systemUptime
                    return self.lock.withLock { Player.Playback(position: self.writes.last { now - $0.time > 0.1 }!.position, length: 200, isPlaying: false) }
                },
                write: { _, position in
                    Thread.sleep(forTimeInterval: 0.01)
                    self.lock.withLock { self.writes.append((position, ProcessInfo.processInfo.systemUptime)) }
                }
            )
        }
    }

    @Test func `a linha do tempo anda o que o dedo andou, mesmo num app que demora a informar a posição`() async throws {
        let app = SlowPlayer(at: 100), player = Player(remote: app.remote)
        func slide(_ seconds: Double) async throws {
            for _ in 0..<40 {
                player.move(by: seconds / 90 / 40, in: "com.spotify.client")
                try await Task.sleep(for: .milliseconds(8))
            }
            try await Task.sleep(for: .milliseconds(150))
        }
        try await slide(30)
        #expect(abs(app.last - 130) < 0.6)
        try await slide(-45)
        #expect(abs(app.last - 85) < 0.6)
        try await slide(300)
        #expect(app.last == 199, "para antes do fim, sem pular de faixa")
    }

    @Test func `toda ação tem um símbolo que existe no macOS`() {
        for id in Action.ID.allCases { #expect(NSImage(systemSymbolName: id.symbol, accessibilityDescription: nil) != nil, "\(id)") }
    }
}

/// Mexem no Mac de verdade e devolvem tudo como estava: `BTP_LIVE=1 swift test --filter LiveTests`.
@Suite("No Mac de verdade", .serialized, .enabled(if: ProcessInfo.processInfo.environment["BTP_LIVE"] != nil))
struct LiveTests {
    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    @Test func volume() async throws {
        let before = try #require(AudioLevel.output.volume), muted = AudioLevel.output.isMuted
        AudioLevel.output.set(0.31)
        await pause(0.2)
        #expect(abs((AudioLevel.output.volume ?? 0) - 0.31) < 0.04)
        AudioLevel.output.toggleMute()
        await pause(0.2)
        #expect(AudioLevel.output.isMuted)
        AudioLevel.output.set(before)
        await pause(0.2)
        #expect(!AudioLevel.output.isMuted)
        if muted { AudioLevel.output.toggleMute() }
    }

    @Test func microfone() async throws {
        let before = try #require(AudioLevel.input.volume)
        AudioLevel.input.set(0.4)
        await pause(0.2)
        #expect(abs((AudioLevel.input.volume ?? 0) - 0.4) < 0.05)
        AudioLevel.input.set(before)
    }

    @Test func brilho() async throws {
        let before = try #require(ScreenBrightness.value)
        ScreenBrightness.set(before * 0.8)
        await pause(0.5)
        #expect(abs((ScreenBrightness.value ?? 0) - before * 0.8) < 0.05)
        ScreenBrightness.set(before)
    }

    @Test func `luz do teclado`() async throws {
        let before = try #require(KeyboardLight.value)
        KeyboardLight.set(0.5)
        await pause(0.7)
        #expect(abs((KeyboardLight.value ?? 0) - 0.5) < 0.1)
        KeyboardLight.set(before)
    }

    @Test func `uma tecla conta como digitação na hora, menos os atalhos e as que o app aperta`() async throws {
        let watch = TypingWatch()
        watch.start()
        // F20 não existe nos teclados da Apple e não faz nada nos apps.
        func press(_ flags: CGEventFlags = []) {
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: 90, keyDown: down)
                event?.flags = flags
                event?.post(tap: .cghidEventTap)
            }
        }
        Keys.press(Keys.Combo(90))
        press(.maskCommand)
        await pause(0.1)
        #expect(watch.lastKey == -.infinity)
        press()
        await pause(0.1)
        #expect(ProcessInfo.processInfo.systemUptime - watch.lastKey < 0.2)
        watch.stop()
        // Um aviso já a caminho ainda procura por ele.
        await pause(0.2)
    }

    /// Com o Spotify aberto e uma faixa carregada, tocando ou em pausa.
    @Test(.enabled(if: !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty)) func `linha do tempo no Spotify`() async throws {
        let id = "com.spotify.client", remote = Player.Remote.scripts, player = Player()
        let before = try #require(remote.read(id))
        try #require(before.length > 120)
        defer { remote.write(id, before.position) }
        remote.write(id, 40)
        await pause(1)
        let start = try #require(remote.read(id)), clock = ProcessInfo.processInfo.systemUptime
        for _ in 0..<60 {
            player.move(by: 30.0 / 90 / 60, in: id)
            await pause(0.016)
        }
        await pause(1)
        let end = try #require(remote.read(id)), elapsed = start.isPlaying ? ProcessInfo.processInfo.systemUptime - clock : 0
        #expect(abs(end.position - start.position - elapsed - 30) < 1, "andou \(end.position - start.position - elapsed)")
        print("spotify: tocando \(start.isPlaying), andou \(end.position - start.position - elapsed) de 30")
    }

    @Test func `modo escuro`() async {
        let before = Desktop.isDark
        Desktop.toggleDark()
        await pause(0.6)
        #expect(Desktop.isDark != before)
        Desktop.toggleDark()
        await pause(0.4)
        #expect(Desktop.isDark == before)
    }

    @Test func `abas do navegador aberto`() async throws {
        let app = try #require(NSWorkspace.shared.runningApplications.first { Config.browserIDs.contains($0.bundleIdentifier ?? "") })
        let clock = ContinuousClock(), start = clock.now
        let tabs = await Tab.inFocusedWindow(of: app.processIdentifier)
        print("ABAS", app.localizedName ?? "", tabs.count, "selecionadas", tabs.count(where: \.isSelected), "em", clock.now - start)
        #expect(tabs.count(where: \.isSelected) == 1)
    }
}

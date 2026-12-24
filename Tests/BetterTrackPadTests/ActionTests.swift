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

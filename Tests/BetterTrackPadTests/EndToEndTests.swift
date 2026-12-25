import AppKit
import Testing
import TrackpadCore
@testable import BetterTrackPad

/// O app inteiro neste Mac, com um dedo de mentira: sensor → gesto → tela → clique engolido → volume.
/// Mexe no volume e clica numa janela própria: BTP_LIVE=1 swift test --filter EndToEnd
@Suite("Ponta a ponta", .serialized, .enabled(if: ProcessInfo.processInfo.environment["BTP_LIVE"] != nil)) struct EndToEndTests {
    /// Fica sob o cursor para receber os cliques que não são dos controles.
    private final class Target: NSView {
        var clicks = 0
        override func mouseDown(with event: NSEvent) { clicks += 1 }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    private func pump(_ seconds: Double) {
        let end = Date(timeIntervalSinceNow: seconds)
        while let event = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
    }
    private func post(_ type: CGEventType, by dx: Double = 0) {
        let here = CGEvent(source: nil)!.location
        let event = CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: type, mouseCursorPosition: CGPoint(x: here.x + dx, y: here.y), mouseButton: .left)!
        if dx != 0 { event.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx)) }
        event.post(tap: .cghidEventTap)
        pump(0.08)
    }

    /// No app, o controlador vive até o fim. Aqui ele some antes, então a animação e os avisos do sistema precisam terminar.
    private func shutDown(_ controller: Controller) {
        controller.shutDown()
        pump(1.2)
    }

    /// Quem estiver usando o Mac estraga o teste, e o teste atrapalha a pessoa.
    private func waitForQuiet() throws {
        let kinds: [CGEventType] = [.mouseMoved, .leftMouseDown, .scrollWheel, .keyDown]
        for _ in 0..<80 {
            if kinds.allSatisfy({ CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) > 6 }) { return }
            Thread.sleep(forTimeInterval: 0.5)
        }
        throw CancellationError()
    }

    @Test func `encostar mostra, pressionar muda, soltar devolve o cursor`() throws {
        try waitForQuiet()
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/config.json")
        let preferences = Preferences(file: file, store: UserDefaults(suiteName: "BetterTrackPadTests")!)
        // A mesma montagem em qualquer app que esteja na frente.
        preferences.config.layouts = [Config.everyApp: Config().zones(for: Config.everyApp)]
        let controller = Controller(preferences: preferences)
        controller.start()
        defer { shutDown(controller) }
        #expect(controller.status == .running)

        let target = Target(frame: NSRect(x: 0, y: 0, width: 160, height: 160)), mouse = NSEvent.mouseLocation
        let window = NSPanel(contentRect: NSRect(x: mouse.x - 80, y: mouse.y - 80, width: 160, height: 160), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.level = .statusBar
        window.backgroundColor = .systemGray
        window.contentView = target
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        pump(0.3)
        let spent = clock()
        pump(1)
        #expect(Double(clock() - spent) / Double(CLOCKS_PER_SEC) < 0.05, "parado, o app quase não gasta processador")
        post(.leftMouseDown)
        post(.leftMouseUp)
        try #require(target.clicks == 1, "sem dedo num controle, o clique passa")

        let before = try #require(AudioLevel.output.volume), muted = AudioLevel.output.isMuted
        AudioLevel.output.set(0.4)
        defer { AudioLevel.output.set(before); if muted { AudioLevel.output.toggleMute() } }
        func finger(_ y: Double, _ seconds: Double) {
            for _ in 0..<Int(seconds / 0.01) {
                controller.receive([Contact(id: 1, position: Point(117, y))], at: ProcessInfo.processInfo.systemUptime)
                pump(0.01)
            }
        }

        let panel = try #require(controller.overlay?.panel)
        #expect(!panel.isVisible)
        finger(45, 0.5)
        #expect(panel.isVisible)
        #expect(abs((AudioLevel.output.volume ?? 0) - 0.4) < 0.03, "encostar não muda nada")

        post(.leftMouseDown)
        for y in stride(from: 45.0, to: 33, by: -0.5) { finger(y, 0.02) }
        let changed = try #require(AudioLevel.output.volume)
        #expect(changed > 0.5)
        #expect(controller.hasUsed)
        if let folder = ProcessInfo.processInfo.environment["SNAPSHOTS"] {
            let capture = try Process.run(URL(fileURLWithPath: "/usr/sbin/screencapture"), arguments: ["-x", "-o", "-l\(panel.windowNumber)", "\(folder)/ao-vivo.png"])
            while capture.isRunning { finger(33, 0.03) }
        }

        let place = CGEvent(source: nil)!.location
        post(.leftMouseDragged, by: 60)
        #expect(abs(CGEvent(source: nil)!.location.x - place.x) < 2, "o cursor espera durante o ajuste")
        post(.leftMouseUp)
        controller.receive([], at: ProcessInfo.processInfo.systemUptime)
        pump(0.05)
        #expect(abs(CGEvent(source: nil)!.location.x - place.x) < 2, "e volta de onde parou")
        pump(1.2)
        // Alguém pode ter mexido o cursor enquanto a animação terminava.
        window.setFrameOrigin(NSPoint(x: NSEvent.mouseLocation.x - 80, y: NSEvent.mouseLocation.y - 80))
        pump(0.2)
        #expect(!panel.isVisible, "a tela volta a ficar livre")
        #expect(target.clicks == 1, "o clique do controle não chega ao app de trás")

        post(.leftMouseDown)
        post(.leftMouseUp)
        #expect(target.clicks == 2, "depois do ajuste, o clique volta a passar")
    }

    @Test func `quem está digitando não abre nada com a mão no trackpad`() throws {
        try waitForQuiet()
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/config.json")
        let preferences = Preferences(file: file, store: UserDefaults(suiteName: "BetterTrackPadTests")!)
        preferences.config.layouts = [Config.everyApp: Config().zones(for: Config.everyApp)]
        let controller = Controller(preferences: preferences)
        controller.start()
        defer { shutDown(controller) }
        try #require(controller.status == .running)
        // F20 não existe nos teclados da Apple e não faz nada nos apps.
        func type() {
            for down in [true, false] { CGEvent(keyboardEventSource: nil, virtualKey: 90, keyDown: down)?.post(tap: .cghidEventTap) }
            pump(0.15)
        }
        func hand(_ seconds: Double) {
            for _ in 0..<Int(seconds / 0.01) {
                controller.receive([Contact(id: 1, position: Point(117, 45))], at: ProcessInfo.processInfo.systemUptime)
                pump(0.01)
            }
        }
        func lift() { controller.receive([], at: ProcessInfo.processInfo.systemUptime) }

        hand(0.4)
        #expect(controller.engine.isShowing)
        type()
        #expect(!controller.engine.isShowing, "a tecla recolhe o controle na hora")
        hand(1.3)
        #expect(!controller.engine.isShowing, "a mão que ficou encostada não volta a valer")
        lift()
        type()
        hand(0.4)
        #expect(!controller.engine.isShowing, "logo depois de uma tecla, o toque não vale")
        lift()
        pump(1)
        hand(0.4)
        #expect(controller.engine.isShowing, "passada a espera, tudo volta")
        lift()
        preferences.config.typing = .off
        type()
        hand(0.4)
        #expect(controller.engine.isShowing, "desligado, digitar não muda nada")
        lift()
    }
}

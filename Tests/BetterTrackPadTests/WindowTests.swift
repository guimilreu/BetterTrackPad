import AppKit
import SwiftUI
import Testing
import TrackpadCore
@testable import BetterTrackPad

@Suite("Montar", .serialized) struct WindowTests {
    let preferences: Preferences
    let builder: Builder
    let original: Config
    let file = URL.temporaryDirectory.appending(path: "BetterTrackPad-\(UUID().uuidString)/config.json")

    init() {
        preferences = Preferences(file: file, store: UserDefaults(suiteName: "BetterTrackPadTests")!)
        builder = Builder(preferences: preferences)
        original = preferences.config
        builder.padFrame = CGRect(x: 0, y: 0, width: 1220, height: 740)
    }

    @Test func `arrastar para fora tira o controle, e desfazer traz de volta`() throws {
        let undo = UndoManager()
        undo.groupsByEvent = false
        builder.undo = undo
        let zone = try #require(builder.existing(.volume)), start = CGPoint(x: zone.center.x * 10, y: zone.center.y * 10)
        undo.beginUndoGrouping()
        builder.dragMoved(zone, isNew: false, from: start, to: CGPoint(x: 1500, y: 300))
        #expect(preferences.config == original, "nada muda antes de soltar")
        builder.dragEnded()
        undo.endUndoGrouping()
        #expect(builder.existing(.volume) == nil)
        undo.undo()
        #expect(preferences.config == original)
    }

    @Test func `um controle novo solto fora do trackpad não entra`() {
        builder.dragMoved(Layout.fresh(Action(.zoom)), isNew: true, from: CGPoint(x: -300, y: 100), to: CGPoint(x: -200, y: 100))
        builder.dragEnded()
        #expect(preferences.config == original)
    }

    @Test func `cada app começa pela montagem que já usava e pode ser desligado`() {
        builder.addApp("com.apple.Safari")
        #expect(builder.zones.map(\.action) == preferences.config.zones(for: Config.browsers).map(\.action))
        builder.commit([])
        #expect(preferences.config.zones(for: "com.apple.Safari").isEmpty)
        builder.removeApp()
        #expect(preferences.config == original)
    }

    @Test func `a montagem sobrevive ao fechar, e um arquivo estragado não se perde`() throws {
        builder.add(.zoom)
        let store = UserDefaults(suiteName: "BetterTrackPadTests")!
        #expect(Preferences(file: file, store: store).config == preferences.config)
        try Data("{ruim".utf8).write(to: file)
        #expect(Preferences(file: file, store: store).config.zones(for: Config.everyApp).map(\.action) == original.zones(for: Config.everyApp).map(\.action))
        #expect(try String(contentsOf: file.deletingLastPathComponent().appending(path: "config.unreadable.json"), encoding: .utf8) == "{ruim")
    }

    @Test func `o app nasce em inglês e guarda o idioma fora da montagem`() {
        let name = "BetterTrackPadLanguageTests", store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        defer {
            store.removePersistentDomain(forName: name)
            Speech.shared.language = .english
        }
        let preferences = Preferences(file: file, store: store), builder = Builder(preferences: preferences)
        #expect(preferences.language == .english && Action(.brightness).name == "Brightness")
        preferences.language = .spanish
        #expect(Action(.brightness).name == "Brillo")
        builder.reset()
        builder.replace(with: Config())
        #expect(preferences.language == .spanish)
        Speech.shared.language = .english
        #expect(Preferences(file: file, store: store).language == .spanish)
    }

    @Test func `o mouse escolhe, tira e põe controles`() async throws {
        _ = NSApplication.shared
        let height = 780.0
        let window = NSWindow(contentRect: NSRect(x: -6000, y: 0, width: 1240, height: height), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = ClickableHost(rootView: BuilderView(controller: Controller(preferences: preferences, status: .running), builder: builder))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        /// Espera acontecer, em vez de contar com a velocidade da máquina.
        func wait(_ happened: () -> Bool) async throws {
            for _ in 0..<200 where !happened() { try await Task.sleep(for: .milliseconds(50)) }
        }
        let before = builder.padFrame
        try await wait { builder.padFrame != before }
        try await Task.sleep(for: .milliseconds(500))

        func mouse(_ type: NSEvent.EventType, _ p: CGPoint) async throws {
            let event = try #require(NSEvent.mouseEvent(with: type, location: NSPoint(x: p.x, y: height - p.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(20))
        }
        func drag(from a: CGPoint, to b: CGPoint, snapshot: String) async throws {
            try await mouse(.leftMouseDown, a)
            for i in 1...14 { try await mouse(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * Double(i) / 14, y: a.y + (b.y - a.y) * Double(i) / 14)) }
            if let folder = ProcessInfo.processInfo.environment["SNAPSHOTS"], let view = window.contentView, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                try await Task.sleep(for: .milliseconds(600))
                view.cacheDisplay(in: view.bounds, to: image)
                try image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appending(path: snapshot))
            }
            try await mouse(.leftMouseUp, b)
            try await wait { builder.drag == nil }
            try await Task.sleep(for: .milliseconds(500))
        }
        func place(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: builder.padFrame.minX + x / Pad.width * builder.padFrame.width, y: builder.padFrame.minY + y / Pad.height * builder.padFrame.height)
        }

        let volume = try #require(builder.existing(.volume)), spot = place(volume.center.x, volume.center.y + 12)
        try await mouse(.leftMouseDown, spot)
        try await mouse(.leftMouseUp, spot)
        try await wait { builder.selected == volume.id }
        #expect(builder.selected == volume.id)

        try await drag(from: spot, to: CGPoint(x: spot.x + 100, y: spot.y), snapshot: "arrasto-fora.png")
        #expect(builder.drag == nil && preferences.config.zones(for: Config.everyApp).allSatisfy { $0.id != volume.id }, "fora do trackpad, o controle sai")

        try await drag(from: CGPoint(x: 727, y: 696), to: place(117, 37), snapshot: "arrasto-dentro.png")
        #expect(builder.existing(.zoom)?.side == .right, "da bandeja para a borda direita")
    }

    /// Imagens para conferir a olho: SNAPSHOTS=pasta swift test --filter WindowTests
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SNAPSHOTS"] != nil)) func `imagens das janelas`() async throws {
        _ = NSApplication.shared
        defer { Speech.shared.language = .english }
        for language in Language.allCases {
            Speech.shared.language = language
            try await saveWindows(to: snapshots(in: language)!)
        }
    }

    private func saveWindows(to folder: URL) async throws {
        let controller = Controller(preferences: preferences, status: .running)
        try await save(BuilderView(controller: controller, builder: builder), 1240, 820, to: folder.appending(path: "montar.png"))
        // Com um dedo na borda direita.
        let stage = controller.engine.stage
        stage.heat.setFingers([1: Heat.Finger(Point(116, 30), radiusX: 8, radiusY: 8, angle: 0)])
        for _ in 0..<30 { _ = stage.step(0.03) }
        builder.selected = builder.existing(.volume)?.id
        try await save(BuilderView(controller: controller, builder: builder), 1240, 820, to: folder.appending(path: "montar-dedo.png"))
        stage.heat.setFingers([:])
        for _ in 0..<90 { _ = stage.step(0.03) }
        builder.selected = builder.zones.first { $0.kind == .fan }?.id
        try await save(BuilderView(controller: controller, builder: builder), 1080, 740, to: folder.appending(path: "montar-leque.png"))
        builder.selected = builder.existing(.volume)?.id
        try await save(BuilderView(controller: controller, builder: builder), 1240, 820, to: folder.appending(path: "montar-volume.png"))
        builder.toggleSettings()
        try await save(BuilderView(controller: controller, builder: builder), 1080, 740, to: folder.appending(path: "montar-ajustes-pequena.png"))
        try await save(BuilderView(controller: controller, builder: builder), 1240, 820, to: folder.appending(path: "montar-ajustes.png"))
        builder.page = .accidents
        try await save(BuilderView(controller: controller, builder: builder), 1080, 740, to: folder.appending(path: "montar-ajustes-toques.png"))
        builder.page = .general
        builder.dismiss()
        try await save(BuilderView(controller: controller, builder: builder), 1080, 740, to: folder.appending(path: "montar-pequena.png"))
        try await save(BuilderView(controller: Controller(preferences: preferences, status: .needsPermission), builder: builder), 1240, 820, to: folder.appending(path: "montar-aviso.png"))
        try await save(WelcomeView(controller: Controller(preferences: preferences, status: .needsPermission)) { _ in }, 900, 500, to: folder.appending(path: "boas-vindas-1.png"))
        try await save(WelcomeView(controller: controller) { _ in }, 900, 500, to: folder.appending(path: "boas-vindas-2.png"))
    }

    private func save(_ content: some View, _ width: Double, _ height: Double, to url: URL) async throws {
        let view = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = view
        view.frame = NSRect(x: 0, y: 0, width: width, height: height)
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(500))
        let image = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * 2), pixelsHigh: Int(height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        image.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: image)
        try #require(image.representation(using: .png, properties: [:])).write(to: url)
    }
}

/// A janela do teste nunca fica ativa, e numa janela inativa o macOS gasta o primeiro clique só para ativá-la.
private final class ClickableHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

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
        #expect(try String(contentsOf: file.deletingLastPathComponent().appending(path: "config.ilegivel.json"), encoding: .utf8) == "{ruim")
    }

    /// Imagens para conferir a olho: SNAPSHOTS=pasta swift test --filter WindowTests
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SNAPSHOTS"] != nil)) func `imagens das janelas`() async throws {
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SNAPSHOTS"]!)
        let controller = Controller(preferences: preferences, status: .running)
        try await save(BuilderView(controller: controller, builder: builder), 1340, 800, to: folder.appending(path: "montar.png"))
        builder.selected = builder.zones.first { $0.kind == .fan }?.id
        try await save(BuilderView(controller: controller, builder: builder), 1160, 700, to: folder.appending(path: "montar-leque.png"))
        try await save(BuilderView(controller: Controller(preferences: preferences, status: .needsPermission), builder: builder), 1340, 800, to: folder.appending(path: "montar-aviso.png"))
        try await save(WelcomeView(controller: Controller(preferences: preferences, status: .needsPermission)) { _ in }, 830, 400, to: folder.appending(path: "boas-vindas-1.png"))
        try await save(WelcomeView(controller: controller) { _ in }, 830, 400, to: folder.appending(path: "boas-vindas-2.png"))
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

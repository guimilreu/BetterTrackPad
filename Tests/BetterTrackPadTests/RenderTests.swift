import AppKit
import Metal
import Testing
import TrackpadCore
@testable import BetterTrackPad

/// Onde salvar as imagens de um idioma, quando a variável SNAPSHOTS diz a pasta.
func snapshots(in language: Language) -> URL? {
    guard let folder = ProcessInfo.processInfo.environment["SNAPSHOTS"] else { return nil }
    let url = URL(fileURLWithPath: folder).appending(path: language.rawValue)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

/// Um Mac de mentira com um dedo de mentira, para desenhar qualquer momento de um gesto fora da tela.
final class StageMac: GestureHost, Scenery {
    let engine = GestureEngine()
    lazy var tracker = TouchTracker(engine: engine)
    let renderer = Renderer()!
    var config = Config()
    var key = Config.browsers
    var levels: [Action.ID: Double] = [.volume: 0.5, .brightness: 0.8, .microphone: 0.6]
    var tabs = ["Perito Moreno", "Ushuaia in 7 days", "How the Mac trackpad feels your fingers", "Flights to El Calafate", "What to pack"]
    var time = 10.0
    var finger = Point(0, 0)
    let size = CGSize(width: 1470, height: 956)

    init() {
        engine.host = self
        engine.visible = UnitRect(0, 0.035, 1, 0.88)
    }

    var zones: [Zone] { config.zones(for: key) }
    func level(of action: Action) -> Double? { levels[action.id] }
    func mapLevel(of action: Action) -> Double? { levels[action.id] }
    func setLevel(_ value: Double, of action: Action) { levels[action.id] = value }
    func moveLevel(by step: Double, of action: Action) {}
    func itemCount(of action: Action) -> Int? { items(of: action).count }
    func choose(_ index: Int, of action: Action) {}
    func run(_ action: Action) {}
    func placeWindow(in region: Region) {}
    func tick(_ strength: Double) {}
    func symbol(for action: Action) -> String { action.id.symbol }
    func text(for action: Action, value: Double, fine: Double) -> String {
        action.id.isRelative ? "+3" : value.formatted(.percent.precision(.fractionLength(fine > 0.12 ? 1 : 0)).locale(Speech.shared.language.locale))
    }
    func absence(of action: Action) -> String { say("No tabs in this window", "Nenhuma aba nesta janela", "No hay pestañas en esta ventana") }
    func items(of action: Action) -> [PickItem] {
        guard action.id == .apps else { return tabs.map { PickItem(title: $0) } }
        return ["Safari", "Mail", "Calendar", "Notes", "Music", "Photos"].map { name in
            let path = (name == "Safari" ? URL(fileURLWithPath: "/Applications/Safari.app").resolvingSymlinksInPath().path : "/System/Applications/\(name).app")
            return PickItem(title: FileManager.default.displayName(atPath: path), icon: (name, NSWorkspace.shared.icon(forFile: path)))
        }
    }

    func rest(_ seconds: Double) {
        for _ in 0..<Int(seconds / 0.008) {
            time += 0.008
            tracker.frame([Contact(id: 1, position: finger)], at: time)
            _ = engine.stage.step(0.008)
        }
    }
    func down(_ x: Double, _ y: Double, _ seconds: Double = 0.6) { finger = Point(x, y); rest(seconds) }
    func slide(_ x: Double, _ y: Double, _ seconds: Double = 0.4) {
        let from = finger, count = Int(seconds / 0.008)
        for i in 1...count { finger = Point(mix(from.x, x, Double(i) / Double(count)), mix(from.y, y, Double(i) / Double(count))); rest(0.0081) }
    }

    func canvas(scale: Double = 1) -> Canvas {
        renderer.sprites.scale = scale
        return Painter.paint(engine.stage, focus: engine.focus, hint: engine.hint, scenery: self, on: Canvas(size: size, sprites: renderer.sprites))
    }

    func image(scale: Double = 1) -> CGImage {
        let width = Int(size.width * scale), height = Int(size.height * scale)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Renderer.format, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        let texture = renderer.device.makeTexture(descriptor: descriptor)!
        renderer.draw(canvas(scale: scale), to: texture) { buffer in
            let done = DispatchSemaphore(value: 0)
            buffer.addCompletedHandler { _ in done.signal() }
            finished = done
        }
        finished?.wait()
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        return CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!.makeImage()!
    }
    private var finished: DispatchSemaphore?

    /// Quanto da imagem está coberto, no retângulo dado em pontos.
    func coverage(_ rect: CGRect) -> Double {
        let image = image(), data = image.dataProvider!.data! as Data, row = image.bytesPerRow
        var sum = 0.0
        for y in stride(from: Int(rect.minY), to: Int(rect.maxY), by: 2) { for x in stride(from: Int(rect.minX), to: Int(rect.maxX), by: 2) { sum += Double(data[y * row + x * 4 + 3]) / 255 } }
        return sum / Double(rect.width * rect.height / 4)
    }
}

@Suite("Desenho", .serialized) struct RenderTests {
    let mac = StageMac()

    static let moments: [(name: String, prepare: (StageMac) -> Void, area: CGRect)] = [
        ("volume-encostar", { $0.down(117, 40) }, CGRect(x: 1440, y: 300, width: 30, height: 300)),
        ("volume-pressionar", { $0.down(117, 45); $0.tracker.press(at: $0.time); $0.slide(117, 32) }, CGRect(x: 1440, y: 300, width: 30, height: 300)),
        ("volume-fino", { $0.down(117, 45); $0.tracker.press(at: $0.time); $0.slide(117, 36); $0.slide(92, 34) }, CGRect(x: 1290, y: 420, width: 50, height: 50)),
        ("canto", { $0.down(114, 5) }, CGRect(x: 1330, y: 5, width: 130, height: 40)),
        ("canto-pressionar", { $0.down(114, 5); $0.tracker.press(at: $0.time); $0.rest(0.15) }, CGRect(x: 1330, y: 5, width: 130, height: 40)),
        ("apps", { $0.down(40, 70); $0.slide(66, 70); $0.rest(0.3) }, CGRect(x: 450, y: 850, width: 500, height: 90)),
        ("abas", { $0.down(30, 4); $0.slide(62, 4); $0.tracker.press(at: $0.time); $0.rest(0.06) }, CGRect(x: 350, y: 5, width: 700, height: 80)),
        ("leque", { $0.down(6, 68); $0.slide(20, 46); $0.rest(0.3) }, CGRect(x: 0, y: 860, width: 90, height: 90)),
        ("leque-orienta", { $0.down(6, 68); $0.tracker.press(at: $0.time); $0.rest(0.3) }, CGRect(x: 150, y: 780, width: 60, height: 30)),
        ("janela", { $0.down(116, 69); $0.slide(30, 36); $0.rest(0.5) }, CGRect(x: 20, y: 60, width: 650, height: 700)),
        ("mapa", { $0.down(8, 6, 1.3); $0.slide(5, 36); $0.rest(0.4) }, CGRect(x: 520, y: 600, width: 440, height: 330)),
        ("disco", { mac in
            mac.config.layouts[Config.browsers] = [Zone(Action(.volume), side: .free, x: 47, y: 23, width: 28, height: 28)]
            mac.down(61, 28); mac.tracker.press(at: mac.time); mac.slide(68, 33)
        }, CGRect(x: 700, y: 440, width: 70, height: 70)),
        ("botao-na-borda", { mac in
            mac.config.layouts[Config.browsers] = [.strip(Action(.darkMode), .left, from: 30, length: 16)]
            mac.down(4, 38)
        }, CGRect(x: 0, y: 470, width: 150, height: 40)),
        ("sem-abas", { $0.tabs = []; $0.down(50, 4); $0.rest(0.3) }, CGRect(x: 640, y: 5, width: 180, height: 80))
    ]

    @Test func `cada controle cobre o seu lugar da tela`() throws {
        defer { Speech.shared.language = .english }
        for language in Language.allCases {
            Speech.shared.language = language
            for moment in Self.moments { try check(moment) }
        }
    }

    private func check(_ moment: (name: String, prepare: (StageMac) -> Void, area: CGRect)) throws {
        let mac = StageMac()
        moment.prepare(mac)
        #expect(mac.coverage(moment.area) > 0.8, "\(moment.name)")
        // Imagens para conferir a olho: SNAPSHOTS=pasta swift test --filter RenderTests
        guard let folder = snapshots(in: Speech.shared.language) else { return }
        let scale = 2.0, image = mac.image(scale: scale), whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let colors = [CGColor(red: 0.45, green: 0.50, blue: 0.59, alpha: 1), CGColor(red: 0.82, green: 0.85, blue: 0.90, alpha: 1)]
        context.drawLinearGradient(CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil)!, start: CGPoint(x: 0, y: whole.height), end: .zero, options: [])
        context.draw(image, in: whole)
        let png = try #require(NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:]))
        try png.write(to: folder.appending(path: "\(moment.name).png"))
    }

    @Test func `nada aparece sem um dedo parado num controle`() {
        mac.down(60, 40)
        #expect(mac.canvas().blobs.isEmpty)
    }

    @Test func `listas longas cabem na tela e o escolhido fica visível`() {
        mac.tabs = (1...40).map { "Aba número \($0)" }
        mac.down(98, 4)
        mac.rest(0.5)
        let chosen = mac.canvas().shapes.filter { $0.style.y > 0 && $0.box.z > 40 }
        #expect(chosen.count == 1)
        #expect(chosen[0].box.x > 60 && chosen[0].box.x < 1410)
    }
}

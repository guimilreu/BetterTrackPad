import AppKit
import QuartzCore
import TrackpadCore

/// A janela transparente sobre tudo, que nunca recebe cliques e só existe enquanto há um controle na tela.
final class Overlay {
    private final class LayerView: NSView {
        let metal = CAMetalLayer()
        override func makeBackingLayer() -> CALayer { metal }
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layerContentsRedrawPolicy = .never
        }
        required init?(coder: NSCoder) { fatalError() }
    }

    private let renderer: Renderer
    let panel: NSPanel
    private let view = LayerView(frame: .zero)
    private let engine: GestureEngine
    private unowned let mac: Mac
    private var link: CADisplayLink?
    private let clock: StageClock

    init?(engine: GestureEngine, mac: Mac, clock: StageClock) {
        guard let renderer = Renderer() else { return nil }
        (self.renderer, self.engine, self.mac, self.clock) = (renderer, engine, mac, clock)
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        (panel.ignoresMouseEvents, panel.isOpaque, panel.hasShadow) = (true, false, false)
        (panel.backgroundColor, panel.animationBehavior, panel.hidesOnDeactivate) = (.clear, .none, false)
        panel.contentView = view
        let layer = view.metal
        (layer.device, layer.pixelFormat, layer.isOpaque, layer.framebufferOnly) = (renderer.device, Renderer.format, false, true)
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    }

    /// Começa a desenhar, se houver o que mostrar.
    func wake() {
        guard link == nil, !engine.stage.isEmpty, let screen = NSScreen.underCursor else { return }
        mac.screen = screen
        let whole = screen.frame, free = screen.visibleFrame
        engine.visible = UnitRect(
            (free.minX - whole.minX) / whole.width, (whole.maxY - free.maxY) / whole.height, free.width / whole.width, free.height / whole.height
        )
        panel.setFrame(whole, display: false)
        renderer.sprites.scale = screen.backingScaleFactor
        view.metal.contentsScale = screen.backingScaleFactor
        view.metal.drawableSize = CGSize(width: whole.width * screen.backingScaleFactor, height: whole.height * screen.backingScaleFactor)
        engine.stage.calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        _ = clock.step(engine.stage)
        draw()
        panel.orderFrontRegardless()
        let link = view.displayLink(target: self, selector: #selector(frame))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func frame() {
        _ = clock.step(engine.stage)
        guard !engine.stage.isEmpty else {
            link?.invalidate()
            link = nil
            panel.orderOut(nil)
            panel.alphaValue = 1
            return
        }
        draw()
    }

    private func draw() {
        guard let drawable = view.metal.nextDrawable() else { return }
        let canvas = Painter.paint(engine.stage, focus: engine.focus, hint: engine.hint, scenery: mac, on: Canvas(size: panel.frame.size, sprites: renderer.sprites))
        renderer.draw(canvas, to: drawable.texture) { $0.present(drawable) }
    }

    /// Some por um instante, para não sair numa captura de tela.
    func conceal() {
        panel.alphaValue = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.panel.alphaValue = 1 }
    }
}

/// O tempo da animação. A sobreposição e a tela Montar desenham a mesma cena, e cada uma avança só o que falta.
final class StageClock {
    private var last = 0.0

    func step(_ stage: Stage) -> Bool {
        let now = CACurrentMediaTime(), elapsed = now - last
        last = now
        return stage.step(max(0, elapsed))
    }
}

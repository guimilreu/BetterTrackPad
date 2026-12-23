import SwiftUI
import TrackpadCore

/// O trackpad como uma forma escura cuja borda incha feito líquido, igual aos controles na tela.
struct Liquid: View, Animatable {
    var pad: CGRect
    /// O inchaço no controle da vez. Vazio quando some para dentro do trackpad.
    var bump: CGRect
    /// O controle na mão durante o arrasto: perto da borda, os dois se juntam.
    var drop: CGRect

    var animatableData: AnimatablePair<CGRect.AnimatableData, CGRect.AnimatableData> {
        get { AnimatablePair(bump.animatableData, drop.animatableData) }
        set { (bump.animatableData, drop.animatableData) = (newValue.first, newValue.second) }
    }

    static func radius(_ pad: CGRect) -> Double { pad.width * 0.05 }

    var body: some View {
        SwiftUI.Canvas { context, _ in
            // Borrar e cortar no meio do degradê junta as formas próximas, com a emenda arredondada.
            context.addFilter(.alphaThreshold(min: 0.5, color: Palette.ink))
            context.addFilter(.blur(radius: 13))
            context.drawLayer { layer in
                layer.fill(Path(roundedRect: pad, cornerRadius: Self.radius(pad)), with: .color(.black))
                for blob in [bump, drop] where blob.width > 1 && blob.height > 1 {
                    layer.fill(Path(roundedRect: blob, cornerRadius: min(blob.width, blob.height) / 2), with: .color(.black))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Os pontos do sensor, acesos onde os dedos estão de verdade.
struct PadDots: View {
    let controller: Controller
    var zones: [Zone]
    var hovered: UUID?
    var selected: UUID?
    /// Lugares que os textos ocupam, em milímetros.
    var covered: [CGRect] = []

    var body: some View {
        // Só anima enquanto há calor na tela.
        TimelineView(.animation(paused: !controller.isWarm)) { timeline in
            SwiftUI.Canvas { context, size in
                _ = timeline.date
                controller.stepScene()
                let heat = controller.engine.stage.heat, scale = size.width / Pad.width
                for row in 0..<Pad.rows {
                    for column in 0..<Pad.columns {
                        // Os quatro pontos dos cantos cairiam fora da curva.
                        if row == 0 || row == Pad.rows - 1, column == 0 || column == Pad.columns - 1 { continue }
                        let p = Pad.center(column: column, row: row), warm = heat.at(column: column, row: row), wave = heat.ripple(p)
                        let glow = (warm + wave * 0.6).clamped()
                        if glow < 0.1, covered.contains(where: { $0.contains(CGPoint(x: p.x, y: p.y)) }) { continue }
                        let zone = zones.first { $0.contains(p) }
                        var (rest, alpha) = zone == nil ? (0.17, 0.16) : (0.36, 0.6)
                        if let zone, zone.id == selected { (rest, alpha) = (0.62, 1) } else if let zone, zone.id == hovered { (rest, alpha) = (0.56, 1) }
                        let radius = (rest + glow * 1.35) * scale, dot = CGRect(x: p.x * scale - radius, y: p.y * scale - radius, width: radius * 2, height: radius * 2)
                        let color = glow > 0.07 ? Ink.heat(glow).color : zone?.id == selected && selected != nil ? Palette.hot : .white.opacity(alpha)
                        context.fill(Path(ellipseIn: dot), with: .color(color))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

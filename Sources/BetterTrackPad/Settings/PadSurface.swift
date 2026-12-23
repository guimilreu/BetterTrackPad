import SwiftUI
import TrackpadCore

/// O vidro do trackpad, com os pontos acendendo onde os dedos estão de verdade.
struct PadSurface: View {
    let controller: Controller
    /// Controles marcados com pontos frios.
    var marked: [Zone] = []

    var body: some View {
        // Só anima enquanto há calor na tela.
        TimelineView(.animation(paused: !controller.isWarm)) { timeline in
            SwiftUI.Canvas { context, size in
                _ = timeline.date
                controller.stepScene()
                let heat = controller.engine.stage.heat, scale = size.width / Pad.width
                for row in 0..<Pad.rows {
                    for column in 0..<Pad.columns {
                        let p = Pad.center(column: column, row: row), warm = heat.at(column: column, row: row), wave = heat.ripple(p)
                        let etched = marked.contains { $0.contains(p) }
                        let radius = ((etched ? 4 : 0) + (warm * 9.5 + wave * 5).clamped(0, 10.5)) * scale / 6
                        guard radius > 0.4 else { continue }
                        let alpha = ((etched ? 0.5 : 0) + warm * 2.2 + wave * 0.75).clamped()
                        let dot = CGRect(x: p.x * scale - radius, y: p.y * scale - radius, width: radius * 2, height: radius * 2)
                        context.fill(Path(ellipseIn: dot), with: .color(Ink.heat(warm, onMetal: true).color.opacity(alpha)))
                    }
                }
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 26)
                .fill(LinearGradient(colors: [Ink(0xC3CECF).color, Ink(0xD6DFDF).color], startPoint: .top, endPoint: .bottom))
                .strokeBorder(Ink(0x8E9B9C).color, lineWidth: 1.5)
                .shadow(color: .white.opacity(0.8), radius: 0, y: 1.5)
        }
        .accessibilityHidden(true)
    }
}

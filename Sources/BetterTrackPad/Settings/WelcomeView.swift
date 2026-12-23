import SwiftUI
import TrackpadCore

/// O primeiro uso: dar a permissão, experimentar um controle e pronto.
struct WelcomeView: View {
    let controller: Controller
    let finish: (_ openBuilder: Bool) -> Void
    @State private var hasAsked = false

    private enum Step { case permission, touch, press, done }
    private var step: Step {
        if controller.status == .needsPermission { return .permission }
        return controller.hasUsed ? .done : controller.hasShown ? .press : .touch
    }

    private static let practice = [Zone.strip(Action(.volume), .right, from: 14, length: 46)]

    var body: some View {
        // O trackpad entra cortado pela esquerda: só a borda direita importa agora.
        let pad = CGRect(x: -330, y: 38, width: 700, height: 700 * Pad.height / Pad.width)
        ZStack(alignment: .topLeading) {
            Liquid(pad: pad, bump: bump(pad), drop: CGRect(x: pad.midX, y: pad.midY, width: 0, height: 0))
            PadDots(controller: controller, zones: Self.practice, selected: step == .permission ? nil : Self.practice[0].id, covered: [CGRect(x: 58, y: 24, width: 38, height: 26)])
                .frame(width: pad.width, height: pad.height)
                .offset(x: pad.minX, y: pad.minY)
            Image(systemName: step == .done ? "checkmark" : "speaker.wave.2.fill")
                .font(.system(size: 24, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(step == .permission ? .white : Palette.onHot)
                .frame(width: 62, height: 62)
                .background { Circle().fill(Palette.hot).scaleEffect(step == .permission ? 0.01 : 1) }
                .position(x: pad.maxX + 8, y: pad.midY)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 14) {
                Text(title).font(.wide(34, .heavy)).lineSpacing(-1).fixedSize(horizontal: false, vertical: true)
                Text(text).font(.system(size: 15, weight: .medium)).lineSpacing(3).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true)
                buttons.padding(.top, 8)
            }
            .id(step)
            .transition(.opacity.combined(with: .offset(y: 14)))
            .frame(width: 370, alignment: .leading)
            .frame(maxHeight: .infinity)
            .offset(x: 474)
        }
        .frame(width: 900, height: 500, alignment: .topLeading)
        .foregroundStyle(Palette.ink)
        .background(.white)
        .clipped()
        .animation(.liquid, value: step)
        .ignoresSafeArea()
    }

    private func bump(_ pad: CGRect) -> CGRect {
        let radius = step == .press || step == .done ? 58.0 : 48
        return CGRect(x: pad.maxX + 8 - radius, y: pad.midY - radius, width: radius * 2, height: radius * 2)
    }

    private var title: String {
        switch step {
        case .permission: "Seu trackpad tem bordas. Use."
        case .touch: "Encoste na borda direita"
        case .press: "Agora aperte e deslize"
        case .done: "Pronto. É só isso."
        }
    }

    private var text: String {
        switch step {
        case .permission:
            hasAsked
                ? "Ligue o BetterTrackPad na lista de Acessibilidade. Esta janela percebe sozinha e continua."
                : "Cada borda e cada canto vira um controle: volume, brilho, apps, janelas. Para isso, o macOS pede a permissão de Acessibilidade. Nada sai do seu Mac, e o app não lê o que você digita."
        case .touch:
            controller.status == .noTrackpad ? "Nenhum trackpad encontrado. Conecte um para continuar." : "O volume aparece na borda da tela. Encostar só mostra: se você levantar o dedo, nada muda."
        case .press:
            "Aperte o trackpad até sentir o clique e deslize sem soltar. Só o clique usa um controle, então nada dispara sem querer."
        case .done:
            "Vale para todas as bordas e cantos. Se esquecer onde está cada coisa, pare o dedo num controle por um segundo: o mapa do trackpad sobe na tela."
        }
    }

    @ViewBuilder private var buttons: some View {
        switch step {
        case .permission:
            Button(hasAsked ? "Abrir Ajustes do Sistema" : "Dar permissão") {
                if hasAsked { Accessibility.openSettings() } else { Accessibility.request() }
                hasAsked = true
            }
            .buttonStyle(Pill(tone: .dark))
            .keyboardShortcut(.defaultAction)
        case .touch, .press:
            Button("Pular") { finish(false) }.buttonStyle(Pill(tone: .mist))
        case .done:
            @Bindable var preferences = controller.preferences
            VStack(alignment: .leading, spacing: 14) {
                Toggle("Abrir junto com o Mac", isOn: $preferences.opensAtLogin).toggleStyle(.switch).controlSize(.small).tint(Palette.hot).font(.system(size: 14, weight: .medium))
                HStack(spacing: 8) {
                    Button("Escolher os controles") { finish(true) }.buttonStyle(Pill(tone: .dark)).keyboardShortcut(.defaultAction)
                    Button("Fechar") { finish(false) }.buttonStyle(Pill(tone: .mist))
                }
            }
        }
    }
}

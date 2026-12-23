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
        HStack(spacing: 38) {
            VStack(alignment: .leading, spacing: 14) {
                Text(title).font(.wide(29)).lineSpacing(1).fixedSize(horizontal: false, vertical: true)
                Text(text).font(.system(size: 15)).lineSpacing(3).foregroundStyle(Palette.ice.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                buttons.padding(.top, 6)
            }
            .frame(width: 330, alignment: .leading)
            PadSurface(controller: controller, marked: Self.practice)
                .aspectRatio(Pad.width / Pad.height, contentMode: .fit)
                .frame(width: 370)
                .shadow(color: .black.opacity(0.35), radius: 24, y: 16)
                .overlay(alignment: .trailing) { if step == .touch || step == .press { arrow.offset(x: 30) } }
        }
        .padding(44)
        .frame(width: 830, height: 400)
        .foregroundStyle(Palette.ice)
        .background(Palette.desk)
        .animation(.snappy, value: step)
        .environment(\.colorScheme, .dark)
    }

    private var arrow: some View {
        Image(systemName: "arrow.left").font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.amber).accessibilityHidden(true)
    }

    private var title: String {
        switch step {
        case .permission: "As bordas do trackpad viram controles"
        case .touch: "Encoste na borda direita e espere"
        case .press: "Agora pressione e deslize"
        case .done: "É só isso"
        }
    }

    private var text: String {
        switch step {
        case .permission:
            hasAsked
                ? "Ligue o BetterTrackPad na lista de Acessibilidade. Esta janela percebe sozinha e continua."
                : "Para ficar com o clique dado num controle, em vez de entregá-lo ao app de trás, o macOS pede a permissão de Acessibilidade. Nada sai do seu Mac, e o app não lê o que você digita."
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
            .buttonStyle(SolidButton(onDark: true))
            .keyboardShortcut(.defaultAction)
        case .touch, .press:
            Button("Pular") { finish(false) }.buttonStyle(TextButton())
        case .done:
            @Bindable var preferences = controller.preferences
            VStack(alignment: .leading, spacing: 14) {
                Toggle("Abrir junto com o Mac", isOn: $preferences.opensAtLogin).toggleStyle(.checkbox)
                HStack(spacing: 20) {
                    Button("Escolher os controles") { finish(true) }.buttonStyle(SolidButton(onDark: true)).keyboardShortcut(.defaultAction)
                    Button("Fechar") { finish(false) }.buttonStyle(TextButton())
                }
            }
        }
    }
}

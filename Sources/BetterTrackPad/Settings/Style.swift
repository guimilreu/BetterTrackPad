import SwiftUI
import TrackpadCore

/// Branco, uma forma escura e cor quente só no que está escolhido.
enum Palette {
    static let ink = Ink(0x15181F).color
    static let soft = Ink(0x59606D).color
    static let mist = Ink(0xF1F2F5).color
    static let ice = Ink.ice.color
    static let hot = Ink.hot.color
    static let onHot = Ink.onHot.color
}

extension Font {
    static func wide(_ size: CGFloat, _ weight: Weight = .bold) -> Font { .system(size: size, weight: weight).width(.expanded) }
}

extension Animation {
    /// O mesmo balanço dos controles na tela.
    static let liquid = Animation.spring(duration: 0.42, bounce: 0.3)
}

/// O botão do app: uma pílula cheia.
struct Pill: ButtonStyle {
    enum Tone { case hot, dark, mist, ghost }
    var tone = Tone.ghost
    @State private var isHovered = false

    private var colors: (Color, Color) {
        switch tone {
        case .hot: (Palette.hot, Palette.onHot)
        case .dark: (Palette.ink, .white)
        case .mist: (Palette.mist, Palette.ink)
        case .ghost: (.white.opacity(isHovered ? 0.2 : 0.11), .white)
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 15)
            .frame(height: 34)
            .foregroundStyle(colors.1)
            .background(colors.0, in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.liquid, value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }
}

/// Opções lado a lado. A marca escorre de uma para a outra.
struct Choice<Value: Hashable>: View {
    let title: String
    @Binding var value: Value
    let options: [(Value, String)]
    @Namespace private var mark

    var body: some View {
        HStack(spacing: 14) {
            Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.7)).frame(width: 118, alignment: .leading)
            HStack(spacing: 0) {
                ForEach(options, id: \.0) { option, name in
                    let on = option == value
                    Button { withAnimation(.liquid) { value = option } } label: {
                        Text(name)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .foregroundStyle(on ? Palette.ink : .white)
                            .background { if on { Capsule().fill(.white).matchedGeometryEffect(id: "mark", in: mark) } }
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(3)
            .background(.white.opacity(0.1), in: .capsule)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

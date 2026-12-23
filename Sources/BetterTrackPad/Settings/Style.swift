import SwiftUI
import TrackpadCore

/// As cores da casca do Mac e da mesa, as mesmas em todas as janelas.
enum Palette {
    static let ink = Ink(0x1B2029).color
    static let soft = Ink(0x4B5361).color
    static let ice = Ink.ice.color
    static let hot = Ink(0xFF5A1F).color
    static let amber = Ink.hot.color
    static let metal = LinearGradient(colors: [Ink(0xCDD1D8).color, Ink(0xE1E4E9).color], startPoint: .top, endPoint: .bottom)
    static let desk = LinearGradient(colors: [Ink(0x2F3743).color, Ink(0x171B22).color], startPoint: .top, endPoint: .bottom)
}

extension Font {
    static func wide(_ size: CGFloat, _ weight: Weight = .semibold) -> Font { .system(size: size, weight: weight).width(Font.Width(0.1)) }
}

struct SolidButton: ButtonStyle {
    var onDark = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 17)
            .padding(.vertical, 10)
            .foregroundStyle(onDark ? Palette.ink : Palette.ice)
            .background(onDark ? Palette.ice : Palette.ink, in: .rect(cornerRadius: 12))
            .opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.8 : 1)
            .contentShape(.rect)
    }
}

struct TextButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .underline(color: .primary.opacity(0.35))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .padding(.vertical, 5)
            .contentShape(.rect)
    }
}

/// Opções lado a lado, com a escolhida preenchida.
struct Choice<Value: Hashable>: View {
    let title: String
    @Binding var value: Value
    let options: [(Value, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.soft)
            HStack(spacing: 2) {
                ForEach(options, id: \.0) { option, name in
                    let on = option == value
                    Button { value = option } label: {
                        Text(name)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 6)
                            .foregroundStyle(on ? Palette.ice : Palette.ink)
                            .background(on ? Palette.ink : .clear, in: .rect(cornerRadius: 9))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(2)
            .background(Palette.ink.opacity(0.1), in: .rect(cornerRadius: 11))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

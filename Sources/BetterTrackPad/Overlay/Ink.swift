import SwiftUI
import TrackpadCore

/// Uma cor pronta para o Metal.
nonisolated struct Ink: Equatable {
    var r, g, b: Float

    init(_ hex: UInt32) {
        (r, g, b) = (Float(hex >> 16 & 255) / 255, Float(hex >> 8 & 255) / 255, Float(hex & 255) / 255)
    }
    private init(_ r: Float, _ g: Float, _ b: Float) { (self.r, self.g, self.b) = (r, g, b) }

    static let ice = Ink(0xE8F4F2)
    /// Só o que está pressionado é quente.
    static let hot = Ink(0xFFB03A)
    static let onHot = Ink(0x1D1000)

    var color: Color { Color(red: Double(r), green: Double(g), blue: Double(b)) }

    static func heat(_ amount: Double, onMetal: Bool = false) -> Ink {
        let stops = onMetal ? metal : dark, t = Float(amount.clamped())
        let i = max(1, stops.firstIndex { $0.0 >= t } ?? stops.count - 1), (a, from) = stops[i - 1], (b, to) = stops[i]
        let k = min(1, max(0, (t - a) / (b - a)))
        return Ink(from.r + (to.r - from.r) * k, from.g + (to.g - from.g) * k, from.b + (to.b - from.b) * k)
    }
    private static let dark: [(Float, Ink)] = [(0, Ink(0x96B2B4)), (0.16, Ink(0xBE2864)), (0.42, Ink(0xF03E30)), (0.66, Ink(0xFF841C)), (0.86, Ink(0xFFD054)), (1, Ink(0xFFF6D2))]
    private static let metal: [(Float, Ink)] = [(0, Ink(0x748486)), (0.14, Ink(0x963462)), (0.4, Ink(0xDC263E)), (0.66, Ink(0xFA6414)), (0.88, Ink(0xFFB024)), (1, Ink(0xFFD66E))]
}

import AppKit
import TrackpadCore

/// Lista do que desenhar num quadro. Em pontos, com a origem em cima à esquerda.
struct Canvas {
    /// Pedaço do líquido: tudo que nasce perto da moldura se funde a ela.
    struct Blob { var box: SIMD4<Float>; var shape: SIMD4<Float> }
    struct Shape { var box: SIMD4<Float>; var style: SIMD4<Float>; var color: SIMD4<Float> }
    struct Stamp { var sprite: Sprite; var box: SIMD4<Float>; var color: SIMD4<Float> }

    enum Alignment { case left, center, right }
    nonisolated static let maxBlobs = 24

    let width, height: Double
    /// Tamanho da interface: cresce um pouco em telas maiores.
    let unit: Double
    let sprites: Sprites
    var melt: Double
    var solid = 1.0
    private(set) var blobs: [Blob] = []
    private(set) var shapes: [Shape] = []
    private(set) var stamps: [Stamp] = []

    init(size: CGSize, sprites: Sprites) {
        (width, height) = (size.width, size.height)
        unit = (size.width / 1470).clamped(0.9, 1.45)
        melt = 44 * unit
        self.sprites = sprites
    }

    // MARK: Líquido

    mutating func blob(_ x: Double, _ y: Double, _ halfWidth: Double, _ halfHeight: Double, radius: Double, melt: Double = 26) {
        guard blobs.count < Self.maxBlobs, halfWidth > 0, halfHeight > 0 else { return }
        blobs.append(Blob(box: SIMD4(Float(x), Float(y), Float(halfWidth), Float(halfHeight)), shape: SIMD4(Float(min(radius, halfWidth, halfHeight)), Float(melt), 0, 0)))
    }
    mutating func blob(from x0: Double, _ y0: Double, to x1: Double, _ y1: Double, radius: Double, melt: Double = 26) {
        blob((x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2, radius: radius, melt: melt)
    }

    // MARK: Formas

    private func premultiplied(_ ink: Ink, _ alpha: Double) -> SIMD4<Float> {
        let a = Float(alpha.clamped())
        return SIMD4(ink.r * a, ink.g * a, ink.b * a, a)
    }

    /// `stroke` zero é preenchido.
    mutating func rect(_ x: Double, _ y: Double, _ halfWidth: Double, _ halfHeight: Double, radius: Double, stroke: Double = 0, _ ink: Ink, alpha: Double = 1) {
        guard alpha > 0.01, halfWidth > 0.2, halfHeight > 0.2 else { return }
        shapes.append(Shape(
            box: SIMD4(Float(x), Float(y), Float(halfWidth), Float(halfHeight)),
            style: SIMD4(Float(min(radius, halfWidth, halfHeight)), Float(stroke), 0, 0), color: premultiplied(ink, alpha)
        ))
    }
    mutating func dot(_ x: Double, _ y: Double, _ radius: Double, _ ink: Ink, alpha: Double = 1) {
        rect(x, y, radius, radius, radius: radius, ink, alpha: alpha)
    }

    // MARK: Ícones e textos

    mutating func symbol(_ name: String, _ x: Double, _ y: Double, _ size: Double, _ ink: Ink, alpha: Double = 1) {
        guard alpha > 0.01, let sprite = sprites.symbol(name, size: size) else { return }
        stamp(sprite, x, y, ink, alpha)
    }

    mutating func text(_ text: String, _ x: Double, _ y: Double, _ size: Double, _ ink: Ink = .ice, alpha: Double = 1, weight: NSFont.Weight = .semibold, align: Alignment = .center, wide: Bool = true) {
        guard alpha > 0.01, let sprite = sprites.text(text, size: size, weight: weight, wide: wide) else { return }
        stamp(sprite, align == .center ? x : align == .left ? x + sprite.size.width / 2 : x - sprite.size.width / 2, y, ink, alpha)
    }

    /// Texto em até duas linhas, centralizado.
    mutating func paragraph(_ text: String, _ x: Double, _ y: Double, width: Double, _ size: Double, _ ink: Ink = .ice, alpha: Double = 1) {
        guard alpha > 0.01, let sprite = sprites.paragraph(text, size: size, width: width) else { return }
        stamp(sprite, x, y, ink, alpha)
    }

    mutating func image(_ image: NSImage, key: String, _ x: Double, _ y: Double, _ size: Double, alpha: Double = 1) {
        guard alpha > 0.01, let sprite = sprites.image(image, key: key) else { return }
        stamps.append(Stamp(sprite: sprite, box: SIMD4(Float(x), Float(y), Float(size / 2), Float(size / 2)), color: SIMD4(repeating: Float(alpha.clamped()))))
    }

    private mutating func stamp(_ sprite: Sprite, _ x: Double, _ y: Double, _ ink: Ink, _ alpha: Double) {
        // Em meio pixel o texto fica borrado.
        let q = sprites.scale, left = ((x - sprite.size.width / 2) * q).rounded() / q, top = ((y - sprite.size.height / 2) * q).rounded() / q
        let halfWidth = sprite.size.width / 2, halfHeight = sprite.size.height / 2
        stamps.append(Stamp(sprite: sprite, box: SIMD4(Float(left + halfWidth), Float(top + halfHeight), Float(halfWidth), Float(halfHeight)), color: premultiplied(ink, alpha)))
    }

    func widthOf(_ text: String, _ size: Double, weight: NSFont.Weight = .semibold, wide: Bool = true) -> Double {
        (sprites.text(text, size: size, weight: weight, wide: wide)?.size.width).map(Double.init) ?? 0
    }
}

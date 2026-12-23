import AppKit
import Metal

/// Um texto ou ícone já desenhado, em branco, para ser tingido na hora.
final class Sprite {
    let texture: any MTLTexture
    let size: CGSize
    init(texture: any MTLTexture, size: CGSize) { (self.texture, self.size) = (texture, size) }
}

/// Guarda os textos e ícones já desenhados. Quase todos se repetem de um quadro para o outro.
final class Sprites {
    private enum Key: Hashable {
        case symbol(String, Double)
        case text(String, Double, CGFloat, Bool)
        case paragraph(String, Double, Double)
        case image(String)
    }

    let device: any MTLDevice
    var scale = 2.0 { didSet { if scale != oldValue { cache.removeAll() } } }
    private var cache: [Key: Sprite] = [:]

    init(device: any MTLDevice) { self.device = device }

    private func cached(_ key: Key, _ make: () -> Sprite?) -> Sprite? {
        if let sprite = cache[key] { return sprite }
        // Um ajuste fino passa por centenas de números; o que já saiu da tela não precisa ficar.
        if cache.count > 400 { cache.removeAll() }
        let sprite = make()
        cache[key] = sprite
        return sprite
    }

    private func render(_ size: CGSize, _ draw: (CGRect) -> Void) -> Sprite? {
        let width = Int((size.width * scale).rounded(.up)), height = Int((size.height * scale).rounded(.up))
        guard width > 0, height > 0, width < 4096, height < 4096,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        draw(CGRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        guard let data = context.data, let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: data, bytesPerRow: width * 4)
        return Sprite(texture: texture, size: CGSize(width: Double(width) / scale, height: Double(height) / scale))
    }

    func symbol(_ name: String, size: Double) -> Sprite? {
        cached(.symbol(name, size)) {
            let configuration = NSImage.SymbolConfiguration(pointSize: size * 0.74, weight: .semibold).applying(.init(paletteColors: [.white]))
            guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else { return nil }
            return render(image.size) { image.draw(in: $0) }
        }
    }

    private func font(_ size: Double, _ weight: NSFont.Weight, wide: Bool) -> NSFont {
        let font = NSFont.systemFont(ofSize: size, weight: weight, width: wide ? NSFont.Width(0.1) : .standard)
        // Algarismos da mesma largura: o número muda sem o texto tremer.
        let descriptor = font.fontDescriptor.addingAttributes([.featureSettings: [[NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType, .selectorIdentifier: kMonospacedNumbersSelector]]])
        return NSFont(descriptor: descriptor, size: size) ?? font
    }

    func text(_ text: String, size: Double, weight: NSFont.Weight, wide: Bool) -> Sprite? {
        cached(.text(text, size, weight.rawValue, wide)) {
            let string = NSAttributedString(string: text, attributes: [.font: font(size, weight, wide: wide), .foregroundColor: NSColor.white])
            let measured = string.size()
            return render(CGSize(width: ceil(measured.width), height: ceil(measured.height))) { _ in string.draw(at: .zero) }
        }
    }

    func paragraph(_ text: String, size: Double, width: Double) -> Sprite? {
        cached(.paragraph(text, size, width)) {
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            style.lineBreakMode = .byWordWrapping
            let string = NSAttributedString(string: text, attributes: [.font: font(size, .medium, wide: false), .foregroundColor: NSColor.white, .paragraphStyle: style])
            let line = ceil(size * 1.24), options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
            let bounds = string.boundingRect(with: CGSize(width: width, height: line * 2), options: options)
            return render(CGSize(width: width, height: min(ceil(bounds.height), line * 2))) { string.draw(with: $0, options: options) }
        }
    }

    func image(_ image: NSImage, key: String) -> Sprite? {
        cached(.image(key)) { render(CGSize(width: 96, height: 96)) { image.draw(in: $0) } }
    }
}

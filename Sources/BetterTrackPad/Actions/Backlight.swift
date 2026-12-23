import AppKit

/// Brilho da tela, pelo mesmo caminho das teclas de brilho.
enum ScreenBrightness {
    private static let library = SystemLibrary("DisplayServices")
    private static let read = library.function("DisplayServicesGetBrightness", as: (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self)
    private static let write = library.function("DisplayServicesSetBrightness", as: (@convention(c) (CGDirectDisplayID, Float) -> Int32).self)
    private static let canChange = library.function("DisplayServicesCanChangeBrightness", as: (@convention(c) (CGDirectDisplayID) -> Bool).self)

    /// A tela do cursor, ou a do próprio Mac quando ela não tem controle de brilho.
    private static var display: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &count)
        let active = ids.prefix(Int(count)), current = NSScreen.underCursor?.displayID
        return ([current].compactMap { $0 } + active.sorted { CGDisplayIsBuiltin($0) > CGDisplayIsBuiltin($1) }).first { canChange?($0) ?? false }
    }

    static var value: Double? {
        guard let display, let read else { return nil }
        var value: Float = 0
        return read(display, &value) == 0 ? Double(value) : nil
    }

    static func set(_ value: Double) {
        if let display { _ = write?(display, Float(value)) }
    }
}

/// Luz do teclado.
enum KeyboardLight {
    private static let client: NSObject? = {
        _ = SystemLibrary("CoreBrightness")
        return (NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type)?.init()
    }()
    private static let keyboard: UInt64? = {
        let ids = client?.perform(Selector(("copyKeyboardBacklightIDs")))?.takeRetainedValue() as? [NSNumber]
        return ids?.first?.uint64Value
    }()
    private static func method<T>(_ name: String, as type: T.Type) -> (NSObject, Selector, T)? {
        let selector = Selector((name))
        guard let client, client.responds(to: selector), let code = client.method(for: selector) else { return nil }
        return (client, selector, unsafeBitCast(code, to: type))
    }

    static var value: Double? {
        guard let keyboard, let (client, selector, read) = method("brightnessForKeyboard:", as: (@convention(c) (NSObject, Selector, UInt64) -> Float).self) else { return nil }
        return Double(read(client, selector, keyboard))
    }

    static func set(_ value: Double) {
        guard let keyboard, let (client, selector, write) = method("setBrightness:forKeyboard:", as: (@convention(c) (NSObject, Selector, Float, UInt64) -> Bool).self) else { return }
        _ = write(client, selector, Float(value), keyboard)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value }

    static var underCursor: NSScreen? {
        let cursor = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(cursor, $0.frame, false) } ?? main
    }

    /// O quadro na escala da Acessibilidade, com a origem em cima à esquerda da tela principal.
    func flipped(_ rect: NSRect) -> CGRect {
        CGRect(x: rect.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - rect.maxY, width: rect.width, height: rect.height)
    }
}

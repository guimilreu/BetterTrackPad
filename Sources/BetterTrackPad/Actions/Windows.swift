import AppKit
import TrackpadCore

/// Acesso curto aos atributos de Acessibilidade.
nonisolated struct Element: @unchecked Sendable {
    let ref: AXUIElement

    init(_ ref: AXUIElement) { self.ref = ref }
    init(app: pid_t) {
        ref = AXUIElementCreateApplication(app)
        // Um app travado não pode travar este junto.
        AXUIElementSetMessagingTimeout(ref, 0.5)
    }

    func value(_ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(ref, name as CFString, &result) == .success ? result : nil
    }
    func element(_ name: String) -> Element? {
        guard let found = value(name), CFGetTypeID(found) == AXUIElementGetTypeID() else { return nil }
        return Element(found as! AXUIElement)
    }
    var children: [Element] { (value(kAXChildrenAttribute) as? [AXUIElement] ?? []).map(Element.init) }
    var role: String { value(kAXRoleAttribute) as? String ?? "" }

    @discardableResult func set(_ name: String, _ new: CFTypeRef) -> Bool { AXUIElementSetAttributeValue(ref, name as CFString, new) == .success }
    func set(position: CGPoint) {
        var position = position
        if let value = AXValueCreate(.cgPoint, &position) { set(kAXPositionAttribute, value) }
    }
    func set(size: CGSize) {
        var size = size
        if let value = AXValueCreate(.cgSize, &size) { set(kAXSizeAttribute, value) }
    }
    func press() { AXUIElementPerformAction(ref, kAXPressAction as CFString) }
}

nonisolated enum Windows {
    /// Fala com os outros apps fora da linha principal: ela também move o cursor, e não pode esperar por ninguém.
    static let queue = DispatchQueue(label: "accessibility", qos: .userInteractive)

    static func focused(of app: pid_t) -> Element? {
        let app = Element(app: app)
        return app.element(kAXFocusedWindowAttribute) ?? app.element(kAXMainWindowAttribute)
    }

    static let gap = 8.0

    /// Onde a janela fica, dentro da área livre da tela.
    static func frame(for region: UnitRect, in area: CGRect) -> CGRect {
        CGRect(x: area.minX + region.x * area.width, y: area.minY + region.y * area.height, width: region.width * area.width, height: region.height * area.height)
            .insetBy(dx: gap / 2, dy: gap / 2)
            .integral
    }

    static func place(app: pid_t, in frame: CGRect) {
        queue.async {
            guard let window = focused(of: app), window.value("AXFullScreen") as? Bool != true else { return }
            // Com este modo ligado, alguns apps animam cada mudança e param no meio do caminho.
            let owner = Element(app: app), enhanced = "AXEnhancedUserInterface"
            let animated = owner.value(enhanced) as? Bool == true
            if animated { owner.set(enhanced, kCFBooleanFalse) }
            // Tamanho, posição e tamanho: ao mudar de tela, o macOS limita o primeiro ao espaço da tela antiga.
            window.set(size: frame.size)
            window.set(position: frame.origin)
            window.set(size: frame.size)
            if animated { owner.set(enhanced, kCFBooleanTrue) }
        }
    }
}

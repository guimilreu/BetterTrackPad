import AppKit

/// Fica entre o trackpad e os apps: entrega o clique ao controle que está na tela e segura o cursor durante o ajuste.
final class PointerTap {
    /// Devolve `true` para ficar com o clique.
    var onPress: ((Double) -> Bool)?
    var onRelease: (() -> Void)?

    private var clicks: CFMachPort?
    // Só fica ligada enquanto o cursor espera: ver cada movimento do mouse o tempo todo custaria energia à toa.
    private var motion: CFMachPort?
    private var swallowing = false
    private var anchor = CGPoint.zero
    private(set) var isFrozen = false

    /// Marca os eventos que o próprio app cria, para não segurá-los.
    nonisolated static let signature: Int64 = 0x4254_5041

    var isRunning: Bool { clicks != nil }

    /// Falha sem a permissão de Acessibilidade.
    func start() -> Bool {
        guard clicks == nil else { return true }
        clicks = makeTap([.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp])
        motion = makeTap([.mouseMoved, .leftMouseDragged, .rightMouseDragged, .scrollWheel])
        guard let clicks, let motion else { stop(); return false }
        CGEvent.tapEnable(tap: motion, enable: false)
        CGEvent.tapEnable(tap: clicks, enable: true)
        return true
    }

    func stop() {
        freeze(false)
        for tap in [clicks, motion] {
            guard let tap else { continue }
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        (clicks, motion, swallowing) = (nil, nil, false)
    }

    /// O cursor também espera entre pressionar e soltar um controle.
    func freeze(_ wanted: Bool) {
        let wanted = wanted || swallowing
        guard wanted != isFrozen, let motion else { return }
        isFrozen = wanted
        if wanted { anchor = CGEvent(source: nil)?.location ?? .zero }
        CGAssociateMouseAndMouseCursorPosition(wanted ? 0 : 1)
        CGEvent.tapEnable(tap: motion, enable: wanted)
    }

    private func makeTap(_ types: [CGEventType]) -> CFMachPort? {
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }
        let callback: CGEventTapCallBack = { _, type, event, info in
            guard let info else { return Unmanaged.passUnretained(event) }
            let keep = MainActor.assumeIsolated { Unmanaged<PointerTap>.fromOpaque(info).takeUnretainedValue().handle(type, event) }
            return keep ? Unmanaged.passUnretained(event) : nil
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        return tap
    }

    /// Devolve `false` para o evento não chegar aos apps.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if event.getIntegerValueField(.eventSourceUserData) == Self.signature { return true }
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // O macOS desliga quem demora a responder. Sem religar, os controles parariam em silêncio.
            // Desligar por conta própria também gera este aviso: mexer em quem já está certo criaria um laço sem fim.
            for (tap, wanted) in [(clicks, true), (motion, isFrozen)] {
                if let tap, wanted, !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }
            }
            return true
        case .leftMouseDown, .rightMouseDown:
            swallowing = onPress?(ProcessInfo.processInfo.systemUptime) ?? false
            if swallowing { freeze(true) }
            return !swallowing
        case .leftMouseUp, .rightMouseUp:
            let mine = swallowing
            swallowing = false
            onRelease?()
            return !mine
        default:
            guard isFrozen else { return true }
            if type != .scrollWheel, hypot(event.location.x - anchor.x, event.location.y - anchor.y) > 1 { CGWarpMouseCursorPosition(anchor) }
            return false
        }
    }
}

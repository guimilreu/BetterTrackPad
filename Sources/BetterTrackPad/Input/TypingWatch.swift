import AppKit

/// Avisa que alguém está digitando, sem olhar qual tecla foi.
///
/// O macOS tem um contador de teclas que dispensaria isto, mas ele só atualiza meio segundo depois:
/// tarde demais para a palma que encosta no meio de uma palavra.
final class TypingWatch {
    var onKey: (() -> Void)?
    private(set) var lastKey = -Double.infinity
    private var tap: CFMachPort?

    func start() {
        guard tap == nil else { return }
        let callback: CGEventTapCallBack = { _, type, event, info in
            if let info { MainActor.assumeIsolated { Unmanaged<TypingWatch>.fromOpaque(info).takeUnretainedValue().handle(type, event) } }
            return Unmanaged.passUnretained(event)
        }
        // Só escuta: a tecla segue para o app em uso sem esperar por este.
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly, eventsOfInterest: 1 << CGEventMask(CGEventType.keyDown.rawValue), callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    }

    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        CFMachPortInvalidate(tap)
        self.tap = nil
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        guard type == .keyDown else {
            // O macOS desliga quem demora a responder.
            if let tap, !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        // As teclas que o próprio app aperta e os atalhos com ⌘ não são digitação.
        guard event.getIntegerValueField(.eventSourceUserData) != PointerTap.signature, !event.flags.contains(.maskCommand) else { return }
        lastKey = ProcessInfo.processInfo.systemUptime
        onKey?()
    }
}

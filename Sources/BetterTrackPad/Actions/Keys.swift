import AppKit
import Carbon.HIToolbox
import TrackpadCore

/// Teclas apertadas pelo app.
enum Keys {
    struct Combo: Equatable {
        var code: CGKeyCode
        var flags: CGEventFlags

        init(_ code: Int, _ flags: CGEventFlags = []) {
            self.code = CGKeyCode(code)
            self.flags = flags
        }

        /// Como fica guardado na configuração: código da tecla e modificadores.
        init?(stored: String) {
            let parts = stored.split(separator: ":").compactMap { UInt64($0) }
            guard parts.count == 2, parts[0] < 256 else { return nil }
            (code, flags) = (CGKeyCode(parts[0]), CGEventFlags(rawValue: parts[1]))
        }
        var stored: String { "\(code):\(flags.rawValue)" }

        init(_ event: NSEvent) {
            var flags: CGEventFlags = []
            if event.modifierFlags.contains(.command) { flags.insert(.maskCommand) }
            if event.modifierFlags.contains(.shift) { flags.insert(.maskShift) }
            if event.modifierFlags.contains(.option) { flags.insert(.maskAlternate) }
            if event.modifierFlags.contains(.control) { flags.insert(.maskControl) }
            self.init(Int(event.keyCode), flags)
        }

        /// "⌘⇧K", na ordem em que os menus do macOS escrevem.
        func name(_ characters: String?) -> String {
            let symbols: [(CGEventFlags, String)] = [(.maskControl, "⌃"), (.maskAlternate, "⌥"), (.maskShift, "⇧"), (.maskCommand, "⌘")]
            let special: [Int: String] = [
                kVK_Space: "Espaço", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Escape: "⎋", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
                kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
                kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
                kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20"
            ]
            return symbols.filter { flags.contains($0.0) }.map(\.1).joined() + (special[Int(code)] ?? characters?.uppercased() ?? "?")
        }
    }

    private static let source: CGEventSource? = {
        let source = CGEventSource(stateID: .hidSystemState)
        source?.localEventsSuppressionInterval = 0
        return source
    }()

    static func press(_ combo: Combo) {
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: combo.code, keyDown: down) else { continue }
            // As setas chegam aos apps com estas marcas quando vêm do teclado.
            let arrow = [kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow].contains(Int(combo.code))
            event.flags = arrow ? combo.flags.union([.maskNumericPad, .maskSecondaryFn]) : combo.flags
            event.setIntegerValueField(.eventSourceUserData, value: PointerTap.signature)
            event.post(tap: .cghidEventTap)
        }
    }

    /// As teclas de mídia, que o macOS entrega a quem está tocando.
    enum Media: Int { case play = 16, next = 17, previous = 18 }

    static func press(_ media: Media) {
        for down in [true, false] {
            let state = down ? 0xA : 0xB
            NSEvent.otherEvent(
                with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)), timestamp: 0, windowNumber: 0, context: nil,
                subtype: 8, data1: media.rawValue << 16 | state << 8, data2: -1
            )?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    /// Rola o que está sob o cursor.
    static func scroll(by points: Double) {
        guard let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: Int32(points), wheel2: 0, wheel3: 0) else { return }
        event.setIntegerValueField(.eventSourceUserData, value: PointerTap.signature)
        event.post(tap: .cghidEventTap)
    }

    /// Um atalho do próprio macOS, na combinação que a pessoa tiver escolhido em Ajustes do Sistema.
    static func pressSystemShortcut(_ id: Int, standard: Combo) {
        let saved = UserDefaults(suiteName: "com.apple.symbolichotkeys")?.dictionary(forKey: "AppleSymbolicHotKeys")?["\(id)"] as? [String: Any]
        let numbers = (saved?["value"] as? [String: Any])?["parameters"] as? [Int]
        if let numbers, numbers.count == 3, numbers[1] < 256 { press(Combo(numbers[1], CGEventFlags(rawValue: UInt64(numbers[2])))) } else { press(standard) }
    }
}

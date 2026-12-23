import AppKit
import Carbon.HIToolbox
import TrackpadCore

/// Avança e volta o que está tocando no app em uso.
final class Player {
    /// Nestes dá para mover a faixa de verdade; nos outros, valem as setas do teclado.
    private static let scriptable = ["com.apple.Music", "com.spotify.client"]
    private let queue = DispatchQueue(label: "player", qos: .userInitiated)
    private var pending = 0.0
    private var isSending = false

    /// Uma passada inteira vale 90 segundos ou 18 setas.
    private static let seconds = 90.0, presses = 18.0

    static func text(_ value: Double, app: NSRunningApplication?, signed: (Double) -> String) -> String {
        scriptable.contains(app?.bundleIdentifier ?? "") ? signed(value * seconds) + " s" : signed(value * presses)
    }

    func move(by step: Double, in app: NSRunningApplication?) {
        pending += step
        if let id = app?.bundleIdentifier, Self.scriptable.contains(id) { seek(id) } else { arrows() }
    }

    private func arrows() {
        let size = 1 / Self.presses
        while abs(pending) >= size {
            Keys.press(Keys.Combo(pending > 0 ? kVK_RightArrow : kVK_LeftArrow))
            pending -= pending > 0 ? size : -size
        }
    }

    /// Junta o que andou enquanto o app responde, em vez de enfileirar um pedido por quadro.
    private func seek(_ id: String) {
        guard !isSending, abs(pending) * Self.seconds >= 1 else { return }
        let seconds = pending * Self.seconds
        (pending, isSending) = (0, true)
        let source = "tell application id \"\(id)\" to set player position to (player position + (\(seconds)))"
        queue.async {
            NSAppleScript(source: source)?.executeAndReturnError(nil)
            DispatchQueue.main.async {
                self.isSending = false
                self.seek(id)
            }
        }
    }
}

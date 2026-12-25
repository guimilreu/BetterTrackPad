import AppKit
import Carbon.HIToolbox
import TrackpadCore

/// Avança e volta o que está tocando no app em uso.
final class Player {
    nonisolated struct Playback: Sendable {
        var position: Double
        /// Zero quando o app não informa, como numa rádio.
        var length: Double
        var isPlaying: Bool
    }

    /// A conversa com o app que toca, separada para os testes usarem um de mentira.
    nonisolated struct Remote: Sendable {
        var read: @Sendable (_ app: String) -> Playback?
        var write: @Sendable (_ app: String, _ position: Double) -> Void
    }

    /// De onde a passada começou. A posição final é sempre calculada a partir daqui.
    private struct Anchor {
        let app: String
        let playback: Playback
        let time: Double
    }

    /// Nestes dá para mover a faixa de verdade; nos outros, valem as setas do teclado.
    private static let scriptable = ["com.apple.Music", "com.spotify.client"]
    private let queue = DispatchQueue(label: "player", qos: .userInitiated)
    private let remote: Remote
    private var pending = 0.0
    private var anchor: Anchor?
    /// Quanto do que andou já foi pedido ao app, e quando.
    private var sent = 0.0
    private var lastSent = 0.0
    private var isBusy = false

    /// Uma passada inteira vale 90 segundos ou 18 setas.
    private static let seconds = 90.0, presses = 18.0

    init(remote: Remote = .scripts) { self.remote = remote }

    static func text(_ value: Double, app: NSRunningApplication?, signed: (Double) -> String) -> String {
        scriptable.contains(app?.bundleIdentifier ?? "") ? signed(value * seconds) + " s" : signed(value * presses)
    }

    func move(by step: Double, in app: String?) {
        pending += step
        if let app, Self.scriptable.contains(app) { seek(app) } else { arrows() }
    }

    /// Um toque novo: a pessoa pode ter trocado de faixa. Logo depois de um pedido a leitura ainda estaria velha.
    func forget() {
        guard now - lastSent > 0.5 else { return }
        (anchor, pending, sent) = (nil, 0, 0)
    }

    private func arrows() {
        let size = 1 / Self.presses
        while abs(pending) >= size {
            Keys.press(Keys.Combo(pending > 0 ? kVK_RightArrow : kVK_LeftArrow))
            pending -= pending > 0 ? size : -size
        }
    }

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    /// O Spotify demora a atualizar a posição que informa. Ler de novo a cada pedido somaria sobre um valor velho
    /// e perderia quase todo o caminho, então a posição é lida uma vez e os pedidos seguintes são contados dela.
    private func seek(_ app: String) {
        guard !isBusy else { return }
        if let anchor, anchor.app != app || now - lastSent > 2 {
            // Parou de deslizar: a faixa pode ter mudado, e a leitura já alcançou o último pedido.
            pending -= sent
            (self.anchor, sent) = (nil, 0)
        }
        guard abs(pending - sent) * Self.seconds >= 0.5 else { return }
        isBusy = true
        let remote = remote
        guard let anchor else {
            queue.async {
                let playback = remote.read(app)
                DispatchQueue.main.async {
                    self.isBusy = false
                    guard let playback else { self.pending = 0; return }
                    (self.anchor, self.lastSent) = (Anchor(app: app, playback: playback, time: self.now), self.now)
                    self.seek(app)
                }
            }
            return
        }
        let start = anchor.playback, elapsed = start.isPlaying ? now - anchor.time : 0
        // Passar do fim pularia para a próxima faixa, e voltar o dedo mexeria nela.
        let end = start.length > 0 ? max(0, start.length - 1) : .infinity
        let target = (start.position + elapsed + pending * Self.seconds).clamped(0, end)
        (sent, lastSent) = (pending, now)
        queue.async {
            remote.write(app, target)
            DispatchQueue.main.async {
                self.isBusy = false
                self.seek(app)
            }
        }
    }
}

nonisolated extension Player.Remote {
    static let scripts = Player.Remote(
        read: { app in
            let source = """
            tell application id "\(app)"
                set span to 0
                try
                    set span to duration of current track
                end try
                return {player position, span, player state is playing}
            end tell
            """
            guard let reply = NSAppleScript(source: source)?.executeAndReturnError(nil), reply.numberOfItems == 3, let position = reply.atIndex(1) else { return nil }
            // O Spotify conta a duração em milésimos, e o Music em segundos.
            let length = (reply.atIndex(2)?.doubleValue ?? 0) / (app == "com.spotify.client" ? 1000 : 1)
            return Player.Playback(position: position.doubleValue, length: length, isPlaying: reply.atIndex(3)?.booleanValue ?? false)
        },
        write: { app, position in
            _ = NSAppleScript(source: "tell application id \"\(app)\" to set player position to \(position)")?.executeAndReturnError(nil)
        }
    )
}

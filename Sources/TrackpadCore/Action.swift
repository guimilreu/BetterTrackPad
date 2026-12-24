import Foundation

public nonisolated enum Kind: Sendable {
    /// Ajusta um valor deslizando: volume, brilho, zoom.
    case level
    /// Faz uma coisa só: tocar, silenciar, abrir um app.
    case button
    /// Escolhe um item de uma lista: apps, abas.
    case pick
    /// Quatro atalhos num canto.
    case fan
    /// O trackpad vira a tela e a janela vai para o lugar escolhido.
    case window

    /// Nestes, deslizar já escolhe alguma coisa na tela. Nos outros, o dedo solto continua movendo o cursor.
    public var choosesBySliding: Bool { self == .pick || self == .fan || self == .window }
}

public nonisolated struct Action: Hashable, Codable, Sendable {
    public enum ID: String, Codable, CaseIterable, Sendable {
        case volume, brightness, keyboardLight, microphone, timeline, zoom, scroll
        case apps, tabs, fan, window
        case playPause, nextTrack, previousTrack, mute, muteMicrophone
        case screenshot, screenshotArea, missionControl, showDesktop, darkMode, focus, lockScreen
        case openApp, openLink, keystroke, shortcut
    }

    /// O que falta a pessoa informar para a ação valer.
    public enum Parameter: Sendable { case app, link, keystroke, shortcut }

    public var id: ID
    /// Caminho do app, endereço, combinação de teclas ou nome do atalho.
    public var value: String?
    /// O nome do que `value` aponta: o app, o site, as teclas ou o atalho.
    public var title: String?

    public init(_ id: ID, value: String? = nil, title: String? = nil) {
        self.id = id
        self.value = value
        self.title = title
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decode(ID.self, forKey: .id)
        value = try box.decodeIfPresent(String.self, forKey: .value)
        title = try box.decodeIfPresent(String.self, forKey: .title)
        // A versão 1.0 guardava "Abrir Safari". Agora o verbo segue o idioma, e só o nome é guardado.
        if id == .openApp || id == .openLink, let title, title.hasPrefix("Abrir ") { self.title = String(title.dropFirst(6)) }
    }

    @MainActor public var name: String {
        guard let title, !title.isEmpty else { return id.name }
        return id == .openApp || id == .openLink ? say("Open \(title)", "Abrir \(title)", "Abrir \(title)") : title
    }
    public var kind: Kind { id.kind }
    public var needsValue: Bool { id.parameter != nil && (value ?? "").isEmpty }
}

public nonisolated extension Action.ID {
    var kind: Kind {
        switch self {
        case .volume, .brightness, .keyboardLight, .microphone, .timeline, .zoom, .scroll: .level
        case .apps, .tabs: .pick
        case .fan: .fan
        case .window: .window
        default: .button
        }
    }

    /// Não há um valor atual para mostrar: o controle só anda para um lado ou para o outro.
    var isRelative: Bool { self == .timeline || self == .zoom || self == .scroll }

    var parameter: Action.Parameter? {
        switch self {
        case .openApp: .app
        case .openLink: .link
        case .keystroke: .keystroke
        case .shortcut: .shortcut
        default: nil
        }
    }

    @MainActor var name: String {
        switch self {
        case .volume: say("Volume", "Volume", "Volumen")
        case .brightness: say("Brightness", "Brilho", "Brillo")
        case .keyboardLight: say("Keyboard light", "Luz do teclado", "Luz del teclado")
        case .microphone: say("Microphone", "Microfone", "Micrófono")
        case .timeline: say("Timeline", "Linha do tempo", "Línea de tiempo")
        case .zoom: "Zoom"
        case .scroll: say("Scroll", "Rolagem", "Desplazamiento")
        case .apps: say("Open apps", "Apps abertos", "Apps abiertas")
        case .tabs: say("Tabs", "Abas", "Pestañas")
        case .fan: say("Shortcut fan", "Leque de atalhos", "Abanico de atajos")
        case .window: say("Place window", "Posicionar janela", "Colocar ventana")
        case .playPause: say("Play or pause", "Tocar ou pausar", "Reproducir o pausar")
        case .nextTrack: say("Next track", "Próxima faixa", "Pista siguiente")
        case .previousTrack: say("Previous track", "Faixa anterior", "Pista anterior")
        case .mute: say("Mute", "Silenciar", "Silenciar")
        case .muteMicrophone: say("Mute microphone", "Silenciar microfone", "Silenciar micrófono")
        case .screenshot: say("Capture screen", "Capturar tela", "Capturar pantalla")
        case .screenshotArea: say("Capture area", "Capturar área", "Capturar área")
        case .missionControl: "Mission Control"
        case .showDesktop: say("Show desktop", "Mostrar mesa", "Mostrar escritorio")
        case .darkMode: say("Dark mode", "Modo escuro", "Modo oscuro")
        case .focus: say("Do Not Disturb", "Não perturbe", "No molestar")
        case .lockScreen: say("Lock screen", "Bloquear tela", "Bloquear pantalla")
        case .openApp: say("Open app", "Abrir app", "Abrir app")
        case .openLink: say("Open link", "Abrir endereço", "Abrir enlace")
        case .keystroke: say("Keyboard shortcut", "Teclas de atalho", "Atajo de teclado")
        case .shortcut: say("Shortcuts app", "Atalho do app Atalhos", "Atajo de la app Atajos")
        }
    }

    /// Nome do símbolo no SF Symbols.
    var symbol: String {
        switch self {
        case .volume: "speaker.wave.2.fill"
        case .brightness: "sun.max.fill"
        case .keyboardLight: "light.max"
        case .microphone: "mic.fill"
        case .timeline: "timeline.selection"
        case .zoom: "plus.magnifyingglass"
        case .scroll: "arrow.up.and.down"
        case .apps: "square.grid.2x2.fill"
        case .tabs: "rectangle.on.rectangle"
        case .fan: "circle.grid.cross.fill"
        case .window: "macwindow"
        case .playPause: "playpause.fill"
        case .nextTrack: "forward.end.fill"
        case .previousTrack: "backward.end.fill"
        case .mute: "speaker.slash.fill"
        case .muteMicrophone: "mic.slash.fill"
        case .screenshot: "camera.viewfinder"
        case .screenshotArea: "rectangle.dashed"
        case .missionControl: "rectangle.3.group"
        case .showDesktop: "menubar.dock.rectangle"
        case .darkMode: "circle.lefthalf.filled"
        case .focus: "moon.fill"
        case .lockScreen: "lock.fill"
        case .openApp: "app.fill"
        case .openLink: "link"
        case .keystroke: "command"
        case .shortcut: "square.2.layers.3d.fill"
        }
    }

    @MainActor var explanation: String {
        switch self {
        case .timeline: say("Moves back and forth in the current app's video or music. In Music and Spotify it moves the track; in other apps it uses the arrow keys.", "Avança e volta o vídeo ou a música do app em uso. No Música e no Spotify move a faixa; nos outros, usa as setas do teclado.", "Avanza y retrocede el video o la música de la app en uso. En Música y Spotify mueve la pista; en las demás, usa las flechas del teclado.")
        case .zoom: say("Makes the current app's content larger or smaller, like ⌘+ and ⌘−.", "Aumenta e diminui o conteúdo do app em uso, como ⌘+ e ⌘−.", "Aumenta y reduce el contenido de la app en uso, como ⌘+ y ⌘−.")
        case .scroll: say("Scrolls whatever is under the pointer, without moving your hand away.", "Rola o que está sob o cursor, sem tirar o dedo do lugar.", "Desplaza lo que está bajo el cursor, sin mover la mano de su sitio.")
        case .tabs: say("Shows the current window's tabs. Works in browsers and in apps that use macOS tabs.", "Mostra as abas da janela em uso. Funciona nos navegadores e nos apps com abas do macOS.", "Muestra las pestañas de la ventana en uso. Funciona en los navegadores y en las apps con pestañas de macOS.")
        case .apps: say("Shows your open apps, always in the same order.", "Mostra os apps abertos, sempre na mesma ordem.", "Muestra las apps abiertas, siempre en el mismo orden.")
        case .fan: say("Four shortcuts in one corner. Slide to one and press.", "Quatro atalhos num canto. Deslize até um deles e pressione.", "Cuatro atajos en una esquina. Desliza hasta uno y presiona.")
        case .window: say("The trackpad becomes the screen. Slide to a spot and press: the window snaps to a half, a quarter or the full screen. With two fingers, it fills the space between them.", "O trackpad vira a tela. Deslize até o lugar e pressione: a janela encaixa em metades, quartos ou na tela inteira. Com dois dedos, ela ocupa o espaço entre eles.", "El trackpad se convierte en la pantalla. Desliza hasta un lugar y presiona: la ventana encaja en mitades, cuartos o pantalla completa. Con dos dedos, ocupa el espacio entre ellos.")
        case .shortcut: say("Runs a shortcut you made in the Shortcuts app.", "Roda um atalho que você criou no app Atalhos.", "Ejecuta un atajo que creaste en la app Atajos.")
        case .keystroke: say("Presses a key combination in the current app.", "Aperta uma combinação de teclas no app em uso.", "Pulsa una combinación de teclas en la app en uso.")
        case .focus: say("Turns Focus on and off, like the moon key on the keyboard.", "Liga e desliga o Foco, como a tecla da lua no teclado.", "Activa y desactiva el modo de concentración, como la tecla de la luna del teclado.")
        default:
            switch kind {
            case .level: say("Press to grab it, then slide. Move your finger away from the edge for finer control. In the middle of the trackpad it becomes a dial: press and turn.", "Pressione para pegar e deslize. Afaste o dedo da borda para um ajuste fino. No meio do trackpad vira um disco: pressione e gire.", "Presiona para tomar el control y desliza. Aleja el dedo del borde para un ajuste fino. En el centro del trackpad se convierte en un dial: presiona y gira.")
            default: say("Touch to see the control. Press to use it.", "Encostar mostra o controle. Pressionar usa.", "Toca para ver el control. Presiona para usarlo.")
            }
        }
    }
}

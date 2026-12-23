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
    public var title: String?

    public init(_ id: ID, value: String? = nil, title: String? = nil) {
        self.id = id
        self.value = value
        self.title = title
    }

    public var name: String {
        if let title, !title.isEmpty { return title }
        return id.name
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

    var name: String {
        switch self {
        case .volume: "Volume"
        case .brightness: "Brilho"
        case .keyboardLight: "Luz do teclado"
        case .microphone: "Microfone"
        case .timeline: "Linha do tempo"
        case .zoom: "Zoom"
        case .scroll: "Rolagem"
        case .apps: "Apps abertos"
        case .tabs: "Abas"
        case .fan: "Leque de atalhos"
        case .window: "Posicionar janela"
        case .playPause: "Tocar ou pausar"
        case .nextTrack: "Próxima faixa"
        case .previousTrack: "Faixa anterior"
        case .mute: "Silenciar"
        case .muteMicrophone: "Silenciar microfone"
        case .screenshot: "Capturar tela"
        case .screenshotArea: "Capturar área"
        case .missionControl: "Mission Control"
        case .showDesktop: "Mostrar mesa"
        case .darkMode: "Modo escuro"
        case .focus: "Não perturbe"
        case .lockScreen: "Bloquear tela"
        case .openApp: "Abrir app"
        case .openLink: "Abrir endereço"
        case .keystroke: "Teclas de atalho"
        case .shortcut: "Atalho do app Atalhos"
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

    var explanation: String {
        switch self {
        case .timeline: "Avança e volta o vídeo ou a música do app em uso. No Música e no Spotify move a faixa; nos outros, usa as setas do teclado."
        case .zoom: "Aumenta e diminui o conteúdo do app em uso, como ⌘+ e ⌘−."
        case .scroll: "Rola o que está sob o cursor, sem tirar o dedo do lugar."
        case .tabs: "Mostra as abas da janela em uso. Funciona nos navegadores e nos apps com abas do macOS."
        case .apps: "Mostra os apps abertos, sempre na mesma ordem."
        case .fan: "Quatro atalhos num canto. Deslize até um deles e pressione."
        case .window: "O trackpad vira a tela. Deslize até o lugar e pressione: a janela encaixa em metades, quartos ou na tela inteira. Com dois dedos, ela ocupa o espaço entre eles."
        case .shortcut: "Roda um atalho que você criou no app Atalhos."
        case .keystroke: "Aperta uma combinação de teclas no app em uso."
        case .focus: "Liga e desliga o Foco, como a tecla da lua no teclado."
        default:
            switch kind {
            case .level: "Pressione para pegar e deslize. Afaste o dedo da borda para um ajuste fino. No meio do trackpad vira um disco: pressione e gire."
            default: "Encostar mostra o controle. Pressionar usa."
            }
        }
    }
}

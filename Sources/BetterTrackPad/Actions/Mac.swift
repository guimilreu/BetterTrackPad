import AppKit
import TrackpadCore

/// O Mac de verdade: faz o que os gestos pedem e conta à tela o que mostrar.
final class Mac: GestureHost, Scenery {
    let preferences: Preferences
    var config: Config { preferences.config }
    private(set) var zones: [Zone] = []

    var onTick: ((Double) -> Void)?
    /// A lista de abas chegou.
    var onItems: (() -> Void)?
    /// Pede para a tela sumir por um instante, para não sair na captura.
    var onCapture: (() -> Void)?
    /// A tela onde os controles aparecem.
    var screen: NSScreen?

    private var app: NSRunningApplication?
    private var tabs: [Tab]?
    private var isLoadingTabs = false
    private var apps: [NSRunningApplication]?
    private let player = Player()
    private var zoomLeft = 0.0
    private var scrollLeft = 0.0
    private let ownID = Bundle.main.bundleIdentifier

    init(preferences: Preferences) {
        self.preferences = preferences
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshZones() }
        }
        refreshZones()
    }

    func refreshZones() {
        app = NSWorkspace.shared.frontmostApplication
        zones = preferences.config.zones(for: app?.bundleIdentifier ?? Config.everyApp).filter { !$0.action.needsValue }
    }

    /// Um toque novo: o que foi lido no anterior pode ter mudado.
    func forget() {
        (tabs, apps, zoomLeft, scrollLeft) = (nil, nil, 0, 0)
        player.forget()
    }

    // MARK: Níveis

    func level(of action: Action) -> Double? {
        switch action.id {
        case .volume: AudioLevel.output.volume.map { AudioLevel.output.isMuted ? 0 : $0 }
        case .microphone: AudioLevel.input.volume.map { AudioLevel.input.isMuted ? 0 : $0 }
        case .brightness: ScreenBrightness.value
        case .keyboardLight: KeyboardLight.value
        default: nil
        }
    }

    func setLevel(_ value: Double, of action: Action) {
        switch action.id {
        case .volume: AudioLevel.output.set(value)
        case .microphone: AudioLevel.input.set(value)
        case .brightness: ScreenBrightness.set(value)
        case .keyboardLight: KeyboardLight.set(value)
        default: break
        }
    }

    /// Quantos passos de zoom e quantos pontos de rolagem cabem numa passada inteira.
    private static let zoomSteps = 10.0, scrollPoints = 2400.0

    func moveLevel(by step: Double, of action: Action) {
        switch action.id {
        case .timeline:
            player.move(by: step, in: app?.bundleIdentifier)
        case .zoom:
            zoomLeft += step * Self.zoomSteps
            // O sinal do teclado numérico não muda de lugar entre os idiomas de teclado.
            while abs(zoomLeft) >= 1 {
                Keys.press(Keys.Combo(zoomLeft > 0 ? 69 : 78, .maskCommand))
                zoomLeft -= zoomLeft > 0 ? 1 : -1
            }
        case .scroll:
            scrollLeft += step * Self.scrollPoints
            let whole = scrollLeft.rounded(.towardZero)
            if whole != 0 { Keys.scroll(by: whole); scrollLeft -= whole }
        default: break
        }
    }

    // MARK: Listas

    private var openApps: [NSRunningApplication] {
        if let apps { return apps }
        // Pela hora em que abriram: a ordem não muda a cada troca, e a mão aprende onde cada um fica.
        let list = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != ownID }
            .sorted { ($0.launchDate ?? .distantPast, $0.processIdentifier) < ($1.launchDate ?? .distantPast, $1.processIdentifier) }
        apps = list
        return list
    }

    func itemCount(of action: Action) -> Int? {
        if action.id == .apps { return openApps.count }
        if tabs == nil, !isLoadingTabs, let app {
            isLoadingTabs = true
            Task {
                tabs = await Tab.inFocusedWindow(of: app.processIdentifier)
                isLoadingTabs = false
                onItems?()
            }
        }
        return tabs?.count
    }

    func items(of action: Action) -> [PickItem] {
        if action.id == .apps {
            return openApps.map { PickItem(title: $0.localizedName ?? "App", icon: ("\($0.bundleIdentifier ?? "\($0.processIdentifier)")", $0.icon ?? NSImage())) }
        }
        return (tabs ?? []).map { PickItem(title: $0.title.isEmpty ? say("Untitled", "Sem título", "Sin título") : $0.title) }
    }

    func choose(_ index: Int, of action: Action) {
        if action.id == .apps {
            guard openApps.indices.contains(index) else { return }
            openApps[index].unhide()
            // Pelo caminho do Dock, que também traz de volta a janela minimizada ou fechada.
            if let url = openApps[index].bundleURL {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            } else {
                openApps[index].activate()
            }
        } else if let tabs, tabs.indices.contains(index) {
            tabs[index].select()
        }
    }

    // MARK: Comandos

    func run(_ action: Action) {
        switch action.id {
        case .playPause: Keys.press(.play)
        case .nextTrack: Keys.press(.next)
        case .previousTrack: Keys.press(.previous)
        case .mute: AudioLevel.output.toggleMute()
        case .muteMicrophone: AudioLevel.input.toggleMute()
        case .screenshot, .screenshotArea:
            onCapture?()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { Desktop.screenshot(area: action.id == .screenshotArea) }
        case .missionControl: Desktop.missionControl()
        case .showDesktop: Desktop.showDesktop()
        case .darkMode: Desktop.toggleDark()
        case .focus: Desktop.toggleFocus()
        case .lockScreen: Desktop.lock()
        case .openApp: action.value.map(Desktop.openApp)
        case .openLink: action.value.map(Desktop.openLink)
        case .keystroke: action.value.flatMap(Keys.Combo.init(stored:)).map { Keys.press($0) }
        case .shortcut: action.value.map(Shortcuts.run)
        default: break
        }
    }

    func placeWindow(in region: Region) {
        guard let screen = screen ?? .underCursor, let app else { return }
        Windows.place(app: app.processIdentifier, in: Windows.frame(for: region.frame, in: screen.flipped(screen.visibleFrame)))
    }

    func tick(_ strength: Double) { onTick?(strength) }

    // MARK: O que a tela mostra

    func symbol(for action: Action) -> String {
        switch action.id {
        case .volume, .mute: AudioLevel.output.isMuted || AudioLevel.output.volume == 0 ? "speaker.slash.fill" : action.id == .mute ? "speaker.wave.2.fill" : action.id.symbol
        case .muteMicrophone, .microphone: AudioLevel.input.isMuted ? "mic.slash.fill" : "mic.fill"
        default: action.id.symbol
        }
    }

    func text(for action: Action, value: Double, fine: Double) -> String {
        func signed(_ number: Double) -> String { number.rounded() == 0 ? "0" : (number > 0 ? "+" : "−") + "\(Int(abs(number.rounded())))" }
        switch action.id {
        case .zoom: return signed(value * Self.zoomSteps)
        case .timeline: return Player.text(value, app: app, signed: signed)
        case .scroll: return abs(value) < 0.01 ? "0" : value > 0 ? "↑" : "↓"
        default: return value.formatted(.percent.precision(.fractionLength(fine > 0.12 ? 1 : 0)).locale(Speech.shared.language.locale))
        }
    }

    func mapLevel(of action: Action) -> Double? { action.id.isRelative ? nil : level(of: action) }

    func absence(of action: Action) -> String {
        switch action.id {
        case .tabs: say("No tabs in this window", "Nenhuma aba nesta janela", "No hay pestañas en esta ventana")
        case .apps: say("No open apps", "Nenhum app aberto", "No hay apps abiertas")
        case .volume: say("This sound output has no volume control", "Esta saída de som não tem volume", "Esta salida de sonido no tiene control de volumen")
        case .microphone: say("No microphone with volume control", "Nenhum microfone com volume", "Ningún micrófono con control de volumen")
        case .brightness: say("This display has no brightness control", "Esta tela não tem ajuste de brilho", "Esta pantalla no tiene ajuste de brillo")
        default: say("This keyboard has no light", "Este teclado não tem luz", "Este teclado no tiene luz")
        }
    }
}

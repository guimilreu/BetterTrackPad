import SwiftUI
import TrackpadCore
import UniformTypeIdentifiers

enum Links {
    static let repository = URL(string: "https://github.com/guimilreu/BetterTrackPad")!
    static let releases = URL(string: "https://github.com/guimilreu/BetterTrackPad/releases")!
}

/// O meio do trackpad, que é vazio, vira a tela de ajustes.
struct Center: View {
    let controller: Controller
    let builder: Builder
    let openWelcome: () -> Void

    var body: some View {
        Group {
            if builder.drag != nil {
                EmptyView()
            } else if let zone = builder.selection {
                ZonePanel(zone: zone, builder: builder).id(zone.id)
            } else if builder.isShowingSettings {
                Settings(builder: builder, openWelcome: openWelcome)
            } else {
                idle
            }
        }
        .transition(.scale(scale: 0.94).combined(with: .opacity))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Sem nada escolhido: um problema a resolver, o app da vez ou o convite.
    private var idle: some View {
        VStack(spacing: 10) {
            Text(message.title).font(.wide(28)).multilineTextAlignment(.center)
            Text(message.text).font(.system(size: 14)).foregroundStyle(.white.opacity(0.66)).multilineTextAlignment(.center).lineSpacing(2)
            HStack(spacing: 8) {
                if let (name, action) = message.button { Button(name, action: action).buttonStyle(Pill(tone: .hot)) }
                if message.isApp {
                    if !builder.zones.isEmpty { Button(say("Turn off in this app", "Desligar neste app", "Desactivar en esta app")) { withAnimation(.liquid) { builder.commit([]) } }.buttonStyle(Pill()) }
                    Button(Config.browserIDs.contains(builder.key) ? say("Use the browser layout", "Usar a dos navegadores", "Usar el de los navegadores") : say("Use the layout for all apps", "Usar a de todos os apps", "Usar el de todas las apps")) { withAnimation(.liquid) { builder.removeApp() } }.buttonStyle(Pill())
                }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: 400)
    }

    private var message: (title: String, text: String, button: (String, () -> Void)?, isApp: Bool) {
        switch controller.status {
        case .needsPermission: (say("One permission missing", "Falta uma permissão", "Falta un permiso"), say("Until Accessibility is turned on, macOS won't let the controls work.", "Sem a Acessibilidade ligada, o macOS não deixa os controles funcionarem.", "Sin Accesibilidad activada, macOS no deja funcionar los controles."), (say("Open System Settings", "Abrir Ajustes do Sistema", "Abrir Ajustes del Sistema"), { Accessibility.request(); Accessibility.openSettings() }), false)
        case .paused: (say("Paused", "Pausado", "En pausa"), say("The trackpad works as usual until you resume.", "O trackpad funciona como sempre até você continuar.", "El trackpad funciona como siempre hasta que continúes."), (say("Resume", "Continuar", "Continuar"), { controller.preferences.isPaused = false }), false)
        case .noTrackpad: (say("Where's the trackpad?", "Cadê o trackpad?", "¿Y el trackpad?"), say("Connect one to use the controls.", "Conecte um para usar os controles.", "Conecta uno para usar los controles."), nil, false)
        case .unreadable: (say("This macOS has changed", "Este macOS mudou", "Este macOS ha cambiado"), say("It sends touches in a different format, so reading them was turned off.", "Ele envia os toques em outro formato, e a leitura foi desligada.", "Envía los toques en otro formato, y la lectura se desactivó."), (say("Check for updates", "Procurar atualização", "Buscar actualizaciones"), { NSWorkspace.shared.open(Links.releases) }), false)
        case .running where builder.isOwnApp:
            (AppInfo.name(builder.key), builder.zones.isEmpty ? say("The controls are turned off in this app.", "Os controles estão desligados neste app.", "Los controles están desactivados en esta app.") : say("This layout applies only here.", "Esta montagem vale só aqui.", "Este diseño solo vale aquí."), nil, true)
        case .running where builder.zones.isEmpty: (say("All clear", "Tudo livre", "Todo libre"), say("Drag a control here.", "Arraste um controle para cá.", "Arrastra un control hasta aquí."), nil, false)
        case .running: (say("Touch the trackpad", "Encoste no trackpad", "Toca el trackpad"), say("The dots light up under your finger. Click a control to adjust it, or drag it somewhere else.", "Os pontos acendem embaixo do seu dedo. Clique num controle para ajustar ou arraste para mudar de lugar.", "Los puntos se encienden bajo tu dedo. Haz clic en un control para ajustarlo o arrástralo para cambiarlo de lugar."), nil, false)
        }
    }
}

private struct Settings: View {
    let builder: Builder
    let openWelcome: () -> Void

    private func setting<Value>(_ path: WritableKeyPath<Config, Value>) -> Binding<Value> {
        Binding(get: { builder.preferences.config[keyPath: path] }, set: { builder.set(path, $0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 22) {
                ForEach(Builder.Page.allCases, id: \.self) { option in
                    Button { withAnimation(.liquid) { builder.page = option } } label: {
                        Text(option.name).font(.wide(19)).fixedSize().opacity(builder.page == option ? 1 : 0.45).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(builder.page == option ? .isSelected : [])
                }
            }
            .padding(.bottom, 8)
            // As duas ocupam o mesmo espaço, para os títulos não saírem do lugar na troca.
            ZStack(alignment: .topLeading) {
                general.opacity(builder.page == .general ? 1 : 0).disabled(builder.page != .general).accessibilityHidden(builder.page != .general)
                accidents.opacity(builder.page == .accidents ? 1 : 0).disabled(builder.page != .accidents).accessibilityHidden(builder.page != .accidents)
            }
        }
        .frame(minWidth: 420)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var accidents: some View {
        VStack(alignment: .leading, spacing: 11) {
            Choice(title: say("Wait after typing", "Espera ao digitar", "Espera al escribir"), value: setting(\.typing), options: Config.Typing.allCases.map { ($0, $0 == .off ? say("None", "Nenhuma", "Ninguna") : $0.seconds.formatted(.number.locale(Speech.shared.language.locale)) + " s") })
            Choice(title: say("Palm", "Palma da mão", "Palma de la mano"), value: setting(\.palm), options: [(.allow, say("Allow", "Aceitar", "Aceptar")), (.ignore, say("Ignore", "Ignorar", "Ignorar")), (.strict, say("Strict", "Rigoroso", "Estricto"))])
            Choice(title: say("Show controls", "Mostrar controles", "Mostrar controles"), value: setting(\.reveal), options: [(.fast, say("Fast", "Rápido", "Rápido")), (.medium, say("Medium", "Médio", "Medio")), (.slow, say("Slow", "Devagar", "Lento"))])
            Text(say("An ignored touch still moves the pointer. To use a control, lift your finger and touch again. Strict may also ignore a thumb lying flat.", "Um toque ignorado ainda move o cursor. Para usar um controle, levante o dedo e encoste de novo. O rigoroso pode ignorar também um polegar deitado.", "Un toque ignorado sigue moviendo el cursor. Para usar un control, levanta el dedo y toca de nuevo. El estricto también puede ignorar un pulgar apoyado."))
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.66))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 420, alignment: .leading)
                .padding(.top, 5)
        }
    }

    private var general: some View {
        @Bindable var preferences = builder.preferences
        return VStack(alignment: .leading, spacing: 11) {
            Choice(title: say("Language", "Idioma", "Idioma"), value: $preferences.language, options: Language.allCases.map { ($0, $0.name) })
            Choice(title: say("On-screen map", "Mapa na tela", "Mapa en pantalla"), value: setting(\.map), options: [(.hesitate, say("If you wait", "Se demorar", "Si esperas")), (.always, say("Always", "Sempre", "Siempre")), (.never, say("Never", "Nunca", "Nunca"))])
            Choice(title: say("Volume, brightness", "Volume e brilho", "Volumen y brillo"), value: setting(\.follow), options: [(.keep, say("From current level", "Do valor atual", "Desde el actual")), (.jump, say("Jump to finger", "Vão até o dedo", "Van hasta el dedo"))])
            Choice(title: say("Haptics", "Vibração", "Vibración"), value: setting(\.haptic), options: [(.off, say("Off", "Nenhuma", "Ninguna")), (.light, say("Light", "Leve", "Suave")), (.strong, say("Strong", "Forte", "Fuerte"))])
            HStack(spacing: 26) {
                Toggle(say("Open at login", "Abrir com o Mac", "Abrir al iniciar sesión"), isOn: $preferences.opensAtLogin)
                Toggle(say("Pause", "Pausar", "Pausar"), isOn: $preferences.isPaused)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(Palette.hot)
            .font(.system(size: 13, weight: .medium))
            .padding(.vertical, 3)
            HStack(spacing: 8) {
                Button(say("Export", "Exportar", "Exportar"), action: export)
                Button(say("Import", "Importar", "Importar"), action: load)
                Button(say("Restore defaults", "Restaurar padrão", "Restaurar")) { withAnimation(.liquid) { builder.reset() } }.help(say("You can undo this with ⌘Z", "Dá para voltar atrás com ⌘Z", "Puedes deshacerlo con ⌘Z"))
                Button(say("Welcome", "Boas-vindas", "Bienvenida"), action: openWelcome)
            }
            .buttonStyle(Pill())
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "BetterTrackPad.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try builder.preferences.config.json.write(to: url) } catch { NSAlert(error: error).runModal() }
    }

    private func load() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url), let config = try? JSONDecoder().decode(Config.self, from: data) else {
            let alert = NSAlert()
            alert.messageText = say("This file couldn't be read", "Não foi possível ler este arquivo", "No se pudo leer este archivo")
            alert.informativeText = say("Choose a file exported by BetterTrackPad. Your current layout hasn't changed.", "Escolha um arquivo exportado pelo BetterTrackPad. A montagem atual continua como estava.", "Elige un archivo exportado por BetterTrackPad. Tu diseño actual sigue igual.")
            alert.runModal()
            return
        }
        builder.replace(with: config)
    }
}

private struct ZonePanel: View {
    let zone: Zone
    let builder: Builder

    var body: some View {
        VStack(spacing: 10) {
            Text(zone.action.name).font(.wide(zone.side == .free ? 22 : 30)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
            Text(zone.action.id.explanation)
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.66))
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 380)
            if zone.kind == .fan {
                VStack(spacing: 7) { ForEach(zone.items.indices, id: \.self) { fanItem($0) } }.frame(width: 350).padding(.vertical, 4)
            } else if zone.action.id.parameter != nil {
                ActionEditor(action: Binding(get: { zone.action }, set: { action in
                    var changed = zone
                    changed.action = action
                    builder.update(changed)
                }))
                .frame(maxWidth: 300)
                .padding(.vertical, 4)
            }
            Button(say("Remove from trackpad", "Tirar do trackpad", "Quitar del trackpad")) { withAnimation(.liquid) { builder.remove(zone.id) } }.buttonStyle(Pill()).padding(.top, 4)
        }
    }

    private static let commands = Action.ID.allCases.filter { $0.kind == .button }

    private func fanItem(_ index: Int) -> some View {
        let low = zone.side.isBottom
        let places = [say("Sideways", "Para o lado", "Hacia el lado"), low ? say("Low diagonal", "Diagonal baixa", "Diagonal baja") : say("High diagonal", "Diagonal alta", "Diagonal alta"), low ? say("High diagonal", "Diagonal alta", "Diagonal alta") : say("Low diagonal", "Diagonal baixa", "Diagonal baja"), low ? say("Up", "Para cima", "Hacia arriba") : say("Down", "Para baixo", "Hacia abajo")]
        let place = zone.items.count == 4 ? places[index] : say("Shortcut \(index + 1)", "Atalho \(index + 1)", "Atajo \(index + 1)")
        func set(_ action: Action) {
            var changed = zone
            changed.items[index] = action
            builder.update(changed)
        }
        return VStack(spacing: 6) {
            HStack(spacing: 10) {
                Text(place).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.7)).frame(width: 104, alignment: .leading).accessibilityHidden(true)
                Menu {
                    ForEach(Self.commands, id: \.self) { id in Button(id.name, systemImage: id.symbol) { set(Action(id)) } }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: zone.items[index].id.symbol).frame(width: 20)
                        Text(zone.items[index].name).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).opacity(0.6)
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 13)
                    .frame(height: 32)
                    .background(.white.opacity(0.11), in: .capsule)
                    .contentShape(.capsule)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .accessibilityLabel("\(place): \(zone.items[index].name)")
            }
            if zone.items[index].id.parameter != nil {
                ActionEditor(action: Binding(get: { zone.items[index] }, set: { set($0) })).id("\(index)-\(zone.items[index].id.rawValue)")
            }
        }
    }
}

/// O que falta dizer às ações que a pessoa configura: qual app, qual endereço, quais teclas.
private struct ActionEditor: View {
    @Binding var action: Action
    @State private var link = ""
    @State private var shortcuts: [String]?

    var body: some View {
        switch action.id.parameter {
        case .app:
            Button(action.needsValue ? say("Choose app…", "Escolher app…", "Elegir app…") : say("Change app…", "Trocar app…", "Cambiar app…")) {
                if let url = AppInfo.chooseApp() { action = Action(action.id, value: url.path, title: AppInfo.displayName(url)) }
            }
            .buttonStyle(Pill(tone: action.needsValue ? .hot : .ghost))
        case .link:
            TextField(say("Link", "Endereço", "Enlace"), text: $link, prompt: Text(say("example.com", "exemplo.com", "ejemplo.com")))
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .medium))
                .padding(.horizontal, 15)
                .frame(height: 36)
                .background(.white.opacity(0.11), in: .capsule)
                .onAppear { link = action.value ?? "" }
                .onChange(of: link) {
                    let text = link.trimmingCharacters(in: .whitespaces), host = URL(string: text.contains(":") ? text : "https://" + text)?.host()
                    if text != action.value ?? "" { action = Action(action.id, value: text, title: host) }
                }
        case .keystroke:
            KeyRecorder(name: action.title) { combo, name in action = Action(action.id, value: combo.stored, title: name) }
        case .shortcut:
            if let shortcuts, shortcuts.isEmpty {
                Text(say("You haven't made any shortcuts in the Shortcuts app yet.", "Você ainda não criou nenhum atalho no app Atalhos.", "Todavía no has creado ningún atajo en la app Atajos.")).font(.system(size: 13)).multilineTextAlignment(.center)
            } else {
                Picker(say("Shortcut", "Atalho", "Atajo"), selection: Binding(get: { action.value ?? "" }, set: { action = Action(action.id, value: $0, title: $0) })) {
                    if action.needsValue { Text(shortcuts == nil ? say("Loading…", "Carregando…", "Cargando…") : say("Choose one", "Escolha um", "Elige uno")).tag("") }
                    ForEach(Set(shortcuts ?? []).union(action.value.map { [$0] } ?? []).sorted(), id: \.self) { Text($0).tag($0) }
                }
                .task { shortcuts = await Shortcuts.names() }
            }
        case nil: EmptyView()
        }
    }
}

private struct KeyRecorder: View {
    let name: String?
    let done: (Keys.Combo, String) -> Void
    @State private var monitor: Any?

    var body: some View {
        HStack {
            Button(monitor != nil ? say("Press the keys", "Aperte as teclas", "Pulsa las teclas") : name ?? say("Record keys", "Gravar teclas", "Grabar teclas")) { monitor == nil ? start() : stop() }.buttonStyle(Pill(tone: monitor != nil || name == nil ? .hot : .ghost))
            if monitor != nil { Text(say("Esc cancels", "Esc cancela", "Esc cancela")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)) }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let combo = Keys.Combo(event)
            if event.keyCode != 53 || !combo.flags.isEmpty { done(combo, combo.name(event.charactersIgnoringModifiers)) }
            stop()
            return nil
        }
    }
    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

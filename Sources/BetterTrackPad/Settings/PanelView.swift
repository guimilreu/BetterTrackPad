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
                    if !builder.zones.isEmpty { Button("Desligar neste app") { withAnimation(.liquid) { builder.commit([]) } }.buttonStyle(Pill()) }
                    Button(Config.browserIDs.contains(builder.key) ? "Usar a dos navegadores" : "Usar a de todos os apps") { withAnimation(.liquid) { builder.removeApp() } }.buttonStyle(Pill())
                }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: 400)
    }

    private var message: (title: String, text: String, button: (String, () -> Void)?, isApp: Bool) {
        switch controller.status {
        case .needsPermission: ("Falta uma permissão", "Sem a Acessibilidade ligada, o macOS não deixa os controles funcionarem.", ("Abrir Ajustes do Sistema", { Accessibility.request(); Accessibility.openSettings() }), false)
        case .paused: ("Pausado", "O trackpad funciona como sempre até você continuar.", ("Continuar", { controller.preferences.isPaused = false }), false)
        case .noTrackpad: ("Cadê o trackpad?", "Conecte um para usar os controles.", nil, false)
        case .unreadable: ("Este macOS mudou", "Ele envia os toques em outro formato, e a leitura foi desligada.", ("Procurar atualização", { NSWorkspace.shared.open(Links.releases) }), false)
        case .running where builder.isOwnApp:
            (AppInfo.name(builder.key), builder.zones.isEmpty ? "Os controles estão desligados neste app." : "Esta montagem vale só aqui.", nil, true)
        case .running where builder.zones.isEmpty: ("Tudo livre", "Arraste um controle para cá.", nil, false)
        case .running: ("Encoste no trackpad", "Os pontos acendem embaixo do seu dedo. Clique num controle para ajustar ou arraste para mudar de lugar.", nil, false)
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
        @Bindable var preferences = builder.preferences
        VStack(alignment: .leading, spacing: 11) {
            Text("Ajustes").font(.wide(28)).padding(.bottom, 4)
            Choice(title: "Mapa na tela", value: setting(\.map), options: [(.hesitate, "Se demorar"), (.always, "Sempre"), (.never, "Nunca")])
            Choice(title: "Volume e brilho", value: setting(\.follow), options: [(.keep, "Do valor atual"), (.jump, "Vão até o dedo")])
            Choice(title: "Vibração", value: setting(\.haptic), options: [(.off, "Nenhuma"), (.light, "Leve"), (.strong, "Forte")])
            HStack(spacing: 26) {
                Toggle("Abrir com o Mac", isOn: $preferences.opensAtLogin)
                Toggle("Pausar", isOn: $preferences.isPaused)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(Palette.hot)
            .font(.system(size: 13, weight: .medium))
            .padding(.vertical, 3)
            HStack(spacing: 8) {
                Button("Exportar", action: export)
                Button("Importar", action: load)
                Button("Restaurar padrão") { withAnimation(.liquid) { builder.reset() } }.help("Dá para voltar atrás com ⌘Z")
                Button("Boas-vindas", action: openWelcome)
            }
            .buttonStyle(Pill())
        }
        .fixedSize(horizontal: true, vertical: false)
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
            alert.messageText = "Não foi possível ler este arquivo"
            alert.informativeText = "Escolha um arquivo exportado pelo BetterTrackPad. A montagem atual continua como estava."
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
            Button("Tirar do trackpad") { withAnimation(.liquid) { builder.remove(zone.id) } }.buttonStyle(Pill()).padding(.top, 4)
        }
    }

    private static let commands = Action.ID.allCases.filter { $0.kind == .button }

    private func fanItem(_ index: Int) -> some View {
        let low = zone.side.isBottom
        let places = ["Para o lado", low ? "Diagonal baixa" : "Diagonal alta", low ? "Diagonal alta" : "Diagonal baixa", low ? "Para cima" : "Para baixo"]
        let place = zone.items.count == 4 ? places[index] : "Atalho \(index + 1)"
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
            Button(action.needsValue ? "Escolher app…" : "Trocar app…") {
                if let url = AppInfo.chooseApp() { action = Action(action.id, value: url.path, title: "Abrir \(AppInfo.displayName(url))") }
            }
            .buttonStyle(Pill(tone: action.needsValue ? .hot : .ghost))
        case .link:
            TextField("Endereço", text: $link, prompt: Text("exemplo.com"))
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .medium))
                .padding(.horizontal, 15)
                .frame(height: 36)
                .background(.white.opacity(0.11), in: .capsule)
                .onAppear { link = action.value ?? "" }
                .onChange(of: link) {
                    let text = link.trimmingCharacters(in: .whitespaces), host = URL(string: text.contains(":") ? text : "https://" + text)?.host()
                    if text != action.value ?? "" { action = Action(action.id, value: text, title: host.map { "Abrir \($0)" }) }
                }
        case .keystroke:
            KeyRecorder(name: action.title) { combo, name in action = Action(action.id, value: combo.stored, title: name) }
        case .shortcut:
            if let shortcuts, shortcuts.isEmpty {
                Text("Você ainda não criou nenhum atalho no app Atalhos.").font(.system(size: 13)).multilineTextAlignment(.center)
            } else {
                Picker("Atalho", selection: Binding(get: { action.value ?? "" }, set: { action = Action(action.id, value: $0, title: $0) })) {
                    if action.needsValue { Text(shortcuts == nil ? "Carregando…" : "Escolha um").tag("") }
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
            Button(monitor != nil ? "Aperte as teclas" : name ?? "Gravar teclas") { monitor == nil ? start() : stop() }.buttonStyle(Pill(tone: monitor != nil || name == nil ? .hot : .ghost))
            if monitor != nil { Text("Esc cancela").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)) }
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

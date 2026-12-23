import SwiftUI
import TrackpadCore
import UniformTypeIdentifiers

enum Links {
    static let repository = URL(string: "https://github.com/guimilreu/BetterTrackPad")!
    static let releases = URL(string: "https://github.com/guimilreu/BetterTrackPad/releases")!
}

/// À direita: os ajustes gerais ou os do controle escolhido.
struct PanelView: View {
    let controller: Controller
    let builder: Builder
    let openWelcome: () -> Void

    var body: some View {
        ScrollView {
            Group {
                if let zone = builder.selection { ZonePanel(zone: zone, builder: builder) } else { general }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
    }

    private func setting<Value>(_ path: WritableKeyPath<Config, Value>) -> Binding<Value> {
        Binding(get: { builder.preferences.config[keyPath: path] }, set: { builder.set(path, $0) })
    }

    private var general: some View {
        @Bindable var preferences = builder.preferences
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Ajustes").font(.wide(19))
                Text("Clique num controle do trackpad para ajustar só ele.").font(.system(size: 13)).foregroundStyle(Palette.soft)
            }
            Choice(title: "Mapa do trackpad na tela", value: setting(\.map), options: [(.hesitate, "Se demorar"), (.always, "Sempre"), (.never, "Nunca")])
            Choice(title: "Ao pressionar volume ou brilho", value: setting(\.follow), options: [(.keep, "Parte do valor atual"), (.jump, "Vai até o dedo")])
            Choice(title: "Vibração", value: setting(\.haptic), options: [(.off, "Desligada"), (.light, "Leve"), (.strong, "Forte")])
            VStack(alignment: .leading, spacing: 9) {
                Toggle("Abrir junto com o Mac", isOn: $preferences.opensAtLogin)
                Toggle("Pausar os controles", isOn: $preferences.isPaused)
            }
            .toggleStyle(.checkbox)
            .font(.system(size: 13, weight: .medium))
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 20) {
                    Button("Exportar…", action: export)
                    Button("Importar…", action: load)
                }
                Button("Restaurar padrão") { builder.reset() }.help("Dá para voltar atrás com ⌘Z")
                Button("Rever as boas-vindas", action: openWelcome)
            }
            .buttonStyle(TextButton())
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
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 9) {
                    Image(systemName: zone.action.id.symbol).font(.system(size: 17, weight: .medium))
                    Text(zone.action.name).font(.wide(19)).lineLimit(2)
                }
                Text(zone.place).font(.system(size: 13)).foregroundStyle(Palette.soft)
            }
            Text(zone.action.id.explanation).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
            if zone.kind == .fan {
                ForEach(zone.items.indices, id: \.self) { index in
                    fanItem(index)
                }
            } else if zone.action.id.parameter != nil {
                ActionEditor(action: Binding(get: { zone.action }, set: { action in
                    var changed = zone
                    changed.action = action
                    builder.update(changed)
                }))
                .id(zone.id)
            }
            VStack(alignment: .leading, spacing: 0) {
                Button("Tirar do trackpad") { builder.remove(zone.id) }
                Button("Ver ajustes gerais") { builder.selected = nil }
            }
            .buttonStyle(TextButton())
        }
    }

    private static let commands = Action.ID.allCases.filter { $0.kind == .button }

    private func fanItem(_ index: Int) -> some View {
        let low = zone.side.isBottom
        let places = ["Para o lado", low ? "Diagonal baixa" : "Diagonal alta", low ? "Diagonal alta" : "Diagonal baixa", low ? "Para cima" : "Para baixo"]
        func set(_ action: Action) {
            var changed = zone
            changed.items[index] = action
            builder.update(changed)
        }
        return VStack(alignment: .leading, spacing: 6) {
            let place = zone.items.count == 4 ? places[index] : "Atalho \(index + 1)"
            HStack(spacing: 8) {
                Text(place).frame(width: 96, alignment: .leading).accessibilityHidden(true)
                Picker(place, selection: Binding(get: { zone.items[index].id }, set: { set(Action($0)) })) {
                    ForEach(Self.commands, id: \.self) { Text($0.name).tag($0) }
                }
                .labelsHidden()
            }
            .font(.system(size: 13, weight: .medium))
            if zone.items[index].id.parameter != nil {
                ActionEditor(action: Binding(get: { zone.items[index] }, set: set)).id("\(zone.id)-\(index)-\(zone.items[index].id.rawValue)")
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
        case .link:
            TextField("Endereço", text: $link, prompt: Text("exemplo.com"))
                .textFieldStyle(.roundedBorder)
                .onAppear { link = action.value ?? "" }
                .onChange(of: link) {
                    let text = link.trimmingCharacters(in: .whitespaces), host = URL(string: text.contains(":") ? text : "https://" + text)?.host()
                    if text != action.value ?? "" { action = Action(action.id, value: text, title: host.map { "Abrir \($0)" }) }
                }
        case .keystroke:
            KeyRecorder(name: action.title) { combo, name in action = Action(action.id, value: combo.stored, title: name) }
        case .shortcut:
            if let shortcuts, shortcuts.isEmpty {
                Text("Você ainda não criou nenhum atalho no app Atalhos.").font(.system(size: 12.5)).foregroundStyle(Palette.soft)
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
            Button(monitor != nil ? "Aperte as teclas" : name ?? "Gravar teclas") { monitor == nil ? start() : stop() }
            if monitor != nil { Text("Esc cancela").font(.system(size: 12)).foregroundStyle(Palette.soft) }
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

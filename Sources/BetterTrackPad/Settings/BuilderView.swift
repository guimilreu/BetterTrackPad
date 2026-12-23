import SwiftUI
import TrackpadCore
import enum TrackpadCore.Layout

/// Montar: o trackpad no centro, os controles à esquerda, os ajustes à direita e os apps embaixo.
struct BuilderView: View {
    let controller: Controller
    @Bindable var builder: Builder
    var openWelcome: () -> Void = {}
    @Environment(\.undoManager) private var undo

    nonisolated static let space = "builder"

    var body: some View {
        VStack(spacing: 0) {
            StatusBanner(controller: controller)
            HStack(alignment: .top, spacing: 22) {
                TrayView(builder: builder).frame(width: 284)
                PadEditor(controller: controller, builder: builder)
                    .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
                PanelView(controller: controller, builder: builder, openWelcome: openWelcome).frame(width: 272)
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 20)
            .background(Palette.metal)
            AppsBar(builder: builder)
        }
        .foregroundStyle(Palette.ink)
        .tint(Palette.ink)
        .coordinateSpace(.named(Self.space))
        .overlay(alignment: .topLeading) { DragLabel(drag: builder.drag) }
        .environment(\.colorScheme, .light)
        .frame(minWidth: 1160, minHeight: 700)
        .onAppear { builder.undo = undo }
        .onChange(of: undo) { builder.undo = undo }
    }
}

/// Por que os gestos não estão valendo, com o que fazer.
private struct StatusBanner: View {
    let controller: Controller

    var body: some View {
        if let (text, button, action) = content {
            HStack(spacing: 14) {
                Text(text).font(.system(size: 13, weight: .medium))
                if let button { Button(button, action: action).buttonStyle(TextButton()) }
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .foregroundStyle(Ink.onHot.color)
            .background(Palette.amber)
        }
    }

    private var content: (String, String?, () -> Void)? {
        switch controller.status {
        case .running: nil
        case .paused: ("Pausado. O trackpad funciona como sempre.", "Continuar", { controller.preferences.isPaused = false })
        case .needsPermission: ("Falta a permissão de Acessibilidade para os controles funcionarem.", "Abrir Ajustes do Sistema", { Accessibility.request(); Accessibility.openSettings() })
        case .noTrackpad: ("Nenhum trackpad encontrado. Conecte um para usar os controles.", nil, {})
        case .unreadable: ("Esta versão do macOS envia os toques em outro formato, e a leitura foi desligada.", "Procurar atualização", { NSWorkspace.shared.open(Links.releases) })
        }
    }
}

/// O que está na mão durante o arrasto, quando fora do trackpad.
private struct DragLabel: View {
    let drag: Builder.Drag?

    var body: some View {
        if let drag, !drag.isInside {
            Label(drag.isNew ? drag.zone.action.name : "Solte para tirar", systemImage: drag.isNew ? drag.zone.action.id.symbol : "trash")
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .foregroundStyle(.white)
                .background(drag.isNew ? Palette.hot : Palette.ink, in: .rect(cornerRadius: 12))
                .shadow(color: .black.opacity(0.3), radius: 12, y: 8)
                .fixedSize()
                .offset(x: drag.location.x + 12, y: drag.location.y + 12)
                .allowsHitTesting(false)
        }
    }
}

// MARK: Trackpad

private struct PadEditor: View {
    let controller: Controller
    let builder: Builder

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            GeometryReader { geometry in
                let scale = geometry.size.width / Pad.width
                ZStack(alignment: .topLeading) {
                    PadSurface(controller: controller).onTapGesture { builder.selected = nil }
                    ForEach(builder.zones) { zone in
                        ZoneView(zone: zone, scale: scale, builder: builder)
                    }
                }
                .animation(.spring(duration: 0.28, bounce: 0.18), value: builder.zones)
            }
            .aspectRatio(Pad.width / Pad.height, contentMode: .fit)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BuilderView.space)) } action: { builder.padFrame = $0 }
            Text(builder.zones.isEmpty ? "Nenhum controle aqui: neste caso, o trackpad funciona como sempre." : "Encoste no seu trackpad: os pontos mostram onde está o dedo.")
                .font(.system(size: 13))
                .foregroundStyle(Palette.soft)
            Spacer(minLength: 0)
        }
    }
}

private struct ZoneView: View {
    let zone: Zone
    let scale: Double
    let builder: Builder
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    private var isSelected: Bool { builder.selected == zone.id }
    private var isDragged: Bool { builder.drag?.zone.id == zone.id }
    private var width: Double { zone.width * scale - 6 }
    private var height: Double { zone.height * scale - 6 }

    var body: some View {
        content
            .frame(width: width, height: height)
            .foregroundStyle(isDragged ? .white : Palette.ink)
            .background {
                shape
                    .fill(isDragged ? AnyShapeStyle(Palette.hot) : AnyShapeStyle(.white.opacity(isSelected ? 0.74 : isHovered ? 0.62 : 0.36)))
                    .strokeBorder(Palette.ink.opacity(isDragged ? 0 : isSelected || isFocused ? 1 : 0.24), lineWidth: isSelected || isFocused ? 2.5 : 1.5)
            }
            .contentShape(shape)
            .help(zone.action.name)
            .overlay { if isSelected, !isDragged { grips } }
            .onHover { isHovered = $0 }
            .onTapGesture { builder.selected = zone.id }
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named(BuilderView.space))
                    .onChanged { builder.dragMoved(zone, isNew: false, from: $0.startLocation, to: $0.location) }
                    .onEnded { _ in builder.dragEnded() }
            )
            .focusable()
            .focusEffectDisabled()
            .focused($isFocused)
            .onMoveCommand { direction in
                switch direction {
                case .left: builder.nudge(zone, -1, 0)
                case .right: builder.nudge(zone, 1, 0)
                case .up: builder.nudge(zone, 0, -1)
                default: builder.nudge(zone, 0, 1)
                }
            }
            .onDeleteCommand { builder.remove(zone.id) }
            .onKeyPress(.return) { builder.selected = zone.id; return .handled }
            .offset(x: zone.x * scale + 3, y: zone.y * scale + 3)
            .zIndex(isDragged ? 2 : isSelected ? 1 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(zone.action.name), \(zone.place)")
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { builder.selected = zone.id }
            .accessibilityAction(named: "Tirar do trackpad") { builder.remove(zone.id) }
    }

    private var shape: UnevenRoundedRectangle {
        if zone.side == .free { return UnevenRoundedRectangle(cornerRadii: .init(topLeading: width / 2, bottomLeading: width / 2, bottomTrailing: width / 2, topTrailing: width / 2)) }
        func radius(_ corner: Side) -> Double { zone.side == corner ? 23 : 12 }
        return UnevenRoundedRectangle(cornerRadii: .init(topLeading: radius(.topLeft), bottomLeading: radius(.bottomLeft), bottomTrailing: radius(.bottomRight), topTrailing: radius(.topRight)))
    }

    private var content: some View {
        let icon = Image(systemName: zone.action.id.symbol).font(.system(size: zone.side == .free ? 22 : zone.side.isCorner ? 15 : 17, weight: .medium))
        let name = Text(zone.action.name).font(.system(size: zone.side.isEdge && !zone.side.isVertical ? 13 : 11.5, weight: .semibold))
        return Group {
            if zone.side == .top || zone.side == .bottom, width > 150 {
                HStack(spacing: 10) { icon; name.lineLimit(1) }
            } else if zone.side.isEdge, zone.side.isVertical {
                VStack(spacing: 4) { icon; name.lineLimit(1).minimumScaleFactor(0.6) }
            } else {
                // Num trackpad pequeno, o ícone inteiro vale mais que um nome cortado.
                ViewThatFits(in: .vertical) {
                    VStack(spacing: 2) { icon; name.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
                    icon
                }
            }
        }
        .padding(.horizontal, 2)
        .overlay(alignment: .topTrailing) {
            if zone.action.needsValue { Circle().fill(Palette.hot).frame(width: 8, height: 8).offset(x: 6, y: -4) }
        }
    }

    @ViewBuilder private var grips: some View {
        if zone.side == .free {
            grip(.end, angle: -45).offset(x: width * 0.34, y: height * 0.34)
        } else if zone.side.isEdge {
            let vertical = zone.side.isVertical
            grip(.start, angle: vertical ? 0 : 90).offset(x: vertical ? 0 : -width / 2 + 7, y: vertical ? -height / 2 + 7 : 0)
            grip(.end, angle: vertical ? 0 : 90).offset(x: vertical ? 0 : width / 2 - 7, y: vertical ? height / 2 - 7 : 0)
        }
    }

    private func grip(_ grip: Layout.Grip, angle: Double) -> some View {
        Capsule()
            .fill(Palette.ink)
            .frame(width: 20, height: 6)
            .frame(width: 30, height: 24)
            .contentShape(.rect)
            .rotationEffect(.degrees(angle))
            .highPriorityGesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named(BuilderView.space))
                    .onChanged { builder.resize(zone, grip, to: $0.location) }
                    .onEnded { _ in builder.resizeEnded() }
            )
            .accessibilityHidden(true)
    }
}

// MARK: Controles

private struct TrayView: View {
    let builder: Builder

    private static let groups: [(String, [Action.ID])] = [
        ("Deslizar", [.volume, .brightness, .timeline, .scroll, .zoom, .keyboardLight, .microphone]),
        ("Escolher", [.apps, .tabs, .fan, .window]),
        ("Fazer", [.playPause, .nextTrack, .previousTrack, .mute, .muteMicrophone, .screenshot, .screenshotArea, .missionControl, .showDesktop, .darkMode, .focus, .lockScreen]),
        ("Do seu jeito", [.openApp, .keystroke, .shortcut, .openLink])
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Controles").font(.wide(19))
                Text("Arraste para o trackpad.").font(.system(size: 13)).foregroundStyle(Palette.soft).padding(.top, 3)
                ForEach(Self.groups, id: \.0) { name, actions in
                    Text(name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.soft).padding(.top, 16).padding(.bottom, 4)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], alignment: .leading, spacing: 0) {
                        ForEach(actions, id: \.self) { TrayItem(id: $0, builder: builder) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
    }
}

private struct TrayItem: View {
    let id: Action.ID
    let builder: Builder
    // O mesmo controle do começo ao fim do arrasto.
    @State private var fresh: Zone?

    var body: some View {
        let used = builder.existing(id)
        Button { builder.add(id) } label: {
            HStack(spacing: 8) {
                Image(systemName: id.symbol).font(.system(size: 14, weight: .medium)).frame(width: 20)
                Text(id == .shortcut ? "Atalhos" : id.name).font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(used == nil ? 1 : 0.45)
        .simultaneousGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named(BuilderView.space))
                .onChanged {
                    let zone = used ?? fresh ?? Layout.fresh(Action(id))
                    if fresh == nil { fresh = zone }
                    builder.dragMoved(fresh ?? zone, isNew: builder.drag?.isNew ?? (used == nil), from: $0.startLocation, to: $0.location)
                }
                .onEnded { _ in
                    builder.dragEnded()
                    fresh = nil
                }
        )
        .help(used == nil ? id.explanation : "Já está no trackpad")
        .accessibilityHint(used == nil ? "Põe no trackpad" : "Já está no trackpad")
    }
}

// MARK: Apps

private struct AppsBar: View {
    @Bindable var builder: Builder

    private var keys: [String] {
        let own = builder.preferences.config.layouts.keys.filter { $0 != Config.everyApp && $0 != Config.browsers }
        return [Config.everyApp, Config.browsers] + own.sorted { AppInfo.name($0).localizedStandardCompare(AppInfo.name($1)) == .orderedAscending }
    }

    var body: some View {
        HStack(spacing: 28) {
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(keys, id: \.self) { key in item(key) }
                    addMenu
                }
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .fixedSize(horizontal: keys.count < 7, vertical: true)
            note.frame(width: 330, alignment: .leading)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .foregroundStyle(Palette.ice)
        .background(Palette.desk)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.7)).frame(height: 2) }
    }

    private func item(_ key: String) -> some View {
        let on = builder.key == key
        return Button { builder.key = key } label: {
            VStack(spacing: 5) {
                Group {
                    if let icon = AppInfo.icon(key) {
                        Image(nsImage: icon).resizable()
                    } else {
                        Image(systemName: key == Config.everyApp ? "square.grid.2x2.fill" : "safari")
                            .font(.system(size: 20, weight: .medium))
                            .frame(width: 38, height: 38)
                            .background(Palette.ice.opacity(0.14), in: .rect(cornerRadius: 10))
                    }
                }
                .frame(width: 44, height: 44)
                Text(AppInfo.name(key)).font(.system(size: 12, weight: .medium)).lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .opacity(on ? 1 : 0.74)
            .background(on ? Color.black.opacity(0.32) : .clear, in: .rect(cornerRadius: 14))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var addMenu: some View {
        Menu {
            ForEach(AppInfo.running().filter { builder.preferences.config.layouts[$0.id] == nil }, id: \.id) { app in
                Button(app.name) { builder.addApp(app.id) }
            }
            Divider()
            Button("Outro app…") {
                if let url = AppInfo.chooseApp(), let id = Bundle(url: url)?.bundleIdentifier { builder.addApp(id) }
            }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: "plus").font(.system(size: 18, weight: .medium)).frame(width: 38, height: 38)
                    .background { RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.ice.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
                    .frame(width: 44, height: 44)
                Text("Só num app").font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .opacity(0.8)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Criar uma montagem só para um app")
    }

    @ViewBuilder private var note: some View {
        VStack(alignment: .leading, spacing: 2) {
            switch builder.key {
            case Config.everyApp: Text("Vale em todo app que não tem uma montagem própria.")
            case Config.browsers: Text("Vale no Safari, Chrome, Firefox, Arc e outros navegadores.")
            default:
                Text("Montagem só para \(AppInfo.name(builder.key)).")
                HStack(spacing: 18) {
                    Button(Config.browserIDs.contains(builder.key) ? "Usar a dos navegadores" : "Usar a de todos os apps") { builder.removeApp() }
                    if !builder.zones.isEmpty { Button("Desligar neste app") { builder.commit([]) } }
                }
                .buttonStyle(TextButton())
            }
        }
        .font(.system(size: 13))
    }
}

enum AppInfo {
    private static var icons: [String: NSImage] = [:]

    static func name(_ key: String) -> String {
        if key == Config.everyApp { return "Todos os apps" }
        if key == Config.browsers { return "Navegadores" }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: key) else { return key.split(separator: ".").last.map(String.init) ?? key }
        return displayName(url)
    }
    static func displayName(_ url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
    static func icon(_ key: String) -> NSImage? {
        if let icon = icons[key] { return icon }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: key) else { return nil }
        icons[key] = NSWorkspace.shared.icon(forFile: url.path)
        return icons[key]
    }
    static func running() -> [(id: String, name: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .compactMap { app in app.bundleIdentifier.map { ($0, app.localizedName ?? $0) } }
            .sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
    }
    static func chooseApp() -> URL? {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.prompt = "Escolher"
        return panel.runModal() == .OK ? panel.url : nil
    }
}

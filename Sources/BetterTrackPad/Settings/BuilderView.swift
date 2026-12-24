import SwiftUI
import TrackpadCore
import enum TrackpadCore.Layout

/// Montar: os apps em cima, o trackpad no meio com os ajustes dentro dele, e os controles embaixo.
struct BuilderView: View {
    let controller: Controller
    @Bindable var builder: Builder
    var openWelcome: () -> Void = {}
    @Environment(\.undoManager) private var undo

    nonisolated static let space = "builder"

    var body: some View {
        VStack(spacing: 0) {
            Header(controller: controller, builder: builder)
            PadEditor(controller: controller, builder: builder, openWelcome: openWelcome)
                .padding(.horizontal, 64)
                .padding(.vertical, 34)
                .zIndex(1)
            Tray(builder: builder)
        }
        .foregroundStyle(Palette.ink)
        .background(.white)
        .coordinateSpace(.named(Self.space))
        .overlay(alignment: .topLeading) { HeldLabel(drag: builder.drag) }
        .frame(minWidth: 1080, minHeight: 740)
        .ignoresSafeArea()
        .onAppear { builder.undo = undo }
        .onChange(of: undo) { builder.undo = undo }
    }
}

// MARK: Em cima

private struct Header: View {
    let controller: Controller
    @Bindable var builder: Builder

    private var keys: [String] {
        let own = builder.preferences.config.layouts.keys.filter { $0 != Config.everyApp && $0 != Config.browsers }
        return [Config.everyApp, Config.browsers] + own.sorted { AppInfo.name($0).localizedStandardCompare(AppInfo.name($1)) == .orderedAscending }
    }

    var body: some View {
        ZStack {
            HStack(spacing: 6) {
                ForEach(keys.prefix(9), id: \.self) { app($0) }
                more
            }
            HStack {
                Spacer()
                Button { withAnimation(.liquid) { builder.toggleSettings() } } label: { Image(systemName: "slider.horizontal.3").font(.system(size: 15, weight: .semibold)) }
                    .buttonStyle(Pill(tone: builder.isShowingSettings ? .dark : .mist))
                    .help(say("Settings", "Ajustes", "Ajustes"))
                    .accessibilityLabel(say("Settings", "Ajustes", "Ajustes"))
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
    }

    private func app(_ key: String) -> some View {
        let on = builder.key == key
        return Button { withAnimation(.liquid) { builder.key = key } } label: {
            HStack(spacing: 8) {
                if let icon = AppInfo.icon(key) {
                    Image(nsImage: icon).resizable().frame(width: 26, height: 26)
                } else {
                    Image(systemName: key == Config.everyApp ? "square.grid.2x2.fill" : "safari.fill").font(.system(size: 15, weight: .semibold)).frame(width: 26, height: 26)
                }
                if on { Text(AppInfo.name(key)).font(.system(size: 14, weight: .semibold)).lineLimit(1).fixedSize() }
            }
            .padding(.leading, 8)
            .padding(.trailing, on ? 16 : 8)
            .frame(height: 42)
            .foregroundStyle(on ? .white : Palette.ink)
            .background(on ? Palette.ink : Palette.mist, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(AppInfo.name(key))
        .accessibilityLabel(AppInfo.name(key))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var more: some View {
        Menu {
            if keys.count > 9 {
                ForEach(keys.dropFirst(9), id: \.self) { key in Button(AppInfo.name(key)) { builder.key = key } }
                Divider()
            }
            Section(say("Layout for a single app", "Montagem só para um app", "Diseño para una sola app")) {
                ForEach(AppInfo.running().filter { builder.preferences.config.layouts[$0.id] == nil }, id: \.id) { app in
                    Button(app.name) { withAnimation(.liquid) { builder.addApp(app.id) } }
                }
                Button(say("Other app…", "Outro app…", "Otra app…")) {
                    if let url = AppInfo.chooseApp(), let id = Bundle(url: url)?.bundleIdentifier { builder.addApp(id) }
                }
            }
        } label: {
            Image(systemName: "plus").font(.system(size: 15, weight: .bold)).frame(width: 42, height: 42).background(Palette.mist, in: .circle).contentShape(.circle)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(say("Create a layout for a single app", "Criar uma montagem só para um app", "Crear un diseño para una sola app"))
        .accessibilityLabel(say("Create a layout for a single app", "Criar uma montagem só para um app", "Crear un diseño para una sola app"))
    }
}

// MARK: Trackpad

private struct PadEditor: View {
    let controller: Controller
    let builder: Builder
    let openWelcome: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / Pad.width, geometry.size.height / Pad.height)
            let size = CGSize(width: Pad.width * scale, height: Pad.height * scale)
            let pad = CGRect(origin: CGPoint(x: (geometry.size.width - size.width) / 2, y: (geometry.size.height - size.height) / 2), size: size)
            // A forma passa dos limites do trackpad quando incha.
            let margin = 60.0
            ZStack(alignment: .topLeading) {
                Liquid(pad: pad.offsetBy(dx: margin, dy: margin), bump: bump(pad, scale).offsetBy(dx: margin, dy: margin), drop: drop(pad).offsetBy(dx: margin, dy: margin))
                    .frame(width: geometry.size.width + margin * 2, height: geometry.size.height + margin * 2)
                    .offset(x: -margin, y: -margin)
                    .animation(.liquid, value: builder.focused)
                    .animation(.liquid, value: builder.drag?.isInside)
                    .animation(.liquid, value: builder.zones)
                    .allowsHitTesting(false)
                ZStack(alignment: .topLeading) {
                    PadDots(controller: controller, zones: builder.zones, hovered: builder.hovered, selected: builder.selected, covered: covered(scale))
                        .contentShape(.rect)
                        .onTapGesture { withAnimation(.liquid) { builder.dismiss() } }
                    Center(controller: controller, builder: builder, openWelcome: openWelcome)
                        .frame(width: centerWidth(scale), height: size.height - 24 * scale)
                        .position(x: centerX * scale, y: size.height / 2)
                    ForEach(pieces) { ZoneView(zone: $0, scale: scale, builder: builder) }
                }
                .frame(width: size.width, height: size.height)
                .animation(.liquid, value: builder.zones)
                .offset(x: pad.minX, y: pad.minY)
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
            }
            .onChange(of: geometry.frame(in: .named(BuilderView.space)), initial: true) { _, frame in builder.padFrame = pad.offsetBy(dx: frame.minX, dy: frame.minY) }
        }
    }

    /// O controle arrastado para fora continua aqui, invisível: sem a peça, o gesto terminaria sem avisar.
    private var pieces: [Zone] {
        guard let drag = builder.drag, !drag.isInside else { return builder.zones }
        return builder.zones + [drag.zone]
    }

    /// Um controle no meio do trackpad empurra os ajustes dele para o lado mais vazio.
    private var loose: Zone? { builder.selection?.side == .free ? builder.selection : nil }
    private var centerX: Double { loose.map { $0.center.x > Pad.width / 2 ? ($0.x + 11) / 2 : ($0.x + $0.width + Pad.width - 11) / 2 } ?? Pad.width / 2 }
    private func centerWidth(_ scale: Double) -> Double {
        (loose.map { ($0.center.x > Pad.width / 2 ? $0.x : Pad.width - $0.x - $0.width) - 16 } ?? 76) * scale
    }

    private func bump(_ pad: CGRect, _ scale: Double) -> CGRect {
        guard builder.drag == nil, let zone = builder.focused, zone.side != .free else {
            return CGRect(x: pad.midX, y: pad.midY, width: 0, height: 0)
        }
        let p = zone.bump(scale), radius = builder.selected == zone.id ? 41.0 : 33
        return CGRect(x: pad.minX + p.x - radius, y: pad.minY + p.y - radius, width: radius * 2, height: radius * 2)
    }

    private func drop(_ pad: CGRect) -> CGRect {
        guard let drag = builder.drag, !drag.isInside else { return CGRect(x: pad.midX, y: pad.midY, width: 0, height: 0) }
        let p = CGPoint(x: pad.minX + drag.location.x - builder.padFrame.minX, y: pad.minY + drag.location.y - builder.padFrame.minY)
        return CGRect(x: p.x - 34, y: p.y - 34, width: 68, height: 68)
    }

    /// Os nomes ficam sobre a malha de pontos; atrás deles ela se apaga.
    private func covered(_ scale: Double) -> [CGRect] {
        var result = builder.zones.map { zone -> CGRect in
            let half = 17 / scale
            return CGRect(x: zone.center.x - half, y: zone.center.y - half, width: half * 2, height: half * 2)
        }
        if let held = builder.drag?.zone.id, let zone = builder.zones.first(where: { $0.id == held }) {
            result.append(CGRect(x: zone.x, y: zone.y, width: zone.width, height: zone.height).insetBy(dx: -1, dy: -1))
        }
        if !builder.isCenterBusy {
            result += builder.zones.filter { $0.side != .free }.map { $0.nameFrame(scale) }
        }
        let width = centerWidth(scale) / scale + 2
        result.append(CGRect(x: centerX - width / 2, y: 13, width: width, height: Pad.height - 26))
        return result
    }
}

private extension Zone {
    static let nameFont = NSFont.systemFont(ofSize: 13, weight: .semibold)

    /// O centro do inchaço, em pontos a partir do canto do trackpad.
    func bump(_ scale: Double) -> CGPoint {
        let x = center.x * scale, y = center.y * scale, right = Pad.width * scale, bottom = Pad.height * scale, out = 3.0
        return CGPoint(
            x: side == .left ? out : side == .right ? right - out : side.isCorner ? (side.isRight ? right - 20 : 20) : x,
            y: side == .top ? out : side == .bottom ? bottom - out : side.isCorner ? (side.isBottom ? bottom - 20 : 20) : y
        )
    }

    /// Onde cabe o nome, do lado de dentro do controle, em milímetros.
    func nameFrame(_ scale: Double) -> CGRect {
        let long = (action.name as NSString).size(withAttributes: [.font: Self.nameFont]).width / scale + 2, tall = 22 / scale
        switch side {
        case .left: return CGRect(x: x + width + 1.2, y: center.y - tall / 2, width: long, height: tall)
        case .right: return CGRect(x: x - 1.2 - long, y: center.y - tall / 2, width: long, height: tall)
        // O nome do canto fica na diagonal, no vão entre as duas faixas vizinhas.
        case .topLeft, .bottomLeft: return CGRect(x: 10.4, y: side.isBottom ? y - tall - 0.6 : y + height + 0.6, width: long, height: tall)
        case .topRight, .bottomRight: return CGRect(x: Pad.width - 10.4 - long, y: side.isBottom ? y - tall - 0.6 : y + height + 0.6, width: long, height: tall)
        case .bottom: return CGRect(x: center.x - long / 2, y: y - tall - 0.8, width: long, height: tall)
        default: return CGRect(x: center.x - long / 2, y: y + height + 0.8, width: long, height: tall)
        }
    }
}

private struct ZoneView: View {
    let zone: Zone
    let scale: Double
    let builder: Builder
    @FocusState private var isFocused: Bool
    @State private var showsFocus = false

    private var isSelected: Bool { builder.selected == zone.id }
    private var isHovered: Bool { builder.hovered == zone.id }
    private var isDragged: Bool { builder.drag?.zone.id == zone.id }
    private var width: Double { zone.width * scale - 6 }
    private var height: Double { zone.height * scale - 6 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            shape
                .fill(isDragged ? AnyShapeStyle(Palette.hot) : AnyShapeStyle(.white.opacity(isHovered && !isSelected ? 0.08 : 0.001)))
                .strokeBorder(.white.opacity(showsFocus && !isSelected ? 0.9 : 0), lineWidth: 2)
                .frame(width: width, height: height)
                .contentShape(shape)
                .overlay { if isSelected, !isDragged { grips } }
                .offset(x: zone.x * scale + 3, y: zone.y * scale + 3)
                .onHover { inside in withAnimation(.liquid) { builder.hovered = inside ? zone.id : builder.hovered == zone.id ? nil : builder.hovered } }
                .onTapGesture { withAnimation(.liquid) { builder.selected = zone.id } }
                .gesture(
                    DragGesture(minimumDistance: 4, coordinateSpace: .named(BuilderView.space))
                        .onChanged { builder.dragMoved(zone, isNew: false, from: $0.startLocation, to: $0.location) }
                        .onEnded { _ in withAnimation(.liquid) { builder.dragEnded() } }
                )
            key
            name
        }
        .opacity(isDragged && builder.drag?.isInside == false ? 0 : 1)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        // O contorno é para quem navega pelo teclado.
        .onChange(of: isFocused) { showsFocus = isFocused && NSApp.currentEvent?.type == .keyDown }
        .onMoveCommand { direction in
            switch direction {
            case .left: builder.nudge(zone, -1, 0)
            case .right: builder.nudge(zone, 1, 0)
            case .up: builder.nudge(zone, 0, -1)
            default: builder.nudge(zone, 0, 1)
            }
        }
        .onDeleteCommand { withAnimation(.liquid) { builder.remove(zone.id) } }
        .onKeyPress(.return) { withAnimation(.liquid) { builder.selected = zone.id }; return .handled }
        .onKeyPress(.escape) { withAnimation(.liquid) { builder.dismiss() }; return .handled }
        .zIndex(isDragged ? 2 : isSelected ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(zone.action.name), \(zone.place)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { builder.selected = zone.id }
        .accessibilityAction(named: say("Remove from trackpad", "Tirar do trackpad", "Quitar del trackpad")) { builder.remove(zone.id) }
    }

    /// O ícone. Escolhido, ele vai para o inchaço da borda e acende, como o botão pressionado na tela.
    private var key: some View {
        let isOut = (isSelected || isHovered) && !isDragged && builder.drag == nil && zone.side != .free
        let place = isOut ? zone.bump(scale) : CGPoint(x: zone.center.x * scale, y: zone.center.y * scale)
        return Image(systemName: zone.action.id.symbol)
            .font(.system(size: zone.side == .free ? 24 : 18, weight: .semibold))
            .foregroundStyle(isSelected || isDragged ? Palette.onHot : .white)
            .frame(width: 46, height: 46)
            .background { Circle().fill(Palette.hot).scaleEffect(isSelected && !isDragged ? 1 : 0.01) }
            .overlay(alignment: .topTrailing) { if zone.action.needsValue, !isSelected { Circle().fill(Palette.hot).frame(width: 9, height: 9).offset(x: -6, y: 6) } }
            .position(place)
            .allowsHitTesting(false)
    }

    @ViewBuilder private var name: some View {
        if zone.side != .free, !isDragged {
            let frame = zone.nameFrame(scale)
            Text(zone.action.name)
                .font(.system(size: 13, weight: .semibold))
                .fixedSize()
                .position(x: frame.midX * scale, y: frame.midY * scale)
                .opacity(builder.isCenterBusy ? 0 : isHovered ? 1 : 0.62)
                .allowsHitTesting(false)
        }
    }

    private var shape: UnevenRoundedRectangle {
        let round = zone.side == .free ? width / 2 : 14.0, outer = Pad.width * scale * 0.05 - 3
        func radius(_ corner: Side) -> Double { zone.side == corner ? outer : round }
        return UnevenRoundedRectangle(cornerRadii: .init(topLeading: radius(.topLeft), bottomLeading: radius(.bottomLeft), bottomTrailing: radius(.bottomRight), topTrailing: radius(.topRight)))
    }

    @ViewBuilder private var grips: some View {
        if zone.side == .free {
            grip(.end, angle: -45).offset(x: width * 0.34, y: height * 0.34)
        } else if zone.side.isEdge {
            let vertical = zone.side.isVertical
            grip(.start, angle: vertical ? 0 : 90).offset(x: vertical ? 0 : -width / 2, y: vertical ? -height / 2 : 0)
            grip(.end, angle: vertical ? 0 : 90).offset(x: vertical ? 0 : width / 2, y: vertical ? height / 2 : 0)
        }
    }

    private func grip(_ grip: Layout.Grip, angle: Double) -> some View {
        Capsule()
            .fill(.white)
            .frame(width: 24, height: 5)
            .frame(width: 40, height: 26)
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

/// O que está na mão quando sai do trackpad.
private struct HeldLabel: View {
    let drag: Builder.Drag?

    var body: some View {
        if let drag, !drag.isInside {
            VStack(spacing: 14) {
                Image(systemName: drag.zone.action.id.symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Palette.onHot)
                    .frame(width: 48, height: 48)
                    .background(Palette.hot, in: .circle)
                Text(drag.isNew ? drag.zone.action.name : say("Let go to remove", "Solte para tirar", "Suelta para quitar"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.white, in: .capsule)
                    .fixedSize()
            }
            .frame(width: 0, height: 0, alignment: .top)
            .offset(x: drag.location.x, y: drag.location.y - 24)
            .allowsHitTesting(false)
        }
    }
}

// MARK: Embaixo

private struct Tray: View {
    let builder: Builder
    @State private var group = 0

    private static var groups: [(String, [Action.ID])] {
        [
            (say("Slide", "Deslizar", "Deslizar"), [.volume, .brightness, .timeline, .scroll, .zoom, .keyboardLight, .microphone]),
            (say("Pick", "Escolher", "Elegir"), [.apps, .tabs, .fan, .window]),
            (say("Do", "Fazer", "Hacer"), [.playPause, .nextTrack, .previousTrack, .mute, .muteMicrophone, .screenshot, .screenshotArea, .missionControl, .showDesktop, .darkMode, .focus, .lockScreen]),
            (say("Your own", "Do seu jeito", "A tu manera"), [.openApp, .keystroke, .shortcut, .openLink])
        ]
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 26) {
                ForEach(Self.groups.indices, id: \.self) { index in
                    Button { withAnimation(.liquid) { group = index } } label: {
                        Text(Self.groups[index].0)
                            .font(.wide(17))
                            .foregroundStyle(group == index ? Palette.ink : Palette.soft.opacity(0.75))
                            .padding(.vertical, 4)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(group == index ? .isSelected : [])
                }
            }
            VStack(spacing: 8) {
                let actions = Self.groups[group].1, half = (actions.count + 1) / 2
                if actions.count > 7 {
                    row(Array(actions.prefix(half)))
                    row(Array(actions.dropFirst(half)))
                } else {
                    row(actions)
                }
            }
            .frame(height: 92, alignment: .top)
        }
        .padding(.bottom, 14)
    }

    private func row(_ actions: [Action.ID]) -> some View {
        HStack(spacing: 8) { ForEach(actions, id: \.self) { TrayItem(id: $0, builder: builder) } }
    }
}

private struct TrayItem: View {
    let id: Action.ID
    let builder: Builder
    // O mesmo controle do começo ao fim do arrasto.
    @State private var fresh: Zone?
    @State private var isHovered = false

    var body: some View {
        let used = builder.existing(id)
        Button { withAnimation(.liquid) { builder.add(id) } } label: {
            HStack(spacing: 8) {
                Image(systemName: id.symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(used != nil ? Palette.hot : Palette.ink)
                Text(id == .shortcut ? say("Shortcuts", "Atalhos", "Atajos") : id.name).font(.system(size: 14, weight: .semibold)).fixedSize()
            }
            .padding(.horizontal, 16)
            .frame(height: 42)
            .foregroundStyle(used != nil ? .white : Palette.ink)
            .background(used != nil ? Palette.ink : Palette.mist, in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(isHovered ? 1.05 : 1)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(.liquid) { isHovered = inside } }
        .simultaneousGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named(BuilderView.space))
                .onChanged { drag in
                    let zone = used ?? fresh ?? Layout.fresh(Action(id))
                    if fresh == nil { fresh = zone }
                    builder.dragMoved(fresh ?? zone, isNew: builder.drag?.isNew ?? (used == nil), from: drag.startLocation, to: drag.location)
                }
                .onEnded { _ in
                    withAnimation(.liquid) { builder.dragEnded() }
                    fresh = nil
                }
        )
        .help(used == nil ? id.explanation : say("Already on the trackpad", "Já está no trackpad", "Ya está en el trackpad"))
        .accessibilityHint(used == nil ? say("Adds it to the trackpad", "Põe no trackpad", "Lo pone en el trackpad") : say("Already on the trackpad", "Já está no trackpad", "Ya está en el trackpad"))
    }
}

enum AppInfo {
    private static var icons: [String: NSImage] = [:]

    static func name(_ key: String) -> String {
        if key == Config.everyApp { return say("All apps", "Todos os apps", "Todas las apps") }
        if key == Config.browsers { return say("Browsers", "Navegadores", "Navegadores") }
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
        panel.prompt = say("Choose", "Escolher", "Elegir")
        return panel.runModal() == .OK ? panel.url : nil
    }
}

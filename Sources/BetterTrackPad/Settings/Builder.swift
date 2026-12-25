import AppKit
import Observation
import TrackpadCore

/// O estado da tela Montar: que montagem está aberta, o que está escolhido e o que está sendo arrastado.
@Observable final class Builder {
    struct Drag {
        let zone: Zone
        let isNew: Bool
        let base: [Zone]
        /// De onde o controle foi pego, para ele não pular para o centro do cursor.
        let offset: Point
        var location: CGPoint
        var isInside: Bool
    }

    /// As duas partes dos ajustes.
    enum Page: CaseIterable {
        case general, accidents
        var name: String {
            switch self {
            case .general: say("General", "Geral", "General")
            case .accidents: say("Accidental touches", "Toques sem querer", "Toques sin querer")
            }
        }
    }

    let preferences: Preferences
    var key = Config.everyApp { didSet { if selection == nil { selected = nil } } }
    var selected: UUID? { didSet { if selected != nil { isShowingSettings = false } } }
    var hovered: UUID?
    private(set) var isShowingSettings = false
    var page = Page.general
    private(set) var drag: Drag?
    private var draft: [Zone]?
    /// O retângulo do trackpad na janela.
    @ObservationIgnored var padFrame = CGRect.zero
    @ObservationIgnored weak var undo: UndoManager?
    @ObservationIgnored private var escape: Any?
    /// Depois de Esc, o resto do arrasto não vale.
    @ObservationIgnored private var wasCancelled = false

    init(preferences: Preferences) { self.preferences = preferences }

    var zones: [Zone] { draft ?? preferences.config.zones(for: key) }
    var selection: Zone? { zones.first { $0.id == selected } }
    /// O controle que incha a borda: o que está sob o cursor ou, sem nenhum, o escolhido.
    var focused: Zone? { zones.first { $0.id == hovered } ?? selection }
    var isOwnApp: Bool { key != Config.everyApp && key != Config.browsers }
    /// Os ajustes estão abertos no meio do trackpad.
    var isCenterBusy: Bool { selection != nil || isShowingSettings }

    func toggleSettings() { (selected, isShowingSettings) = (nil, !isShowingSettings) }
    func dismiss() { (selected, isShowingSettings) = (nil, false) }

    /// Fora as ações que a pessoa configura, cada controle existe uma vez só na montagem.
    func existing(_ id: Action.ID) -> Zone? { id.parameter == nil ? zones.first { $0.action.id == id } : nil }

    // MARK: Guardar

    private func change(_ body: (inout Config) -> Void) {
        let before = preferences.config
        body(&preferences.config)
        guard preferences.config != before else { return }
        undo?.registerUndo(withTarget: self) { builder in builder.change { $0 = before } }
        if selection == nil { selected = nil }
    }
    func commit(_ zones: [Zone]) { change { $0.layouts[key] = zones } }
    func update(_ zone: Zone) { commit(zones.map { $0.id == zone.id ? zone : $0 }) }
    func set<Value>(_ path: WritableKeyPath<Config, Value>, _ value: Value) { change { $0[keyPath: path] = value } }
    func reset() { change { $0 = Config() } }
    func replace(with config: Config) { change { $0 = config } }

    func add(_ id: Action.ID) {
        if let found = existing(id) { selected = found.id; return }
        let before = Set(zones.map(\.id)), result = Layout.add(Action(id), to: zones)
        commit(result)
        selected = result.first { !before.contains($0.id) }?.id
    }
    func remove(_ id: UUID) { commit(zones.filter { $0.id != id }) }

    // MARK: Apps

    /// Um app passa a ter a sua montagem, começando pela que ele já usava.
    func addApp(_ id: String) {
        if preferences.config.layouts[id] == nil {
            change { $0.layouts[id] = $0.zones(for: id).map { zone in
                var copy = zone
                copy.id = UUID()
                return copy
            } }
        }
        key = id
    }
    func removeApp() {
        let old = key
        key = Config.everyApp
        change { $0.layouts[old] = nil }
    }

    // MARK: Arrastar

    func padPoint(_ location: CGPoint) -> Point {
        Point((location.x - padFrame.minX) / padFrame.width * Pad.width, (location.y - padFrame.minY) / padFrame.height * Pad.height)
    }

    func dragMoved(_ zone: Zone, isNew: Bool, from start: CGPoint, to location: CGPoint) {
        guard !wasCancelled, padFrame.width > 0 else { return }
        let p = padPoint(location)
        if drag == nil {
            let grab = padPoint(start), center = zone.center
            drag = Drag(zone: zone, isNew: isNew, base: zones, offset: isNew ? Point(0, 0) : Point(center.x - grab.x, center.y - grab.y), location: location, isInside: !isNew)
            selected = zone.id
            watchEscape()
        }
        guard var drag else { return }
        drag.location = location
        drag.isInside = p.x > -3 && p.x < Pad.width + 3 && p.y > -3 && p.y < Pad.height + 3
        self.drag = drag
        guard drag.isInside else { draft = drag.base.filter { $0.id != zone.id }; return }
        // Enquanto fica na mesma borda, a faixa acompanha o ponto por onde foi pega.
        let same = !isNew && Layout.slot(for: zone.kind, at: p) == zone.side
        draft = Layout.arrange(drag.base, drag.zone, at: (same ? Point(p.x + drag.offset.x, p.y + drag.offset.y) : p).clampedToPad)
    }

    func dragEnded() {
        defer { finishDrag(); wasCancelled = false }
        guard let drag, let result = draft else { return }
        if !drag.isInside, drag.isNew { return }
        draft = nil
        commit(result)
    }

    func resize(_ zone: Zone, _ grip: Layout.Grip, to location: CGPoint) {
        guard !wasCancelled else { return }
        if escape == nil { watchEscape() }
        draft = Layout.resize(preferences.config.zones(for: key), zone.id, grip, to: padPoint(location))
    }
    func resizeEnded() {
        let result = draft
        finishDrag()
        wasCancelled = false
        if let result { commit(result) }
    }

    /// Move com as setas do teclado.
    func nudge(_ zone: Zone, _ dx: Double, _ dy: Double) {
        let far: (Double, Double) = zone.side.isCorner ? (100, 62) : zone.side == .free ? (4, 4) : zone.side.isVertical ? (45, 3) : (3, 45)
        commit(Layout.arrange(zones, zone, at: Point(zone.center.x + dx * far.0, zone.center.y + dy * far.1).clampedToPad))
        selected = zone.id
    }

    private func finishDrag() {
        (drag, draft) = (nil, nil)
        if let escape { NSEvent.removeMonitor(escape) }
        escape = nil
        if selection == nil { selected = nil }
    }

    private func watchEscape() {
        escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }
            self?.wasCancelled = true
            self?.finishDrag()
            return nil
        }
    }
}

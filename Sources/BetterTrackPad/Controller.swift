import AppKit
import Observation
import TrackpadCore

/// Liga as partes: sensor → gestos → ações e tela.
@Observable final class Controller {
    enum Status { case needsPermission, noTrackpad, unreadable, paused, running }

    private(set) var status: Status
    /// Para as boas-vindas saberem que a pessoa já encostou e pressionou.
    private(set) var hasShown = false
    private(set) var hasUsed = false
    /// Há dedo ou calor para a tela Montar desenhar.
    private(set) var isWarm = false

    let preferences: Preferences
    @ObservationIgnored let engine = GestureEngine()
    @ObservationIgnored let clock = StageClock()
    @ObservationIgnored private let mac: Mac
    @ObservationIgnored private let tracker: TouchTracker
    @ObservationIgnored private let trackpads = Trackpads()
    @ObservationIgnored private let tap = PointerTap()
    @ObservationIgnored private let typing = TypingWatch()
    @ObservationIgnored private(set) var overlay: Overlay?
    @ObservationIgnored private var permissionCheck: Timer?
    @ObservationIgnored private var restCheck: Timer?
    @ObservationIgnored private var lastFrame = 0.0
    @ObservationIgnored private var isStarted = false

    init(preferences: Preferences, status: Status = .paused) {
        (self.preferences, self.status) = (preferences, status)
        mac = Mac(preferences: preferences)
        tracker = TouchTracker(engine: engine)
        engine.host = mac
        overlay = Overlay(engine: engine, mac: mac, clock: clock)
        connect()
    }

    private func connect() {
        trackpads.onFrame = { [weak self] in self?.receive($0, at: $1) }
        trackpads.onStateChange = { [weak self] in self?.refresh() }
        tap.onPress = { [weak self] in self?.press(at: $0) ?? false }
        tap.onRelease = { [weak self] in
            self?.tracker.release()
            self?.settle()
        }
        typing.onKey = { [weak self] in
            // A mão que já estava no trackpad quando a digitação começou.
            self?.engine.dismiss()
            self?.settle()
        }
        mac.onItems = { [weak self] in self?.engine.refreshItems() }
        mac.onCapture = { [weak self] in self?.overlay?.conceal() }
        mac.onTick = { [weak self] strength in
            guard let self, preferences.config.haptic != .off else { return }
            trackpads.vibrate(strength * (preferences.config.haptic == .strong ? 1 : 0.55))
        }
        preferences.onChange = { [weak self] in
            self?.mac.refreshZones()
            self?.refresh()
        }
        // A permissão pode ser tirada com o app aberto. Um filtro de eventos sem permissão travaria o mouse.
        DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.refresh() }
        }
    }

    /// Até aqui nada toca no Mac: dá para criar as janelas sem ligar o sensor.
    func start() {
        isStarted = true
        refresh()
    }

    /// Liga ou desliga tudo conforme a permissão, a pausa e os trackpads presentes.
    private func refresh() {
        guard isStarted else { return }
        guard Accessibility.isGranted else { stop(.needsPermission); waitForPermission(); return }
        permissionCheck?.invalidate()
        permissionCheck = nil
        guard !preferences.isPaused else { stop(.paused); return }
        guard trackpads.state != .unreadable else { stop(.unreadable); return }
        guard tap.start() else { stop(.needsPermission); waitForPermission(); return }
        if preferences.config.typing == .off { typing.stop() } else { typing.start() }
        trackpads.start()
        let next: Status = trackpads.state == .running ? .running : trackpads.state == .unreadable ? .unreadable : .noTrackpad
        if status != next { status = next }
    }

    /// Ao encerrar, o cursor e o sensor voltam ao normal.
    func shutDown() {
        // Sem isto, o aviso de que o sensor parou ligaria tudo de novo.
        isStarted = false
        stop(.paused)
    }

    private func stop(_ reason: Status) {
        tap.stop()
        typing.stop()
        if trackpads.state == .running { trackpads.stop() }
        tracker.lift()
        if status != reason { status = reason }
    }

    private func waitForPermission() {
        guard permissionCheck == nil else { return }
        permissionCheck = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if Accessibility.isGranted { self?.refresh() } }
        }
    }

    // MARK: Toques

    func receive(_ contacts: [Contact], at time: Double) {
        lastFrame = time
        let starting = !engine.isTouching && !contacts.isEmpty
        if starting { mac.forget() }
        tracker.frame(contacts, at: time, typing: starting && time - typing.lastKey < preferences.config.typing.seconds)
        if !isWarm, !contacts.isEmpty { isWarm = true }
        watchRest()
        settle()
    }

    /// O sensor manda quadros mesmo com o dedo parado. Se ele se calar, o tempo do dedo parado continua contando.
    private func watchRest() {
        guard engine.isTouching else {
            restCheck?.invalidate()
            restCheck = nil
            return
        }
        guard restCheck == nil else { return }
        let timer = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                guard now - self.lastFrame > 0.06 else { return }
                self.engine.advance(to: now)
                self.settle()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        restCheck = timer
    }

    private func press(at time: Double) -> Bool {
        let mine = tracker.press(at: time)
        if mine, engine.isTouching, !hasUsed { hasUsed = true }
        settle()
        return mine
    }

    private func settle() {
        tap.freeze(engine.ownsFinger)
        if engine.isShowing, !hasShown { hasShown = true }
        overlay?.wake()
    }

    func restartPractice() { (hasShown, hasUsed) = (false, false) }

    /// Avança a cena para quem a desenha dentro de uma janela.
    func stepScene() {
        if !clock.step(engine.stage), isWarm { DispatchQueue.main.async { self.isWarm = false } }
    }
}

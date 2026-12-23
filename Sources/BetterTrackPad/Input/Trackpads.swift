import AppKit
import CMultitouch
import IOKit
import TrackpadCore

/// Lê os toques de todos os trackpads ligados e aciona a vibração deles.
final class Trackpads {
    private nonisolated struct Multitouch: @unchecked Sendable {
        typealias Device = UnsafeMutableRawPointer
        let list: @convention(c) () -> Unmanaged<CFArray>?
        let register: @convention(c) (Device, BTPFrameCallback) -> Void
        let unregister: @convention(c) (Device, BTPFrameCallback) -> Void
        let start: @convention(c) (Device, Int32) -> Int32
        let stop: @convention(c) (Device) -> Int32
        let surface: @convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32
        let actuator: (@convention(c) (Device) -> Unmanaged<CFTypeRef>?)?
        let openActuator: (@convention(c) (CFTypeRef) -> Int32)?
        let closeActuator: (@convention(c) (CFTypeRef) -> Int32)?
        let actuate: (@convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32)?

        static let shared: Multitouch? = {
            let library = SystemLibrary("MultitouchSupport")
            guard
                let list = library.function("MTDeviceCreateList", as: (@convention(c) () -> Unmanaged<CFArray>?).self),
                let register = library.function("MTRegisterContactFrameCallback", as: (@convention(c) (Device, BTPFrameCallback) -> Void).self),
                let unregister = library.function("MTUnregisterContactFrameCallback", as: (@convention(c) (Device, BTPFrameCallback) -> Void).self),
                let start = library.function("MTDeviceStart", as: (@convention(c) (Device, Int32) -> Int32).self),
                let stop = library.function("MTDeviceStop", as: (@convention(c) (Device) -> Int32).self),
                let surface = library.function("MTDeviceGetSensorSurfaceDimensions", as: (@convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32).self)
            else { return nil }
            return Multitouch(
                list: list, register: register, unregister: unregister, start: start, stop: stop, surface: surface,
                actuator: library.function("MTDeviceGetMTActuator", as: (@convention(c) (Device) -> Unmanaged<CFTypeRef>?).self),
                openActuator: library.function("MTActuatorOpen", as: (@convention(c) (CFTypeRef) -> Int32).self),
                closeActuator: library.function("MTActuatorClose", as: (@convention(c) (CFTypeRef) -> Int32).self),
                actuate: library.function("MTActuatorActuate", as: (@convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32).self)
            )
        }()
    }

    private nonisolated struct Actuator: @unchecked Sendable { let ref: CFTypeRef }

    enum State { case stopped, running, noTrackpad, unreadable }

    /// Quadro de toques, com o instante em que saiu do sensor.
    var onFrame: (([Contact], Double) -> Void)?
    var onStateChange: (() -> Void)?
    private(set) var state = State.stopped { didSet { if state != oldValue { onStateChange?() } } }

    private var devices: [Multitouch.Device] = []
    // A lista é dona dos dispositivos. A anterior fica guardada porque um quadro atrasado ainda pode citar um deles.
    private var lists: [CFArray] = []
    private var actuators: [Multitouch.Device: Actuator] = [:]
    private var touched: Multitouch.Device?
    private let haptics = DispatchQueue(label: "haptics", qos: .userInteractive)
    private var ports: [IONotificationPortRef] = []
    private var rescan: Task<Void, Never>?

    fileprivate static var current: Trackpads?

    init() {
        Trackpads.current = self
        watchConnections()
        // Depois do repouso o sensor para de mandar quadros até ser religado.
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.restartSoon() }
            }
        }
    }

    func start() {
        guard state != .running, let mt = Multitouch.shared else { return }
        guard let list = mt.list()?.takeRetainedValue() else { state = .noTrackpad; return }
        lists = lists.suffix(1) + [list]
        for i in 0..<CFArrayGetCount(list) {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            var width: Int32 = 0, height: Int32 = 0
            // Centésimos de milímetro. O Magic Mouse também aparece aqui, e tem só 5 cm de largura.
            guard mt.surface(device, &width, &height) == 0, width >= 9000 else { continue }
            mt.register(device, receiveFrame)
            guard mt.start(device, 0) == 0 else { mt.unregister(device, receiveFrame); continue }
            devices.append(device)
            if let ref = mt.actuator?(device)?.takeUnretainedValue(), mt.openActuator?(ref) == 0 { actuators[device] = Actuator(ref: ref) }
        }
        state = devices.isEmpty ? .noTrackpad : .running
    }

    func stop() {
        guard let mt = Multitouch.shared else { return }
        for device in devices {
            mt.unregister(device, receiveFrame)
            _ = mt.stop(device)
            if let actuator = actuators[device] { _ = mt.closeActuator?(actuator.ref) }
        }
        (devices, actuators, touched) = ([], [:], nil)
        onFrame?([], ProcessInfo.processInfo.systemUptime)
        state = .stopped
    }

    private func restartSoon() {
        guard state != .stopped, state != .unreadable else { return }
        rescan?.cancel()
        rescan = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, state != .stopped else { return }
            stop()
            start()
        }
    }

    /// Um Magic Trackpad que conecta ou sai.
    private func watchConnections() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        ports.append(port)
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .commonModes)
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            IOServiceAddMatchingNotification(port, kind, IOServiceMatching("AppleMultitouchDevice"), { _, iterator in
                while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
                MainActor.assumeIsolated { Trackpads.current?.restartSoon() }
            }, nil, &iterator)
            while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
        }
    }

    // MARK: Quadros

    fileprivate func receive(_ contacts: [Contact], from device: UInt, at time: Double) {
        guard let device = UnsafeMutableRawPointer(bitPattern: device), devices.contains(device) else { return }
        // Com dois trackpads, vale um por vez.
        if touched == nil || touched == device {
            touched = contacts.isEmpty ? nil : device
            onFrame?(contacts, time)
        }
        if !contacts.isEmpty { lastTouched = device }
    }
    private var lastTouched: Multitouch.Device?

    fileprivate func layoutChanged() {
        guard state == .running else { return }
        stop()
        state = .unreadable
    }

    // MARK: Vibração

    func vibrate(_ strength: Double) {
        guard let actuate = Multitouch.shared?.actuate, let device = touched ?? lastTouched, let actuator = actuators[device] else { return }
        let pattern: Int32 = strength > 0.75 ? 6 : strength > 0.4 ? 4 : 3
        haptics.async { _ = actuate(actuator.ref, pattern, 0, 0, 0) }
    }
}

/// Chamada numa linha de execução do sistema. Copia o que interessa e devolve logo.
private nonisolated func receiveFrame(_ device: UnsafeMutableRawPointer?, _ touches: UnsafePointer<BTPTouch>?, _ count: Int32, _ timestamp: Double, _ frame: Int32) -> Int32 {
    let time = ProcessInfo.processInfo.systemUptime
    let source = UInt(bitPattern: device)
    let all = UnsafeBufferPointer(start: touches, count: touches == nil ? 0 : Int(count))
    // O horário dentro de cada toque bate com o do quadro. Se não bater, a Apple mudou a estrutura, e os outros
    // campos também estariam errados: melhor parar do que acionar controles com lixo.
    if all.contains(where: { abs($0.timestamp - timestamp) > 1 }) {
        DispatchQueue.main.async { Trackpads.current?.layoutChanged() }
        return 0
    }
    let contacts = all.compactMap { touch -> Contact? in
        // 3 e 4 são os estados de contato; os outros são o dedo chegando ou saindo.
        guard touch.state == 3 || touch.state == 4 else { return nil }
        return Contact(
            id: Int(touch.identifier),
            position: Point(Double(touch.x) * Pad.width, (1 - Double(touch.y)) * Pad.height),
            major: Double(touch.major), minor: Double(touch.minor), angle: -Double(touch.angle)
        )
    }
    DispatchQueue.main.async { Trackpads.current?.receive(contacts, from: source, at: time) }
    return 0
}

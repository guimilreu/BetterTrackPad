import AppKit
import Observation
import ServiceManagement
import TrackpadCore

/// O que a pessoa escolheu, salvo num arquivo que ela pode copiar para outro Mac.
@Observable final class Preferences {
    var config: Config { didSet { if config != oldValue { save(); onChange?() } } }
    var isPaused: Bool { didSet { store.set(isPaused, forKey: "paused"); onChange?() } }
    var hasSeenWelcome: Bool { didSet { store.set(hasSeenWelcome, forKey: "welcomed") } }

    /// Fica fora de `config`: restaurar o padrão ou importar a montagem de outra pessoa não troca o idioma.
    var language: Language {
        get { Speech.shared.language }
        set {
            Speech.shared.language = newValue
            store.set(newValue.rawValue, forKey: "language")
            onLanguageChange?()
        }
    }

    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored var onLanguageChange: (() -> Void)?
    private let store: UserDefaults
    private let file: URL

    static let standardFile = URL.applicationSupportDirectory.appending(path: "BetterTrackPad/config.json")

    init(file: URL = Preferences.standardFile, store: UserDefaults = .standard) {
        (self.file, self.store) = (file, store)
        config = Config()
        isPaused = store.bool(forKey: "paused")
        hasSeenWelcome = store.bool(forKey: "welcomed")
        Speech.shared.language = store.string(forKey: "language").flatMap(Language.init(rawValue:)) ?? .english
        guard let data = try? Data(contentsOf: file) else { return }
        if let saved = try? JSONDecoder().decode(Config.self, from: data) {
            config = saved
        } else {
            // Arquivo ilegível: guarda uma cópia antes que o padrão seja gravado por cima.
            let copy = file.deletingPathExtension().appendingPathExtension("unreadable.json")
            try? FileManager.default.removeItem(at: copy)
            try? FileManager.default.copyItem(at: file, to: copy)
        }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? config.json.write(to: file, options: .atomic)
    }

    // MARK: Abrir com o Mac

    var opensAtLogin: Bool {
        get {
            access(keyPath: \.opensAtLogin)
            return SMAppService.mainApp.status == .enabled
        }
        set {
            withMutation(keyPath: \.opensAtLogin) {
                do { try newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch { NSSound.beep() }
            }
            if newValue, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
    }
}

import AppKit

/// A permissão que o macOS exige para ficar com o clique de um controle e mover janelas.
enum Accessibility {
    static var isGranted: Bool { AXIsProcessTrusted() }

    /// Põe o app na lista de Ajustes do Sistema e abre a lista.
    static func request() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    static func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

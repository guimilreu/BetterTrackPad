import Foundation

/// Funções do macOS sem interface pública. Todas são buscadas em tempo de execução: se a Apple tirar uma,
/// só aquele controle para de funcionar, e o app continua abrindo.
nonisolated struct SystemLibrary: @unchecked Sendable {
    private let handle: UnsafeMutableRawPointer?

    init(_ framework: String) {
        handle = dlopen("/System/Library/PrivateFrameworks/\(framework).framework/\(framework)", RTLD_NOW)
    }

    func function<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }
}

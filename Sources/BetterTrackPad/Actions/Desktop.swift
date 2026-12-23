import AppKit
import Carbon.HIToolbox

/// O que o macOS faz como um todo: Mission Control, aparência, bloqueio e capturas.
enum Desktop {
    private static let dock: (@convention(c) (CFString, Int32) -> Void)? = {
        guard let handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_NOW), let symbol = dlsym(handle, "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(symbol, to: (@convention(c) (CFString, Int32) -> Void).self)
    }()
    static func missionControl() { dock?("com.apple.expose.awake" as CFString, 0) }
    static func showDesktop() { dock?("com.apple.showdesktop.awake" as CFString, 0) }

    private static let skyLight = SystemLibrary("SkyLight")
    static var isDark: Bool { skyLight.function("SLSGetAppearanceThemeLegacy", as: (@convention(c) () -> Bool).self)?() ?? false }
    static func toggleDark() { skyLight.function("SLSSetAppearanceThemeLegacy", as: (@convention(c) (Bool) -> Void).self)?(!isDark) }

    static func lock() { _ = SystemLibrary("login").function("SACLockScreenImmediate", as: (@convention(c) () -> Int32).self)?() }

    /// A tecla da lua, que os teclados da Apple têm em F6.
    static func toggleFocus() { Keys.press(Keys.Combo(178)) }

    static func screenshot(area: Bool) {
        Keys.pressSystemShortcut(area ? 30 : 28, standard: Keys.Combo(area ? kVK_ANSI_4 : kVK_ANSI_3, [.maskCommand, .maskShift]))
    }

    static func openApp(_ path: String) {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration())
    }

    static func openLink(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespaces)
        if let url = URL(string: text.contains(":") ? text : "https://" + text) { NSWorkspace.shared.open(url) }
    }
}

/// Os atalhos do app Atalhos, pela ferramenta de linha de comando que vem com o macOS.
enum Shortcuts {
    private nonisolated static func call(_ arguments: [String]) async -> String {
        await withCheckedContinuation { done in
            let process = Process(), output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = arguments
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            DispatchQueue.global(qos: .userInitiated).async {
                do { try process.run() } catch { done.resume(returning: ""); return }
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                done.resume(returning: String(decoding: data, as: UTF8.self))
            }
        }
    }
    static func run(_ name: String) { Task { _ = await call(["run", name]) } }
    static func names() async -> [String] {
        await call(["list"]).split(separator: "\n").map(String.init).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

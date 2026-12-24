import AppKit
import TrackpadCore

let delegate = AppDelegate()
// Os textos do próprio macOS dentro do app, como os do painel Abrir, seguem o idioma escolhido. Ele só lê isto ao abrir o app.
UserDefaults.standard.set([Speech.shared.language.rawValue], forKey: "AppleLanguages")
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()

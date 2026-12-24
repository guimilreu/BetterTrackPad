import AppKit
import SwiftUI
import TrackpadCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let preferences = Preferences()
    private lazy var controller = Controller(preferences: preferences)
    private lazy var builder = Builder(preferences: preferences)
    private var statusItem: NSStatusItem?
    private var builderWindow: NSWindow?
    private var welcomeWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        preferences.onLanguageChange = { [weak self] in self?.translate() }
        translate()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.menuIcon
        item.button?.setAccessibilityLabel("BetterTrackPad")
        item.menu = NSMenu()
        item.menu?.delegate = self
        statusItem = item
        controller.start()
        if !preferences.hasSeenWelcome || controller.status == .needsPermission { openWelcome() }
    }

    func applicationWillTerminate(_ notification: Notification) { controller.shutDown() }

    /// Abrir o app de novo pelo Finder leva à tela Montar: é o caminho de quem não acha o ícone na barra de menus.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { openBuilder() }
        return true
    }

    /// As telas trocam de idioma sozinhas; os menus e os títulos do AppKit, não.
    private func translate() {
        NSApp.mainMenu = makeMainMenu()
        welcomeWindow?.title = Self.welcomeTitle
    }
    private static var welcomeTitle: String { say("Welcome", "Boas-vindas", "Te damos la bienvenida") }

    // MARK: Menus

    /// O trackpad com um dedo na borda.
    private static let menuIcon: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()
            let pad = NSBezierPath(roundedRect: NSRect(x: 1.25, y: 3.25, width: 15.5, height: 11.5), xRadius: 2.8, yRadius: 2.8)
            pad.lineWidth = 1.5
            pad.stroke()
            NSBezierPath(roundedRect: NSRect(x: 12.2, y: 6, width: 2.2, height: 6), xRadius: 1.1, yRadius: 1.1).fill()
            return true
        }
        image.isTemplate = true
        return image
    }()

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let problem: String? = switch controller.status {
        case .running, .paused: nil
        case .needsPermission: say("Accessibility permission needed…", "Falta a permissão de Acessibilidade…", "Falta el permiso de Accesibilidad…")
        case .noTrackpad: say("No trackpad found", "Nenhum trackpad encontrado", "No se encontró ningún trackpad")
        case .unreadable: say("This version of macOS isn't supported", "Esta versão do macOS não é compatível", "Esta versión de macOS no es compatible")
        }
        if let problem {
            menu.addItem(makeItem(problem, controller.status == .needsPermission ? #selector(openWelcome) : nil))
            menu.addItem(.separator())
        }
        menu.addItem(makeItem(say("Customize…", "Montar…", "Personalizar…"), #selector(openBuilder), ","))
        let pause = makeItem(say("Pause", "Pausar", "Pausar"), #selector(togglePause))
        pause.state = preferences.isPaused ? .on : .off
        menu.addItem(pause)
        let login = makeItem(say("Open at login", "Abrir junto com o Mac", "Abrir al iniciar sesión"), #selector(toggleLogin))
        login.state = preferences.opensAtLogin ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(makeItem(say("Check for updates", "Procurar atualização", "Buscar actualizaciones"), #selector(openReleases)))
        menu.addItem(makeItem(say("About BetterTrackPad", "Sobre o BetterTrackPad", "Acerca de BetterTrackPad"), #selector(openAbout)))
        menu.addItem(.separator())
        menu.addItem(withTitle: say("Quit", "Encerrar", "Salir"), action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    private func makeItem(_ title: String, _ action: Selector?, _ key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    /// A barra de menus que aparece quando uma janela do app está aberta.
    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [NSMenuItem]) {
            let holder = NSMenuItem(), menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            holder.submenu = menu
            main.addItem(holder)
        }
        func standard(_ title: String, _ action: String, _ key: String, _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: Selector((action)), keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            return item
        }
        submenu("BetterTrackPad", [
            makeItem(say("About BetterTrackPad", "Sobre o BetterTrackPad", "Acerca de BetterTrackPad"), #selector(openAbout)), .separator(),
            standard(say("Hide BetterTrackPad", "Ocultar BetterTrackPad", "Ocultar BetterTrackPad"), "hide:", "h"), .separator(), standard(say("Quit BetterTrackPad", "Encerrar BetterTrackPad", "Salir de BetterTrackPad"), "terminate:", "q")
        ])
        submenu(say("Edit", "Editar", "Edición"), [
            standard(say("Undo", "Desfazer", "Deshacer"), "undo:", "z"), standard(say("Redo", "Refazer", "Rehacer"), "redo:", "z", [.command, .shift]), .separator(),
            standard(say("Cut", "Recortar", "Cortar"), "cut:", "x"), standard(say("Copy", "Copiar", "Copiar"), "copy:", "c"), standard(say("Paste", "Colar", "Pegar"), "paste:", "v"), standard(say("Select all", "Selecionar tudo", "Seleccionar todo"), "selectAll:", "a")
        ])
        submenu(say("Window", "Janela", "Ventana"), [standard(say("Close", "Fechar", "Cerrar"), "performClose:", "w"), standard(say("Minimize", "Minimizar", "Minimizar"), "performMiniaturize:", "m")])
        return main
    }

    @objc private func togglePause() { preferences.isPaused.toggle() }
    @objc private func toggleLogin() { preferences.opensAtLogin.toggle() }
    @objc private func openReleases() { NSWorkspace.shared.open(Links.releases) }
    @objc private func openAbout() {
        NSApp.activate()
        let credits = NSMutableAttributedString(string: say("Open source, MIT license", "Código aberto, licença MIT", "Código abierto, licencia MIT") + "\ngithub.com/guimilreu/BetterTrackPad", attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        credits.addAttribute(.link, value: Links.repository, range: (credits.string as NSString).range(of: "github.com/guimilreu/BetterTrackPad"))
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    // MARK: Janelas

    @objc func openBuilder() {
        if builderWindow == nil {
            let window = makeWindow("BetterTrackPad", BuilderView(controller: controller, builder: builder, openWelcome: { [weak self] in self?.openWelcome() }))
            window.styleMask.formUnion([.resizable, .miniaturizable])
            window.setContentSize(NSSize(width: 1240, height: 820))
            window.center()
            window.setFrameAutosaveName("builder")
            builderWindow = window
            show(window)
            // Sem isto a janela abre com o primeiro controle parecendo escolhido.
            DispatchQueue.main.async { window.makeFirstResponder(nil) }
            return
        }
        show(builderWindow!)
    }

    @objc func openWelcome() {
        controller.restartPractice()
        if welcomeWindow == nil {
            let window = makeWindow(Self.welcomeTitle, WelcomeView(controller: controller) { [weak self] openBuilder in
                self?.preferences.hasSeenWelcome = true
                self?.welcomeWindow?.close()
                if openBuilder { self?.openBuilder() }
            })
            window.isMovableByWindowBackground = true
            window.center()
            welcomeWindow = window
        }
        show(welcomeWindow!)
    }

    private func makeWindow(_ title: String, _ content: some View) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = title
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        // Fundo branco sempre, também com o Mac no modo escuro.
        window.appearance = NSAppearance(named: .aqua)
        window.isReleasedWhenClosed = false
        window.delegate = self
        return window
    }

    private func show(_ window: NSWindow) {
        // Com uma janela aberta o app aparece no Dock e no ⌘Tab; sem nenhuma, vive só na barra de menus.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === welcomeWindow, controller.hasUsed { preferences.hasSeenWelcome = true }
        DispatchQueue.main.async { [self] in
            if builderWindow?.isVisible != true, welcomeWindow?.isVisible != true { NSApp.setActivationPolicy(.accessory) }
        }
    }
}

import AppKit

/// As abas da janela em uso, lidas pela Acessibilidade: servem os navegadores e os apps com abas do macOS.
nonisolated struct Tab: Sendable {
    let title: String
    let isSelected: Bool
    fileprivate let element: Element

    func select() { Windows.queue.async { element.press() } }

    static func inFocusedWindow(of app: pid_t) async -> [Tab] {
        await withCheckedContinuation { done in
            Windows.queue.async { done.resume(returning: Windows.focused(of: app).map(read) ?? []) }
        }
    }

    private static func read(_ window: Element) -> [Tab] {
        // Busca em largura, sem entrar no conteúdo da página, que pode ter milhares de elementos.
        var level = [window], seen = 0
        while !level.isEmpty, seen < 600 {
            for element in level where element.role == kAXTabGroupRole {
                let tabs = buttons(in: element)
                if tabs.count > 1 { return tabs }
            }
            seen += level.count
            level = level.filter { !["AXWebArea", kAXScrollAreaRole, kAXTableRole, kAXOutlineRole, kAXTextAreaRole].contains($0.role) }.flatMap(\.children)
        }
        return []
    }

    private static func buttons(in group: Element) -> [Tab] {
        var found: [Tab] = [], level = group.children, depth = 0
        // O Safari põe os botões direto no grupo; o Chrome os guarda um ou dois níveis abaixo.
        while !level.isEmpty, depth < 5 {
            for element in level where element.role == kAXRadioButtonRole {
                let names = [kAXTitleAttribute, kAXDescriptionAttribute].compactMap { element.value($0) as? String }
                found.append(Tab(title: names.first { !$0.isEmpty } ?? "Sem título", isSelected: (element.value(kAXValueAttribute) as? NSNumber)?.boolValue ?? false, element: element))
            }
            if !found.isEmpty { return found }
            level = level.flatMap(\.children)
            depth += 1
        }
        return []
    }
}

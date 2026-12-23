import Foundation

public nonisolated struct Config: Codable, Equatable, Sendable {
    public enum MapMode: String, Codable, CaseIterable, Sendable { case hesitate, always, never }
    /// Ao pegar um nível: continua do valor atual ou vai até onde o dedo está.
    public enum Follow: String, Codable, CaseIterable, Sendable { case keep, jump }
    public enum Haptic: Int, Codable, CaseIterable, Sendable { case off, light, strong }

    public static let everyApp = "all"
    public static let browsers = "browsers"
    /// Navegadores que já nascem com as abas na borda de cima.
    public static let browserIDs: Set<String> = [
        "com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.google.Chrome", "com.google.Chrome.canary", "org.chromium.Chromium",
        "company.thebrowser.Browser", "company.thebrowser.dia", "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "app.zen-browser.zen",
        "com.microsoft.edgemac", "com.brave.Browser", "com.operasoftware.Opera", "com.vivaldi.Vivaldi", "com.kagi.kagimacOS", "ai.perplexity.comet", "com.openai.atlas"
    ]

    public var map = MapMode.hesitate
    public var follow = Follow.keep
    public var haptic = Haptic.strong
    /// A chave é o identificador do app, `everyApp` ou `browsers`.
    public var layouts: [String: [Zone]]

    public init() {
        layouts = [Config.everyApp: Config.essential(top: Action(.timeline)), Config.browsers: Config.essential(top: Action(.tabs))]
    }

    static func essential(top: Action) -> [Zone] {
        [
            .strip(Action(.brightness), .left, from: 14, length: 46), .strip(Action(.volume), .right, from: 14, length: 46),
            .strip(top, .top, from: 22, length: 78), .strip(Action(.apps), .bottom, from: 22, length: 78),
            .corner(Action(.screenshot), .topLeft), .corner(Action(.playPause), .topRight),
            .corner(Action(.fan), .bottomLeft), .corner(Action(.window), .bottomRight)
        ]
    }

    /// De onde vem a montagem de um app que ainda não tem uma só dele.
    public static func parent(of key: String) -> String? {
        key == everyApp ? nil : browserIDs.contains(key) ? browsers : everyApp
    }

    public func zones(for key: String) -> [Zone] {
        if let own = layouts[key] { return own }
        return Config.parent(of: key).map { zones(for: $0) } ?? []
    }

    // MARK: Arquivo

    private enum Key: String, CodingKey { case map, follow, haptic, layouts }

    /// Aceita arquivos incompletos ou de outra versão: o que não reconhece fica no padrão, e o resto é aproveitado.
    public init(from decoder: any Decoder) throws {
        self.init()
        let box = try decoder.container(keyedBy: Key.self)
        map = (try? box.decode(MapMode.self, forKey: .map)) ?? map
        follow = (try? box.decode(Follow.self, forKey: .follow)) ?? follow
        haptic = (try? box.decode(Haptic.self, forKey: .haptic)) ?? haptic
        guard let saved = try box.decodeIfPresent([String: [Lenient<Zone>]].self, forKey: .layouts) else { return }
        let read = saved.mapValues { $0.compactMap(\.value) }
        layouts = read[Config.everyApp] == nil ? layouts.merging(read) { $1 } : read
    }

    private struct Lenient<Value: Codable & Sendable>: Codable, Sendable {
        let value: Value?
        init(from decoder: any Decoder) throws { value = try? Value(from: decoder) }
        func encode(to encoder: any Encoder) throws { try value?.encode(to: encoder) }
    }

    public var json: Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(self)) ?? Data()
    }
}

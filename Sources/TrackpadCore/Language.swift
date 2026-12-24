import Foundation
import Observation

public nonisolated enum Language: String, CaseIterable, Sendable {
    case english = "en", portuguese = "pt-BR", spanish = "es"

    /// Cada idioma aparece no nome que ele dá a si mesmo.
    public var name: String {
        switch self {
        case .english: "English"
        case .portuguese: "Português"
        case .spanish: "Español"
        }
    }

    public var locale: Locale { Locale(identifier: rawValue) }
}

/// O idioma em uso. É observável para as janelas abertas trocarem de texto na hora.
@Observable public final class Speech {
    public static let shared = Speech()
    public var language = Language.english
}

/// O texto no idioma em uso. Os três ficam juntos, então nenhum texto novo compila sem as traduções.
public func say(_ english: String, _ portuguese: String, _ spanish: String) -> String {
    switch Speech.shared.language {
    case .english: english
    case .portuguese: portuguese
    case .spanish: spanish
    }
}

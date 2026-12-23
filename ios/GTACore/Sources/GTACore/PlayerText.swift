// What the web version says about scenes that are still being made, in the words of an app that somebody downloads. The texts of the
// port stay as they are, because the tests compare them with the original.
import Foundation

public enum PlayerText {
    /// The original stops before the house of Simão and André. Here that visit is a mission of its own (ios/Dados/missoes/mc-sogra.json).
    private static let ends = " Você pode viver essa visita na página Missões do menu: “A cidade à porta”."
    private static let changes: [(from: String, to: String)] = [
        (" Esta cena ainda está em preparação.", ends),
        (" A cena de lá ainda está em preparação.", ends),
        (" A cena ainda está em preparação.", ends),
        ("A continuação da história ainda está em preparação.", "Caminhe livremente pela cidade e pela Galileia."),
        (" não é encenado nesta versão.", " não é encenado no jogo."),
        (Journey.developmentNotice, "Alguns personagens não abriram neste aparelho."),
    ]

    public static func settled(_ text: String) -> String { changes.reduce(text) { $0.replacingOccurrences(of: $1.from, with: $1.to) } }
}

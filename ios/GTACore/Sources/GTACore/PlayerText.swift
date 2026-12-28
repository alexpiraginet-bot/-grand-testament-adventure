// What the web version says about scenes that are still being made, in the words of an app that somebody downloads. The texts of the
// port stay as they are, because the tests compare them with the original.
import Foundation

public enum PlayerText {
    /// The original stops before the house of Simão and André. Here that visit is a mission of its own (ios/Dados/missoes/mc-sogra.json).
    private static let ends = " Você pode viver essa visita na página Missões do menu: “A cidade à porta”."
    /// In the web version he teaches in an open court. Here the synagogue stands (Homes/Synagogue.swift), and what comes after the
    /// teaching is a mission (ios/Dados/missoes/mc-sinagoga.json).
    private static let sabbath = " está na página Missões do menu: “O sábado na sinagoga”."
    private static let changes: [(from: String, to: String)] = [
        (" Esta cena ainda está em preparação.", ends),
        (" A cena de lá ainda está em preparação.", ends),
        (" A cena ainda está em preparação.", ends),
        ("A continuação da história ainda está em preparação.", "Caminhe livremente pela cidade e pela Galileia."),
        (" não é encenado nesta versão.", sabbath),
        ("Este pátio representa o lugar de reunião da cidade. A posição é uma escolha do jogo.", "Esta é a sinagoga do jogo, de pedra preta como as casas. A posição exata é uma escolha do jogo."),
        ("O lugar fica logo adiante, no pátio aberto.", "A sinagoga fica logo adiante. A porta está aberta."),
        ("Siga pela rua, entre as casas, até o pátio.", "Siga pela rua, entre as casas, até a sinagoga de pedra preta."),
        ("Vá ao pátio para começar a ensinar.", "Vá à sinagoga para começar a ensinar."),
        (Journey.developmentNotice, "Alguns personagens não abriram neste aparelho."),
    ]

    public static func settled(_ text: String) -> String { changes.reduce(text) { $0.replacingOccurrences(of: $1.from, with: $1.to) } }
}

public extension String {
    /// "Marcos 5:7" stays in one piece at the end of a line.
    var unbroken: String { replacingOccurrences(of: " ", with: "\u{00A0}") }
}

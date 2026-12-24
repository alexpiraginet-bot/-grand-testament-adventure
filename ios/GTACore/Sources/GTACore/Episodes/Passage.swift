// The words of a mission. A verse is copied literally from Bíblia Livre by ios/tools/gerar-missoes.py; the script of a mission
// only names it. What the game tells in its own words is another kind of line, and the two never mix.
import Foundation

/// The verses of one mission: ios/Dados/missoes/textos/<id>.json. Those of the healings in the streets are in ruas.json.
public struct Passage: Decodable, Sendable {
    public let id: String
    public let ref_pt: String
    public let versiculos: [String: String]

    public enum Fault: Error, CustomStringConvertible {
        case unknown(String), notLiteral(String, String)
        public var description: String {
            switch self {
            case .unknown(let key): return "the verse \(key) is not in the passage"
            case .notLiteral(let key, let part): return "“\(part)” is not in \(key)"
            }
        }
    }

    /// The books as ios/tools/gerar-missoes.py writes them, and as the reader knows them.
    private static let books = ["Mark": "Marcos", "Matt": "Mateus"]

    /// A verse, or a clause of it that keeps its sense. Anything that is not letter by letter in the source is refused.
    public func line(_ key: String, part: String? = nil) throws -> Fala {
        guard let whole = versiculos[key] else { throw Fault.unknown(key) }
        if let part, part.isEmpty || !whole.contains(part) { throw Fault.notLiteral(key, part) }
        let bits = key.split(separator: ".")
        guard bits.count == 3, let book = Self.books[String(bits[0])] else { throw Fault.unknown(key) }
        return Fala(texto: part ?? whole, ref: "\(book) \(bits[1]):\(bits[2])")
    }
}

/// One line of a mission: a verse, shown as "Bíblia Livre · Marcos 1:31", or words of the game, shown as "Narrativa do jogo".
/// `voz` is who says the words of the game: the name of somebody of the scene, or one of the four. Never Jesus: what he says is a verse.
public enum EpisodeLine: Decodable, Equatable, Sendable {
    case told(String, voice: String?)
    case verse(String, part: String?)

    private enum Key: String, CodingKey { case narrativa, versiculo, trecho, voz }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        if let key = try c.decodeIfPresent(String.self, forKey: .versiculo) {
            self = .verse(key, part: try c.decodeIfPresent(String.self, forKey: .trecho))
        } else { self = .told(try c.decode(String.self, forKey: .narrativa), voice: try c.decodeIfPresent(String.self, forKey: .voz)) }
    }
}

/// A line as the screen shows it. `ref` is nil for the words of the game.
public struct SpokenWords: Equatable, Sendable {
    public let text: String
    public let ref: String?
    /// How the game calls who says it, and his name in the scene.
    public var speaker: String?, voice: String?
    var seconds: Double { readingTime(text) }
}

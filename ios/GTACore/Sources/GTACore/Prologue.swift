// The film before a new story: from the birth to the morning at the lake, told by the passages.
import Foundation

public struct Prologue: Decodable, Sendable {
    public struct File: Decodable, Sendable { public let url: String, bytes: Int, sha256: String }
    /// A passage over the picture, word for word, from one second to another.
    public struct Line: Decodable, Equatable, Sendable {
        public let from, to: Double, text, reference: String
        enum CodingKeys: String, CodingKey { case from = "de", to = "ate", text = "texto", reference = "ref" }
    }
    public let film: File, seconds: Double, lines: [Line]
    enum CodingKeys: String, CodingKey { case film = "filme", seconds = "segundos", lines = "textos" }

    public init(data: Data) throws { self = try JSONDecoder().decode(Self.self, from: data) }

    public func line(at second: Double) -> Line? { lines.first { $0.from <= second && second < $0.to } }
}

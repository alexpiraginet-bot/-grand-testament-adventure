// After the episode: the way back to the village and the clause of Mark 1:21 that closes it. Port of src/freeroam.ts.
import Foundation

/// "Mark.1.21" with the book name of the episode ("Marcos 1:16–20") gives "Marcos 1:21".
func verseRef(_ reference: String, _ key: String) -> String? {
    guard let k = VerseKey(key), let end = reference.range(of: #"\s+\d"#, options: .regularExpression) else { return nil }
    let book = reference[..<end.lowerBound]
    return book.isEmpty ? nil : "\(book) \(k.chapter):\(k.verse)"
}

/// "Mark.1.16" in parts.
struct VerseKey: Equatable, Comparable {
    let book: String
    let chapter, verse: Int
    init?(_ key: String) {
        let parts = key.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, !parts[0].isEmpty, let c = Int(parts[1]), let v = Int(parts[2]) else { return nil }
        (book, chapter, verse) = (String(parts[0]), c, v)
    }
    init(book: String, chapter: Int, verse: Int) { (self.book, self.chapter, self.verse) = (book, chapter, verse) }
    static func < (a: Self, b: Self) -> Bool { a.chapter < b.chapter || (a.chapter == b.chapter && a.verse < b.verse) }
}

public struct FreeRoam: Equatable, Sendable {
    /// off: the episode, or its last card. back: the way back is ahead. line: the clause is on screen. free: nothing is left to do.
    public enum Phase: String, Sendable { case off, back = "return", line, free }
    public enum Event: Equatable, Sendable { case line(Fala), done }
    static let verse = "Mark.1.21", radius = 25.0

    public private(set) var phase = Phase.off
    public private(set) var line: Fala?
    private var left = 0.0

    /// The verse up to its first semicolon, as the text has it.
    static func epilogue(_ ep: EpisodeData) -> Fala? {
        guard let text = ep.versiculos[verse], let ref = verseRef(ep.ref_pt, verse) else { return nil }
        let clause = String(text.split(separator: ";", omittingEmptySubsequences: false)[0]).trimmingCharacters(in: .whitespaces)
        return clause.isEmpty ? nil : Fala(texto: clause, ref: ref)
    }

    mutating func start(_ line: Fala?) { if phase == .off { phase = line == nil ? .free : .back } }
    /// Somebody who finished before comes only to walk.
    mutating func open() { if phase == .off { phase = .free } }

    mutating func step(_ line: Fala?, home: Vec2, pos: Vec2, dt: Double) -> [Event] {
        if phase == .back, let line, distance(pos, home) <= Self.radius {
            phase = .line
            self.line = line
            left = readingTime(line.texto)
            return [.line(line)]
        }
        guard phase == .line else { return [] }
        left -= dt
        guard left <= 0 else { return [] }
        (self.line, left, phase) = (nil, 0, .free)
        return [.done]
    }
}

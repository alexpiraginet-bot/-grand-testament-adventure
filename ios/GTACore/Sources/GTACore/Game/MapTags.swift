// Where the names of a map go, so that none covers another nor the mark of a place. The app draws them.
import Foundation

public struct MapTag: Equatable, Sendable {
    public let name: String
    /// The mark that it names, and the size of its plate, in points of the screen.
    public let at: (x: Double, y: Double), size: (w: Double, h: Double)
    public init(_ name: String, at: (x: Double, y: Double), size: (w: Double, h: Double)) { (self.name, self.at, self.size) = (name, at, size) }
    public static func == (a: MapTag, b: MapTag) -> Bool { a.name == b.name && a.at == b.at && a.size == b.size }

    public struct Plate: Equatable, Sendable {
        public let x, y, w, h: Double
        func meets(_ o: Plate, _ gap: Double) -> Bool { x < o.x + o.w + gap && o.x < x + w + gap && y < o.y + o.h + gap && o.y < y + h + gap }
        /// How much of both is the same place.
        func shared(_ o: Plate) -> Double { max(0, min(x + w, o.x + o.w) - max(x, o.x)) * max(0, min(y + h, o.y + o.h) - max(y, o.y)) }
    }

    /// One plate for each tag, in the same order: below its mark if it can be, or else above, beside or a little farther.
    public static func lay(_ tags: [MapTag], marks: [(x: Double, y: Double)], width: Double, height: Double) -> [Plate] {
        let dots = marks.map { Plate(x: $0.x - 7, y: $0.y - 7, w: 14, h: 14) }
        var laid: [Plate] = []
        for t in tags {
            let (w, h) = t.size, (x, y) = t.at
            var best: Plate?, least = Double.infinity
            for far in [9.0, 24] {
                for (u, v) in [(-w / 2, far), (-w / 2, -far - h), (far, -h / 2), (-far - w, -h / 2), (far * 0.4, far * 0.8), (-w - far * 0.4, far * 0.8), (far * 0.4, -far * 0.8 - h), (-w - far * 0.4, -far * 0.8 - h)] {
                    let p = Plate(x: min(max(x + u, 3), max(3, width - w - 3)), y: min(max(y + v, 3), max(3, height - h - 3)), w: w, h: h)
                    let cost = (laid + dots).reduce(far * 0.5) { $0 + (p.meets($1, 2) ? 40 + p.shared($1) : 0) }
                    if cost < least { (best, least) = (p, cost) }
                }
                if least < 40 { break }
            }
            laid.append(best!)
        }
        return laid
    }
}

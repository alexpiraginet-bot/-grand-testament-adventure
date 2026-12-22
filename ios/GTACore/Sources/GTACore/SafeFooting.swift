// Port of src/safe-footing.ts: visited, grounded positions for manual recovery.
import Foundation

public struct Foothold: Equatable, Sendable {
    public var pos: Vec2
    public var heading: Double
    public var port: String?
}

public struct SafeFooting {
    private var trail: [Foothold] = []
    private var initial: Foothold?
    public init() {}
    public var latest: Foothold? { trail.last ?? initial }
    public var size: Int { trail.count }
    public mutating func reset() { trail = []; initial = nil }

    @discardableResult
    public mutating func remember(_ pos: Vec2, heading: Double, port: String?, clear: (Vec2) -> Bool) -> Bool {
        guard (pos.x + pos.z + heading).isFinite else { return false }
        if let end = latest, port == end.port, distance(end.pos, pos) < 1.48 { return false }
        guard clear(pos) else { return false }
        let point = Foothold(pos: pos, heading: heading, port: port)
        if initial == nil { initial = point }
        trail.append(point)
        if trail.count > 36 { trail.removeFirst() }
        return true
    }

    /// Doors and objects are checked again on demand.
    public mutating func retreat(from current: Vec2, clear: (Vec2) -> Bool,
                                 connected: (Vec2, Vec2) -> Bool = { _, _ in true }) -> Foothold? {
        for i in stride(from: trail.count - 1, through: 0, by: -1) {
            let stop = trail[i]
            if distance(stop.pos, current) < 1.32 || !clear(stop.pos) { continue }
            trail.removeSubrange((i + 1)...)
            return stop
        }
        if let first = initial, distance(current, first.pos) > 1.32, clear(first.pos) {
            trail = [first]
            return first
        }
        for stop in [latest, initial].compactMap({ $0 }) {
            for radius in [1.45, 2.7, 4.1, 6.4, 9.2] {
                for i in 0..<24 {
                    let a = stop.heading + Double.pi * (1 + Double(i) / 12)
                    let pos = Vec2(x: stop.pos.x + radius * sin(a), z: stop.pos.z - radius * cos(a))
                    if distance(current, pos) > 0.86 && clear(pos) && connected(stop.pos, pos) {
                        let point = Foothold(pos: pos, heading: stop.heading, port: stop.port)
                        trail = [point]
                        return point
                    }
                }
            }
        }
        return nil
    }
}

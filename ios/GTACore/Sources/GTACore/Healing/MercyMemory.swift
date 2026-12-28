// What the streets remember of the people whom he met: who waits for him and where, and who was healed. It is kept with the save.
import Foundation

struct MercyMemory: Codable, Equatable {
    /// Somebody who was healed lives on near the place where it happened.
    struct Healed: Codable, Equatable {
        let n: Int
        let at: Vec2
        /// How often they have spoken since.
        var talks = 0
        /// He gave him bread.
        var gave = false
    }
    struct Waiting: Codable, Equatable {
        let n: Int
        let spot: MercySpot
        /// He has listened to him.
        var isHeard = false
        /// Others told him where he is: there is a mark on the map.
        var isKnown = false
    }
    static let key = "RoadOfMercy"
    /// More are not kept: the oldest of them have moved away.
    private static let most = 120

    var v = 1
    /// The number of the next one whom nobody has seen yet, and those who had to wait for a better place.
    var next = 0, pending: [Int] = []
    var waiting: [Waiting] = []
    var healed: [Healed] = []
    /// All whom he healed, also those who are no longer in the list, and how many there were at the last evening at the door.
    var count = 0, evening = 0

    init() {}
    init?(_ text: String?) {
        guard let text, let old = try? JSONDecoder().decode(MercyMemory.self, from: Data(text.utf8)), old.v == 1, old.next >= 0, old.next < 1_000_000,
              old.healed.count <= Self.most, old.waiting.count <= 12, (old.pending + old.healed.map(\.n) + old.waiting.map(\.n)).allSatisfy({ (0..<1_000_000).contains($0) }) else { return nil }
        // Numbers that no game writes: the places are looked up in grids and the counts go on from here.
        guard ([old.count, old.evening] + old.healed.map(\.talks)).allSatisfy({ (0..<1_000_000_000).contains($0) }),
              (old.healed.map(\.at) + old.waiting.flatMap { [$0.spot.at, $0.spot.lane, $0.spot.beside ?? $0.spot.at] }).allSatisfy(Terrain.holds),
              old.waiting.allSatisfy({ abs($0.spot.heading) < 1000 }) else { return nil }
        self = old
    }
    var text: String? { (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } }

    /// The next few who may come, the oldest first.
    mutating func coming() -> [Int] {
        while pending.count < 5 {
            if !waiting.contains(where: { $0.n == next }), !healed.contains(where: { $0.n == next }) { pending.append(next) }
            next += 1
        }
        return pending
    }
    mutating func place(_ n: Int, _ spot: MercySpot) {
        pending.removeAll { $0 == n }
        waiting.append(Waiting(n: n, spot: spot))
    }
    /// He was not met. He waits somewhere else another time, after the others: not the same one again in the next town.
    mutating func release(_ n: Int) {
        waiting.removeAll { $0.n == n }
        pending.append(n)
    }
    mutating func heal(_ n: Int, at p: Vec2) {
        waiting.removeAll { $0.n == n }
        healed.append(Healed(n: n, at: p))
        if healed.count > Self.most { healed.removeFirst(healed.count - Self.most) }
        count += 1
    }
    subscript(waiting n: Int) -> Waiting? { waiting.first { $0.n == n } }
    mutating func change(_ n: Int, _ how: (inout Waiting) -> Void) { if let i = waiting.firstIndex(where: { $0.n == n }) { how(&waiting[i]) } }
}

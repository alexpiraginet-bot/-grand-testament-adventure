// Which walls are held, and for how long the phone has to do without those for later.
import Foundation

/// The walls that are ready, whatever a mesh is. What he sees leaves only when what takes its place is there.
public struct HouseWalls<Mesh> {
    public typealias Need = HouseSectors.Need
    private var held: [Need: (mesh: Mesh, used: Int)] = [:]
    private var wanted = Set<Need>(), limit = 0, turn = 0

    public init() {}

    public subscript(_ need: Need) -> Mesh? { held[need]?.mesh }
    public var needs: [Need] { held.keys.sorted { ($0.block, $0.detail.rawValue) < ($1.block, $1.detail.rawValue) } }

    /// The list of `HouseSectors.update`. Gives back what goes.
    public mutating func want(_ needs: [Need], limit: Int) -> [Mesh] {
        (wanted, self.limit) = (Set(needs), limit)
        turn += 1
        for n in needs { held[n]?.used = turn }
        return prune()
    }

    /// A mesh is ready. Nil if there was no memory for it: then the walls stay as they were. Gives back what goes.
    public mutating func add(_ mesh: Mesh?, for need: Need) -> [Mesh] {
        guard let mesh else { return [] }
        let old = held.updateValue((mesh, turn), forKey: need)
        return [old?.mesh].compactMap { $0 } + prune()
    }

    /// What stands in a block that is to be seen at `level`: the other walls while these are in the making, and nil if there are none yet.
    public func shown(_ block: Int, _ level: HouseDetail) -> Mesh? {
        let first: HouseDetail = level == .fine ? .fine : .plain
        return self[.init(block: block, detail: first)] ?? self[.init(block: block, detail: Self.other(first))]
    }

    private static func other(_ d: HouseDetail) -> HouseDetail { d == .fine ? .plain : .fine }

    /// Those that he left longest ago go first.
    private mutating func prune() -> [Mesh] {
        guard held.count > limit else { return [] }
        let idle = held.filter { n, _ in
            let next = Need(block: n.block, detail: Self.other(n.detail))
            return !wanted.contains(n) && !(wanted.contains(next) && held[next] == nil)
        }
        let order = idle.sorted { ($0.value.used, $0.key.block, $0.key.detail.rawValue) < ($1.value.used, $1.key.block, $1.key.detail.rawValue) }
        return order.prefix(held.count - limit).compactMap { held.removeValue(forKey: $0.key)?.mesh }
    }
}

/// How many walls may be held for later. iOS says that memory is short and never that it no longer is, so the room comes back after a calm time.
public struct WallRoom: Sendable {
    public private(set) var limit: Int
    private let full: Int
    /// Seconds without a warning, how many of them it takes, and the megabytes that have to be free besides.
    private var calm = Double.infinity, patience = 30.0
    public static let least = 200

    public init(_ full: Int) { (self.full, limit) = (full, full) }

    /// iOS closes the game if this does not help.
    public mutating func warned() {
        // Where the walls themselves brought the warning back, the next try waits longer.
        if limit > 0 { patience = calm < 120 ? min(480, patience * 2) : 30 }
        (limit, calm) = (0, 0)
    }

    /// Once per frame. `free` is nil where the system does not tell. True when the room is given back.
    public mutating func passed(_ dt: Double, free: () -> Int?) -> Bool {
        let was = calm
        calm += dt
        guard limit < full, calm >= patience, Int(calm) > Int(was), free() ?? .max >= Self.least else { return false }
        (limit, calm) = (full, 0)
        return true
    }
}

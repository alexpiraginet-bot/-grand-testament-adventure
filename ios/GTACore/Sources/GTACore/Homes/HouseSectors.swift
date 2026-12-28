// Which houses stand around him, and how much of each one is drawn.
import Foundation

/// Blocks of up to five houses. From near to far: every stone, the straight walls, the outline.
public final class HouseSectors {
    public struct Block: Sendable {
        public let homes: [Dwelling]
        /// Rectangle of the centres of its houses, from which the distance is measured.
        public let area: (minX: Double, minZ: Double, maxX: Double, maxZ: Double)
        public fileprivate(set) var distance = Double.infinity
        /// Nothing beyond the reach.
        public fileprivate(set) var detail: HouseDetail?
    }
    /// A mesh to have: a block at one level of detail.
    public struct Need: Hashable, Sendable {
        public let block: Int, detail: HouseDetail
        public init(block: Int, detail: HouseDetail) { (self.block, self.detail) = (block, detail) }
    }

    public private(set) var blocks: [Block] = []
    /// How many meshes with walls to keep in memory. With 0 there are only those that are drawn. A new limit counts at the next `update`.
    public var limit: Int { didSet { last = Vec2(.infinity, .infinity) } }
    /// Where the stones end, where the walls end and where the outlines end.
    public let fine, plain, reach: Double
    private var last = Vec2(.infinity, .infinity)

    public init(_ homes: [Dwelling], mobile: Bool) {
        (fine, plain, reach, limit) = mobile ? (24, 84, 520, 56) : (36, 130, 900, 90)
        var order: [Int] = [], bins: [Int: [Dwelling]] = [:]
        for h in homes {
            let id = Int((h.plan.x / 29).rounded(.down)) * 65536 + Int((h.plan.z / 29).rounded(.down))
            if bins[id] == nil { order.append(id) }
            bins[id, default: []].append(h)
        }
        func split(_ list: [Dwelling]) {
            let xs = list.map(\.plan.x), zs = list.map(\.plan.z), area = (minX: xs.min()!, minZ: zs.min()!, maxX: xs.max()!, maxZ: zs.max()!)
            if list.count <= 5 { return blocks.append(Block(homes: list, area: area)) }
            let axis: KeyPath<Dwelling, Double> = area.maxX - area.minX > area.maxZ - area.minZ ? \.plan.x : \.plan.z
            let sorted = list.sorted { ($0[keyPath: axis], $0.id) < ($1[keyPath: axis], $1.id) }, half = (list.count + 1) / 2
            split(Array(sorted[..<half]))
            split(Array(sorted[half...]))
        }
        for id in order { split(bins[id]!) }
    }

    /// Call it every frame. The meshes with walls to have, those that are seen now first and then those he may reach soon, each the
    /// nearest first. Forget the others when there are more than `limit`. Nil while he has not moved two metres.
    public func update(_ p: Vec2) -> [Need]? {
        if (last.x - p.x) * (last.x - p.x) + (last.z - p.z) * (last.z - p.z) <= 2.1 * 2.1 { return nil }
        last = p
        var now: [(Double, Need)] = [], soon: [(Double, Need)] = []
        for i in blocks.indices {
            let a = blocks[i].area, dx = max(a.minX - p.x, 0, p.x - a.maxX), dz = max(a.minZ - p.z, 0, p.z - a.maxZ), d = (dx * dx + dz * dz).squareRoot()
            // Whoever is inside a level leaves it a little later than one enters.
            func within(_ edge: Double, _ level: HouseDetail) -> Bool { d < edge + (blocks[i].detail.map { $0.rawValue <= level.rawValue } ?? false ? 4 : 0) }
            blocks[i].distance = d
            blocks[i].detail = within(fine, .fine) ? .fine : within(plain, .plain) ? .plain : d < reach ? .far : nil
            if let level = blocks[i].detail, level != .far { now.append((d, Need(block: i, detail: level))) }
            if blocks[i].detail != .fine && d < fine + 16 { soon.append((d, Need(block: i, detail: .fine))) }
            if blocks[i].detail == .fine || blocks[i].detail == .far && d < plain + 24 { soon.append((d, Need(block: i, detail: .plain))) }
        }
        func close(_ list: [(Double, Need)]) -> [Need] { list.sorted { ($0.0, $0.1.block) < ($1.0, $1.1.block) }.map(\.1) }
        return close(now) + close(soon).prefix(max(0, limit - now.count))
    }
}

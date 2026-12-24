// Port of src/physics/land.ts: the ground, the walls and the piers around what is moving, and nothing else.
import CJolt
import Foundation

/// The upright box around a thing, along its longest board. It works for a basket lying upside down.
func footprint(_ o: LooseObject) -> Obstacle {
    let q = o.rotation, h = o.half
    let x = q.x, y = q.y, z = q.z, w = q.w
    let xx = 1 - 2 * (y * y + z * z), xz = 2 * (x * z - y * w), xy = 2 * (x * y + z * w)
    let yx = 2 * (x * y - z * w), yz = 2 * (y * z + x * w), yy = 1 - 2 * (x * x + z * z)
    let zx = 2 * (x * z + y * w), zz = 1 - 2 * (x * x + y * y), zy = 2 * (y * z - x * w)
    let rot = xx * xx + xz * xz > 0.01 ? atan2(-xz, xx) : atan2(zx, zz)
    let a = cos(rot), b = sin(rot)
    func radius(_ u: Double, _ v: Double, _ k: Double) -> Double { abs(u) * h.x + abs(v) * h.y + abs(k) * h.z }
    let hy = radius(xy, yy, zy)
    return Obstacle(x: o.position.x, z: o.position.z,
                    hx: radius(a * xx - b * xz, a * yx - b * yz, a * zx - b * zz),
                    hz: radius(b * xx + a * xz, b * yx + a * yz, b * zx + a * zz),
                    rot: rot, bottom: o.position.y - hy, top: o.position.y + hy)
}

final class ObjectGround {
    private struct Wall { let source: Obstacle; let body: cj_body; let y: Double; var x, z, rot: Double }
    private struct Tile: Equatable { let i, j: Int }

    private let world: SolidWorld
    private let land: ObjectLand
    /// Lists, not dictionaries: the order in which bodies are created is part of the result.
    private var walls: [Wall] = []
    private var tiles: [(at: Tile, body: cj_body)] = []
    private var deck: [Obstacle] = []
    private var last: [Vec2] = []
    private static let reach = 5.0

    var wallCount: Int { walls.count }
    var tileCount: Int { tiles.count }

    init(world: SolidWorld, land: ObjectLand, piers: [ObjectPier]) {
        self.world = world
        self.land = land
        // The ramp in nine stairs of half a metre, then the level boards.
        for p in piers {
            for n in 0...9 {
                let length = n == 9 ? p.length - 4.5 : 0.5
                let z = p.z + Double(n) * 0.5 + length / 2
                let top = p.base + min(1, (z - p.z) / 4.5) * (p.top - p.base)
                deck.append(Obstacle(x: p.x, z: z, hx: p.half, hz: length / 2, rot: 0, bottom: top - (n == 9 ? 0.23 : 2), top: top))
            }
        }
    }

    func update(_ current: [LooseObject], ownBoxes: Set<ObjectIdentifier>) {
        let moving = current.filter { !$0.settled && !$0.anchored && !$0.carried }
        if moving.isEmpty { return }
        if moving.contains(where: { o in !last.contains { squared($0, o.ground) < 2.25 } }) {
            refresh(moving.map(\.ground), ownBoxes)
        }
        for k in walls.indices {
            let o = walls[k].source
            if walls[k].x == o.x && walls[k].z == o.z && walls[k].rot == o.rot { continue }
            world.moveSolid(walls[k].body, to: Point3(x: o.x, y: walls[k].y, z: o.z), Rotation3(yaw: o.rot))
            walls[k].x = o.x; walls[k].z = o.z; walls[k].rot = o.rot
        }
    }

    private func refresh(_ spots: [Vec2], _ ownBoxes: Set<ObjectIdentifier>) {
        last = spots
        var needed: [Obstacle] = [], seen = Set<ObjectIdentifier>()
        var wanted: [Tile] = []
        let d = land.groundLattice, r = Self.reach
        for at in spots {
            for o in land.surfaces(near: at, within: r) where !ownBoxes.contains(ObjectIdentifier(o)) {
                if seen.insert(ObjectIdentifier(o)).inserted { needed.append(o) }
            }
            for o in deck where abs(o.x - at.x) < o.hx + r && abs(o.z - at.z) < o.hz + r {
                if seen.insert(ObjectIdentifier(o)).inserted { needed.append(o) }
            }
            for j in Int(floor((at.z - r) / d))...Int(floor((at.z + r) / d)) {
                for i in Int(floor((at.x - r) / d))...Int(floor((at.x + r) / d)) where !wanted.contains(Tile(i: i, j: j)) {
                    wanted.append(Tile(i: i, j: j))
                }
            }
        }
        for t in tiles where !wanted.contains(t.at) { world.remove(t.body) }
        tiles.removeAll { !wanted.contains($0.at) }
        for w in walls where !seen.contains(ObjectIdentifier(w.source)) { world.remove(w.body) }
        walls.removeAll { !seen.contains(ObjectIdentifier($0.source)) }
        for t in wanted where !tiles.contains(where: { $0.at == t }) {
            let x = Double(t.i) * d, z = Double(t.j) * d
            let heights = [land.ground(x, z), land.ground(x + d, z), land.ground(x, z + d), land.ground(x + d, z + d)]
            tiles.append((t, world.addTile(x: x, z: z, side: d, heights: heights, friction: 0.72, bounce: 0.09)))
        }
        let known = Set(walls.map { ObjectIdentifier($0.source) })
        for o in needed where !known.contains(ObjectIdentifier(o)) { raise(o) }
    }

    private func raise(_ o: Obstacle) {
        let bottom = o.bottom.isFinite ? o.bottom : land.ground(o.x, o.z) - 1
        let top = o.top.isFinite ? o.top : bottom + 3
        guard top > bottom, o.hx > 0, o.hz > 0 else { return }
        let body = world.addBox(o, bottom: bottom, top: top, friction: 0.57, bounce: 0.25)
        walls.append(Wall(source: o, body: body, y: (top + bottom) / 2, x: o.x, z: o.z, rot: o.rot))
    }

    /// The rectangle that stops the hero follows the thing, and is gone while he carries it and until he is clear of it.
    func track(_ o: LooseObject) {
        guard let box = o.box else { return }
        let next = o.carried || o.isBroken || o.clearingHero ? Obstacle(x: box.x, z: box.z, hx: 0, hz: 0, rot: box.rot, bottom: -100, top: -100) : footprint(o)
        land.replaceObstacle(box, with: next)
    }
}

extension ObjectLand {
    /// How far a thing in the hands may go before a wall. The start is the chest of the hero.
    func clip(_ start: Point3, _ goal: Point3, _ o: LooseObject) -> Point3 {
        var weight = 1.0
        let r = min(0.31, o.half.x)
        for box in surfaces(near: Vec2(x: start.x, z: start.z), within: 2) {
            if box === o.box || box.hx == 0 || box.top <= min(start.y, goal.y) - o.half.y { continue }
            let at = impact(start, goal, box, r)
            if at < weight { weight = max(0, at - 0.016) }
        }
        if weight >= 1 { return goal }
        return Point3(x: mix(start.x, goal.x, weight), y: mix(start.y, goal.y, weight), z: mix(start.z, goal.z, weight))
    }
}

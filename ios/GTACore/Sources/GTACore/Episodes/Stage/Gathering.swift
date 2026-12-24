// People who move as a group: they stand around somebody, follow him, wait in a line or open a way. Each keeps a place of his own
// in the group, so that a crowd is neither a grid nor a knot.
import Foundation

public final class Gathering {
    enum Order {
        case free
        /// Around a place, facing it. `open` is the heading where nobody stands, for the camera and for who comes.
        case around(Vec2, radius: Double, open: Double?)
        /// Behind the hero or behind somebody, at a small distance.
        case following(StagedPerson?)
        /// One behind the other along a line.
        case line([Vec2])
    }
    public private(set) var members: [StagedPerson]
    private let ground: StageGround
    /// Where others of the scene stand or are going to, whose places the group leaves free.
    private let taken: () -> [Vec2]
    private(set) var order = Order.free
    private var slots: [ObjectIdentifier: Vec2] = [:]
    /// The way of who is followed.
    private var trail = HeroTrail()
    /// Someone passes between these two places, and the way stays free.
    public private(set) var lane: (from: Vec2, to: Vec2, width: Double)?
    private var checked = 0.0
    public var pace = 1.35
    /// They look at the one in the middle, or at him whom they follow.
    public var watches: StageAim? = .hero

    init(_ people: [StagedPerson], _ ground: StageGround, taken: @escaping () -> [Vec2] = { [] }) {
        (members, self.ground, self.taken) = (people, ground, taken)
        for p in people { p.gathering?.remove(p); p.gathering = self }
    }
    public func add(_ p: StagedPerson) {
        if members.contains(where: { $0 === p }) { return }
        p.gathering?.remove(p)
        p.gathering = self
        members.append(p)
        if case .around(let c, let r, let o) = order { gather(around: c, radius: r, open: o) }
    }
    public func remove(_ p: StagedPerson) {
        members.removeAll { $0 === p }
        slots[ObjectIdentifier(p)] = nil
        if p.gathering === self { p.gathering = nil }
    }

    /// Everybody comes and stands around the place, the nearest at `radius`, in as many rows as there is room for.
    public func gather(around c: Vec2, radius: Double = 1.7, open: Double? = nil) {
        order = .around(c, radius: radius, open: open)
        var free = ring(c, radius, open)
        slots = [:]
        // Who is nearest takes the nearest place, so nobody crosses the circle.
        for p in members.sorted(by: { distance($0.pos, c) < distance($1.pos, c) }) {
            guard let i = free.indices.min(by: { distance(free[$0], p.pos) + 0.35 * distance(free[$0], c) < distance(free[$1], p.pos) + 0.35 * distance(free[$1], c) }) else { break }
            slots[ObjectIdentifier(p)] = free.remove(at: i)
        }
        send()
    }
    private func ring(_ c: Vec2, _ radius: Double, _ open: Double?) -> [Vec2] {
        var out: [Vec2] = [], r = radius, row = 0
        let others = taken()
        while out.count < members.count && row < 9 {
            let n = max(5, Int(2 * .pi * r / 0.86)), shift = Double(row % 2) * 0.5 + 0.13 * Double(row)
            for i in 0..<n {
                let a = (Double(i) + shift) / Double(n) * 2 * .pi, wobble = sin(Double(i * 7 + row * 13) * 1.7)
                if let open, abs(turnBetween(open, a)) < 0.62 { continue }
                let q = Vec2(c.x + sin(a + wobble * 0.06) * (r + wobble * 0.14), c.z - cos(a + wobble * 0.06) * (r + wobble * 0.14))
                if others.contains(where: { squared($0, q) < 0.42 }) { continue }
                if ground.isFree(q), abs(ground.floor(q.x, q.z) - ground.floor(c.x, c.z)) < 1.2, ground.mesh.clearLine?(c, q) != false { out.append(q) }
            }
            r += 0.82
            row += 1
        }
        return out
    }

    /// Everybody is in his place already, for a scene that begins or comes back.
    public func settle() {
        for p in members {
            guard let slot = slots[ObjectIdentifier(p)] else { continue }
            p.place(at: outOfTheWay(slot), y: ground.floor(slot.x, slot.z))
            if case .around(let c, _, _) = order { p.heading = heading(from: p.pos, to: c) }
        }
    }

    /// They walk behind the hero, or behind `leader`.
    public func follow(_ leader: StagedPerson? = nil) {
        order = .following(leader)
        trail.clear()
        checked = 0
    }
    /// One behind the other from the first place on.
    public func line(_ places: [Vec2]) {
        order = .line(places)
        slots = [:]
        for (p, at) in zip(members, places) { slots[ObjectIdentifier(p)] = at }
        send()
    }
    /// Everybody stays where he is, and the group gives no more orders.
    public func rest() { order = .free; for p in members { p.stop() } }

    /// Those between the two places step aside until `close`.
    public func part(from a: Vec2, to b: Vec2, width: Double = 1.5) { lane = (a, b, width); send() }
    public func close() { lane = nil; send() }

    /// Everybody stands where he was sent.
    public var isThere: Bool { members.allSatisfy { p in !p.isGoing && (slots[ObjectIdentifier(p)].map { distance($0, p.pos) < 1.1 } ?? true) } }
    /// How many are within `d` metres of a place.
    public func count(within d: Double, of p: Vec2) -> Int { members.filter { distance($0.pos, p) < d }.count }

    private func outOfTheWay(_ p: Vec2) -> Vec2 {
        guard let lane else { return p }
        let dx = lane.to.x - lane.from.x, dz = lane.to.z - lane.from.z, l = max(0.01, hypot(dx, dz))
        let u = ((p.x - lane.from.x) * dx + (p.z - lane.from.z) * dz) / (l * l), side = (p.x - lane.from.x) * -dz / l + (p.z - lane.from.z) * dx / l
        guard u > -0.6 / l, u < 1 + 0.6 / l, abs(side) < lane.width / 2 + 0.3 else { return p }
        for way in [side >= 0 ? 1.0 : -1.0, side >= 0 ? -1.0 : 1.0] {
            let k = way * (lane.width / 2 + 0.36) - side, q = Vec2(p.x - dz / l * k, p.z + dx / l * k)
            if ground.isFree(q) { return q }
        }
        return p
    }

    private func send() {
        for p in members {
            guard let slot = slots[ObjectIdentifier(p)] else { continue }
            let at = outOfTheWay(slot)
            if distance(p.pos, at) > 0.45 { p.go(to: at, pace: pace, within: 0.3) } else { p.stop() }
            if case .around(let c, _, _) = order { p.faces = .place(Point3(c, y: ground.floor(c.x, c.z))) }
        }
    }

    /// Whoever stopped on the way, behind somebody in a door, tries again. Those who sit already stay down.
    public func urge() {
        for p in members where p.isUp && !p.isGoing && !p.posture.isLow {
            if let slot = slots[ObjectIdentifier(p)], distance(p.pos, slot) > 0.6 { p.go(to: outOfTheWay(slot), pace: pace, within: 0.3) }
        }
    }

    func update(_ dt: Double, hero: Vec2) {
        if let watches { for p in members where p.watches == .nobody { p.watches = watches } }
        guard case .following(let leader) = order else { return }
        let at = leader?.pos ?? hero
        trail.note(at)
        checked -= dt
        if checked > 0 { return }
        checked = 0.45
        for (i, p) in members.enumerated() {
            // Two or three beside each other, and nobody exactly behind another.
            let row = Double(i / 3), side = Double(i % 3) - 1, back = 1.7 + row * 1.05 + 0.3 * abs(sin(Double(i) * 2.3))
            guard let (q, way) = trail.behind(back) ?? (distance(p.pos, at) > back + 1.5 ? (at, Vec2(0, 0)) : nil) else { continue }
            let off = side * (0.82 + 0.12 * sin(Double(i) * 5.1)), slot = Vec2(q.x - way.z * off, q.z + way.x * off)
            let place = ground.isFree(slot) && ground.mesh.clearLine?(q, slot) != false ? slot : q
            let left = distance(p.pos, place)
            if left > 0.9 { p.go(to: place, pace: left > 6 ? 2.6 : left > 2.6 ? 1.75 : pace, within: 0.45) }
            p.faces = leader.map { .person($0) } ?? .hero
        }
    }
}

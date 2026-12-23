// Fired clay breaks when it hits something hard enough: a jar that falls from a counter, that is thrown, or that rolls into a wall.
// Its pieces fall and stay a while, and the potter brings another when nobody is looking.
import Foundation

extension ObjectKind {
    /// Speed of the blow that breaks it, in m/s.
    var brittle: Double? {
        switch self {
        case .jar, .pitcher: return 3.5
        case .amphora: return 1.9
        default: return nil
        }
    }
}

public struct ObjectBreak: Equatable, Sendable {
    public let index: Int
    public let kind: ObjectKind
    public let place: Point3
    public let speed: Double
}

final class ObjectBreaks {
    let field: DebrisField
    var notify: ((ObjectBreak) -> Void)?
    private var before: [(thing: LooseObject, v: Point3, w: Point3)] = []
    private var gone: [(thing: LooseObject, age: Double)] = []
    static let life = 75.0, refill = 110.0, unseen = 30.0

    init(_ land: ObjectLand, deck: ((Double, Double) -> Double?)? = nil) {
        weak let land = land
        // A piece is small: past the edge of a table there is only the ground. The boards of a pier are not among the solids.
        func floor(_ x: Double, _ z: Double, _ y: Double) -> Double {
            guard let land else { return 0 }
            var top = land.ground(x, z)
            if let boards = deck?(x, z), boards <= y + 0.03 { top = max(top, boards) }
            for b in land.surfaces(near: Vec2(x, z), within: 0.03) where b.hx > 0 && b.top.isFinite && b.top > top && b.top <= y + 0.03 {
                if contact(x, z, b, 0.02) != nil { top = b.top }
            }
            return top
        }
        field = DebrisField(most: 5, cleanup: Self.life, floor: floor) { x, z, r, y in
            guard let land else { return true }
            return !land.surfaces(near: Vec2(x, z), within: r).contains { b in
                b.hx > 0 && b.top > y + 0.12 && b.bottom < y + 0.1 && contact(x, z, b, r) != nil
            }
        }
    }

    func forget() { field.clear(); before = []; gone = [] }

    /// Just before the engine moves everything.
    func watch(_ all: ObjectPhysics) {
        before.removeAll(keepingCapacity: true)
        for o in all.current where !o.settled && !o.carried && o.kind.brittle != nil {
            let s = all.world.state(o.body!)
            before.append((o, s.velocity, s.spin))
        }
    }

    /// Just after: what changed its way at once was hit.
    func judge(_ all: ObjectPhysics) {
        for (o, v, w) in before {
            let s = all.world.state(o.body!), dv = Point3(x: s.velocity.x - v.x, y: s.velocity.y - v.y, z: s.velocity.z - v.z)
            let dw = Point3(x: s.spin.x - w.x, y: s.spin.y - w.y, z: s.spin.z - w.z)
            let blow = (dv.x * dv.x + dv.y * dv.y + dv.z * dv.z).squareRoot() / (1 + o.kind.goods.bounce)
            // A tall one that falls over strikes with its neck.
            let speed = blow + 0.9 * o.half.y * (dw.x * dw.x + dw.y * dw.y + dw.z * dw.z).squareRoot()
            if let most = o.kind.brittle, speed > most { shatter(o, v, speed, all) }
        }
    }

    private func shatter(_ o: LooseObject, _ v: Point3, _ speed: Double, _ all: ObjectPhysics) {
        let scale = 2 * o.half.y / Clay.height, at = o.body.map { all.world.state($0) }
        let p = at?.position ?? o.position, turn = at?.rotation ?? o.rotation
        (o.position, o.rotation) = (p, turn)
        // First it leaves the way, or its pieces would stand on it.
        all.takeAway(o)
        field.split(.jar, id: o.index, from: Point3(x: p.x, y: p.y - o.half.y, z: p.z), yaw: o.placement.angle, velocity: Vec2(v.x, v.z), speed: speed,
                    scale: scale, spill: o.kind == .amphora ? 1.7 : 0) { shape in
            let d = turn.turning(Point3(x: shape.x * scale, y: shape.y * scale - o.half.y, z: shape.z * scale))
            return Point3(x: d.x, y: d.y + o.half.y, z: d.z)
        }
        gone.append((o, 0))
        notify?(ObjectBreak(index: o.index, kind: o.kind, place: p, speed: speed))
    }

    func step(_ dt: Double) { if !field.breaks.isEmpty { field.step(dt) } }

    /// The potter comes with the new day.
    func hurry() { for i in gone.indices { gone[i].age = Self.refill } }

    /// Once a frame.
    func renew(_ dt: Double, hero: Vec2, _ all: ObjectPhysics) {
        if gone.isEmpty { return }
        for i in gone.indices { gone[i].age += dt }
        gone.removeAll { g in
            let home = g.thing.placement.center
            guard g.age > Self.refill, squaredDistance(hero, Vec2(home.x, home.z)) > Self.unseen * Self.unseen else { return false }
            all.bringBack(g.thing)
            return true
        }
    }
}

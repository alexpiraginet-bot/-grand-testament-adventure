// The four are not people of a scene: they have bodies of their own and follow him everywhere. A scene can still send one of
// them somewhere, let him wait there, or seat him in a boat.
import Foundation

/// Something that one of the four does instead of following.
public final class Errand {
    public enum Order {
        /// Walks there along the streets and stays.
        case walk(to: Vec2, pace: Double, facing: Double?)
        /// Something else moves him, such as a boat: his place on it and where he looks.
        case held(() -> (at: Point3, heading: Double))
    }
    public let order: Order
    /// On a bench of the boat, or what his hands do there.
    public var seat: HeroMotion.Seat?
    public var gesture: HandGesture?
    /// On one knee, a hand on somebody, in prayer.
    public var care: CareHold?
    /// Metres a second of his own steps, while something else moves him.
    public var pace = 0.0
    /// He is in the boat: no mission that ends sends him over the water, and only the boat lets him go.
    var isAboard = false
    public internal(set) var isThere = false
    /// He waits on the way.
    public var isHalted = false
    var path: [Vec2] = [], next = 0, search: FootpathSearch?, isLost = false
    /// How long he has stood where his way ends short of the place, and after how long he looks for another one.
    var idle = 0.0, patience = 1.0
    init(_ order: Order) { self.order = order }
}

/// Somebody who can be sent: a person of the scene or one of the four.
protocol Performer: AnyObject {
    var pos: Vec2 { get }
    func send(to p: Vec2, pace: Double, facing: Double?)
    /// Stands still and turns to him.
    func wait(for hero: Vec2)
    func carryOn()
    var hasArrived: Bool { get }
    /// Nothing holds him any more.
    func dismiss()
}

extension StagedPerson: Performer {
    func send(to p: Vec2, pace: Double, facing: Double?) { faces = .nobody; go(to: p, pace: pace, facing: facing) }
    func wait(for hero: Vec2) { if !isHalted { isHalted = true; watches = .hero } }
    func carryOn() { if isHalted { isHalted = false; watches = .nobody } }
    var hasArrived: Bool { !isGoing && !isStuck }
    func dismiss() { isHalted = false }
}

final class DisciplePerformer: Performer {
    let disciple: Disciple
    init(_ d: Disciple) { disciple = d }
    var pos: Vec2 { disciple.pos }
    func send(to p: Vec2, pace: Double, facing: Double?) { disciple.errand = Errand(.walk(to: p, pace: pace, facing: facing)) }
    func wait(for hero: Vec2) { disciple.errand?.isHalted = true }
    func carryOn() { disciple.errand?.isHalted = false }
    var hasArrived: Bool { disciple.errand?.isThere == true }
    func dismiss() { disciple.errand = nil }
}

extension Calling {
    /// One frame of an errand.
    func obey(_ d: Disciple, _ errand: Errand, _ hero: Hero, _ dt: Double) {
        d.air.land = max(0, d.air.land - dt * 3.4)
        switch errand.order {
        case .held(let place):
            let p = place(), v = Vec2(sin(p.heading) * errand.pace, -cos(p.heading) * errand.pace)
            (d.pos, d.y, d.heading, d.velocity, errand.isThere) = (Vec2(p.at.x, p.at.z), p.at.y, p.heading, v, true)
        case .walk(let goal, let pace, let facing):
            var want = Vec2(0, 0)
            let left = distance(d.pos, goal)
            if errand.isHalted {
                d.turn(to: GTACore.heading(from: d.pos, to: hero.pos), rate: 3, dt)
            } else if left < 0.3 || errand.isThere && left < 0.9 {
                errand.isThere = true
                d.turn(to: facing ?? GTACore.heading(from: d.pos, to: hero.pos), rate: 3, dt)
            } else {
                errand.isThere = false
                // The way was found while a door was still shut: he looks again, each time after a longer wait.
                if errand.isLost || errand.path.last.map({ distance($0, goal) > 0.9 && distance($0, d.pos) < 0.9 }) == true { errand.idle += dt }
                if errand.idle > errand.patience {
                    (errand.path, errand.next, errand.search, errand.isLost) = ([], 0, nil, false)
                    (errand.idle, errand.patience) = (0, min(16, errand.patience * 2))
                }
                if errand.path.isEmpty, let mesh { look(errand, mesh, d.pos, goal) }
                if errand.next < errand.path.count {
                    while errand.next < errand.path.count - 1, distance(d.pos, errand.path[errand.next]) < 0.5 { errand.next += 1 }
                    let aim = errand.path[errand.next], gap = max(0.01, distance(d.pos, aim)), v = min(pace, 0.35 + left * 1.8)
                    want = Vec2((aim.x - d.pos.x) / gap * v, (aim.z - d.pos.z) / gap * v)
                }
            }
            for p in [hero.pos] + friends.filter({ $0 !== d }).map(\.pos) + ground.others(d.pos) {
                let ax = d.pos.x - p.x, az = d.pos.z - p.z, l = max(0.05, hypot(ax, az))
                if l < 0.74 { let k = 1.6 * (1 - l / 0.74) / l; want = Vec2(want.x + ax * k - az * k * 0.5, want.z + az * k + ax * k * 0.5) }
            }
            if hypot(want.x, want.z) < 0.14 { want = Vec2(0, 0) }
            d.steer(want, grip: 7, dt)
            step(d, dt)
        }
        d.crumb = trail.last
    }

    private func look(_ e: Errand, _ mesh: WalkMesh, _ from: Vec2, _ goal: Vec2) {
        if e.isLost { return }
        if mesh.canWalk(from, goal) { (e.path, e.next) = ([from, goal], 1); return }
        let s = e.search ?? FootpathSearch(mesh, from: from, to: goal)
        e.search = s
        for _ in 0..<12 where s.result == nil { s.advance() }
        guard let found = s.result else { return }
        e.search = nil
        if found.points.count > 1 { (e.path, e.next) = (found.points, 1) } else { e.isLost = true }
    }
}

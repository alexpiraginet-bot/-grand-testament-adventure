// Port of the people half of src/physics/capsules.ts. A thrown basket stops at a person. Nothing ever pushes a person.
import CJolt
import Foundation

public final class ObjectPeople {
    private struct Actor {
        let id: String
        let tag: Int
        let body: cj_body
        var from, to: Point3
        var frame: Int
        var moving = false
    }

    public static let range = 16.0
    public private(set) var stops = 0
    /// Who last stopped something, and what.
    public private(set) var last: (id: String, object: Int)?
    private let world: SolidWorld
    private var actors: [Actor] = []
    private var center = Vec2(0, 0)
    private var frame = 0, tags = 0

    init(_ world: SolidWorld) { self.world = world }
    public var count: Int { actors.count }

    /// Once a frame before `ObjectPhysics.advance`: `begin`, `add` for everybody, `end`. Who is not added again is gone.
    public func begin(around p: Vec2) {
        center = p
        frame += 1
        for i in actors.indices { actors[i].moving = false; actors[i].from = actors[i].to }
    }

    public func add(_ id: String, at p: Vec2, ground: Double, radius: Double = 0.32, height: Double = 1.73) {
        guard radius > 0, height > 0, (p.x + ground + p.z).isFinite, squaredDistance(center, p) <= Self.range * Self.range else { return }
        let goal = Point3(p, y: ground + height / 2)
        guard let i = actors.firstIndex(where: { $0.id == id }) else {
            tags += 1
            let body = world.addPerson(hero: false, radius: radius, height: height, at: goal, tag: tags)
            actors.append(Actor(id: id, tag: tags, body: body, from: goal, to: goal, frame: frame))
            return
        }
        actors[i].frame = frame
        let a = actors[i].to
        let d = squaredDistance(Vec2(x: a.x, z: a.z), p) + (a.y - goal.y) * (a.y - goal.y)
        if d < 1e-9 { return }
        actors[i].to = goal
        if d > 1.44 {
            // Somebody who appears elsewhere did not cross the town.
            actors[i].from = goal
            world.teleport(actors[i].body, to: goal)
        } else {
            actors[i].from = a
            actors[i].moving = true
        }
    }

    public func end() {
        for a in actors where a.frame != frame { world.remove(a.body) }
        actors.removeAll { $0.frame != frame }
    }

    func idle() { for a in actors where a.moving { world.teleport(a.body, to: a.to) } }

    func step(_ u: Double, _ dt: Double) {
        for a in actors {
            let p = Point3(x: mix(a.from.x, a.to.x, u), y: mix(a.from.y, a.to.y, u), z: mix(a.from.z, a.to.z, u))
            world.movePerson(a.body, to: p, dt)
        }
    }

    func stop(_ items: [LooseObject], _ world: SolidWorld) {
        if actors.isEmpty { return }
        for touch in world.touches() {
            let o = items[touch.object]
            guard !o.carried, !o.settled, let body = o.body, let who = actors.first(where: { $0.tag == touch.person }) else { continue }
            let v = world.state(body).velocity
            if v.x * v.x + v.z * v.z > 0.001 || v.y > 0.05 {
                stops += 1
                last = (who.id, o.index)
            }
            world.setVelocity(body, Point3(x: 0, y: min(v.y, 0), z: 0), Point3(x: 0, y: 0, z: 0))
        }
    }
}

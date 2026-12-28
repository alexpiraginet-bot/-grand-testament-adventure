// The physics engine as the object layer sees it: Double outside, Float inside.
import CJolt
import Foundation

final class SolidWorld {
    struct State {
        var position, velocity, spin: Point3
        var rotation: Rotation3
        var awake: Bool
    }

    private let world: OpaquePointer
    private var shapes: [Point3Key: OpaquePointer] = [:]
    private struct Point3Key: Hashable { let kind: ObjectKind; let x, y, z: Double }
    /// Bodies the objects, the nearby walls and the ground may need together.
    private static let capacity: UInt32 = 4096

    init() {
        guard let w = cj_world_create(Self.capacity, -9.81) else { fatalError("Out of memory for the physics world") }
        world = w
    }

    deinit {
        cj_world_destroy(world)
        for shape in shapes.values { cj_shape_release(shape) }
    }

    static var version: String { String(cString: cj_engine_version()) }
    var bodies: Int { Int(cj_world_bodies(world)) }

    @discardableResult func step(_ dt: Double) -> Bool { cj_world_step(world, Float(dt)) }


    /// One shape for each kind and size. Falls back to a box when the size is degenerate.
    private func shape(_ kind: ObjectKind, _ half: Point3) -> OpaquePointer {
        let key = Point3Key(kind: kind, x: half.x, y: half.y, z: half.z)
        if let known = shapes[key] { return known }
        var made: OpaquePointer?
        if !kind.isBox {
            var points: [cj_vec3] = []
            for ring in kind.rings {
                for i in 0..<12 {
                    let a = Double(i) * .pi / 6
                    points.append(cj_vec3(Point3(x: half.x * ring.radius * cos(a), y: half.y * ring.height, z: half.z * ring.radius * sin(a))))
                }
            }
            made = cj_shape_hull(points, UInt32(points.count))
        }
        guard let shape = made ?? cj_shape_box(cj_vec3(half)) else { fatalError("No shape for \(kind) \(half)") }
        shapes[key] = shape
        return shape
    }

    func addObject(_ kind: ObjectKind, half: Point3, at p: Point3, _ q: Rotation3, tag: Int, fixed: Bool) -> cj_body {
        let g = kind.goods
        if fixed { return cj_add_fixture(world, shape(kind, half), cj_vec3(p), cj_quat(q), Float(g.friction), Float(g.bounce)) }
        let material = cj_material(mass: Float(g.mass), friction: Float(g.friction), restitution: Float(g.bounce),
                                   linear_damping: 0.14, angular_damping: 0.82)
        return cj_add_object(world, shape(kind, half), cj_vec3(p), cj_quat(q), material, UInt32(tag))
    }

    func addBox(_ b: Obstacle, bottom: Double, top: Double, friction: Double, bounce: Double) -> cj_body {
        cj_add_box(world, cj_vec3(Point3(x: b.hx, y: (top - bottom) / 2, z: b.hz)), cj_vec3(Point3(x: b.x, y: (top + bottom) / 2, z: b.z)),
                   cj_quat(Rotation3(yaw: b.rot)), Float(friction), Float(bounce))
    }

    /// The two triangles of the drawn ground, split along the +X/-Z diagonal, in small pieces that lie in the same two planes. Above a triangle of
    /// twelve metres the engine now and then finds the wrong way out for a thing of twenty centimetres that has just touched it: downwards. The thing
    /// was pushed through the ground and fell for ever.
    private static let cells = 8

    func addTile(x: Double, z: Double, side: Double, heights h: [Double], friction: Double, bounce: Double) -> cj_body {
        let n = Self.cells, step = side / Double(n)
        func height(_ i: Int, _ j: Int) -> Double {
            let u = Double(i) / Double(n), w = Double(j) / Double(n)
            return i + j <= n ? h[0] + (h[1] - h[0]) * u + (h[2] - h[0]) * w : h[3] + (h[2] - h[3]) * (1 - u) + (h[1] - h[3]) * (1 - w)
        }
        var points: [cj_vec3] = [], list: [UInt32] = []
        for j in 0...n { for i in 0...n { points.append(cj_vec3(Point3(x: Double(i) * step, y: height(i, j), z: Double(j) * step))) } }
        for j in 0..<n {
            for i in 0..<n {
                let a = UInt32(j * (n + 1) + i), b = a + 1, c = a + UInt32(n + 1), d = c + 1
                list += [a, c, b, c, d, b]
            }
        }
        return cj_add_ground(world, points, UInt32(points.count), list, UInt32(list.count / 3), cj_vec3(Point3(x: x, y: 0, z: z)), Float(friction), Float(bounce))
    }

    func addPerson(hero: Bool, radius: Double, height: Double, at p: Point3, tag: Int) -> cj_body {
        cj_add_person(world, hero ? CJ_HERO : CJ_PERSON, Float(radius), Float(height), cj_vec3(p), UInt32(tag))
    }

    func remove(_ b: cj_body) { cj_remove(world, b) }
    func setEnabled(_ b: cj_body, _ on: Bool) { cj_set_enabled(world, b, on) }
    func loosen(_ b: cj_body) { cj_loosen(world, b) }
    func wake(_ b: cj_body) { cj_wake(world, b) }
    func sleep(_ b: cj_body) { cj_sleep(world, b) }
    func ignoreHero(_ b: cj_body, _ on: Bool) { cj_ignore_hero(world, b, on) }
    func moveSolid(_ b: cj_body, to p: Point3, _ q: Rotation3) { cj_move_solid(world, b, cj_vec3(p), cj_quat(q)) }
    func movePerson(_ b: cj_body, to p: Point3, _ dt: Double) { cj_move_person(world, b, cj_vec3(p), Float(dt)) }
    func teleport(_ b: cj_body, to p: Point3, _ q: Rotation3 = Rotation3()) { cj_teleport(world, b, cj_vec3(p), cj_quat(q)) }
    func setVelocity(_ b: cj_body, _ v: Point3, _ w: Point3) { cj_set_velocity(world, b, cj_vec3(v), cj_vec3(w)) }
    func impulse(_ b: cj_body, _ i: Point3, at p: Point3) { cj_impulse(world, b, cj_vec3(i), cj_vec3(p)) }

    func state(_ b: cj_body) -> State {
        let s = cj_get(world, b)
        return State(position: Point3(s.position), velocity: Point3(s.velocity), spin: Point3(s.spin),
                     rotation: Rotation3(x: Double(s.rotation.x), y: Double(s.rotation.y), z: Double(s.rotation.z), w: Double(s.rotation.w)),
                     awake: s.awake)
    }

    /// Person and object in contact during the last step.
    func touches() -> [(person: Int, object: Int)] {
        let n = cj_touches(world, nil, 0)
        guard n > 0 else { return [] }
        var list = [cj_touch](repeating: cj_touch(), count: Int(n))
        _ = cj_touches(world, &list, n)
        return list.map { (Int($0.person), Int($0.object)) }
    }
}

extension cj_vec3 { init(_ p: Point3) { self.init(x: Float(p.x), y: Float(p.y), z: Float(p.z)) } }
extension cj_quat { init(_ q: Rotation3) { self.init(x: Float(q.x), y: Float(q.y), z: Float(q.z), w: Float(q.w)) } }
extension Point3 { init(_ v: cj_vec3) { self.init(x: Double(v.x), y: Double(v.y), z: Double(v.z)) } }

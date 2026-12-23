// Where the donkey can go with a rider: port of src/riding-world.ts and of the ground rules of src/mount-controller.ts. Every step
// of the ride, and every step of the hero on his way to the saddle, is swept through the street before it is taken.
import Foundation

/// The donkey and its rider as one long body: a disc at the saddle, drawn out to the nose and to the tail.
struct MountPose {
    let id: String, scale: Double
    var pos: Vec2, y, heading: Double
    var speed = 0.0

    init(_ a: Animal) { (id, scale, pos, y, heading) = (a.id, a.scale, a.pos, a.y, a.heading) }

    var radius: Double { 0.314 * scale + 0.30 }
    var arm: Double { Self.arm * scale }
    /// Of both together.
    var height: Double { 1.01 * scale + 1.05 }
    /// Forward.
    var way: Vec2 { Vec2(sin(heading), -cos(heading)) }
    var foot: Point3 { Point3(pos, y: y) }
    static let arm = 0.57
}

func distance(_ a: Point3, _ b: Point3) -> Double { ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) + (a.z - b.z) * (a.z - b.z)).squareRoot() }
extension Point3 { var flat: Vec2 { Vec2(x, z) } }

final class RidingWorld {
    /// Lowest dry ground, steepest slope, and what a sole may hang over it.
    private static let dry = 0.25, slope = 0.42, tolerance = 0.015, footError = 0.06
    static let riderRadius = 0.30, riderHeight = 1.76
    /// The nearest wall: the way out of it and how far it is.
    struct Barrier { let x, z, gap: Double }

    let ground: AnimalGround
    private var physics: VillagePhysics { ground.physics }
    /// All that is fixed in the streets. An open house stays closed for a rider.
    private var grid: [Int: [Obstacle]] = [:]
    private static let cell = 8.0, reach = 1.65
    private let isTaken, isPerson: AnimalGround.Occupied, isShore: (Double, Double) -> Bool, animals: () -> [Animal]

    init(_ ground: AnimalGround, isTaken: @escaping AnimalGround.Occupied, isShore: @escaping (Double, Double) -> Bool, isPerson: @escaping AnimalGround.Occupied, animals: @escaping () -> [Animal]) {
        (self.ground, self.isTaken, self.isShore, self.isPerson, self.animals) = (ground, isTaken, isShore, isPerson, animals)
        for b in ground.obstacles {
            let c = abs(cos(b.rot)), s = abs(sin(b.rot)), x = c * b.hx + s * b.hz + Self.reach, z = c * b.hz + s * b.hx + Self.reach
            for i in Self.axis(b.x - x)...Self.axis(b.x + x) { for j in Self.axis(b.z - z)...Self.axis(b.z + z) { grid[i + 65536 * j, default: []].append(b) } }
        }
    }

    private static func axis(_ v: Double) -> Int { Int((v / cell).rounded(.down)) }
    private func fixed(_ x: Double, _ z: Double, _ r: Double) -> [Obstacle] { r > Self.reach ? ground.obstacles : grid[Self.axis(x) + 65536 * Self.axis(z)] ?? [] }

    func height(_ x: Double, _ z: Double) -> Double { physics.ground(x, z) }
    private func isInside(_ x: Double, _ z: Double) -> Bool { ground.isInside(x, z) && !isShore(x, z) }

    // MARK: Ground under a sole and under the four hooves

    private static let ring: [Vec2] = {
        let d = 0.5.squareRoot()
        return [Vec2(1, 0), Vec2(-1, 0), Vec2(0, 1), Vec2(0, -1), Vec2(d, d), Vec2(-d, d), Vec2(d, -d), Vec2(-d, -d)]
    }()

    /// The point on the ground, nil when a disc there would not stand dry and level.
    func support(_ x: Double, _ z: Double, _ radius: Double) -> Point3? {
        let center = height(x, z)
        guard center.isFinite, center >= Self.dry, isInside(x, z) else { return nil }
        for d in Self.ring {
            let sx = x + d.x * radius, sz = z + d.z * radius, y = height(sx, sz)
            if !isInside(sx, sz) || !y.isFinite || y < Self.dry || abs(y - center) > radius * Self.slope + Self.tolerance { return nil }
        }
        return Point3(x: x, y: center, z: z)
    }

    /// The slope along the body, nil when it does not stand. The nose and the tail are measured too.
    func footing(_ s: MountPose) -> Double? {
        guard let p = support(s.pos.x, s.pos.z, s.radius), abs(p.y - s.y) <= Self.footError else { return nil }
        let d = s.way, reach = s.arm + s.radius
        var grade = 0.0
        for sign in [1.0, -1.0] {
            guard let end = support(p.x + sign * d.x * s.arm, p.z + sign * d.z * s.arm, s.radius), abs(end.y - p.y) <= s.arm * Self.slope + Self.tolerance else { return nil }
            let x = p.x + sign * d.x * reach, z = p.z + sign * d.z * reach, y = height(x, z)
            if !isInside(x, z) || !y.isFinite || y < Self.dry || abs(y - p.y) > reach * Self.slope + Self.tolerance { return nil }
            grade += sign * (y - p.y) / (2 * reach)
        }
        return grade
    }

    /// Whether the ground carries the body from one place to the next.
    func climbs(_ s: MountPose, to y: Double, travel: Double) -> Bool { abs(y - s.y) <= abs(travel) * Self.slope + Self.tolerance }

    /// Whether the rider, `height` tall, can go or be lifted from one foothold to the other.
    func isFree(_ a: Point3, _ b: Point3, height tall: Double = riderHeight, beside id: String) -> Bool {
        let d = GTACore.distance(a.flat, b.flat)
        if d > 4 { return false }
        let steps = max(1, Int((d / 0.12).rounded(.up)))
        var previous = a.y
        for i in 0...steps {
            let u = Double(i), n = Double(steps)
            guard let p = support(a.x + (b.x - a.x) * u / n, a.z + (b.z - a.z) * u / n, Self.riderRadius) else { return false }
            if i == 0 && abs(p.y - a.y) > Self.footError || i == steps && abs(p.y - b.y) > Self.footError { return false }
            if i > 0 && abs(p.y - previous) > d / n * Self.slope + Self.tolerance { return false }
            previous = p.y
        }
        return sweep(a, b, Self.riderRadius, tall, id)
    }

    /// Whether the donkey with its rider can go and turn from one pose to the other. `skin` makes the body thinner by so much.
    func isFree(_ a: MountPose, _ b: MountPose, skin: Double = 0) -> Bool {
        sweep(a.foot, b.foot, a.radius - skin, a.height, a.id, arm: a.arm, a.heading, b.heading)
    }

    // MARK: The sweep

    /// A rider leans over on a bank, and on a grade the animal covers more ground.
    private func tilted(_ x: Double, _ z: Double, _ yaw: Double, _ r: Double, _ arm: Double) -> (radius: Double, arm: Double) {
        let dx = sin(yaw), dz = -cos(yaw), scale = arm / MountPose.arm
        func sine(_ u: Double, _ v: Double, _ d: Double) -> Double {
            let h = height(x + u * d, z + v * d) - height(x - u * d, z - v * d)
            return abs(h) / hypot(h, 2 * d)
        }
        return (r + scale * sine(-dz, dx, r), arm + 1.1 * scale * sine(dx, dz, arm))
    }

    /// The same body as discs, for those who walk in the street.
    func discs(_ s: MountPose) -> [(pos: Vec2, radius: Double)] {
        let size = tilted(s.pos.x, s.pos.z, s.heading, s.radius, s.arm), d = s.way, r = hypot(size.radius, size.arm * 0.5)
        return [-1.0, 0, 1].map { (Vec2(s.pos.x + d.x * size.arm * $0, s.pos.z + d.z * size.arm * $0), r) }
    }

    /// Only what is fixed turns the donkey aside. It feels a little farther than its body.
    func barrier(_ s: MountPose) -> Barrier? {
        let size = tilted(s.pos.x, s.pos.z, s.heading, s.radius, s.arm), sections = Int((2 * size.arm / 0.22).rounded(.up)), d = s.way
        let reach = 0.16 + 0.06 * s.speed, probe = hypot(size.radius, size.arm / Double(sections)) + reach
        var overlap = 0.0, best: Barrier?
        for j in 0...sections {
            let v = size.arm * (2 * Double(j) / Double(sections) - 1), x = s.pos.x + d.x * v, z = s.pos.z + d.z * v
            for b in fixed(x, z, probe) where b.top > s.y && b.bottom < s.y + s.height {
                guard let push = contact(x, z, b, probe) else { continue }
                let d = hypot(push.x, push.z)
                if d > overlap { (overlap, best) = (d, Barrier(x: push.x / d, z: push.z / d, gap: reach - d)) }
            }
        }
        return best
    }

    /// One disc of the sweep. `root` is the ground at the saddle and `along` the distance from it.
    private func isClear(_ x: Double, _ z: Double, _ r: Double, _ root: Double, _ along: Double, _ tall: Double, _ herd: [Animal], _ id: String) -> Bool {
        if !physics.terrain.inside(x, z, margin: GameSimulation.margin + r) || isShore(x, z) || ground.isTree(x, z, r) || isTaken(x, z, r) || isPerson(x, z, r) { return false }
        let y = height(x, z)
        if !y.isFinite || y < Self.dry || abs(y - root) > along * Self.slope + Self.tolerance { return false }
        let low = min(root, y), high = max(root, y) + max(bodyHeight, tall)
        if fixed(x, z, r).contains(where: { $0.top > low && $0.bottom < high && contact(x, z, $0, r) != nil }) { return false }
        if physics.home(at: Vec2(x, z)) != nil || physics.ceilingAt(x, z, feetY: low) < high { return false }
        // Swinging doors, beams of the market, foundations and ladders, over the whole height.
        let layers = max(1, Int(((high - low) / (2 * r)).rounded(.up)))
        for i in 0..<layers {
            let level = layers == 1 ? (low + high) * 0.5 : low + r + Double(i) * (high - low - 2 * r) / Double(layers - 1)
            if physics.cameraSolid(x, level, z, radius: r) { return false }
        }
        if herd.contains(where: { $0.id != id && squared($0.pos, Vec2(x, z)) < (r + $0.radius) * (r + $0.radius) }) { return false }
        // A hoof can hang over the lake while the middle is dry.
        return Self.ring.allSatisfy { d in
            let px = x + d.x * r, pz = z + d.z * r, foot = height(px, pz)
            return foot.isFinite && foot >= Self.dry && abs(foot - y) <= Self.slope * r + Self.tolerance && !isShore(px, pz)
        }
    }

    private func sweep(_ a: Point3, _ b: Point3, _ r: Double, _ tall: Double, _ id: String, arm: Double = 0, _ heading: Double = 0, _ end: Double = 0) -> Bool {
        let dx = b.x - a.x, dz = b.z - a.z, d = hypot(dx, dz)
        if d > 4 || !isInside(a.x, a.z) || !isInside(b.x, b.z) { return false }
        let turn = turnBetween(heading, end)
        var spine = arm, width = r
        if spine > 0 {
            let checks = Int(((d + abs(turn) * spine) / 0.18).rounded(.up))
            for i in 0...checks {
                let u = checks > 0 ? Double(i) / Double(checks) : 0, size = tilted(a.x + dx * u, a.z + dz * u, heading + turn * u, r, arm)
                if !(size.radius + size.arm).isFinite { return false }
                (spine, width) = (max(spine, size.arm), max(width, size.radius))
            }
        }
        // The discs also cover what lies between them, and the arc of the nose and of the haunches.
        let travel = d + abs(turn) * spine, steps = Int((travel / 0.18).rounded(.up)), sections = Int((2 * spine / 0.22).rounded(.up)), n = Double(steps)
        let padding = steps > 0 ? spine * (1 - cos(0.5 * turn / n)) : 0
        let across = sections > 0 ? spine / Double(sections) : 0, ahead = steps > 0 ? 0.5 * travel / n : 0
        let radius = (width * width + across * across + ahead * ahead).squareRoot() + padding, herd = animals()
        var previous = a.y
        for i in 0...steps {
            let u = steps > 0 ? Double(i) / n : 0, x = a.x + dx * u, z = a.z + dz * u, y = height(x, z)
            if !y.isFinite || y < Self.dry || i == 0 && abs(y - a.y) > Self.footError || i == steps && abs(y - b.y) > Self.footError { return false }
            if i > 0 && abs(y - previous) > Self.slope * d / n + Self.tolerance { return false }
            previous = y
            let angle = heading + turn * u, s = sin(angle), c = cos(angle)
            for j in 0...sections {
                let v = sections > 0 ? spine * (Double(j) * 2 / Double(sections) - 1) : 0
                if !isClear(x + s * v, z - c * v, radius, y, abs(v), tall, herd, id) { return false }
            }
        }
        return true
    }
}

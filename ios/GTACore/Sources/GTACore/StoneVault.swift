// Port of src/traversal-vault.ts: running at a low stone wall and jumping, he puts one hand on it and passes over.
import Foundation

let vaultRadius = 0.69

/// One pass over a wall, planned at the take-off. It never starts by itself: a jump that would clear the stone stays a jump.
public struct RunningVault {
    let start, finish: Point3
    /// Where the feet come over the stone and leave it, and the whole way, in metres along the run.
    let entry, exit, distance: Double
    let duration, top: Double
    let point: Point3, side: Double
    let middle: Double
    let ux, uz, speed: Double
    let busy: (Double, Double) -> Bool
    let clear: (Vec2) -> Bool
    public fileprivate(set) var elapsed = 0.0

    private var phase: Double { elapsed / duration }

    /// The torso rises much less than the tucked feet, and the camera follows the torso.
    var followY: Double { mix(start.y, finish.y, ease(phase)) + 0.112 * pow(sin(.pi * phase), 2) }

    var pose: HeroMotion.Vault {
        let offset = phase * distance - middle
        let weight = ease((offset + 0.965) / 0.45) * (1 - ease((offset + 0.206) / 0.395))
        // A ballistic middle of the body with folded legs, which unfold for braking on the other side.
        let pelvis = start.y + 0.925 + (finish.y - start.y) * phase + 0.5 * Motion.gravity * duration * duration * phase * (1 - phase)
        return .init(phase: phase, weight: weight, side: side, point: point, hip: pelvis - floor(phase * distance), offset: offset, landing: finish.y, left: duration - elapsed)
    }

    private func floor(_ d: Double) -> Double {
        let crest = top + 0.034
        func rise(_ y: Double, _ x: Double, _ span: Double) -> Double {
            let u = clamp(x / span)
            return y + (crest - y) * ease(u) + Motion.launch * span / speed * u * (1 - u) * (1 - u)
        }
        if d < entry { return rise(start.y, d, entry) }
        if d > exit { return rise(finish.y, distance - d, distance - exit) }
        return crest + 0.06 * pow(sin(.pi * (d - entry) / (exit - entry)), 2)
    }

    /// Nil when somebody stands in the way now or a wall moved: gravity takes over where he is.
    mutating func step(_ p: Vec2, _ y: Double, _ h: Double, _ world: TravelSpace, check: Bool) -> (at: Point3, vy: Double, done: Bool)? {
        let next = min(duration, elapsed + h), phase = next / duration, d = phase * distance
        let x = start.x + ux * d, z = start.z + uz * d
        if check && elapsed > 0 {
            guard clear(p) else { return nil }
            let left = distance - d + 0.22, n = max(1, Int(ceil(left / 0.18))), r = vaultRadius - bodyRadius
            for i in 0...n {
                let t = left * Double(i) / Double(n), ax = x + ux * t, az = z + uz * t
                if busy(ax, az) || busy(ax - uz * r, az + ux * r) || busy(ax + uz * r, az - ux * r) { return nil }
            }
        }
        let floor = floor(d), q = world.move(p, x - p.x, z - p.z, max(y, floor), false)
        if hypot(q.x - x, q.z - z) > 0.00002 { return nil }
        elapsed = next
        return (Point3(x: x, y: floor, z: z), (finish.y - start.y) / duration + Motion.gravity * duration * (0.5 - phase), phase >= 1)
    }
}

extension StoneWalls {
    private static let front = cos(15 * Double.pi / 180)

    /// The ground on both sides of the low walls, for those who put things in the streets: a running man needs it free.
    static func lanes(_ stones: [Obstacle]) -> [Segment] {
        stones.map { b in
            let s = sin(b.rot) * 3.4, c = cos(b.rot) * 3.4
            return Segment(ax: b.x - s, az: b.z - c, bx: b.x + s, bz: b.z + c, r: vaultRadius)
        }
    }

    /// The pass that this jump begins, nil when it is an ordinary jump.
    func vault(_ physics: VillagePhysics, _ p: Vec2, _ y: Double, _ heading: Double, _ drive: Drive, vx: Double, vz: Double, runSpeed: Double = Motion.runSpeed,
               busy: @escaping (Double, Double) -> Bool) -> RunningVault? {
        guard drive.run, drive.jump, !drive.loaded, drive.walkSpeed == nil, y >= 0.15 else { return nil }
        let speed = hypot(vx, vz), power = hypot(drive.x, drive.z)
        let least = drive.hasWeight ? 3.4 : 3.85
        if speed < least || speed > 5.25 || power < 0.78 { return nil }
        let ux = vx / speed, uz = vz / speed
        if (drive.x * ux + drive.z * uz) / power < Self.front || sin(heading) * ux - cos(heading) * uz < Self.front { return nil }
        for b in walls {
            let rise = b.top - y
            if rise < 0.51 || rise > 0.825 || b.hz > 0.26 || abs(p.x - b.x) > 3.4 || abs(p.z - b.z) > 3.4 { continue }
            let q = localPoint(b, p.x, p.z), sign: Double = q.z > 0 ? -1 : 1
            let c = cos(b.rot), s = sin(b.rot), dot = sign * (ux * s + uz * c), gap = abs(q.z) - b.hz
            let toward = sign * (drive.x * s + drive.z * c) / power
            if dot < Self.front || toward < Self.front || gap < 0.755 || gap > 1.24 { continue }
            let entry = (gap - bodyRadius - 0.01) / dot, exit = (gap + 2 * b.hz + bodyRadius + 0.01) / dot
            // The longest time a free jump could take to the stone. If it clears it, he just jumps.
            let approach = min(speed * dot, runSpeed * min(1, power) * toward)
            let t = (gap - bodyRadius) / approach + 0.75 * Motion.step
            // A man who gathers speed step by step comes slower and would brush the stone: his hand helps him there too.
            if drive.launch(speed) * t - drive.gravity * t * t * 0.5 >= rise + (drive.hasWeight ? 0.24 : 0) { continue }
            let middle = (gap + b.hz) / dot, x = q.x + middle * (ux * c - uz * s)
            if abs(x) > b.hx - 0.61 || abs(y - physics.ground(p.x, p.z)) > 0.024
                || abs(y - physics.supportAt(p.x, p.z, feetY: y, grounded: false)) > 0.024 { continue }
            func at(_ d: Double) -> Vec2 { Vec2(p.x + ux * d, p.z + uz * d) }
            let distance = (gap + 2 * b.hz + 0.94) / dot, end = at(distance), low = physics.ground(end.x, end.z)
            let descent = b.top - low, stop = at(distance + 0.18)
            if descent < 0.455 || descent > 0.87 || low < 0.1 || !physics.stoneLane(p, stop, b) { continue }
            let n = Int(ceil((distance + 0.37) / 0.105)), r = vaultRadius - bodyRadius
            let isSafe = (0...n).allSatisfy { i in
                let d = (distance + 0.37) * Double(i) / Double(n), point = at(d), level = y + (low - y) * min(1, d / distance)
                return [0, -r, r].allSatisfy { side in
                    let ax = point.x - uz * side, az = point.z + ux * side
                    return abs(physics.ground(ax, az) - level) <= 0.125 && !busy(ax, az)
                }
            }
            if !isSafe { continue }
            // The stone is chipped at one end: the hand goes to the flat ridge.
            let side: Double = sign > 0 ? -1 : 1, d = middle - 0.021, across = max(least, min(4.22, speed * 0.84))
            let hand = Point3(x: p.x + ux * d - uz * side * 0.345, y: b.top - 0.01, z: p.z + uz * d + ux * side * 0.345)
            return RunningVault(start: Point3(p, y: y), finish: Point3(end, y: low), entry: entry, exit: exit, distance: distance, duration: distance / across,
                                top: b.top, point: hand, side: side, middle: d, ux: ux, uz: uz, speed: across, busy: busy) { physics.stoneLane($0, stop, b) }
        }
        return nil
    }
}

extension VillagePhysics {
    /// A lane from `a` to `b` with nothing in it but this wall, also below the folded feet and beside the stretched arm.
    func stoneLane(_ a: Vec2, _ b: Vec2, _ wall: Obstacle) -> Bool {
        let r = vaultRadius, low = wall.bottom - 0.34, high = wall.top + bodyHeight + 0.12
        let from = Point3(a, y: 0), to = Point3(b, y: 0)
        func overlaps(_ o: Obstacle) -> Bool {
            impact(from, to, Obstacle(x: o.x, z: o.z, hx: o.hx, hz: o.hz, rot: o.rot, bottom: -.infinity, top: .infinity), r) != .infinity
        }
        guard solids(at: wall.x, wall.z).contains(where: { $0 === wall }) else { return false }
        for (solids, homes) in cells(from: Vec2(min(a.x, b.x) - r, min(a.z, b.z) - r), to: Vec2(max(a.x, b.x) + r, max(a.z, b.z) + r)) {
            for o in solids where o !== wall && o.top > low && o.bottom < high && overlaps(o) { return false }
            for h in homes {
                let p = h.plan, d = Double(h.steps.count) * stepRun + 0.13, stairs = buildingPoint(p, h.gate.x, p.d / 2 + d / 2)
                if overlaps(Obstacle(x: p.x, z: p.z, hx: p.w / 2, hz: p.d / 2, rot: p.rot))
                    || overlaps(Obstacle(x: stairs.x, z: stairs.z, hx: stepWidth / 2, hz: d / 2, rot: p.rot)) { return false }
            }
        }
        return true
    }
}

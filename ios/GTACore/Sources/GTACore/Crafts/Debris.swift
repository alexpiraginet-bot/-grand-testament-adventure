// Port of src/handwork-fracture.ts: the pieces of a broken jar or bowl fall, turn over and lie still until they are swept
// or the potter replaces the vessel. They never stop people, doors or other vessels.
import Foundation

struct Shard {
    let shape: Int
    var x, y, z: Double
    var vx, vy, vz: Double
    var yaw, spin, tilt, tumble: Double
    let rest: Double
    var floor: Double
    var asleep = false
    var normalX = 0.0, normalZ = 0.0
}

struct Breakage {
    let kind: ClayKind
    let id: Int
    let x, y, z: Double
    var time = 0.0
    var parts: [Shard]
    var rest = false
    var canSweep: Bool { rest && time < DebrisField.cleanup - 1 }
}

final class DebrisField {
    static let most = 2, cleanup = 14.0
    private(set) var breaks: [Breakage] = []
    private let floor: (Double, Double) -> Double
    private let pass: (_ x: Double, _ z: Double, _ r: Double, _ y: Double) -> Bool

    init(floor: @escaping (Double, Double) -> Double, pass: @escaping (Double, Double, Double, Double) -> Bool) {
        self.floor = floor
        self.pass = pass
    }

    func clear() { breaks = [] }
    func sweep(_ id: Int) { if let i = breaks.firstIndex(where: { $0.id == id }) { breaks.remove(at: i) } }

    private static func support(_ shape: ShardShape, _ tilt: Double) -> Double {
        let c = cos(tilt), s = sin(tilt)
        return shape.supports.reduce(0) { max($0, $1.z * s - $1.y * c) }
    }

    func split(_ kind: ClayKind, _ v: WorkPiece, speed: Double) {
        // The seed is a small integer in the original too.
        var random = SeededRandom(UInt32(truncatingIfNeeded: v.id * 1877 + Int((310 * speed + 0.5).rounded(.down)) + 45))
        let c = cos(v.yaw), s = sin(v.yaw), kit = Clay.kits[kind]!
        var parts: [Shard] = []
        for (i, shape) in kit.enumerated() {
            let dx = c * shape.x + s * shape.z, dz = c * shape.z - s * shape.x
            var r = 1.0
            // Close to a wall a tilted piece needs more room than it had in the vessel: start it nearer to the middle.
            while r > 0 && !pass(v.x + dx * r, v.z + dz * r, shape.radius, v.y) { r -= 0.25 }
            let x = v.x + dx * r, z = v.z + dz * r, ground = floor(x, z)
            let dir = atan2(dz, dx) + (random.next() - 0.5) * 0.8
            let eject = min(speed, 6) * (0.095 + 0.25 * random.next())
            let tumble = (random.next() - 0.5) * 22
            let rest = random.next() > 0.55 ? 0 : -Double.pi
            let up = 0.34 + random.next() * min(speed * 0.27, 1.64), spin = (random.next() - 0.5) * 19
            parts.append(Shard(shape: i, x: x, y: max(v.y + shape.y, ground + Self.support(shape, shape.tilt)), z: z,
                               vx: v.vx * 0.29 + cos(dir) * eject, vy: up, vz: v.vz * 0.29 + sin(dir) * eject,
                               yaw: shape.yaw + v.yaw, spin: spin, tilt: shape.tilt, tumble: tumble, rest: rest, floor: ground))
        }
        if breaks.count == Self.most { breaks.removeFirst() }
        breaks.append(Breakage(kind: kind, id: v.id, x: v.x, y: v.y, z: v.z, parts: parts))
    }

    func step(_ dt: Double) {
        guard dt > 0, dt.isFinite else { return }
        for i in breaks.indices.reversed() {
            breaks[i].time += dt
            if breaks[i].time >= Self.cleanup { breaks.remove(at: i); continue }
            if breaks[i].rest { continue }
            breaks[i].rest = true
            let time = breaks[i].time, kit = Clay.kits[breaks[i].kind]!
            for k in breaks[i].parts.indices where !breaks[i].parts[k].asleep {
                fall(&breaks[i].parts[k], kit[breaks[i].parts[k].shape], dt, late: time > 1.2)
                if !breaks[i].parts[k].asleep { breaks[i].rest = false }
            }
        }
    }

    private func fall(_ v: inout Shard, _ shape: ShardShape, _ dt: Double, late: Bool) {
        let r = shape.radius, x = v.x + v.vx * dt, z = v.z + v.vz * dt
        if pass(x, z, r, v.y) {
            (v.x, v.z) = (x, z)
            v.floor = floor(x, z)
        } else {
            v.vx *= -0.24
            v.vz *= -0.24
        }
        v.vy -= 9.81 * dt
        v.y += v.vy * dt
        v.yaw += v.spin * dt
        v.tilt += v.tumble * dt
        guard v.y <= v.floor + Self.support(shape, v.tilt) || late else { return }
        let hit = max(0, -v.vy), hard = hit > 0.55, brake = hard ? 0.55 : 0.78
        v.vy = hard ? 0.24 * hit : 0
        v.spin *= brake
        v.tumble *= brake
        v.vx *= brake
        v.vz *= brake
        // It leans to its nearest face, without another turn after the ones of the flight.
        let turn = 2 * Double.pi
        let delta = ((v.rest - v.tilt).truncatingRemainder(dividingBy: turn) + turn * 1.5).truncatingRemainder(dividingBy: turn) - .pi
        v.tilt += delta * 0.32
        if (!hard && abs(delta) < 0.02 && hypot(v.vx, v.vz) < 0.025) || late {
            v.tilt = v.rest
            (v.vx, v.vy, v.vz, v.tumble, v.spin) = (0, 0, 0, 0, 0)
            v.normalZ = atan2(floor(v.x + r, v.z) - floor(v.x - r, v.z), 2 * r)
            v.normalX = -atan2(floor(v.x, v.z + r) - floor(v.x, v.z - r), 2 * r)
            v.asleep = true
        }
        v.y = v.floor + Self.support(shape, v.tilt) / max(0.7, cos(v.normalX) * cos(v.normalZ))
    }
}

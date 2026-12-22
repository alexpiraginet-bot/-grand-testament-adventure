// The setting pole that pushes a boat off the first pier, its rests on board, and the oars while they are stowed: port of
// src/pier-tools.ts for the three boats that are tied there.
import Foundation

/// Places and turns between a hull, which floats at its own size, and the world.
struct HullFrame {
    let pose: BoatPose, scale: Double, turn: Rotation3
    init(_ pose: BoatPose, _ scale: Double) { (self.pose, self.scale, turn) = (pose, scale, pose.rotation) }

    func world(_ p: Point3) -> Point3 {
        let q = turn.turning(p * scale)
        return Point3(x: q.x + pose.x, y: q.y + pose.y, z: q.z + pose.z)
    }
    func local(_ p: Point3) -> Point3 { turn.inverse.turning(p - Point3(x: pose.x, y: pose.y, z: pose.z)) * (1 / scale) }
}

extension Point3 {
    static func + (a: Point3, b: Point3) -> Point3 { Point3(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z) }
    static func - (a: Point3, b: Point3) -> Point3 { Point3(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z) }
    static func * (a: Point3, k: Double) -> Point3 { Point3(x: a.x * k, y: a.y * k, z: a.z * k) }
    var size: Double { (x * x + y * y + z * z).squareRoot() }
    var unit: Point3 { self * (1 / size) }
    func toward(_ b: Point3, _ k: Double) -> Point3 { self + (b - self) * k }
    func dot(_ b: Point3) -> Double { x * b.x + y * b.y + z * b.z }
}

struct PierTools {
    static let length = 3.37
    /// Where the pole pushes on the side timber, between two posts.
    private static let push = [355.429, 349.61, 358.728]

    private(set) var id = -1, side = 1.0
    /// How far the pole is back in its place, and the long oars out of theirs.
    private(set) var stowed = 1.0, open = 1.0
    private(set) var pole: (at: Point3, turn: Rotation3)?
    /// Where the pole went into the lake in this frame.
    private(set) var dip: Point3?
    private(set) var isWet = false
    private var near = Point3(x: 0, y: 0, z: 0), far = Point3(x: 0, y: 0, z: 0), station = Point3(x: 0, y: 0, z: 0)
    private var right = Point3(x: 1, y: 0, z: 0), ahead = Point3(x: 0, y: 0, z: -1), frame: HullFrame?
    private var last = -Double.infinity, reach = 0.0

    /// +z to a direction, with the blade upright, then around the shaft.
    static func aim(_ d: Point3, _ feather: Double) -> Rotation3 {
        Rotation3(yaw: atan2(d.x, d.z)) * .aroundX(-asin(clamp(d.y, -1, 1))) * .aroundZ(feather)
    }
    /// From the deck to the man, who stays upright on it.
    private func actor(_ p: Point3) -> Point3 {
        let d = frame!.world(p) - station
        return Point3(x: d.dot(right), y: d.y, z: d.dot(ahead))
    }
    private func world(_ x: Double, _ y: Double, _ z: Double) -> Point3 { station + right * x + ahead * z + Point3(x: 0, y: y, z: 0) }

    mutating func start(_ p: FreeBoatPilot, _ f: HullFrame, _ channel: PierChannel?, pier: BoatRide.Site, time t: Double, isNew: Bool,
                        _ wave: BoatPose.Wave, bed: (Double, Double) -> Double) {
        let scale = f.scale
        (id, frame, dip, pole) = (p.id, f, nil, nil)
        // The tiller stays outside of the shaft that stands on that side; on a boat that heels it comes under him.
        reach = id == 2 ? scale * 0.282 + max(0, sin(f.pose.roll)) * 1.18 : 0
        if isNew { (last, isWet) = (-.infinity, false) }
        guard Fleet.tied.contains(id) else { (open, stowed) = (1, 1); return }
        let way = channel?.id == id ? channel : nil, gear = way?.tackle
        side = gear?.poleSide ?? (id == 2 ? 1 : -1)
        let phase = way.map { $0.fraction * FirstPier.paths[id].last!.t } ?? .infinity
        stowed = way?.stowed ?? 1
        open = id == 1 ? gear?.oars ?? 1 : 1
        if stowed < 1 || open < 1 {
            station = f.world(FreeBoats.station)
            right = Point3(x: sin(f.pose.yaw), y: 0, z: cos(f.pose.yaw))
            ahead = Point3(x: right.z, y: 0, z: -right.x)
        }
        if stowed == 1 {
            if id == 1 {
                pole = (Point3(x: 1.73 / scale, y: 0.88, z: 0.688 * side), Self.aim(Point3(x: -1, y: 0, z: 0), side * .pi / 2))
            } else {
                let d = Point3(x: 0.065, y: 1, z: 0).unit
                pole = (Point3(x: 0.044, y: 1.561, z: 0.108 * side) - d * 0.818, Self.aim(d, 0))
            }
            isWet = false
            return
        }
        let beat = gear?.stroke ?? p.stroke, c = cos(beat), s = sin(beat), effort = p.effort
        let contact = 1 - smoothstep(phase, 0.31, 1.08), offset = side * (-0.078 + 0.126 * (1 - contact))
        let forward = id == 1 ? 0.445 - 0.034 * c * effort : 0.464 * scale, height = 1.571 + 0.026 * s * effort
        far = Point3(x: offset, y: height, z: forward)
        var arm = world(offset, height, forward)
        let pull = clamp(p.speed / 0.87, -1, 1)
        var tip = world(side * 2.617, 0, id == 1 ? 0.43 + 0.546 * c * pull : 0.283 * scale + 0.214 * c * pull)
        // The blade comes back outside of the timbers, also when he changes his mind.
        let wall: Double = id == 0 ? -1 : 1, limit = pier.x + wall * (pier.half + 0.256), end = pier.z + pier.length
        tip.x += wall * max(0, (limit - tip.x) * wall) * (1 - smoothstep(tip.z, end + 0.26, end + 1.17))
        let dock = Point3(x: pier.x + wall * (pier.half + 0.028), y: pier.top + 0.061, z: Self.push[id])
        let lateral = abs((tip - arm).dot(right)), cap = f.pose.y + scale * 0.957
        let clearance = arm.y - (arm.y - cap) * lateral / (scale * 1.16 - offset * side)
        let over = id == 2 ? 0.111 - (0.131 + 0.144 * s) * effort : 0.194 - (0.143 + 0.218 * s) * effort
        tip.y = max(max(bed(tip.x, tip.z) + 0.025, clearance), wave(tip.x, tip.z) + over)
        tip = tip.toward(dock, contact)
        let slide = (0.371 - side * offset) / abs((tip - arm).dot(right))
        arm = f.local(arm)
        tip = f.local(tip)
        if id != 1 {
            // Between two shrouds, on the side where nobody boards.
            let w = (0.746 + side * arm.z) / (0.746 + side * tip.z)
            if tip.x > 0.079 { tip.x = mix(tip.x, 0.079, smoothstep(phase, 0.39, 0.71)) }
            arm.x = clamp(mix(0.155, tip.x, w), -0.05, 0.085)
            far = actor(arm)
        }
        var pivot = arm.toward(tip, slide), axis = tip - pivot
        let span = axis.size, k = stowed
        axis = axis.unit
        if id != 1 {
            // Back between the shrouds, upright, then down into the socket at the mast.
            let gather = smoothstep(k, 0, 0.264), feed = smoothstep(k, 0.162, 0.649), stand = smoothstep(k, 0.478, 0.92)
            pivot = pivot.toward(Point3(x: 0.058, y: 1.618, z: 0.344 * side).toward(Point3(x: 0.044, y: 1.561, z: 0.108 * side), stand), gather)
            axis = axis.toward(Point3(x: -0.057, y: -0.584, z: 0.807 * side), gather).unit
            axis = axis.toward(Point3(x: -0.096 + 0.031 * smoothstep(stand, 0.84, 0.955), y: -1, z: 0), stand).unit
            tip = pivot + axis * mix(span, 0.818, feed)
            pole = (tip, Self.aim(axis * -1, 0))
        } else {
            let raise = smoothstep(k, 0, 0.375), swing = smoothstep(k, 0.265, 0.78), lower = smoothstep(k, 0.793, 1)
            let lift = Point3(x: 0.016, y: 1.47, z: 0.438 * side).toward(Point3(x: -0.108, y: 1.432, z: 0.685 * side), swing)
            pivot = pivot.toward(lift.toward(Point3(x: -0.092, y: 0.88, z: 0.688 * side), lower), raise)
            axis = axis.toward(Point3(x: 0.015, y: 0, z: side), raise).unit
            // The handle passes in front of his chest, and only then the shaft goes aft through one palm.
            axis = axis.toward(Point3(x: 1, y: 0.059 * sin(.pi * swing), z: 0), swing).unit
            tip = pivot + axis * mix(mix(span, 3.08 / scale, raise), 1.73 / scale + 0.092, smoothstep(k, 0.616, 0.962))
            pole = (tip, Self.aim(axis * -1, side * .pi / 2 * swing))
        }
        near = actor(pivot)
        let foot = f.world(tip), wet = foot.y < wave(foot.x, foot.z)
        if wet && !isWet && effort > 0.2 && t - last > 0.32 { (last, dip) = (t, foot) }
        isWet = wet
    }

    /// The wrists of the man at the helm, moved to the pole and to the oars that are still inboard.
    func wrist(_ sign: Double, _ target: Point3) -> Point3 {
        var w = target
        if sign > 0 && reach > 0 { w.x += clamp((0.368 - w.x) / 0.186) * max(0, reach - 0.182) }
        if stowed == 1 && open == 1 { return w }
        let isClose = sign == side, a = isClose ? near : far
        let release = isClose ? smoothstep(stowed, id == 1 ? 0.532 : 0.804, 1) : smoothstep(stowed, 0.06, 0.39)
        let dx = sign < 0 ? 0.002784 : 0.000864, dy = sign < 0 ? 0.02921 : 0.02626, dz = sign < 0 ? 0.11162 : 0.114846
        var q = w
        if id == 1 && open < 1 {
            let carry = smoothstep(open, 0.125, 0.836), rise = smoothstep(open, 0, 0.412), grip = actor(Point3(x: -0.184, y: 1.233, z: 0.461 * sign))
            q = Point3(x: mix(grip.x + dx, q.x, carry), y: mix(grip.y + dy + 0.302 * rise, q.y, carry), z: mix(dz - grip.z - 0.107 * rise, q.z, carry))
        }
        return Point3(x: mix(a.x + dx, q.x, release), y: mix(a.y + dy, q.y, release), z: mix(dz - a.z, q.z, release))
    }

    /// Where the sheet and the tiller are while his hands have the pole.
    func helm(_ sign: Double, _ palm: Point3) -> Point3 {
        if stowed == 1 { return palm }
        let rest = sign < 0 ? Point3(x: 0.345, y: 0.625, z: -0.61) : Point3(x: -0.015, y: 1.79, z: 0.913)
        return rest.toward(palm, sign == side ? smoothstep(stowed, 0.807, 1) : smoothstep(stowed, 0.17, 0.53))
    }

    /// An oar on its rests or on the way out, nil once it is in use.
    func fold(_ sign: Double, _ palm: Point3, _ way: Point3, _ feather: Double, scale: Double) -> (at: Point3, turn: Rotation3)? {
        if open == 1 { return nil }
        let rise = smoothstep(open, 0, 0.412), swing = smoothstep(open, 0.119, 0.951), down = smoothstep(open, 0.666, 1), angle = swing * atan2(abs(way.z), way.x)
        let axis = Point3(x: cos(angle), y: 0.041 * rise, z: sign * sin(angle)).toward(way, down).unit
        let at = open == 0 ? Point3(x: -1.65 / scale, y: 1.233, z: 0.461 * sign) : palm - axis * ((1.65 / scale - 0.184) * (1 - rise))
        return (at, Self.aim(axis, mix(sign * .pi / 2, feather, down)))
    }
}

// The one basket of the favour, wherever it is: port of `createFisherBasket` in src/fisher-basket.ts and of
// src/creel-carrier.ts. It floats, hangs on his back, follows him on a cord while he swims, or lies on a deck.
import Foundation

final class Creel {
    enum Place: Int { case lake, back, tow, deck, stern }
    /// Who carries it. Hips and neck give the lean of the back when the body is known.
    struct Bearer { var at: Point3; var heading: Double; var hips: Point3?; var neck: Point3? }

    private(set) var place: Place?
    private(set) var at = Point3(x: 0, y: 0, z: 0), turn = Rotation3()
    private(set) var hasStraps = false
    /// From the handle to his shoulder.
    private(set) var cord: (from: Point3, to: Point3)?
    private(set) var drift = BasketDrift([.init(id: Fleet.skiff, scale: Fleet.plans[Fleet.skiff].scale)])
    private var transfer = 0.0, span = 0.0, arc = 0.0, start = Point3(x: 0, y: 0, z: 0), from = Rotation3()
    private var angle = 0.0, offset = 0.0
    var isMoving: Bool { transfer < span }

    /// On the water, before he reaches for it. `read` gives the boats that can push it.
    func float(_ t: Double, _ dt: Double, _ read: (Int) -> BoatPose?, _ wave: BoatPose.Wave) {
        drift.step(t, dt) { read($0).map { ($0.x, $0.z, $0.yaw) } }
        let p = drift.point, yaw = 0.16 + 0.33 * sin(t * 0.24) + 0.12 * sin(t * 0.79) + drift.torque
        let a = 0.232 * cos(yaw), b = 0.232 * sin(yaw)
        let bow = wave(p.x + a, p.z - b), aft = wave(p.x - a, p.z + b), left = wave(p.x - b, p.z - a), right = wave(p.x + b, p.z + a)
        let roll = atan2(left - right, 0.464) + 0.015 * cos(1.4 * t) + drift.torque * 0.15, pitch = atan2(bow - aft, 0.464) + 0.013 * sin(1.8 * t)
        at = Point3(x: p.x, y: (bow + aft + left + right) * 0.25, z: p.z)
        turn = Rotation3(yaw: yaw) * .aroundX(roll) * .aroundZ(pitch)
        (place, hasStraps, cord) = (.lake, false, nil)
    }

    func reset() {
        drift.reset()
        (place, transfer, span, arc, offset, hasStraps, cord) = (nil, 0, 0, 0, 0, false, nil)
    }

    /// Once per frame after what he did. `helm` is the boat he steers, `owner` the boat of the fisherman and `clear` tells the open
    /// water while he swims.
    func carry(_ t: Double, _ dt: Double, _ stage: WorldRecord.Stage?, _ bearer: Bearer, helm: (pose: BoatPose, scale: Double)?, owner: BoatPose,
               wave: BoatPose.Wave, clear: ((Double, Double) -> Bool)?) {
        cord = nil
        hasStraps = false
        guard let stage else { if place != nil { reset() }; return }
        if stage == .accepted { return }
        let plan = Fleet.plans[CreelFavour.owner]
        if stage == .completed, hypot(bearer.at.x - plan.x, bearer.at.z - plan.z) > 65 { reset(); return }
        drift.reset()
        var next = Place.stern, point: Point3, facing: Rotation3, loop = Point3(x: 0, y: 0, z: 0)
        if stage == .completed {
            (point, facing) = Self.onBoat(owner, plan.scale, home: true)
        } else if let helm {
            next = .deck
            (point, facing) = Self.onBoat(helm.pose, helm.scale, home: false)
        } else {
            next = .back
            (point, facing) = Self.back(bearer)
            if let clear {
                loop = point + facing.turning(Point3(x: offset < 0 ? -0.16 : 0.16, y: 0.41, z: -0.27))
                if let towed = tow(t, dt, bearer, wave, clear) { next = .tow; (point, facing) = towed }
            }
        }
        if place != next {
            let d = at.away(point)
            span = place != nil && d < 10 ? (next == .stern ? min(1.22, 0.35 + 0.1 * d) : 0.41) : 0
            transfer = 0
            arc = next == .stern ? max(0.52, 1.23 * span * span) : next == .deck ? 0.62 : 0.265
            (start, from) = (at, turn)
            place = next
        }
        if transfer < span && start.away(point) > 10 { span = 0 }
        transfer += max(0, dt)
        if transfer < span {
            let u = transfer / span, v = next == .stern ? u : u * u * (3 - 2 * u)
            at = Point3(x: mix(start.x, point.x, v), y: mix(start.y, point.y, v) + 4 * arc * u * (1 - u), z: mix(start.z, point.z, v))
            turn = from.slerped(to: facing, v)
            return
        }
        (at, turn) = (point, facing)
        if next == .tow { cord = (at + turn.turning(BasketDrift.handle), loop) }
        hasStraps = next == .back
    }

    private static func back(_ b: Bearer) -> (Point3, Rotation3) {
        var right = Point3(x: cos(b.heading), y: 0, z: sin(b.heading)), up = Point3(x: 0, y: 1, z: 0), p = Point3(x: b.at.x, y: b.at.y + 1.45, z: b.at.z)
        if let neck = b.neck, let hips = b.hips {
            let v = Point3(x: neck.x - hips.x, y: neck.y - hips.y, z: neck.z - hips.z), l = v.away(Point3(x: 0, y: 0, z: 0))
            if l > 1e-6 {
                let u = v * (1 / l)
                if abs(dot(u, right)) <= 0.95 { (up, p) = (u, neck) }
            }
        }
        let back = cross(right, up).unit
        right = cross(up, back).unit
        return (p + up * -0.475 + back * 0.435, Rotation3(right: right, up: up, back: back))
    }

    /// On the duckboards before the mast, or on the aft bench of its owner.
    private static func onBoat(_ pose: BoatPose, _ size: Double, home: Bool) -> (Point3, Rotation3) {
        let turn = pose.rotation, p = turn.turning(Point3(x: (home ? -2.5 : 1.305) * size, y: (home ? 0.472 : 0.176) * size + 0.068, z: 0))
        return (pose.at + p, turn)
    }

    /// Behind him, to one side so that the elbows are free. It changes side around a post; nil when neither side has room.
    private func tow(_ t: Double, _ dt: Double, _ b: Bearer, _ wave: BoatPose.Wave, _ clear: (Double, Double) -> Bool) -> (Point3, Rotation3)? {
        let facing = -b.heading, towed = place == .tow
        angle = towed ? angle + atan2(sin(facing - angle), cos(facing - angle)) * (1 - exp(-dt * 4.6)) : facing
        let slant = offset < 0 ? -0.61 : 0.61, k = 1 - exp(-4 * dt)
        func safe(_ a: Double) -> Bool {
            let dx = 1.04 * sin(a), dz = 1.04 * cos(a)
            return clear(b.at.x + dx, b.at.z + dz) && clear(b.at.x + dx * 0.55, b.at.z + dz * 0.55)
        }
        let lean = towed ? (1 - k) * offset + k * slant : slant
        if safe(angle + lean) { offset = lean }
        else if safe(angle + slant * 1.82) { offset = slant * 1.82 }
        else if safe(angle - slant) { offset = -slant }
        else { return nil }
        let yaw = angle + offset, x = b.at.x + 1.04 * sin(yaw), z = b.at.z + 1.04 * cos(yaw)
        let heel = atan2(wave(x, z - 0.24) - wave(x, z + 0.24), 0.48), bank = atan2(wave(x + 0.24, z) - wave(x - 0.24, z), 0.48)
        return (Point3(x: x, y: wave(x, z) + 0.006 * sin(5 * t), z: z), .aroundZ(bank) * .aroundX(heel) * Rotation3(yaw: yaw))
    }
}

private func + (a: Point3, b: Point3) -> Point3 { Point3(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z) }
private func * (a: Point3, k: Double) -> Point3 { Point3(x: a.x * k, y: a.y * k, z: a.z * k) }
private func dot(_ a: Point3, _ b: Point3) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
private func cross(_ a: Point3, _ b: Point3) -> Point3 { Point3(x: a.y * b.z - a.z * b.y, y: a.z * b.x - a.x * b.z, z: a.x * b.y - a.y * b.x) }

fileprivate extension Point3 {
    func away(_ p: Point3) -> Double { ((x - p.x) * (x - p.x) + (y - p.y) * (y - p.y) + (z - p.z) * (z - p.z)).squareRoot() }
    var unit: Point3 { self * (1 / away(Point3(x: 0, y: 0, z: 0))) }
}

fileprivate extension Rotation3 {
    /// The turn that takes x, y and z to these three directions, square to each other and of length 1.
    init(right r: Point3, up u: Point3, back b: Point3) {
        let trace = r.x + u.y + b.z
        if trace > 0 {
            let s = 0.5 / (trace + 1).squareRoot()
            self.init(x: (u.z - b.y) * s, y: (b.x - r.z) * s, z: (r.y - u.x) * s, w: 0.25 / s)
        } else if r.x > u.y && r.x > b.z {
            let s = 2 * (1 + r.x - u.y - b.z).squareRoot()
            self.init(x: 0.25 * s, y: (u.x + r.y) / s, z: (b.x + r.z) / s, w: (u.z - b.y) / s)
        } else if u.y > b.z {
            let s = 2 * (1 + u.y - r.x - b.z).squareRoot()
            self.init(x: (u.x + r.y) / s, y: 0.25 * s, z: (b.y + u.z) / s, w: (b.x - r.z) / s)
        } else {
            let s = 2 * (1 + b.z - r.x - u.y).squareRoot()
            self.init(x: (b.x + r.z) / s, y: (b.y + u.z) / s, z: 0.25 * s, w: (r.y - u.x) / s)
        }
    }

    /// By the short way, at an even rate.
    func slerped(to b: Rotation3, _ t: Double) -> Rotation3 {
        let dot = x * b.x + y * b.y + z * b.z + w * b.w
        if abs(dot) >= 0.9995 { return blended(to: b, t) }
        let a = acos(abs(dot)), s = sin(a), u = sin((1 - t) * a) / s, v = sin(t * a) / s * (dot < 0 ? -1 : 1)
        return Rotation3(x: u * x + v * b.x, y: u * y + v * b.y, z: u * z + v * b.z, w: u * w + v * b.w)
    }
}

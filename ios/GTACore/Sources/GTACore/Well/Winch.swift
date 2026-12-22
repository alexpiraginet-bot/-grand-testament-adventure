// Port of src/well-winch.ts: where every part of the well is at each instant of one draw of water.
import Foundation

/// The action clock of the well. Points are metres in the well frame: +Y up, +Z towards the hero. That frame turns about Y by the
/// station's `rot`, plus half a turn when he stands on the back side. Angles are radians.
public enum Winch {
    /// Seconds of a whole draw, and when the pail has given its water.
    public static let duration = 6.4, filled = 4.64
    public static let startFlow = 3.50, endFlow = 4.46, lift = 2.60
    /// Heights of the axle, the pool, the top of the kerb and the hanging pail.
    public static let beam = 2.08, water = 0.473, rim = 0.92, rest = 0.40
    static let bucketHeight = 0.203, bucketInside = 0.120, bucketBottom = 0.015, bucketFoot = 0.090
    static let pivot = 0.159, bailRise = 0.144, gripX = 0.060
    static let jarHeight = 0.18, jarInside = 0.035, jarHandle = 0.136, jarHandleY = 0.091
    static let ropeRadius = 0.012, drumRadius = 0.12
    /// Length of the lever that leads the rope to the hands.
    static let arm = 0.355
    /// When the pail that he lowers himself meets the pool.
    static let plunge = 5.895

    /// Smooth step with a flat second derivative, and the plain one.
    static func step(_ a: Double, _ b: Double, _ t: Double) -> Double {
        let u = clamp((t - a) / (b - a))
        return u * u * u * (10 + u * (6 * u - 15))
    }
    static func rise(_ a: Double, _ b: Double, _ t: Double) -> Double { ease((t - a) / (b - a)) }
    /// Rises over a…b and falls over c…d.
    static func on(_ t: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double { step(a, b, t) - step(c, d, t) }

    private static let ramp = 0.16

    /// Outflow at the lip of the pail, 1 on the plateau.
    static func flow(_ t: Double) -> Double { rise(startFlow, startFlow + ramp, t) - rise(endFlow - ramp, endFlow, t) }

    /// The share of one filling that has left the pail.
    static func transfer(_ t: Double) -> Double {
        let length = endFlow - startFlow, x = clamp(t - startFlow, 0, length)
        func area(_ u: Double) -> Double { ramp * u * u * u * (1 - u * 0.5) / (length - ramp) }
        if x < ramp { return area(x / ramp) }
        if x > length - ramp { return 1 - area((length - x) / ramp) }
        return (x - 0.5 * ramp) / (length - ramp)
    }

    private static func lip(_ base: Point3, _ tilt: Double) -> Point3 {
        let c = cos(tilt), s = sin(tilt)
        return Point3(x: base.x, y: base.y + bucketHeight * c - bucketInside * s, z: base.z + bucketHeight * s + bucketInside * c)
    }

    /// The end that he pulls folds over the kerb and hangs in the shaft.
    private static func line(_ draw: Double) -> [Point3] {
        var line = [Point3(x: 0.12, y: 2.196, z: 0.025), Point3(x: 0.24, y: 2.04, z: 0.635)]
        let y = 1.08 - draw
        guard y < 0.985 else { return line + [Point3(x: 0.24, y: y, z: 0.635)] }
        line.append(Point3(x: 0.24, y: 0.985, z: 0.635))
        var left = 0.985 - y
        for (nextY, nextZ) in [(0.948, 0.607), (0.943, 0.516), (0.933, 0.460), (0.896, 0.432)] {
            let p = line[line.count - 1], h = hypot(nextY - p.y, nextZ - p.z)
            if left <= h { return line + [Point3(x: 0.24, y: mix(p.y, nextY, left / h), z: mix(p.z, nextZ, left / h))] }
            line.append(Point3(x: 0.24, y: nextY, z: nextZ))
            left -= h
        }
        return line + [Point3(x: 0.24, y: 0.896 - left, z: 0.432)]
    }

    private static let lengthAtRest = beam - arm - (rest + pivot + bailRise)
    /// The knot slides clear of the fingers as the lever comes forward.
    private static func offset(_ guide: Point3) -> Double { 0.020 * step(0.004, 0.18, guide.z) }

    /// The parts that hang together, from the pose of the pail.
    private static func hang(_ base: Point3, _ tilt: Double, _ bail: Double, _ guide: Point3, into f: inout WinchFrame) {
        f.bucket = base
        f.tilt = tilt
        f.bail = bail
        f.guide = guide
        f.pivot = Point3(x: base.x, y: base.y + pivot * cos(tilt), z: base.z + pivot * sin(tilt))
        f.handle = Point3(x: base.x, y: f.pivot.y + bailRise * cos(bail), z: f.pivot.z + bailRise * sin(bail))
        let knot = Point3(x: f.handle.x - offset(guide), y: f.handle.y, z: f.handle.z)
        let y = guide.y - knot.y, z = guide.z - knot.z
        let draw = lengthAtRest - (y * y + z * z + knot.x * knot.x).squareRoot()
        f.lip = lip(base, tilt)
        f.rope = [Point3(x: 0, y: beam, z: 0), guide, knot]
        f.line = line(draw)
        f.turn = draw / drumRadius
    }

    /// The tilt that spills a pail from .35 down to .23 full.
    private static func tip(_ u: Double) -> Double { 0.77462742 + u * (0.12378431 + u * (0.00817343 + u * 0.00419072)) }

    private static func lever(_ angle: Double) -> Point3 { Point3(x: 0, y: beam - arm * cos(angle), z: arm * sin(angle)) }

    /// `floor` is the ground under the hero, relative to the foot of the well.
    public static func frame(_ seconds: Double, floor ground: Double = 0) -> WinchFrame {
        let t = clamp(seconds.isNaN ? 0 : seconds, 0, duration), floor = clamp(ground.isFinite ? ground : 0, -0.33, 0.03)
        let high = 1.49 + 0.56 * floor
        let dip = step(0.64, 0.99, t), first = step(1.00, 1.64, t), second = step(1.99, 2.59, t)
        let draw = 0.268 * first + 0.256 * second - 0.175 * dip
        let lower = step(5.13, 6.23, t), raised = step(1.69, 2.61, t) - step(5.28, 6.24, t)
        let guide = lever(1.26 * raised)
        let length = mix(lengthAtRest - draw, lengthAtRest, lower) + 0.051 * on(t, 5.79, 6.20, 6.20, 6.40)
        let swing = 0.525 * (step(1.84, 2.95, t) - step(5.18, 6.12, t))
        let aside = swing - guide.z, slack = offset(guide)
        let upwards = guide.y - max(0.01, length * length - aside * aside - slack * slack).squareRoot() - pivot - bailRise
        let pour = on(t, 2.95, 3.50, 4.66, 5.19), take = transfer(t)
        let goalTilt = tip(take), off = lip(Point3(x: 0, y: 0, z: 0), goalTilt)
        let goalY = 1.273 + floor * 0.046 - off.y, goalZ = 0.668 - off.z
        // The hanging pail lags behind the lever before the hand steadies it.
        let cable = asin(clamp((guide.z - swing) / length, -1, 1))
        let drift = 0.83 * cable * (on(t, 1.76, 2.05, 2.38, 2.92) + step(5.48, 5.78, t))
        let sway = 0.32 * drift, bow = 0.89 * drift
        let bail = pour * goalTilt + 0.12 * on(t, 2.94, 3.09, 5.12, 5.23) + bow
        let y = mix(upwards, goalY, pour) + pivot * (1 - cos(sway)) + bailRise * (1 - cos(bow))
        let z = mix(swing, goalZ, pour) - pivot * sin(sway) - bailRise * sin(bow)
        var f = WinchFrame(t: t, floor: floor)
        hang(Point3(x: 0, y: y, z: z), pour * goalTilt + sway, bail, guide, into: &f)
        // He lifts the flask clear of the stone and then crosses above the ledge.
        let up = on(t, 0.43, 1.00, 5.48, 5.91), place = on(t, 1.31, 1.97, 4.68, 5.16), over = on(t, 0.99, 1.45, 5.04, 5.48)
        let jarY = mix(mix(0.94 + floor, 0.993, up), 0.943 + 0.012 * floor, place)
        f.jar = Point3(x: -0.32 * (1 - place), y: jarY, z: mix(1, 0.753, over))
        f.jarWeight = on(t, 0.30, 0.43, 5.90, 6.00)
        f.mouth = Point3(x: f.jar.x, y: f.jar.y + jarHeight, z: f.jar.z)
        let grip = Point3(x: f.jar.x - jarHandle, y: f.jar.y + jarHandleY, z: f.jar.z), toJar = on(t, 0.02, 0.30, 6.08, 6.40)
        f.left = Point3(x: mix(-0.309, grip.x, toJar), y: mix(0.76 + floor, grip.y, toJar), z: mix(1.06, grip.z, toJar))
        f.leftGrip = on(t, 0.30, 0.43, 5.91, 6.08)
        // The hand slides back up the rope between the pulls and then takes the bow of the pail.
        let again = step(1.67, 1.99, t), reach = step(0.05, 0.55, t), change = step(2.62, 2.89, t)
        let hand = Point3(x: mix(0.24, f.handle.x + gripX, change), y: mix(high - 0.175 - draw + 0.268 * again, f.handle.y, change),
                          z: mix(0.635, f.handle.z, change))
        f.bailGrip = step(2.62, 2.93, t) - step(5.25, 5.63, t)
        f.right = Point3(x: mix(mix(0.332, hand.x, reach), 0.332, step(5.49, 6.05, t)),
                         y: mix(mix(0.77 + floor, hand.y, step(0.015, 0.495, t)), 0.77 + floor, step(5.79, 6.32, t)),
                         z: mix(mix(1.068, hand.z, step(0.19, 0.55, t)), 1.068, step(5.26, 5.81, t)))
        f.right.y += 0.21 * on(t, 5.28, 5.72, 5.72, 6.32)
        f.rightGrip = on(t, 0.55, 0.69, 1.64, 1.72) + on(t, 1.91, 1.99, 2.54, 2.62) + on(t, 2.89, 2.95, 5.15, 5.26)
        f.fill = 0.23 + 0.12 * (step(0.86, 1.20, t) - take)
        f.flow = flow(t)
        f.level = transfer(t - 0.18)
        f.splashAt = plunge
        return f
    }

    /// What the rig does `seconds` after he lets go of it, or nil when all is still. The hero is never held.
    /// - `lift`: how far a jump has taken him up. - `walk`: the step he took on the ground, in the plane of the well.
    static func release(_ start: WinchFrame, _ seconds: Double, lift: Double = 0, walk: Vec2? = nil) -> WinchFrame? {
        let elapsed = max(0, seconds.isNaN ? 0 : seconds), t = start.t + elapsed, lowering = start.t >= 5.26
        if elapsed >= 1.55 || lowering && t >= duration { return nil }
        let tail = start.t > startFlow && start.t < filled ? 0.18 : 0
        let letGo = 1 - step(0, 0.13, elapsed), jumped = lift > 0 && lift.isFinite && elapsed > 0
        let pose = lowering ? frame(t, floor: start.floor) : start
        // A rising thigh pushes the flask off the belt, a step pulls it off the kerb.
        let belt = jumped && start.jarWeight > 0 ? rise(0.84, 0.96, pose.jar.z) * (1 - step(0.16, 0.42, elapsed)) : 0
        let sway = belt * rise(0.085, 0.33, lift), side = belt * rise(0.173, 0.37, lift), knee = belt * rise(0.36, 0.48, lift)
        let step2 = walk.flatMap { elapsed > 0 && ($0.x + $0.z).isFinite ? $0 : nil }
        let carry = step2 != nil && start.jarWeight > 0 ? rise(0.80, 0.96, pose.jar.z) * (1 - step(0.16, 0.32, elapsed)) : 0
        var dx = 0.0, dy = 0.0, dz = 0.0
        func follow(_ p: Point3) -> Point3 {
            Point3(x: p.x - 0.047 * side - 0.023 * knee + dx, y: p.y + 0.005 * sway + dy, z: p.z - 0.063 * sway - 0.011 * knee + dz)
        }
        if carry != 0, let walk = step2 {
            let clear = carry * rise(0.003, 0.064, elapsed)
            dx = carry * clamp(walk.x, -0.23, 0.14) + 0.052 * clear
            dy = 0.060 * clear
            dz = carry * clamp(walk.z, -0.054, 0.19) - 0.072 * clear
            let jar = follow(pose.jar), edge = max(0, 0.95 * 0.95 - jar.x * jar.x).squareRoot()
            dz += max(0, edge - jar.z) * (1 - rise(rim + 0.019, rim + 0.038, jar.y))
        }
        let window = on(start.t, 2.71, 2.815, 5.4, 5.6), fading = 1 - step(0.10, 0.37, elapsed)
        let byJump = jumped ? (0.19 - 0.122 * rise(0.06, 0.62, start.tilt)) * window * rise(0.025, 0.225, lift) * fading : 0
        let onFoot = step2 != nil ? 0.165 * window * (1 - rise(0.06, 0.55, start.tilt)) * rise(0.006, 0.066, elapsed) * fading : 0
        let recoil = max(byJump, onFoot)

        func released(_ from: WinchFrame) -> WinchFrame {
            var f = from
            if sway != 0 || carry != 0 {
                f.jar = follow(pose.jar)
                f.mouth = follow(pose.mouth)
                f.left = follow(pose.left)
            }
            f.t = t
            f.releaseAt = start.t
            f.flow = 0
            f.level = min(transfer(start.t), transfer(t - 0.18))
            f.leftGrip = start.leftGrip * letGo
            f.rightGrip = start.rightGrip * letGo
            f.bailGrip = start.bailGrip * letGo
            f.jarWeight = start.jarWeight * (1 - step(tail, tail + 0.16, elapsed))
            return f
        }
        if lowering {
            var f = released(pose)
            f.line = bend(pose.line, recoil)
            return f
        }
        if start.t < 0.64 {
            guard elapsed < 0.18 else { return nil }
            var f = released(start)
            f.splashAt = nil
            return f
        }
        // The pull runs down along its own curve and then the pail falls back into the pool.
        let brake = start.t >= 0.96 && start.t < 2.64 ? 0.32 : 0.20, u = clamp(elapsed / brake)
        let hold = frame(start.t + 0.5 * brake, floor: start.floor)
        let coast = 0.5 * brake * (u + sin(.pi * u) / .pi)
        let moving = u == 1 ? hold : frame(start.t + coast, floor: start.floor)
        let height = max(0, hold.bucket.y - rest)
        let delay = brake + (0.39 - brake) * rise(0.28, 0.45, hold.bucket.z)
        let drop = 0.36 + 1.08 * (2 * height / 9.81).squareRoot(), contact = delay + drop, end = contact + 0.26
        if elapsed >= end { return nil }
        let dive = 0.048 * rise(0, 0.31, height)
        let y = mix(moving.bucket.y, rest - dive, rise(delay, contact, elapsed)) + dive * rise(contact, end, elapsed)
        let z = moving.bucket.z * (1 - step(0.025, min(contact, 0.74), elapsed))
        let settle = 1 - step(0, 0.49, elapsed)
        let tilt = min(moving.tilt, tip(transfer(start.t))) * settle
        let angle = atan2(moving.guide.z, beam - moving.guide.y) * (1 - step(0.08, contact, elapsed))
        var f = start
        hang(Point3(x: 0, y: y, z: z), tilt, tilt + (moving.bail - moving.tilt) * settle, lever(angle), into: &f)
        let hanging = f.line
        f = released(f)
        f.line = bend(hanging, recoil)
        f.fill = mix(start.fill, 0.23, rise(contact - 0.07, end, elapsed))
        // Inverse of the ease of the fall, at the height of the pool.
        let share = clamp((hold.bucket.y - water) / (height + dive))
        f.splashAt = hold.bucket.y > water ? start.t + delay + drop * (0.5 - sin(asin(1 - 2 * share) / 3)) : nil
        return f
    }

    /// The loose strand bows as the arm leaves it, and its end rises so that its length stays the same.
    private static func bend(_ line: [Point3], _ amplitude: Double) -> [Point3] {
        if amplitude == 0 { return line }
        let eye = line[1], q = line[2], neck = Point3(x: eye.x, y: eye.y - 0.060, z: eye.z)
        var out = [line[0], eye, neck], y = neck.y, prior = 0.0
        let span = (neck.y - q.y) / 8, side = 0.16, forward = (1 - side * side).squareRoot()
        for i in 1...8 {
            let d = amplitude * sin(Double(i) * .pi / 8), across = d - prior
            y -= (span * span - across * across).squareRoot()
            out.append(Point3(x: eye.x - side * d, y: y, z: eye.z - forward * d))
            prior = d
        }
        for p in line.dropFirst(3) { out.append(Point3(x: p.x, y: p.y + y - q.y, z: p.z)) }
        return out
    }
}

/// One instant of the well, as the renderer, the hands, the camera and the sound read it.
public struct WinchFrame: Equatable, Sendable {
    public var t, floor: Double
    /// When he let go, and when the pail meets the pool.
    public var releaseAt, splashAt: Double?
    /// The bronze eye at the end of the lever.
    public var guide = Point3(x: 0, y: 0, z: 0)
    /// Foot of the pail, its tilt, and the turn of its bow about `pivot`. `handle` is the middle of the bow.
    public var bucket = Point3(x: 0, y: 0, z: 0), pivot = Point3(x: 0, y: 0, z: 0), handle = Point3(x: 0, y: 0, z: 0)
    public var tilt = 0.0, bail = 0.0
    /// Foot of the flask, and how much of it is there: it comes from his belt.
    public var jar = Point3(x: 0, y: 0, z: 0), jarWeight = 0.0
    /// Where the palms are, how firmly they close, and how much the right hand has turned from the rope to the bow.
    public var left = Point3(x: 0, y: 0, z: 0), right = Point3(x: 0, y: 0, z: 0)
    public var leftGrip = 0.0, rightGrip = 0.0, bailGrip = 0.0
    /// Axle, eye and knot; and the strand that he pulls, from the drum to its loose end.
    public var rope: [Point3] = [], line: [Point3] = []
    public var turn = 0.0
    /// Water in the pail, leaving its lip, and in the flask.
    public var fill = 0.0, flow = 0.0, level = 0.0
    /// The low point of the tilted pail and the mouth of the flask.
    public var lip = Point3(x: 0, y: 0, z: 0), mouth = Point3(x: 0, y: 0, z: 0)
    init(t: Double, floor: Double) { self.t = t; self.floor = floor }
}

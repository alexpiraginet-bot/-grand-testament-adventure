// The legs of the donkey under a rider: port of src/donkey-gait.ts. Every hoof stays where it landed until it is lifted.
import Foundation

private let across = Double3(1, 0, 0), up = Double3(0, 1, 0), tau = 2 * Double.pi

/// Phase 0 is the strike of the left fore hoof. Bits 1, 2, 4, 8 and the hooves are left fore, right fore, left hind, right hind.
struct DonkeyStride {
    var phase = 0.0, cadence = 0.0, speed = 0.0, turn = 0.0, trot = 0.0
    var contacts = 15, strikes = 0
    var hooves: [Double3] = []
    /// Moves a point of the blanket from the idle pose to where it is now, in the frame of the animal.
    var body = Frame3()
    var bob = 0.0, sway = 0.0, pitch = 0.0, roll = 0.0
}

/// One solver for a mounted donkey. It works on the idle pose of the frame, after the animal was moved.
struct DonkeyGait {
    typealias Floor = (Double, Double) -> Double
    private static let seat = Double3(0.089, 1.002, 0.08), origin = Double3(0, 0.08370691, -0.00000029)
    /// The automatic names call one foreleg a spine. Then the ankle and the middle of the sole in the idle pose.
    private static let anatomy: [(bones: [String], ankle: Double3, sole: Double3)] = [
        (["tripo::Spine_2", "bone_8", "bone_9"], Double3(-0.046658, 0.134359, -0.264947), Double3(-0.081308, 0, -0.326587)),
        (["tripo::0_Right_Limb_0", "tripo::0_Right_Limb_1", "tripo::0_Right_Limb_2"], Double3(0.199400, 0.127019, -0.289553), Double3(0.201842, 0, -0.352799)),
        (["tripo::0_Left_Limb_1", "tripo::0_Left_Limb_2", "tripo::0_Left_Limb_3"], Double3(-0.022063, 0.146884, 0.477864), Double3(-0.055995, 0, 0.423506)),
        (["tripo::1_Right_Limb_1", "tripo::1_Right_Limb_2", "tripo::1_Right_Limb_3"], Double3(0.230157, 0.131290, 0.453260), Double3(0.243286, 0, 0.382158))]

    private struct Leg {
        let upper, lower, foot, parent: Int, isFore: Bool, side: Double
        // Measured in the idle pose, in the frame of the animal.
        let rest, home, offset, thigh, shin, pelvis: Double3
        let thighLength, shinLength, reach: Double
        let upperTurn, lowerTurn, footTurn, parentTurn: Rotation3
        /// One metre of the animal backwards and downwards, for the parent bone.
        let slide, drop: Double3
        var sole = Double3(), takeoff = Double3(), park = Double3(), hip = Double3(), target = Double3()
        var orientation = Rotation3(), lift = Rotation3(), parkTurn = Rotation3(), carrier: Rotation3
        var isGrounded = true, isEarly = false
        var launch = 0.0, delay = 0.0, duration = 0.0, rejoin = 0.0, lastPhase = 0.0, extent = 0.0
    }
    private var legs: [Leg]
    private let trunk, neck, head: Int, trunkRest, trunkParent, neckParent, headParent: Rotation3
    private(set) var stride = DonkeyStride()
    private var isStarted = false, isWalking = false
    private var heading = 0.0, lag = 0.25, elapsed = 0.0, motion = 0.0, lean = 0.0, tilt = 0.0, settle = 1.0, quiet = 0.0
    private var speed = 0.0, turn = 0.0, phase = 0.0, steer = 0.0, spin = 0.0, travel = 0.0, heave = 0.0
    private var root = Frame3(), last = Double3()

    init?(_ rig: AnimalRig) {
        guard let body = rig.bones(["tripo::Root", "tripo::Head_0", "tripo::Head_1"]) else { return nil }
        let idle = rig.pose(walking: 0, 0, idle: 0)
        (trunk, neck, head) = (body[0], body[1], body[2])
        let base = rig.frame(trunk, idle)
        trunkRest = base.turn
        trunkParent = rig.parentFrame(trunk, idle).turn
        neckParent = rig.parentFrame(neck, idle).turn
        headParent = rig.parentFrame(head, idle).turn
        legs = []
        for (i, part) in Self.anatomy.enumerated() {
            guard let b = rig.bones(part.bones), rig.parents[b[1]] == b[0], rig.parents[b[2]] == b[1], rig.parents[b[0]] >= 0 else { return nil }
            let hip = rig.frame(b[0], idle), knee = rig.frame(b[1], idle), ankle = rig.frame(b[2], idle), parent = rig.parentFrame(b[0], idle)
            let thigh = knee.at - hip.at, shin = ankle.at - knee.at, own = parent.turn.inverse
            guard thigh.length > 0.3, thigh.length < 0.42, shin.length > 0.2, shin.length < 0.3 else { return nil }
            legs.append(Leg(upper: b[0], lower: b[1], foot: b[2], parent: rig.parents[b[0]], isFore: i < 2, side: i % 2 == 0 ? -1 : 1,
                            rest: hip.at - base.at + Self.origin, home: part.sole, offset: part.ankle - part.sole, thigh: thigh.unit, shin: shin.unit,
                            pelvis: parent.at - base.at + Self.origin, thighLength: thigh.length, shinLength: shin.length,
                            reach: thigh.length + shin.length - 0.0005, upperTurn: hip.turn, lowerTurn: knee.turn, footTurn: ankle.turn, parentTurn: parent.turn,
                            slide: own.turning(Double3(0, 0, 1 / parent.size)), drop: own.turning(Double3(0, -1 / parent.size, 0)), carrier: parent.turn))
        }
        stride.hooves = legs.map(\.sole)
    }

    /// Two opposite feet must not meet on the same ground: the middle of the track stays free.
    private func clearTrack(_ l: Leg, _ p: inout Double3) {
        let inward = (l.home.x - root.inside(p).x) * l.side
        if inward > 0.042 {
            let correction = inward - 0.042 - 0.022 * tanh((inward - 0.042) / 0.022)
            p += root.turn.turning(Double3(l.side * root.size * correction, 0, 0))
        }
    }

    /// Where the hoof will land in `t` seconds on the arc that he rides, turned to the slope under the sole.
    private func landing(_ l: Leg, _ t: Double, _ floor: Floor, align: Double = 1, underfoot: Bool = false) -> (at: Double3, turn: Rotation3) {
        let arc = t * steer, mid = heading + arc * 0.5, way = abs(arc) < 1e-5 ? travel * t : travel * 2 * sin(arc * 0.5) / steer
        var turn = Rotation3(yaw: -arc) * root.turn, end = turn.turning(l.home * root.size) + root.at
        end.x += sin(mid) * way
        end.z -= cos(mid) * way
        if underfoot {
            var p = root.inside(l.sole)
            p.y = 0
            end = root.point(p)
        } else { clearTrack(l, &end) }
        end.y = floor(end.x, end.z)
        if align > 0 {
            let d = 0.04 * root.size, x = floor(end.x + d, end.z), z = floor(end.x, end.z + d)
            let normal = Double3(clamp((end.y - x) / d, -0.45, 0.45), 1, clamp((end.y - z) / d, -0.45, 0.45)).unit
            turn = turn.slerp(to: Rotation3(from: turn.turning(up), to: normal) * turn, align)
        }
        return (end, turn)
    }

    private func swing(_ l: inout Leg, _ u: Double, _ lift: Double, to end: (at: Double3, turn: Rotation3), _ floor: Floor) {
        let w = ease(u + 0.038 * sin(tau * u)), arc = sin(.pi * clamp(u))
        var p = l.takeoff.mixed(end.at, w)
        clearTrack(l, &p)
        l.sole = p
        let rise = root.size * lift * pow(arc, 1.46)
        l.sole.y = max(l.sole.y + rise, floor(l.sole.x, l.sole.z) + 0.65 * rise)
        l.orientation = l.lift.slerp(to: end.turn, w) * .aroundX(-1.75 * lift * arc * sin(tau * u))
        l.isGrounded = false
    }

    private mutating func land(_ l: inout Leg, _ i: Int, _ end: (at: Double3, turn: Rotation3)) {
        if !l.isGrounded { stride.strikes |= 1 << i }
        (l.sole, l.orientation, l.isGrounded) = (end.at, end.turn, true)
    }

    /// `pose` is the idle pose of this frame and comes back with the rider's gait. `at` is the animal in the world.
    mutating func apply(_ dt: Double, at place: Frame3, _ floor: Floor, _ rig: AnimalRig, _ pose: inout [Frame3]) {
        root = place
        let scale = root.size, forward = root.turn.turning(Double3(0, 0, -1)), yaw = atan2(forward.x, -forward.z), angle = yaw - heading
        let movement = root.at - last
        let isNew = !isStarted || dt > 0.16 || movement.length > max(0.8, dt * 6)
        if isNew {
            (isStarted, isWalking) = (true, false)
            (motion, lean, tilt, steer, spin, travel, heave, phase, settle, lag) = (0, 0, 0, 0, 0, 0, 0, 0, 1, 0.25)
            (stride.trot, stride.bob, stride.sway, stride.pitch, stride.roll) = (0, 0, 0, 0, 0)
        }
        let previous = isNew ? 0 : speed
        turn = isNew ? 0 : clamp(atan2(sin(angle), cos(angle)) / dt, -3, 3)
        // On a straight way only the rounding of the numbers is left, and its sign must not move a hoof.
        if abs(turn) < 1e-9 { turn = 0 }
        heading = yaw
        speed = isNew ? 0 : clamp((movement.x * sin(yaw) - movement.z * cos(yaw)) / dt, -2, 4.5)
        last = root.at
        elapsed += dt
        travel = damped(travel, speed, 22, dt)
        steer = damped(steer, turn, 12, dt)
        spin = damped(spin, abs(turn), 17, dt)
        quiet = hypot(speed / scale, 0.55 * turn) > 0.015 ? 0 : quiet + dt
        let pace = hypot(speed / scale, 0.81 * spin), isMoving = quiet == 0 || isWalking && abs(previous) < 0.15 && quiet < 0.061
        let trot = ease((abs(speed) / scale - 1.3) / 0.7), cadence = mix(0.78 + 0.69 * pace, 1.35 + 0.315 * pace, trot)
        let duty = mix(0.69 - 0.14 * ease(pace / 1.4), clamp(0.57 - 0.069 * pace, 0.275, 0.44), trot), share = cadence * dt, offset = (1 - trot) * 0.25
        if isMoving {
            if !isWalking { (phase, lag) = (0.5 + 0.5 * duty * trot, offset) }
            phase = (phase + share).truncatingRemainder(dividingBy: 1)
            lag += clamp(offset - lag, -0.36 * share, 0.36 * share)
        }
        (stride.phase, stride.cadence, stride.speed, stride.turn) = (phase, isMoving ? cadence : 0, speed, turn)
        let before = stride.contacts, recovery = before == 15 ? 0 : 0.15, gain = ease(pace / 0.65)
        (stride.contacts, stride.strikes) = (0, 0)
        if isWalking && !isMoving { settle = 0 }
        if !isMoving { settle += dt }
        for i in legs.indices {
            var l = legs[i]
            if isNew {
                l.isGrounded = true
                land(&l, i, landing(l, 0, floor))
            } else if isMoving {
                step(&l, i, dt, cadence, duty, height: (0.024 + 0.042 * gain + 0.052 * trot) * (l.isFore ? 1 : 0.94) * ease(pace / 0.19), floor)
            } else if settle < 0.72 {
                // Steps in the air end first. Then the two diagonals come home one after the other.
                if isWalking {
                    let end = landing(l, 0, floor)
                    (l.takeoff, l.lift, l.park, l.parkTurn) = (l.sole, l.orientation.unit, end.at, end.turn)
                    l.delay = l.isGrounded ? recovery + (i == 0 || i == 3 ? 0 : 0.19) : 0
                    l.duration = l.isGrounded ? 0.17 : 0.14
                }
                let end = (at: l.park, turn: l.parkTurn), u = (settle - l.delay) / l.duration, far = (l.takeoff - end.at).length / scale
                if far < 0.001 || u >= 1 { land(&l, i, end) } else if u > 0 { swing(&l, u, min(0.052, far * 0.3), to: end, floor) }
            }
            if l.isGrounded { stride.contacts |= 1 << i }
            legs[i] = l
        }
        if isMoving && stride.contacts == 0 && trot < 0.05 && stride.trot < 0.2 { support(before, floor) }
        for i in legs.indices { legs[i].target = root.inside(legs[i].orientation.turning(legs[i].offset * scale) + legs[i].sole) }
        isWalking = isMoving
        carry(dt, previous: previous, gain: isMoving ? gain : 0, trot: isMoving ? trot : 0, cadence: cadence, duty: duty, rig, &pose)
        stride.hooves = legs.map(\.sole)
    }

    private mutating func step(_ l: inout Leg, _ i: Int, _ dt: Double, _ cadence: Double, _ duty: Double, height: Double, _ floor: Floor) {
        let f = (phase + [0, 0.5, 0.5 - lag, 1 - lag][i]).truncatingRemainder(dividingBy: 1)
        let reach = hypot(travel / root.size - l.home.x * steer, l.home.z * steer), lead = min(0.5 * duty / cadence, (l.isFore ? 0.207 : 0.225) / max(reach, 0.01))
        let d = root.inside(l.sole) - l.home, extent = hypot(d.x, d.z)
        // A hind leg could stay planted for another quarter of a cycle while the walk opens from a trot.
        let isTrailing = extent > (l.isFore ? 0.207 : 0.216) && extent > l.extent && f > 0.09
        let isClosing = -d.x * l.side > 0.060 && turn * l.home.z * l.side < 0, isCrossing = isWalking && f < l.lastPhase
        if isCrossing || !isWalking { l.isEarly = false }
        if !isWalking {
            // A short stop can end while a leg comes home: that landing is completed first.
            l.rejoin = !l.isGrounded && f < 0.4 ? 0.082 : 0
            if l.rejoin != 0 { (l.takeoff, l.lift) = (l.sole, l.orientation.unit) }
        }
        if l.rejoin > 0 {
            l.rejoin -= dt
            let end = landing(l, lead - f / cadence, floor)
            if l.rejoin <= 0 { land(&l, i, end) } else { swing(&l, 1 - l.rejoin / 0.082, 0.009, to: end, floor) }
        } else if !l.isGrounded && isCrossing {
            land(&l, i, landing(l, lead - f / cadence, floor))
        } else if !l.isEarly && (!l.isGrounded || f >= duty || isTrailing || isClosing) {
            if l.isGrounded || !isWalking {
                // Swift 6.4.4 with -O on x86 copies only x and z of a turn here: computed anew it arrives whole. FaunaTests finds it.
                (l.takeoff, l.lift) = (l.sole, l.orientation.unit)
                l.launch = isWalking && !isCrossing ? max(l.lastPhase, min(duty, f - cadence * dt * 0.3)) : max(0, f - cadence * dt)
            }
            let u = clamp((f - l.launch) / max(0.0001, 1 - l.launch))
            swing(&l, u, height, to: landing(l, (1 - f) / cadence + lead, floor, align: ease((u - 0.6) / 0.4)), floor)
        }
        (l.extent, l.lastPhase) = (extent, f)
    }

    /// Only a trot leaves the ground. When a sharp turn lifts the last hoof early, the weight goes to the one that comes down.
    private mutating func support(_ before: Int, _ floor: Floor) {
        var first = 0, keep = -1
        for i in legs.indices {
            let l = legs[i]
            if l.lastPhase > legs[first].lastPhase { first = i }
            if before & 1 << i != 0 {
                let d = root.inside(l.takeoff) - l.home
                if -d.x * l.side < 0.083 && hypot(d.x, d.z) < 0.235 { keep = i }
            }
        }
        if keep >= 0 {
            (legs[keep].sole, legs[keep].orientation, legs[keep].isGrounded) = (legs[keep].takeoff, legs[keep].lift, true)
            stride.contacts = 1 << keep
        } else {
            var l = legs[first]
            land(&l, first, landing(l, 0, floor, align: 1, underfoot: true))
            l.isEarly = true
            legs[first] = l
            stride.contacts = 1 << first
        }
    }

    /// The trunk follows the hooves, and then the legs reach from the trunk to them.
    private mutating func carry(_ dt: Double, previous: Double, gain: Double, trot: Double, cadence: Double, duty: Double, _ rig: AnimalRig, _ pose: inout [Frame3]) {
        motion = damped(motion, gain, 12, dt)
        stride.trot = damped(stride.trot, trot, 12, dt)
        lean = damped(lean, clamp(-turn * speed * 0.012, -0.05, 0.05), 7, dt)
        tilt = damped(tilt, clamp((speed - previous) / dt * 0.005, -0.027, 0.02), 8, dt)
        let cycle = phase * tau, walk = motion * (1 - stride.trot)
        stride.pitch = 0.014 * walk * sin(cycle * 2) + tilt
        stride.roll = 0.015 * walk * sin(cycle) + lean
        stride.sway = 0.012 * walk * cos(cycle) - 0.14 * lean
        // A damped spring, so that no change of gait throws the rider up.
        let frequency = 2 * tau * cadence, spring = 40.0, k = frequency / spring, wave = min(0.006 * motion + 0.010 * stride.trot, 9.4 / (frequency * frequency))
        let rest: Double = 0.0015 * (cos(elapsed * tau / 2.4) - 1) * (1 - motion), beat: Double = cos(2 * (cycle - .pi * duty + atan(k)))
        let goal: Double = rest - 0.011 * stride.trot - wave * (1 + k * k) * beat
        let gap = stride.bob - goal, rate = heave + spring * gap, decay = exp(-spring * dt)
        var bob = goal + (gap + rate * dt) * decay
        heave = (heave - spring * rate * dt) * decay
        let body = Rotation3.aroundX(stride.pitch) * .aroundZ(stride.roll)
        var shift = Self.seat - body.turning(Self.seat)
        shift.x += stride.sway
        for i in legs.indices {
            var l = legs[i]
            let reach = (l.target.z - l.rest.z) * motion
            l.hip = l.rest
            l.carrier = l.parentTurn
            if l.isFore {
                // The shoulder blade slides on the ribs.
                let slide = clamp(reach * 0.135, -0.038, 0.038)
                pose[l.upper].at += l.slide * slide
                l.hip.z += slide
            } else {
                let thigh = Rotation3.aroundX(clamp(-reach * 0.48, -0.15, 0.15))
                l.hip = thigh.turning(l.rest - l.pelvis) + l.pelvis
                l.carrier = thigh * l.parentTurn
                pose[l.parent].turn = (trunkRest.inverse * l.carrier).unit
            }
            l.hip = body.turning(l.hip) + shift
            func highest() -> Double {
                let dx = l.target.x - l.hip.x, dz = l.target.z - l.hip.z
                return l.target.y + max(0, l.reach * l.reach - dx * dx - dz * dz).squareRoot() - l.hip.y
            }
            var limit = highest()
            if l.isFore && bob > limit - 0.012 {
                let drop = clamp((bob - limit + 0.012) * 0.78, 0, 0.026)
                pose[l.upper].at += l.drop * drop
                l.hip += body.turning(Double3(0, -drop, 0))
                limit = highest()
            }
            bob = min(bob, limit)
            legs[i] = l
        }
        stride.bob = clamp(bob, -0.11, 0.05)
        shift.y += stride.bob
        stride.body = Frame3(at: shift, turn: body)
        pose[trunk].at = rig.parentFrame(trunk, pose).inside(stride.body.point(Self.origin))
        pose[trunk].turn = (trunkParent.inverse * body * trunkRest).unit
        for i in legs.indices {
            legs[i].hip.y += stride.bob
            reach(legs[i], body, &pose)
        }
        let nod = motion * (0.041 - 0.022 * stride.trot) * sin(2 * cycle - 0.55) - tilt * 0.65
        func bend(_ bone: Int, _ parent: Rotation3, _ axis: Double3, _ angle: Double) { pose[bone].turn = Rotation3(around: parent.inverse.turning(axis), angle) * pose[bone].turn }
        bend(neck, neckParent, across, nod)
        bend(neck, neckParent, up, -0.043 * steer)
        bend(head, headParent, across, -0.52 * nod)
    }

    private func reach(_ l: Leg, _ body: Rotation3, _ pose: inout [Frame3]) {
        let way = l.target - l.hip, d = clamp(way.length, abs(l.thighLength - l.shinLength) + 0.0001, l.reach), to = way.unit
        let along = (l.thighLength * l.thighLength - l.shinLength * l.shinLength + d * d) / (2 * d)
        // Knees fold forwards, hocks backwards.
        var pole = Double3(0, 0, l.isFore ? -1 : 1)
        pole = (pole - to * pole.dot(to)).unit
        let knee = to * along + pole * max(0, l.thighLength * l.thighLength - along * along).squareRoot(), shin = (to * d - knee).unit
        let upper = Rotation3(from: l.thigh, to: knee.unit) * l.upperTurn, lower = Rotation3(from: l.shin, to: shin) * l.lowerTurn
        pose[l.upper].turn = ((body * l.carrier).inverse * upper).unit
        pose[l.lower].turn = (upper.inverse * lower).unit
        pose[l.foot].turn = (lower.inverse * root.turn.inverse * l.orientation * l.footTurn).unit
    }
}

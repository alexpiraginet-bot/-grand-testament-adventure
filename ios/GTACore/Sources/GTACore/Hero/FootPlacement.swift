// Port of src/foot-gait.ts, src/foot-placement.ts and src/boarding-feet.ts: strides as long as the ground covered, soles that
// stay where they land on slopes and steps, a stop in two short steps, and the exact treads of the way into a boat.
// The clip keeps the time of body and sound; `cadence` of the first file is in Gait.swift.
import Foundation

/// The delivered walk of 7/3 s has two strides.
let strideSeconds = 7.0 / 6

struct GaitFrame {
    /// Share of a stride that a foot is on the ground, and how far the body moves meanwhile.
    let duty, travel: Double
    let run, load, strength: Double

    init(_ speed: Double, grade: Double, load: Double) {
        let rate = cadence(speed, grade: grade, load: load)
        let stride = rate > 0 ? speed * strideSeconds / rate : 0
        run = smoothstep(speed, 2.5, 4.3)
        // A shorter stride on stairs lets the leg behind leave a lower tread.
        let contact: Double = 0.83 + (0.026 - 0.012 * load) * run - 0.215 * smoothstep(abs(grade), 0.22, 0.48)
        duty = clamp(contact / max(0.01, stride), 0.22, 0.585)
        travel = stride * duty
        strength = smoothstep(speed, 0.04, 0.7)
        self.load = load
    }
}

/// Where one foot is in its stride. A foot on the ground moves back at the speed of the body; heel and toes roll around
/// the point that carries. `back` and `roll` are metres to the rear, angles are radians.
struct FootPath {
    let phase, swing, pitch, toePitch, back, roll, lift: Double
    let isStance: Bool

    /// `release` ends the contact early, so that a runner who slows down does not put the same foot down twice.
    init(_ clock: Double, isLeft: Bool, _ g: GaitFrame, release: Double) {
        let cycle = (clock - 0.256) / strideSeconds + (isLeft ? 0.5 : 0)
        phase = cycle - floor(cycle)
        let run = g.run, travel = g.travel
        let duty = g.duty - max(0, g.duty - release - 0.025) * (1 - smoothstep(phase, 0.44, 0.8))
        isStance = phase <= duty
        let t = clamp(phase / duty)
        swing = clamp((phase - duty) / (1 - duty))
        let toeOff = 0.58 + 0.251 * run, heel = 0.247 - 0.165 * run, arch = sin(.pi * swing)
        let angle: Double
        if isStance {
            angle = heel * (1 - smoothstep(t, 0, 0.26)) - toeOff * smoothstep(t, 0.61, 1)
        } else {
            angle = -toeOff + (heel + toeOff) * smoothstep(swing, 0.23, 0.93) - (0.14 + 0.11 * run) * arch
        }
        pitch = angle * g.strength
        toePitch = isStance ? max(-0.085, pitch * 0.84) : pitch * (0.134 + 0.675 * smoothstep(swing, 0, 0.3))
        // The same ground speed on both sides of a contact. The leg behind folds fast after toe-off and the heel brakes
        // before it lands.
        let rate = travel * (1 - duty) / duty
        let fold = 1 - 0.71 * smoothstep(swing, 0, 0.045) * (1 - smoothstep(swing, 0.16, 0.39))
        let stop = 1 - 0.84 * smoothstep(swing, 0.39, 0.75) * (1 - smoothstep(swing, 0.946, 1))
        let turn = min(0.56, rate) * (1 - run) + run * rate * stop * fold
        let place: Double = t - 0.43 + 0.038 * run - ease(swing)
        back = travel * place + turn * swing * (1 - swing) * (1 - 2 * swing)
        roll = heelRoll(pitch)
        let recovery: Double = 0.067 - 0.02 * g.load + 0.275 * (1 - smoothstep(swing, 0.19, 0.5)) + 0.043 * smoothstep(swing, 0.63, 0.86)
        lift = g.strength * pow(max(0, arch), 1.6 - 0.18 * run) * (0.073 + run * recovery)
    }
}
/// How far the ankle moves back when the foot rolls over its heel or its ball.
func heelRoll(_ pitch: Double) -> Double { 0.102 * sin(pitch) + (pitch > 0 ? 0.052 : -0.137) * (1 - cos(pitch)) }

/// The way between a pier and the helm: eight points in the world, `phase` counting the spans between them.
public struct BoardingSteps {
    public var phase: Double
    /// Seconds since he arrived at the last one.
    public var settle: Double
    public var isBackwards: Bool
    public var points: [Point3]
    /// Attitude of the boat in radians.
    public var yaw, roll, pitch: Double
    public init(phase: Double, settle: Double, isBackwards: Bool, points: [Point3], yaw: Double, roll: Double, pitch: Double) {
        self.phase = phase; self.settle = settle; self.isBackwards = isBackwards; self.points = points
        self.yaw = yaw; self.roll = roll; self.pitch = pitch
    }

    /// How much the treads lead the feet. The first braking step settles before he stands again.
    var weight: Double {
        guard points.count == 8 else { return 0 }
        return smoothstep(phase, 2.51, 3.12) * (1 - smoothstep(settle - (isBackwards ? 0 : 0.17), 0, 0.21))
    }

    /// Place of one sandal, the normal of what it stands on, its lift above it and its pitch.
    func tread(sign: Double) -> (point: Triple, normal: Triple, lift: Double, pitch: Double, isFront: Bool) {
        let p = points.map { Triple($0) }, t = phase
        func along(_ a: Triple, _ b: Triple) -> Triple {
            let e = b - a, k = -e.y / max(0.001, e.x * e.x + e.z * e.z)
            return Triple(e.x * k, 1, e.z * k).unit
        }
        // On the way back he faces the pier and leads with the other foot.
        let isFront = sign == (isBackwards ? -1 : 1)
        let q = Rotation3(yaw: yaw) * .aroundX(roll) * .aroundZ(pitch)
        let f = q.turning(.right), side = q.turning(.back), boatUp = q.turning(.up), deck = along(p[4], p[3])
        var from, to, normal: Triple, u: Double, arch = 0.078, isDescent = true
        if isFront {
            let board = p[5] + f * 0.078 + side * -0.043
            if t < 5 {
                from = p[3].mixed(with: p[4], 0.088) + f * 0.082
                to = board
                u = smoothstep(t, 3.53, 4.85)
                normal = deck.mixed(with: boatUp, u).unit
            } else {
                from = board
                to = p[7] + f * 0.034 + side * 0.111
                u = smoothstep(t, 5.89, 6.63)
                normal = boatUp
                arch = 0.11
            }
        } else {
            let edge = p[4].mixed(with: p[3], 0.216) + f * -0.082, floor = p[6] + f * -0.045 + side * -0.072
            if t < 3.64 {
                from = p[3].mixed(with: p[2], 0.26) + f * -0.061
                to = edge
                u = smoothstep(t, 2.68, 3.55)
                normal = along(p[2], p[3]).mixed(with: deck, u).unit
                arch = 0.112
                isDescent = false
            } else if t < 6 {
                from = edge
                to = floor
                u = smoothstep(t, 4.85, 5.88)
                normal = deck.mixed(with: boatUp, u).unit
            } else {
                from = floor
                to = p[7] + f * -0.017 + side * -0.109
                u = smoothstep(t, 6.58, 7)
                normal = boatUp
                arch = 0.034
                isDescent = false
            }
        }
        // The heel clears the edge above before the foot goes down.
        let swing = sin(.pi * u), height = mix(from.y, to.y, isDescent ? u * u : u)
        var point = from.mixed(with: to, isDescent ? 1 - pow(1 - u, 1.66) : u)
        point.y = height
        return (point, normal, 0.003 + arch * swing, isDescent ? swing * (isBackwards ? 0.42 : -0.38) : 0, isFront)
    }
}

/// Vertices of the sandals with the joints that move them, so that the real sole is what touches the ground.
struct SoleVertex {
    let parts: [(joint: Joint, weight: Double, point: Triple)]
    /// Where it is, as of the last refresh of its joints.
    var place: Triple {
        var p = Triple()
        for part in parts { p += part.joint.world.point(part.point) * part.weight }
        return p
    }
}

final class FootPlacement {
    typealias Ground = (_ x: Double, _ z: Double) -> Double
    fileprivate struct Contact { var x = 0.0, z = 0.0, pitch = 0.0, toe = 0.0, lift = 0.0 }

    final class Leg {
        let hip, knee, ankle, toe: Joint
        let isLeft: Bool
        /// 1 on the right, -1 on the left.
        let sign: Double
        fileprivate let thigh, shin: Double
        fileprivate var base: Triple
        fileprivate let shoe: Rotation3, tip: Rotation3
        /// Degrees to the left that it points in the world, on foot.
        var toward: Double { spotTurn * 180 / .pi }
        /// Lowest vertices of a coarse grid, and of a fine one for edges.
        fileprivate let coarse: [SoleVertex]
        let fine: [SoleVertex]
        fileprivate var pose, brake: Contact
        fileprivate var isSecond = false, duty = 1.0, phase = -1.0, retain = 0.0
        fileprivate var goal = Triple(), pole = Triple(), targetAnkle = Rotation3(), targetToe = Rotation3()
        fileprivate var plant = Triple(), isLocked = false, dx = 0.0, dz = 0.0
        fileprivate var lowest: SoleVertex?, anchor = Triple(), drift = Triple()
        fileprivate var floor = 0.0, gx = 0.0, gz = 0.0, isRough = false
        fileprivate(set) var isStance = false
        /// For a recorded walk. How far the foot is from where the recording has it, in the axes of the world, radians to the left; how
        /// much of that the swing has given back; what is left of an attitude from before the walk began.
        fileprivate var away = Triple(), awayTurn = 0.0, given = 1.0, left = Contact(), plantTurn = 0.0, isReleased = false
        /// When it had to leave the ground before its time, because the body was already too far ahead.
        fileprivate var early: Double?, swing = 0.0
        /// Radians that the heel behind him goes up further than in the recording, because his step is longer.
        fileprivate var push = 0.0
        /// How it stands while it waits for the other one, although the recording has it in the air already.
        fileprivate var kept: Contact?
        /// 0…1 while it turns over its ball: the heel is light then.
        fileprivate var twist = 0.0
        fileprivate(set) var isTwisted = false
        /// Seconds since it left the ground, and how much of the last push it keeps from one picture to the next.
        fileprivate var loose = 0.0, gives = 0.0
        /// The point of the sole under the ball of the foot. What turns over it holds this one in its place.
        let middle: SoleVertex
        /// From where a recorded foot in the air goes to where it will stand, when he stops or goes round a corner, and how far it turns for it.
        fileprivate var steer = Triple(), steerTurn = 0.0
        /// Where that is, from the point under the body.
        fileprivate var lands: Triple?
        /// What the real sole changed of the place of the ankle in the picture before, on the ground.
        fileprivate var settled = Triple()
        /// How far this leg alone drew the hips down in the picture before.
        fileprivate var short = 0.0
        fileprivate var isStepping = false
        /// Where it stands, from the point under the body, and its turn in the world. A step to a better place goes from 0 to 1.
        fileprivate var spot = Triple(), spotTurn = 0.0, step = 1.0, seconds = 0.3, from = (Triple(), 0.0, Contact())

        fileprivate init?(_ rig: Rig, isLeft: Bool, _ soles: [SoleVertex], home: Placement) {
            let side = isLeft ? "Left" : "Right"
            guard let hip = rig[side + "UpLeg"], let knee = rig[side + "Leg", under: hip], let ankle = rig[side + "Foot", under: knee],
                  let toe = rig[side + "ToeBase", under: ankle] else { return nil }
            thigh = hip.world.position.distance(to: knee.world.position)
            shin = knee.world.position.distance(to: ankle.world.position)
            guard (0.32...0.52).contains(thigh), (0.32...0.52).contains(shin) else { return nil }
            self.hip = hip; self.knee = knee; self.ankle = ankle; self.toe = toe; self.isLeft = isLeft
            sign = isLeft ? -1 : 1
            base = home.point(ankle.world.position)
            pose = Contact(x: base.x, z: base.z)
            brake = pose
            shoe = home.turn * ankle.world.turn
            tip = home.turn * toe.world.turn
            var cells: [Int: Int] = [:], edges: [Int: Int] = [:], low: [(SoleVertex, Double)] = [], dense: [(SoleVertex, Double)] = []
            func sample(_ map: inout [Int: Int], _ list: inout [(SoleVertex, Double)], _ cell: Int, _ v: SoleVertex, _ y: Double) {
                if let i = map[cell] { if list[i].1 > y { list[i] = (v, y) } } else { map[cell] = list.count; list.append((v, y)) }
            }
            func grid(_ x: Double, _ n: Double) -> Int { Int((x * n).rounded(.down)) }
            for v in soles {
                var foot = 0.0
                for part in v.parts where part.joint === ankle || part.joint === toe { foot += part.weight }
                if foot < 0.38 { continue }
                let p = home.point(v.place)
                if p.y > base.y - 0.048 { continue }
                sample(&cells, &low, grid(p.x, 28) + 256 * grid(p.z, 28), v, p.y)
                // At toe-off the upper lip of the sandal can reach a tread first.
                sample(&edges, &dense, grid(p.x, 88) + 256 * grid(p.z, 88) + 65536 * grid(p.y, 64), v, p.y)
            }
            let ball = base + Triple(0, 0, -0.145)
            guard let near = low.min(by: { hypot(home.point($0.0.place).x - ball.x, home.point($0.0.place).z - ball.z) < hypot(home.point($1.0.place).x - ball.x, home.point($1.0.place).z - ball.z) }) else { return nil }
            middle = near.0
            coarse = low.map(\.0)
            fine = dense.map(\.0)
        }
        /// Where a vertex would be if only the foot moved it. On some sandals the shin has a part in it, and pulled the foot along with every step.
        fileprivate func grip(_ v: SoleVertex) -> Triple {
            var p = Triple(), sum = 0.0
            for part in v.parts where part.joint === ankle || part.joint === toe { p += part.joint.world.point(part.point) * part.weight; sum += part.weight }
            return sum > 0 ? p * (1 / sum) : v.place
        }
        fileprivate func turn(_ node: Joint, along tip: Joint, to target: Triple) {
            let away = node.parent!.world.turn.inverse, now = node.turn.turning(tip.position.unit).unit
            node.turnBy(Rotation3(from: now, to: away.turning((target - node.world.position).unit)))
            node.refreshAlone()
            tip.refreshAlone()
        }
        fileprivate func orient(_ node: Joint, _ target: Rotation3) {
            node.turn = (node.parent!.world.turn.inverse * target).normalized
            node.refreshAlone()
        }
        fileprivate func solve() {
            let a = hip.world.position, reach = goal - a, axis = reach.unit
            let d = clamp(reach.length, abs(thigh - shin) + 0.01, thigh + shin - 0.001)
            turn(hip, along: knee, to: bentJoint(a, along: axis, d, thigh, shin, pole: pole))
            turn(knee, along: ankle, to: goal)
            orient(ankle, targetAnkle)
            orient(toe, targetToe)
        }
    }

    private let rig: Rig, ground: Ground
    let legs: [Leg]
    private let hipHeight: Double
    /// How far the hips may go above the clip, as long as both legs reach the ground: with it they carry him straight.
    private let rise: Double
    private var saved: KeptTurns
    private(set) var grade = 0.0
    /// How fast the hips go down to where the legs let them be, and what they still have to make good for since the ground under him was a step higher
    /// or lower from one picture to the next.
    private var sinking = 0.0, jolt = 0.0, jolting = 0.0
    /// Whether the hips go softly: on foot in a recorded walk, and neither on a gangway nor carried.
    private var bears = false
    /// Metres that a leg which carries keeps until it is straight. With less of it a knee snaps, with more the hips lie lower than they were recorded.
    private static let spare = 0.0075
    private var pace = 0.0, pelvis = 0.0, braking = 1.0, restart = 1.0, isActive = false
    private var origin = Triple(), yaw = Rotation3(), right = Triple.right, rear = Triple.back
    /// To the left, and whether he went on foot in the frame before.
    private var angle = 0.0, wasWalking = false, hasStood = false, isRecorded = false
    /// For a recorded walk: how fast he turns, to the left, and the way that he really goes, which in a turn is not the one that he faces.
    private var spin = 0.0, way = Triple.ahead, went = 0.0
    /// Radians to the left from the way that he goes to the one that he wants.
    private var course = 0.0, wanted = 0.0, off = 0.0
    /// And how far his way turned in this picture.
    private var bend = 0.0
    /// Metres that the hips go to the right while he steps round on the spot.
    private(set) var sidestep = 0.0
    /// 1 when the foot in the air should be down by now, because the other one cannot stay any longer.
    private(set) var hurry = 0.0

    /// On the standing pose, with a refreshed rig.
    init?(_ rig: Rig, soles: [SoleVertex], bearing: Bearing = .recorded, ground: @escaping Ground) {
        let home = rig.root.world.inverse
        guard let l = Leg(rig, isLeft: true, soles, home: home), let r = Leg(rig, isLeft: false, soles, home: home) else { return nil }
        self.rig = rig
        self.ground = ground
        legs = [l, r]
        rise = bearing == .command ? 0.05 : 0
        if bearing == .command {
            // Weight on both feet, one barely ahead of the other.
            let middle = (l.base.z + r.base.z) / 2
            for leg in legs { leg.base.z = mix(middle, leg.base.z, 0.3); leg.pose.z = leg.base.z; leg.brake = leg.pose }
        }
        hipHeight = home.point(l.hip.world.position.mixed(with: r.hip.world.position, 0.5)).y
        saved = KeptTurns(legs.flatMap { [$0.hip, $0.knee, $0.ankle, $0.toe] })
    }

    /// Playback rate of the walk, slower or faster with the slope under him.
    func rate(_ speed: Double, load: Double) -> Double { cadence(speed, grade: grade, load: load) }

    /// The foot that is farther back, or has less to do, takes the first step.
    /// Whoever flew has no place on the ground any more from which a foot would come.
    func leaveGround() { hasStood = false }
    var leadsWithLeft: Bool { legs[0].pose.z + 6 * legs[0].pose.lift >= legs[1].pose.z + 6 * legs[1].pose.lift }
    /// The foot that is in the air when somebody who stands sets off, and how far it is on its way. It goes on from there.
    var stepping: (isLeft: Bool, done: Double)? { legs.first { $0.step < 1 }.map { ($0.isLeft, $0.step) } }

    /// Where the two sandals are, the left one first.
    var soles: [Sole] {
        legs.map { leg in
            let turn = Rotation3(yaw: isRecorded ? leg.spotTurn : angle), toes = -turn.turning(.back)
            // The middle of the sandal is 66 mm ahead of the ankle and 19 mm outside of it.
            let at = (leg.isLocked ? leg.plant : Triple(leg.goal.x, 0, leg.goal.z)) + toes * 0.066 + turn.turning(.right) * (0.019 * leg.sign)
            return Sole(at: Point3(x: at.x, y: leg.floor, z: at.z), heading: atan2(toes.x, -toes.z), isDown: leg.isStance)
        }
    }

    func restore() { saved.giveBack(&isActive) }

    private func height(_ x: Double, _ z: Double, _ expected: Double, _ most: Double) -> Double {
        let h = ground(x, z)
        return h.isFinite && abs(h - expected) <= most ? h : expected
    }

    /// Slope below a whole footprint. Ledges without support and short steep gradients at a wall do not count.
    private func feel(_ leg: Leg) -> Rotation3 {
        if isOverStone {
            (leg.gx, leg.gz, leg.floor, leg.isRough) = (0, 0, origin.y, false)
            return Self.tilt(leg)
        }
        let x = leg.goal.x, z = leg.goal.z, mid = height(x, z, origin.y, 0.41)
        let fore = height(x - rear.x * 0.244, z - rear.z * 0.244, mid, 0.25), heel = height(x + rear.x * 0.089, z + rear.z * 0.089, mid, 0.2)
        let outer = height(x + right.x * 0.083, z + right.z * 0.083, mid, 0.2), inner = height(x - right.x * 0.083, z - right.z * 0.083, mid, 0.2)
        let sx = clamp((outer - inner) / 0.166, -0.43, 0.43), sz = clamp((heel - fore) / 0.333, -0.48, 0.48)
        leg.gx = right.x * sx + rear.x * sz
        leg.gz = right.z * sx + rear.z * sz
        leg.floor = mid
        let isSteep = abs(grade) > 0.24 || abs(sx) > 0.23 || abs(sz) > 0.23
        let bumps: [Double] = [fore + sz * 0.244, heel - sz * 0.089, outer - sx * 0.083, inner + sx * 0.083]
        leg.isRough = isSteep || bumps.contains { abs($0 - mid) > 0.003 }
        return Self.tilt(leg)
    }
    private static func tilt(_ leg: Leg) -> Rotation3 { Rotation3(from: .up, to: Triple(-leg.gx, 1, -leg.gz).unit) }

    /// Height of the lowest vertex of the sole above the ground.
    private func clearance(_ leg: Leg) -> (gap: Double, vertex: SoleVertex?) {
        var gap = Double.infinity, lowest: SoleVertex?
        for v in leg.isRough ? leg.fine : leg.coarse {
            let p = v.place
            let below = leg.isRough ? height(p.x, p.z, leg.floor, 0.25) : leg.floor + (p.x - leg.goal.x) * leg.gx + (p.z - leg.goal.z) * leg.gz
            if p.y - below < gap { gap = p.y - below; lowest = v }
        }
        return (gap, lowest)
    }

    /// How far the hips have to come down so that no leg that carries is stretched.
    /// Up to `most` above where they are.
    private func requiredOffset(_ run: Double, most: Double = 0, slack: Double = 0.004, tells: Bool = false) -> Double {
        var offset = most
        for leg in legs {
            let hip = leg.hip.world.position, g = leg.goal, whole = leg.thigh + leg.shin - slack - (isRecorded ? 0.013 : 0.007) * run
            let dx = hip.x - g.x, dz = hip.z - g.z
            let drop = max(0, whole * whole - dx * dx - dz * dz).squareRoot()
            // A recorded leg asks for its room before it lands, so that the hips do not drop with the strike.
            let free = isRecorded ? 1 - ease((leg.swing - 0.35) / 0.5) : 1
            // Whoever runs flies over it: a leg in the air does not pull him down until it is about to land.
            let flies = isRecorded && !leg.isStance ? run * (1 - ease((leg.swing - 0.7) / 0.3)) : 0
            let own = g.y + drop - hip.y + min(0.10, leg.pose.lift * (3 - 1.9 * run)) * free + flies
            if tells { leg.short = -own }
            offset = min(offset, own)
        }
        return offset
    }

    /// How far the hips may be above where they are for a leg that is shorter than it could be by `slack`. Before the real sole has been put down (`settled`) the
    /// few millimetres count by which it moved the ankle in the picture before.
    private func need(_ leg: Leg, _ slack: Double, settled: Triple = Triple()) -> Double {
        let hip = leg.hip.world.position, g = leg.goal + settled, whole = leg.thigh + leg.shin - slack, dx = hip.x - g.x, dz = hip.z - g.z
        return g.y + max(0, whole * whole - dx * dx - dz * dz).squareRoot() - hip.y
    }

    /// The same for one in the air at the moment when it comes down: the place is known by then, and also how high the hips will be.
    private func due(_ leg: Leg, _ l: RecordedGait.Landing, _ slack: Double) -> Double {
        let hip = leg.hip.world.position, whole = leg.thigh + leg.shin - slack, on = way * (went * l.time)
        let foot = leg.lands ?? way * l.ahead - Triple(-way.z, 0, way.x) * l.left, there = origin + on + foot, away = hip - origin + way * l.gain - foot
        let floor = height(there.x, there.z, origin.y, 0.41)
        // On a slope the ground takes him along. A tread that he is about to step on does not.
        let here = height(origin.x, origin.z, origin.y, 0.41), half = height(origin.x + on.x / 2, origin.z + on.z / 2, here, 0.41), then = height(origin.x + on.x, origin.z + on.z, here, 0.41)
        let slope = abs(half - (here + then) / 2) < 0.006 ? then - here : 0
        return floor - slope + 0.103 + max(0, whole * whole - away.x * away.x - away.z * away.z).squareRoot() - (hip.y + l.rise)
    }

    /// The hips of a recorded walk are where the recording has them, a little lower where his own legs do not reach that far. They go there softly: a leg in the
    /// air asks for its room in time before it lands, not for where it is just now, and one on the ground has a few millimetres left until it is straight.
    private func bear(_ gait: RecordedGait, _ dt: Double, up: Double, soft: Double, hard: Double, isWalking: Bool, required: Double) {
        var goal = isWalking ? up : required, most = Double.infinity
        for leg in legs {
            if leg.isStance {
                if isWalking { goal = min(goal, need(leg, soft, settled: leg.settled)) }
                most = min(most, need(leg, hard, settled: leg.settled))
            } else if isWalking, let l = gait.landing(isLeft: leg.isLeft), l.time < 0.22 {
                goal = min(goal, due(leg, l, min(soft, 0.0115)))
            }
        }
        let low = -0.16 - max(0, jolt), was = pelvis
        Self.settle(&pelvis, &sinking, to: clamp(goal, low, up), 20, dt)
        // The end of a leg that carries is the end. The hips keep a part of the speed that it gave them, or they would stop as hard as they went.
        if pelvis > max(low, most) {
            pelvis = max(low, most)
            if dt > 0 { sinking = min(sinking, max(-0.5, (pelvis - was) / dt)) }
        }
    }

    /// Towards `goal` without a jolt and without going past it, the same at any number of pictures a second.
    private static func settle(_ x: inout Double, _ v: inout Double, to goal: Double, _ y: Double, _ dt: Double) {
        let off = x - goal, c = (v + y * off) * dt, fade = exp(-y * dt)
        (x, v) = (goal + (off + c) * fade, (v - y * c) * fade)
        if abs(x - goal) < 1e-6, abs(v) < 1e-5 { (x, v) = (goal, 0) }
    }

    /// A stop in two short steps. Both feet at once would drag the one that carries.
    private func settle(_ leg: Leg) {
        let brake = leg.brake, t = ease((braking - (leg.isSecond ? 0.145 : 0)) / 0.172)
        leg.pose.x = mix(brake.x, leg.base.x, t)
        leg.pose.z = mix(brake.z, leg.base.z, t)
        leg.pose.pitch = brake.pitch * (1 - t)
        leg.pose.toe = brake.toe * (1 - t)
        let step = min(0.045, hypot(brake.x - leg.base.x, brake.z - leg.base.z) * 0.23) * sin(.pi * t)
        leg.pose.lift = brake.lift * (1 - (leg.isSecond ? ease(braking / 0.065) : t)) + step
        leg.isLocked = false
        leg.isStance = leg.pose.lift < 0.002
    }

    private func pass(_ speed: Double, _ dt: Double) {
        guard speed > 0.06 else {
            restart = 1
            grade.approach(0, 10, dt)
            if braking == 0 {
                func score(_ leg: Leg) -> Double { leg.pose.lift * 8 + abs(leg.pose.z - leg.base.z) }
                let first = score(legs[0]) > score(legs[1]) ? legs[0] : legs[1]
                for leg in legs { leg.brake = leg.pose; leg.isSecond = leg !== first }
            }
            braking += dt
            return
        }
        if braking > 0 && braking < 0.317 {
            // He goes on while a foot is still on its way to rest: blend from where it is.
            for leg in legs { leg.brake = leg.pose }
            restart = 0
        }
        restart = min(1, restart + dt / 0.14)
        if braking >= 0.317 { pace = speed } else { pace.approach(speed, 13, dt) }
        braking = 0
        func h(_ d: Double) -> Double { height(origin.x + rear.x * d, origin.z + rear.z * d, origin.y, 0.33) }
        grade.approach(clamp((h(0.34) - h(-0.34)) / 0.68, -0.56, 0.56), 12, dt)
    }

    private func stride(_ leg: Leg, _ path: FootPath, _ speed: Double, _ dt: Double, _ weight: Double) {
        let last = leg.pose, base = leg.base
        var p = Contact()
        p.x = mix(base.x, -0.018 + leg.sign * 0.078, weight)
        p.z = mix(base.z, path.back + 0.01 + clamp(grade * 0.29, -0.074, 0.074), weight)
        let goal = origin + right * p.x + rear * p.z
        if path.isStance && weight > 0.48 {
            if !leg.isLocked || path.phase < leg.phase { leg.plant = goal }
            // The pin gives way during a turn and lets go when he is somewhere else at once.
            let dx = leg.plant.x - goal.x, dz = leg.plant.z - goal.z, drift = hypot(dx, dz)
            let blend = drift > 0.54 ? 0 : min(1, 0.085 / max(0.001, drift))
            leg.dx = dx * blend
            leg.dz = dz * blend
            leg.plant = Triple(goal.x + leg.dx, origin.y, goal.z + leg.dz)
            leg.isLocked = true
        } else {
            if path.isStance || weight <= 0.48 { leg.dx = 0; leg.dz = 0 }
            leg.isLocked = false
        }
        let pin = 1 - ease(path.swing)
        p.x += (right.x * leg.dx + right.z * leg.dz) * pin
        p.z += (rear.x * leg.dx + rear.z * leg.dz) * pin + path.roll * weight
        p.lift = path.lift * weight
        p.pitch = path.pitch * weight
        p.toe = path.toePitch * weight
        if restart < 1 {
            let from = leg.brake, t = ease(restart)
            p = Contact(x: mix(from.x, p.x, t), z: mix(from.z, p.z, t), pitch: mix(from.pitch, p.pitch, t),
                        toe: mix(from.toe, p.toe, t), lift: mix(from.lift, p.lift, t))
        }
        // Sudden speed can shorten a contact by a fifth of the stride. The foot still travels all of the way.
        let distance = hypot(p.x - last.x, p.z - last.z), limit = (3 + speed * 0.65) * dt
        if distance > limit {
            p.x = last.x + (p.x - last.x) * limit / distance
            p.z = last.z + (p.z - last.z) * limit / distance
        }
        leg.pose = p
        leg.isStance = path.isStance
    }

    // MARK: The feet of a recorded walk

    /// A foot that carries stays where it came down. In the air it goes back to where the recording has it.
    private func follow(_ leg: Leg, _ recorded: RecordedGait.Step, _ dt: Double, begins: Bool, _ run: Double, halts: Bool, lands: Double? = nil) {
        var step = recorded
        let flat = right * step.side - way * step.back + rear * clamp(grade * 0.29, -0.074, 0.074), last = leg.pose
        if step.phase < leg.phase - 0.5 || begins { leg.isReleased = false; leg.early = nil }
        // Whoever walks always has one foot on the ground: this one stays until the other has come down, and that one hurries.
        let other = leg === legs[0] ? legs[1] : legs[0], mayLeave = run >= 0.5 || begins || other.isStance
        var isKept = false
        // The body slows down or speeds up while he stands on it: the leg only reaches so far.
        if leg.isLocked, step.isDown, !leg.isReleased {
            var place = leg.plant - origin
            place.y = 0
            // And a foot that stands as steep as this on its toes has nothing left to push with.
            var ends = place.length < 1 && place.dot(rear) > 0.1 && (place.length > mix(0.49, 0.66, run) || last.pitch < mix(-0.9, -1.25, run))
            // Nor does he go down on his knee to leave a foot behind in a sharp turn.
            if run < 0.5, leg.short > 0.035, place.length > 0.25, place.dot(way) < 0.05 { ends = true }
            // Who runs leaves the ground when his leg is stretched up to the tip of the foot, and does not go down after it.
            let hip = leg.hip.world.position, back = place.dot(rear) + heelRoll(-1.25)
            if run > 0.5, back > 0.1, hypot(back, hip.y - leg.floor - 0.146) > leg.thigh + leg.shin { ends = true }
            if ends, mayLeave { leg.isReleased = true; leg.early = step.phase } else if ends { hurry = 1 }
        } else if leg.isLocked, leg.isStance, !mayLeave {
            isKept = true
            leg.isReleased = true
            leg.early = step.phase
            hurry = 1
        }
        leg.swing = leg.early.map { clamp((step.phase - $0) / max(0.05, 1 - $0)) } ?? step.swing
        if begins {
            leg.away = leg.spot - flat - Rotation3(yaw: leg.spotTurn).turning(.back) * step.roll
            leg.awayTurn = turnBetween(angle + step.turn, leg.spotTurn)
            leg.left = Contact(pitch: last.pitch - step.pitch, toe: last.toe - step.toes, lift: last.lift - step.lift)
            leg.given = ease(step.swing / 0.85)
            leg.swing = step.swing
            leg.isLocked = false
            if !hasStood { (leg.away, leg.awayTurn, leg.left) = (Triple(), 0, Contact()) }
        }
        leg.isStance = step.isDown && !leg.isReleased || isKept
        if isKept {
            // Its heel goes on rising, or a leg that is stretched already would drag it along.
            var stays = leg.kept ?? Contact(pitch: last.pitch + leg.push, toe: last.toe)
            if stays.pitch > -1.1, leg.kept != nil { stays.pitch = max(-1.1, stays.pitch - 3 * dt) }
            leg.kept = stays
            (step.pitch, step.toes, step.lift, step.roll) = (stays.pitch, stays.toe, 0, heelRoll(stays.pitch))
        } else if let was = leg.kept {
            leg.kept = nil
            leg.left = Contact(pitch: was.pitch - step.pitch, toe: was.toe - step.toes, lift: -step.lift)
            leg.away += Rotation3(yaw: leg.spotTurn).turning(.back) * (heelRoll(was.pitch) - step.roll)
        }
        // The other one hurries before this one is far away.
        if leg.isStance, leg.isLocked, !other.isStance, run < 0.5, !halts, lands == nil {
            let hip = leg.hip.world.position, time = 0.4 * (1 - other.swing), far = 0.29 + 0.05 * went
            // He speeds up again towards where he wants to go.
            let then = leg.plant - Triple(hip.x, leg.plant.y, hip.z) - way * (went * time) - Rotation3(yaw: course).turning(way) * (max(0, min(2 * time, wanted - went)) * time)
            let turns = smoothstep(max(abs(course), abs(turnBetween(leg.plantTurn, angle + step.turn))), 0.15, 0.4)
            // Straight ahead only when his step gets longer than the legs are: the hips would drop into it.
            let l = hypot(then.x, then.z), long = smoothstep(l, 0.44, 0.55) * smoothstep(other.swing, 0.35, 0.6)
            hurry = max(hurry, smoothstep(l, far, far + 0.12) * turns, long)
        }
        if leg.isStance {
            if !leg.isLocked {
                leg.plant = origin + flat + leg.away + leg.steer
                leg.plantTurn = angle + step.turn + leg.awayTurn + leg.steerTurn
                (leg.steer, leg.steerTurn) = (Triple(), 0)
                // Where the leg does not reach from hips that go on as they do he puts it down a little shorter, and does not drop to it.
                if hasStood, !halts, lands == nil {
                    let hip = leg.hip.world.position, back = Rotation3(yaw: leg.plantTurn).turning(.back) * step.roll, away = leg.plant + back - hip, long = leg.thigh + leg.shin - Self.spare
                    let high = hip.y + pelvis + sinking * dt - origin.y - 0.103, side = away - way * away.dot(way), room = max(0, long * long - high * high - side.x * side.x - side.z * side.z).squareRoot()
                    leg.plant -= way * clamp(away.dot(way) - room, 0, 0.05)
                }
                leg.isLocked = true
            }
            // Round a corner the heel that comes up takes the foot round over its ball, or it would stay behind across his way: with
            // the heel towards where he came from the leg reaches much farther.
            let from = leg.plant - origin, far = run < 0.5 ? smoothstep(hypot(from.x, from.z), 0.13, 0.27) * (1 - smoothstep(from.dot(way), -0.05, 0.12)) : 0
            // Straight ahead it lies where the recording has it, a hand to the side of him, and that turns nothing.
            let ahead = far > 0 ? clamp(turnBetween(atan2(flat.x, flat.z), atan2(from.x, from.z)), -0.9, 0.9) * far * smoothstep(hypot(flat.x, flat.z), 0.06, 0.13) : 0
            let off = turnBetween(leg.plantTurn, angle + step.turn + ahead), wrung = run < 0.5 ? smoothstep(abs(turnBetween(leg.plantTurn, angle + step.turn)), 0.35, 0.7) : 0
            let up = max(far, wrung, smoothstep(-last.pitch, 0.03, 0.30)), isTurning = up > 0 && abs(off) > 0.2 && abs(off) < 2
            leg.isTwisted = run < 0.5 && abs(off) > 0.12
            leg.twist.approach(max(isTurning ? max(far, wrung) : 0, hurry), 14, dt)
            if isTurning {
                let ball = Triple.ahead * 0.137, new = leg.plantTurn + (off < 0 ? -1 : 1) * min(abs(off) - 0.2, 9 * up * dt)
                leg.plant += Rotation3(yaw: leg.plantTurn).turning(ball) - Rotation3(yaw: new).turning(ball)
                leg.plantTurn = new
            }
            // What held the ball in its place until now belongs to where the foot stands, or a long turn would tear it off.
            if leg.isTwisted { leg.plant += Triple(leg.drift.x, 0, leg.drift.z); leg.drift = Triple() }
            // It gives way where the leg ends, and stays behind when the body is somewhere else at once.
            var place = leg.plant - origin
            place.y = 0
            let l = place.length
            leg.away = l > 1 ? Triple() : place * min(1, mix(0.62, 0.74, run) / max(0.001, l)) - flat
            leg.awayTurn = clamp(turnBetween(angle + step.turn, leg.plantTurn), -0.9, 0.9)
            leg.plant = origin + flat + leg.away
            leg.plantTurn = angle + step.turn + leg.awayTurn
            leg.given = 0
        } else {
            if leg.isLocked { leg.isReleased = true }
            leg.isLocked = false
            (leg.twist, leg.isTwisted) = (0, false)
            let share = ease(leg.swing / 0.85), rest = leg.given < 1 ? clamp((1 - share) / (1 - leg.given)) : 0
            // It goes round with him: what it has left from where it stood is behind him and not in the same place of the world.
            leg.away = Rotation3(yaw: bend).turning(leg.away) * rest
            leg.awayTurn *= rest
            leg.given = max(leg.given, share)
            var there = flat, round = 0.0
            leg.lands = nil
            if let lands {
                // Who turns on his place puts it down where it belongs when he faces there.
                there = Rotation3(yaw: lands).turning(right * leg.base.x + rear * leg.base.z)
                round = lands - step.turn
                leg.lands = there
            } else if halts {
                // Whoever stops puts each foot down where he is going to stand, a little ahead as long as he still moves.
                there = right * leg.base.x + rear * leg.base.z + way * min(0.3, went * went / 7.4 + 0.02)
                leg.lands = there
            } else if run < 0.5 {
                // Whoever goes round a corner puts it down where he will be over it, and not on the way that he is about to leave.
                let bend = min(5.6 / max(went, 0.8), 4.5) * (0.22 + 0.35 * (1 - leg.swing)), ahead = clamp(course, -bend, bend)
                there = Rotation3(yaw: ahead).turning(Triple(-way.z, 0, way.x) * step.side - way * step.back)
                round = clamp(turnBetween(angle, atan2(-way.x, -way.z)) + 0.8 * ahead, -0.6, 0.6)
            }
            let near = ease((leg.swing - 0.1) / 0.75), soon = 1 - exp(-30 * dt)
            leg.steer = leg.steer.mixed(with: (there - flat) * near, soon)
            leg.steerTurn += (round * near - leg.steerTurn) * soon
        }
        // What it has left goes softly and not at once, or the knee would snap in the first picture off the ground.
        let fade = Self.rest(leg.loose + dt, 26) / Self.rest(leg.loose, 26)
        leg.gives = Self.rest(leg.loose + dt, 30) / Self.rest(leg.loose, 30)
        leg.loose = leg.isStance ? 0 : leg.loose + dt
        leg.left = Contact(pitch: leg.left.pitch * fade, toe: leg.left.toe * fade, lift: leg.left.lift * fade)
        leg.spotTurn = angle + step.turn + leg.awayTurn + leg.steerTurn
        // It rolls the way that it points, which in a bend is not where he goes.
        leg.spot = flat + leg.away + leg.steer + Rotation3(yaw: leg.spotTurn).turning(.back) * step.roll
        leg.pose = Contact(x: leg.spot.dot(right), z: leg.spot.dot(rear), pitch: step.pitch + leg.left.pitch, toe: step.toes + leg.left.toe,
                           lift: max(0, step.lift + leg.left.lift, leg.early == nil ? 0 : 0.05 * sin(.pi * leg.swing)))
        leg.step = 1
    }

    /// What is left after `t` seconds of something that comes to rest softly.
    private static func rest(_ t: Double, _ y: Double) -> Double { (1 + y * t) * exp(-y * t) }

    /// Nobody slides into his stance: one foot after the other steps to it, and also when he turns on the spot.
    private func stand(_ dt: Double, isCarried: Bool, rest: Double) {
        // A foot goes where the body will be when it carries it, so that he steps round instead of dragging both feet after him, and never past
        // where he wants to look.
        func lead(_ leg: Leg) -> Double {
            let time = leg.isStepping ? (1 - leg.step) * leg.seconds : leg.step < 1 ? leg.seconds : 0.3, soon = clamp(spin * (0.10 + time), -0.75, 0.75)
            return isCarried ? 0 : rest < 0 ? clamp(soon, max(rest, -0.75), 0) : clamp(soon, 0, min(rest, 0.75))
        }
        func goal(_ leg: Leg) -> Triple { Rotation3(yaw: lead(leg)).turning(right * leg.base.x + rear * leg.base.z) }
        func need(_ leg: Leg) -> Double {
            // A foot that is still in the air comes down before the other one leaves the ground.
            if leg.pose.lift > 0.004 { return 1 + leg.pose.lift }
            // The foot on the side that he turns to opens the way, or the other one would come round with its toes inwards.
            let opens = abs(spin) > 0.3 && abs(rest) > 0.25 && (spin < 0) == (leg.sign > 0)
            return leg.spot.distance(to: goal(leg)) + 0.16 * abs(turnBetween(angle, leg.spotTurn)) + (abs(leg.pose.pitch) > 0.12 ? 0.06 : 0) + (opens ? 0.04 : 0)
        }
        for leg in legs {
            // What held the sole in its place goes with him into the stance.
            if wasWalking, leg.isStance { leg.spot += Triple(leg.drift.x, 0, leg.drift.z) * leg.retain }
            leg.isLocked = false
            leg.isReleased = false
            if isCarried || !hasStood {
                // What carries him takes his feet along.
                let share = hasStood ? 1 - exp(-12 * dt) : 1
                leg.spot = leg.spot.mixed(with: goal(leg), share)
                leg.spotTurn += turnBetween(leg.spotTurn, angle) * share
                leg.pose.lift *= 1 - share; leg.pose.pitch *= 1 - share; leg.pose.toe *= 1 - share
                leg.step = 1
            } else if leg.step < 1 {
                leg.step = min(1, leg.step + dt / leg.seconds)
                let t = leg.step, u = ease(t), way = leg.from.0.distance(to: goal(leg)), arch = sin(.pi * t)
                leg.spot = leg.from.0.mixed(with: goal(leg), u)
                leg.spotTurn = leg.from.1 + turnBetween(leg.from.1, angle + lead(leg)) * u
                leg.pose.lift = leg.from.2.lift * (1 - u) + min(0.05, 0.018 + way * 0.12) * arch
                leg.pose.pitch = leg.from.2.pitch * (1 - u) - min(0.3, way) * 0.9 * sin(.pi * min(1, t * 1.25))
                leg.pose.toe = leg.from.2.toe * (1 - u)
            }
        }
        hasStood = true
        for leg in legs where leg.step >= 1 { leg.isStepping = false }
        // The next foot leaves when the first is down.
        if !isCarried, legs.allSatisfy({ $0.step >= 1 }), let leg = legs.filter({ $0.step >= 1 }).max(by: { need($0) < need($1) }), need(leg) > 0.055 {
            leg.from = (leg.spot, leg.spotTurn, leg.pose)
            leg.seconds = clamp(0.22 + 0.4 * leg.spot.distance(to: goal(leg)), 0.24, 0.38)
            leg.step = 0
            leg.isStepping = true
        }
        // His weight goes over the foot that stays, or he would lift the other one like a doll.
        sidestep.approach(legs.first { $0.step < 1 }.map { -0.034 * $0.sign } ?? 0, 13, dt)
        for leg in legs {
            // Never farther round than a hip turns.
            let round = turnBetween(angle, leg.spotTurn)
            if abs(round) > 0.8 { leg.spotTurn = angle + clamp(round, -0.8, 0.8) }
            leg.pose.x = leg.spot.dot(right)
            leg.pose.z = leg.spot.dot(rear)
            leg.isStance = leg.step >= 1 && leg.pose.lift < 0.004
        }
    }

    private func board(_ leg: Leg, _ steps: BoardingSteps, _ w: Double) {
        let s = steps.tread(sign: leg.sign), gx = -s.normal.x / s.normal.y, gz = -s.normal.z / s.normal.y
        // The middle of the sandal is 66 mm ahead of the ankle.
        let ahead = 0.066 + heelRoll(s.pitch), dx = rear.x * ahead - right.x * 0.019 * leg.sign, dz = rear.z * ahead - right.z * 0.019 * leg.sign
        let point = s.point + Triple(dx, dx * gx + dz * gz, dz)
        leg.goal = leg.goal.mixed(with: point, w)
        leg.floor = mix(leg.floor, point.y, w)
        leg.gx = mix(leg.gx, gx, w)
        leg.gz = mix(leg.gz, gz, w)
        leg.pose.pitch = mix(leg.pose.pitch, s.pitch, w)
        leg.pose.toe = mix(leg.pose.toe, s.pitch * 0.82, w)
        leg.pose.lift = mix(leg.pose.lift, s.lift, w)
        if steps.phase < 3.12 {
            // A wider stance around the bend of the gangway.
            let change = sin(w * .pi), shift = 0.026 * change * leg.sign
            leg.goal += right * shift
            leg.floor += shift * (leg.gx * right.x + leg.gz * right.z)
            leg.pose.lift += (s.isFront ? 0.006 : 0.008) * change
        }
        leg.isRough = false
    }

    /// He passes over a wall, and the ground is not to draw his hips down as soon as it is near enough.
    var isOverStone = false
    private func sink(_ dy: Double) {
        rig.visual.position.y += dy
        rig.visual.refresh()
    }
    private var middleOfHips: Double { (legs[0].hip.world.position.y + legs[1].hip.world.position.y) * 0.5 - origin.y }

    /// `weight` 1 walks, 0 stands. `clock` is the time in the clip.
    /// `rest` radians to the left of him lies where he wants to go.
    /// With `gait` the feet go as it was recorded. `isCarried` when something else than the ground moves him. He `settles` with the last step of a recorded stop.
    func apply(_ speed: Double, _ dt: Double, weight: Double, clock: Double, load: Double, boarding: BoardingSteps?, gait: RecordedGait? = nil, isCarried: Bool = false, settles: Bool = false, rest: Double = 0, wanted: Double = 0) {
        saved.keep()
        isActive = true
        rig.root.refresh()
        let isWalking = speed > 0.06 || settles, before = (origin, angle)
        let flew = !bears
        bears = gait != nil && boarding == nil && !isCarried
        // A foot that was down a moment before he touched the ground stood on nothing: it finds its place now.
        let touches = bears && flew
        if touches { for leg in legs { leg.isLocked = false } }
        origin = rig.root.world.position
        yaw = rig.root.world.turn
        right = yaw.turning(.right)
        rear = yaw.turning(.back)
        pass(speed, dt)
        let g = GaitFrame(pace, grade: grade, load: load), tread = boarding?.weight ?? 0
        angle = atan2(rear.x, rear.z)
        if gait != nil, dt > 0 {
            var moved = origin - before.0
            moved.y = 0
            went = moved.length / dt
            // A kerb lifts the point under him at once, and on the steps of a house it goes over one steep slope after the other. His hips take the way in the
            // middle, that of the ground ahead of and behind him, and are where they belong again within a quarter of a second. Who is set down elsewhere climbed nothing.
            let step = origin.y - before.0.y, apart = step - grade * moved.dot(rear)
            if hasStood, !isCarried, !isOverStone, went < 9, abs(apart) > 0.001 + 0.2 * moved.length, abs(step) < 0.3 { jolt -= apart }
            Self.settle(&jolt, &jolting, to: 0, 10, dt)
            if jolt != 0 { sink(jolt) }
            spin.approach(hasStood && went < 9 ? clamp(turnBetween(before.1, angle) / dt, -6, 6) : 0, 14, dt)
            // He steps along his real way as soon as it is one.
            let real = went > 0.1 && went < 9 ? turnBetween(angle, atan2(-moved.x, -moved.z)) * smoothstep(went, 0.1, 0.5) : 0
            // Who turns back has his way behind him at one moment and ahead of him at the next. No foot jumps after it.
            let old = before.1 + off
            if hasStood { off += clamp(real - off, -8 * dt, 8 * dt) } else { off = real }
            bend = hasStood && wasWalking ? clamp(turnBetween(old, angle + off), -0.3, 0.3) : 0
            way = Rotation3(yaw: off).turning(-rear)
            (course, self.wanted) = (turnBetween(off, rest), wanted)
        }
        let steps = gait.map { gait in legs.map { gait.step(isLeft: $0.isLeft) } }
        hurry = 0
        isRecorded = gait != nil
        let turns = gait?.walk.isTurning == true
        if gait != nil, !isWalking { stand(dt, isCarried: isCarried, rest: rest) } else { sidestep.approach(turns ? legs.first { !$0.isStance }.map { -0.034 * $0.sign } ?? 0 : 0, 9, dt) }
        for (i, leg) in legs.enumerated() {
            if let step = steps?[i] {
                if isWalking { follow(leg, step, dt, begins: !wasWalking, gait?.run ?? 0, halts: gait?.walk.kind == .halt, lands: turns ? gait?.walk.landing(leg.isLeft ? 0 : 1, left: rest) : nil) }
                if step.phase < leg.phase || !isWalking { leg.lowest = nil; leg.drift = Triple() }
                leg.retain = 1 - ease((isWalking ? leg.swing : step.swing) / 0.16)
                leg.phase = step.phase
                let floor = leg.floor, stood = leg.isStance && leg.isLocked
                aim(leg, boarding, tread, facing: Rotation3(yaw: leg.spotTurn))
                // The foot that alone carries him stays on the edge it stands on. When the ankle goes over it the ground below is a whole step lower.
                if bears, !touches, isWalking, stood, leg.isStance, floor - leg.floor > 0.03, !legs[1 - i].isStance {
                    leg.goal.y += floor - leg.floor
                    leg.floor = floor
                }
                leg.pole = yaw.turning(isWalking ? step.knee : Triple(leg.sign * 0.16, 0, -1))
                continue
            }
            let path = FootPath(clock, isLeft: leg.isLeft, g, release: leg.duty)
            leg.duty = !isWalking || weight < 0.86 || path.phase > 0.8 ? 1 : min(leg.duty, g.duty)
            if isWalking { stride(leg, path, speed, dt, weight) } else { settle(leg) }
            if path.phase < leg.phase || !isWalking { leg.lowest = nil; leg.drift = Triple() }
            leg.retain = 1 - ease(path.swing / 0.16)
            leg.phase = path.phase
            aim(leg, boarding, tread, facing: yaw)
            leg.pole = yaw.turning(Triple(leg.sign * 0.16, 0, -1))
        }
        (wasWalking, hasStood) = (isWalking, true)
        let run = (gait?.run ?? g.run) * weight
        // The hips are lowest in the middle of a contact and highest between two, not as in the clip.
        if run > 0.0001, gait == nil {
            let wave = cos(4 * .pi * (legs[1].phase - g.duty * 0.49))
            let low = 0.068 + 0.031 * wave
            sink(run * (hipHeight - low - 0.008 * load - middleOfHips))
        }
        if tread > 0 { sink(tread * (hipHeight - 0.032 - middleOfHips)) }
        if isRecorded, isWalking, tread == 0 { for leg in legs { pushOff(leg, weight, dt, gait?.run ?? 0) } }
        let up = rise * (1 - tread) * (gait == nil ? 1 : 1 - weight), slack = isRecorded && isWalking ? mix(0.004, 0.0105, weight * (1 - run)) : rise > 0 ? 0.0012 + 0.0022 * weight : 0.004
        let flex = gait != nil ? up : up - (0.023 * (1 - run) + 0.12 * abs(grade)) * weight * ease((pace - 0.55) / 1.7)
        let required = clamp(requiredOffset(run, most: up, slack: slack, tells: true), -0.16, up)
        let hard = mix(rise > 0 ? 0.0012 : 0.004, Self.spare, weight)
        if bears, let gait { bear(gait, dt, up: up, soft: slack + 0.013 * run, hard: hard, isWalking: isWalking, required: min(required, flex)) } else {
            pelvis.approach(min(required, flex), 13, dt)
            pelvis = min(required, pelvis)
            sinking = 0
        }
        sink(pelvis)
        for leg in legs { plant(leg, gait == nil ? run : 1) }
        let extra = clamp(bears ? legs.reduce(0) { $1.isStance ? min($0, need($1, hard)) : $0 } : requiredOffset(run, slack: slack), min(0, -0.16 - max(0, jolt) - pelvis), 0)
        if extra < -0.0001 { pelvis += extra; sink(extra) }
        for leg in legs {
            if gait != nil, isWalking, !leg.isStance {
                // His leg behind and ahead of him stays a little bent. A leg that is quite straight snaps.
                let hip = leg.hip.world.position, way = leg.goal - hip, l = way.length, whole = leg.thigh + leg.shin
                let most = whole * mix(0.99, mix(0.99, 0.962, run), smoothstep(leg.swing, 0, 0.12) * (1 - smoothstep(leg.swing, 0.8, 1)))
                let near = 0.5 * (l + most - ((l - most) * (l - most) + 0.0004).squareRoot())
                leg.goal = hip + way * (near / l)
            }
            leg.solve()
            if let v = leg.lowest { leg.anchor = isRecorded ? leg.grip(v) : v.place }
            // A steep edge can move from heel to toe when the leg is too short.
            if leg.isRough {
                let gap = clearance(leg).gap
                if gap < -0.002 { leg.goal.y = leg.ankle.world.position.y - gap + 0.002; leg.solve() }
            }
        }
    }

    /// A step that is longer than the recorded one would draw the hips down to the foot behind him. The heel goes up instead, over the ball that stays.
    private func pushOff(_ leg: Leg, _ share: Double, _ dt: Double, _ run: Double) {
        let hip = leg.hip.world.position, whole = (leg.thigh + leg.shin) * 0.992, pitch = leg.pose.pitch, back = Rotation3(yaw: leg.spotTurn).turning(.back)
        func ankle(_ push: Double) -> Triple {
            // The real sole gives less height than the straight line to the ball that `aim` starts from: without this the hips sink before every step.
            let p = pitch - push, roll = heelRoll(p) - heelRoll(pitch), high = p < 0 ? 0.103 * cos(p) - 0.098 * sin(p) : 0.103
            return leg.goal + back * roll + Triple(0, high - (pitch < 0 ? 0.103 * cos(pitch) - 0.12 * sin(pitch) : 0.103), 0)
        }
        let behind = (leg.goal - hip).dot(back), hold = leg.isStance ? 1 : 1 - ease(leg.swing / 0.4)
        var low = 0.0, high = 0.0
        // The heel of a runner begins to rise before the leg is stretched, or it would shoot up in a single picture.
        let far = ankle(0).distance(to: hip), soft = 0.08 * run, most = 0.5 * (far + whole - ((far - whole) * (far - whole) + soft * soft).squareRoot())
        if behind > 0.1, hold > 0, far > most + 1e-6 {
            high = clamp(1.25 + pitch, 0, mix(0.42, 0.9, max(run, leg.twist)))
            for _ in 0..<7 { let m = (low + high) / 2; if ankle(m).distance(to: hip) > most { low = m } else { high = m } }
        }
        // A heel that would have to shoot up within a picture has left the ground already, and so has a foot that he cannot reach on its tip: the hips
        // would drop to it.
        if run > 0.5, leg.isStance, high > leg.push + 0.32 || behind > 0.1 && ankle(high).distance(to: hip) > whole + 0.004 {
            leg.isReleased = true
            leg.early = leg.phase
            leg.isStance = false
            high = min(high, leg.push)
        }
        // The foot behind him leaves when its leg is stretched, and does not draw the hips down to it. Whoever walks has his other one down by then.
        let other = leg === legs[0] ? legs[1] : legs[0]
        if bears, leg.isStance, run >= 0.5 || other.isStance, behind > 0.2, (ankle(high) + leg.settled).distance(to: hip + Triple(0, pelvis, 0)) > leg.thigh + leg.shin - Self.spare + 0.001 {
            leg.isReleased = true
            leg.early = leg.phase
            leg.isStance = false
        }
        // Off the ground nothing pushes any more.
        if run < 0.5, !leg.isStance { high = min(high, leg.push + 4 * dt) }
        leg.push = max(high * share * smoothstep(behind, 0.1, 0.2) * hold, leg.isStance ? min(0.18, max(0, 0.5 + pitch)) * leg.twist : leg.push * leg.gives)
        guard leg.push > 0.0005 else { return }
        let goal = ankle(leg.push)
        leg.pose.pitch -= leg.push
        leg.targetAnkle = Self.tilt(leg) * Rotation3(yaw: leg.spotTurn) * .aroundZ(leg.sign * 0.047) * .aroundX(0.1396 + leg.pose.pitch) * leg.shoe
        leg.goal = goal
    }

    /// Where the ankle goes and how foot and toes lie, on the ground that is there.
    private func aim(_ leg: Leg, _ boarding: BoardingSteps?, _ tread: Double, facing: Rotation3) {
        leg.goal = origin + right * leg.pose.x + rear * leg.pose.z
        var tilt = feel(leg)
        if tread > 0, let boarding { board(leg, boarding, tread); tilt = Self.tilt(leg) }
        // A recorded heel rises far, where a straight line would put the ankle much too high.
        let high = isRecorded && leg.pose.pitch < 0 ? 0.103 * cos(leg.pose.pitch) - 0.12 * sin(leg.pose.pitch) : 0.103 + max(leg.pose.pitch * 0.05, -leg.pose.pitch * 0.103)
        leg.goal.y = leg.floor + leg.pose.lift + high
        // The ball stays down while the heel rises, then the toes flex freely.
        let local = tilt * facing * .aroundZ(leg.sign * 0.047)
        leg.targetAnkle = local * .aroundX(0.1396 + leg.pose.pitch) * leg.shoe
        leg.targetToe = local * .aroundX(0.0698 + leg.pose.toe) * leg.tip
    }

    /// First solution, then what the real sole says about it: its gap to the ground, and how far its lowest point has slid.
    private func plant(_ leg: Leg, _ held: Double) {
        leg.solve()
        let aimed = leg.goal
        leg.settled = Triple()
        let isHeld = leg.isStance && leg.isLocked && held > 0.001 && !leg.isRough
        if isHeld, let v = leg.lowest {
            var drift = leg.anchor - (isRecorded ? leg.grip(v) : v.place)
            drift.y = 0
            let l = drift.length
            leg.drift = l * l > 0.0081 ? Triple() : l > 0.053 ? drift * (0.053 / l) : drift
        }
        let low = clearance(leg)
        leg.lowest = isHeld ? low.vertex : nil
        leg.goal.y = leg.ankle.world.position.y + clamp(leg.pose.lift + 0.001 - low.gap, isRecorded ? -0.10 : -0.065, leg.isRough ? 0.20 : 0.06)
        if leg.retain != 0 && held != 0 && !leg.isRough {
            let dx = leg.drift.x * leg.retain * held, dz = leg.drift.z * leg.retain * held
            leg.goal += Triple(dx, dx * leg.gx + dz * leg.gz, dz)
        }
        if bears, leg.isStance {
            leg.settled = leg.goal - aimed
            // At an edge the lowest point of the sole changes from the heel to the toes and back, by a whole step.
            if leg.isRough { leg.settled = Triple(0, clamp(leg.settled.y, -0.03, 0.03), 0) }
        }
    }
}

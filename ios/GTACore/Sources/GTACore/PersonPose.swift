// Animation of the 31-joint figures: src/portrait-pose.ts, src/street-reaction-pose.ts, src/portage-grip.ts and the
// blending of src/portrait-actor.ts. Everything is computed; there are no clips to load.
import Foundation

typealias Quat = SIMD4<Double>
typealias Triple = SIMD3<Double>

private let still = Quat(0, 0, 0, 1)
private func multiply(_ a: Quat, _ b: Quat) -> Quat {
    let x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y
    let y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x
    let z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w
    let w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z
    return Quat(x, y, z, w)
}
private func inverse(_ q: Quat) -> Quat { Quat(-q.x, -q.y, -q.z, q.w) }
private func turn(_ q: Quat, _ v: Triple) -> Triple {
    let tx = 2 * (q.y * v.z - q.z * v.y), ty = 2 * (q.z * v.x - q.x * v.z), tz = 2 * (q.x * v.y - q.y * v.x)
    return Triple(v.x + q.w * tx + q.y * tz - q.z * ty, v.y + q.w * ty + q.z * tx - q.x * tz, v.z + q.w * tz + q.x * ty - q.y * tx)
}
/// Intrinsic X, then Y, then Z.
private func quaternion(_ e: Triple) -> Quat {
    let c1 = cos(e.x / 2), c2 = cos(e.y / 2), c3 = cos(e.z / 2)
    let s1 = sin(e.x / 2), s2 = sin(e.y / 2), s3 = sin(e.z / 2)
    return Quat(s1 * c2 * c3 + c1 * s2 * s3, c1 * s2 * c3 - s1 * c2 * s3, c1 * c2 * s3 + s1 * s2 * c3, c1 * c2 * c3 - s1 * s2 * s3)
}
private func about(x a: Double) -> Quat { Quat(sin(a / 2), 0, 0, cos(a / 2)) }
private func about(y a: Double) -> Quat { Quat(0, sin(a / 2), 0, cos(a / 2)) }
private func about(z a: Double) -> Quat { Quat(0, 0, sin(a / 2), cos(a / 2)) }
private func matrix(_ q: Quat, _ t: Triple, _ s: Triple = Triple(1, 1, 1)) -> Mat4 {
    Mat4(translation: Float3(Float(t.x), Float(t.y), Float(t.z)), rotation: Float4(Float(q.x), Float(q.y), Float(q.z), Float(q.w)),
         scale: Float3(Float(s.x), Float(s.y), Float(s.z)))
}

/// One leg in the sagittal plane, in units of body height. The planted foot does not slide.
/// `ahead` is how far the feet stand before the hips; with `haste` the steps are those of a run, longer and higher.
func solveStep(phase: Double, weight: Double, sink: Double, ahead: Double = 0, haste: Double = 0) -> (thigh: Double, knee: Double, ankle: Double, toe: Double, offset: Double) {
    let cycle = phase / (2 * .pi), u = cycle - floor(cycle)
    let swing = u > 0.5
    let t = swing ? (u - 0.5) * 2 : u * 2
    let rise = swing ? sin(t * .pi) : 0
    let push = max(0, (t - 0.7) / 0.3)
    let roll = weight * (swing ? 0.33 * sin(t * 2 * .pi) * rise : 0.215 * push * push)
    let offset = weight * 0.149 * (1 + 0.6 * haste) * (swing ? 2 * (t * t * (3 - 2 * t)) - 1 : 1 - 2 * t)
    let y = 0.471 - sink - weight * (0.047 + 0.1 * haste) * rise * rise - max(0, roll) * 0.061
    let z = offset - 0.002 + ahead
    let d = (y * y + z * z).squareRoot()
    let l1 = 0.23608, l2 = 0.23514
    let upper = atan2(z, y) + acos(clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1))
    let bend = acos(clamp((d * d - l1 * l1 - l2 * l2) / (2 * l1 * l2), -1, 1))
    let thigh = atan2(0.006, 0.236) - upper
    let knee = bend - atan2(0.006, 0.236) - atan2(0.008, 0.235)
    return (thigh, knee, roll - thigh - knee, -max(0, roll) * 0.8, offset)
}

struct BodyPose {
    var stride = 0.0, move = 0.0, time = 0.0, look = 0.0
    var greeting = 0.0, serve = 0.0, work = 0.0, carry = 0.0, talk = 0.0
    /// Bent over the ground, with the hands at the plants.
    var stoop = 0.0
    /// 1 when he runs.
    var haste = 0.0
    /// The head inclined before somebody.
    var bow = 0.0
    /// In the right hand.
    var tool: Tool?
}

private struct Skeleton {
    var hips = Triple()
    var angle = [Triple](repeating: Triple(), count: 31)

    mutating func pose(_ rig: PersonRig, _ p: BodyPose) {
        let h = rig.height, male = rig.male
        let stride = p.stride, move = p.move, time = p.time, look = p.look, work = p.work, carry = p.carry, talk = p.talk
        let sway = sin(stride) * move, fwd = cos(stride) * move
        let reach = p.serve + work, handling = carry + reach
        let wave = sin(time * 2 * .pi / 3.8), busy = 0.5 - 0.5 * cos(time * 2 * .pi / 2.8)
        // The seat goes back as the chest comes down, so that the weight stays over the feet.
        let bent = p.stoop, seat = 0.112 * bent, haste = p.haste * move, tilt = 0.56 * bent + 0.2 * haste
        let sink = move * (0.005 + 0.0215 * pow(cos(stride), 2)) + 0.092 * bent + haste * (0.034 - 0.02 * pow(sin(stride), 2))
        hips = Triple(0.012 * h * sway, (0.525 - sink + 0.00094 * move) * h, -seat * h)
        angle[0] = Triple(tilt, -0.067 * fwd, -0.019 * sway)
        angle[1] = Triple(0.017 + 0.024 * move + reach * (0.024 + 0.09 * busy), 0.066 * fwd + 0.11 * look, 0.018 * sway)
        angle[2] = Triple(-0.008 + 0.009 * wave + 0.045 * reach, 0.08 * fwd + 0.12 * look, 0.01 * sway)
        angle[3] = Triple(-0.006 + 0.004 * wave, 0.039 * fwd + 0.11 * look, -0.017 * sway)
        angle[4] = Triple(-0.014 - move * 0.018 + 0.062 * reach, 0.18 * look - 0.047 * fwd, 0.013 * sin(time * 1.38))
        let nod = 0.005 + 0.014 * sin(time * 2.3) + 0.04 * reach + 0.048 * talk * sin(time * 4.2)
        angle[5] = Triple(nod, 0.48 * look - 0.067 * fwd + 0.051 * sin(time * 1.57), -0.025 * cos(time * 1.36))
        if bent > 0 {
            let give = 0.035 * sin(time * 1.9)
            angle[1].x += bent * (0.4 + give)
            angle[2].x += bent * 0.27
            angle[3].x += bent * 0.17
            angle[4].x -= 0.13 * bent
            angle[5].x -= bent * (0.16 + give)
        }
        angle[5].x -= 0.13 * haste
        if p.bow > 0 {
            // Whoever is bent already has less left to bow.
            let bow = p.bow * (1 - 0.7 * bent)
            angle[3].x += 0.05 * bow
            angle[4].x += 0.14 * bow
            angle[5].x += 0.26 * bow
        }
        angle[6] = Triple(talk * (0.014 + 0.018 * (1 + sin(time * 16.1) * sin(time * 5.71))), 0, 0)
        for side in [1.0, -1.0] {
            let j = side > 0 ? 7 : 19
            let phase = stride + (side < 0 ? .pi : 0)
            let step = solveStep(phase: phase, weight: move, sink: sink, ahead: seat + 0.045 * side * bent, haste: haste)
            angle[j] = Triple(step.thigh - tilt, 0, -0.016 * side * move - 0.05 * side * bent)
            angle[j + 1] = Triple(step.knee, 0, 0)
            angle[j + 2] = Triple(step.ankle, 0, 0)
            angle[j + 3] = Triple(step.toe, 0, 0)
            let hello = side < 0 ? p.greeting : 0
            let turn = side * fwd
            let sweep = side * work * sin(time * 2 * .pi / 2.8)
            let natural = 1 - min(1, handling + hello)
            angle[j + 4] = Triple(-0.07 * reach - 0.071 * hello, side * (0.048 * handling + 0.027 * wave), side * 0.052 * hello)
            let swing = 0.075 + (0.245 + 0.36 * haste) * turn * natural - 0.32 * carry
            let ease = rig.armEase ?? (male ? 0.23 : 0.166)
            angle[j + 5] = Triple(swing - (0.36 + 0.07 * busy) * reach - 0.135 * sweep - 0.82 * hello,
                                  -side * (0.012 + 0.103 * handling + 0.11 * hello),
                                  side * (-ease + 0.014 * wave + 0.4 * hello + 0.045 * handling))
            let elbow = -0.227 - 0.1 * move * (1 - turn) - 0.95 * haste * natural - 0.71 * carry - reach * (0.44 + 0.29 * busy) + 0.14 * sweep
            angle[j + 6] = Triple(elbow - hello * (1.43 + 0.064 * sin(time * 5.2)),
                                  -side * (0.055 + 0.217 * handling + 0.23 * hello),
                                  side * ((male ? -0.126 : -0.086) - 0.14 * handling + 0.177 * hello * sin(time * 6.7)))
            angle[j + 7] = Triple(0.05 + 0.069 * reach, side * (0.06 + 0.16 * reach), side * (0.039 + 0.165 * hello * cos(time * 8.1)))
            angle[j + 8] = Triple(-0.022, 0.032, -side * (0.113 + 0.137 * handling - 0.14 * hello))
            angle[j + 9] = Triple(-0.065, 0.05, -side * 0.04)
            if bent > 0 {
                // One hand holds, the other pulls and lays aside.
                let pull = 0.5 + 0.5 * sin(time * 2.6 + (side > 0 ? 0 : 1.9))
                angle[j + 4].x -= 0.1 * bent
                angle[j + 5].x -= bent * (1.16 + 0.17 * pull)
                angle[j + 5].z += side * 0.1 * bent
                angle[j + 6].x -= bent * (0.02 + 0.4 * pull)
                angle[j + 6].y -= side * 0.2 * bent
                angle[j + 7].x += 0.22 * bent
            }
            if let tool = p.tool, side < 0 {
                let on = max(bent, min(1, work)) * (1 - move), k = tool.stroke(time) * on
                switch tool {
                case .hoe:
                    // Out of the way of the face, and down to the soil.
                    angle[j + 5].x += 0.1 * on - 0.34 * k
                    angle[j + 5].z -= 0.2 * k
                    angle[j + 6].x += 0.12 * on - 0.62 * k
                case .mallet:
                    // Bent, he reaches out to the block before him.
                    angle[j + 5].x -= 0.22 * on + 0.44 * k + 0.5 * bent
                    angle[j + 6].x -= 0.18 * on + 0.92 * k + 0.12 * bent
                case .sickle:
                    angle[j + 5].y += 0.34 * on - 0.62 * k
                    angle[j + 6].x -= 0.22 * k
                }
                // The fingers close on the handle.
                angle[j + 8].z += 1.78
            }
            // Front and back of a long tunic lift with the leading and trailing leg.
            let lag = sin(phase - 0.53) * move
            let open = male ? 0.29 : 0.43
            angle[j + 10] = Triple(-step.thigh * open - 0.036 * lag - 0.018 * move, 0, 0)
            angle[j + 11] = Triple(-step.thigh * (open - 0.13) - 0.048 * lag + 0.074 * move, 0, 0)
        }
    }

    /// Recoil, nod and spoken answer, added to a fresh pose.
    mutating func acknowledge(_ r: StreetReaction) {
        func rise(_ x: Double) -> Double { x <= 0 ? 0 : x >= 1 ? 1 : x * x * (3 - 2 * x) }
        let t = r.elapsed, lean = r.lean
        let fold = r.strength * rise(t / 0.135) * rise((0.65 - t) / 0.515)
        let nod = rise((t - 0.48) / 0.23) * rise((1.14 - t) / 0.37)
        let response = t - brushReply
        let answer = r.spoken ? rise((response + 0.17) / 0.34) * rise((1.13 - response) / 0.46) : 0
        let voice = r.spoken ? rise(response / 0.09) * rise((brushEnd - 0.29 - t) / 0.29) : 0
        let tip = fold * lean
        angle[1] -= Triple(0.046 * fold - 0.028 * nod, 0.106 * tip, 0.098 * tip)
        angle[2].z -= 0.073 * tip
        angle[3].y -= 0.086 * tip
        angle[4].z += 0.051 * tip
        angle[6].x += voice * (0.022 + 0.018 * sin(17 * t) * sin(5.3 * t))
        angle[5] += Triple(0.145 * nod + 0.036 * fold + 0.058 * voice * sin(6.6 * response), 0.108 * tip, 0.077 * tip)
        for sign in [1.0, -1.0] {
            let arm = sign > 0 ? 12 : 24
            if sign != lean {
                angle[arm - 1].z += sign * 0.107 * fold
                angle[arm].x += 0.21 * fold
                angle[arm + 1].x -= 0.47 * fold
            } else {
                angle[arm].x -= 0.27 * answer
                angle[arm].z += sign * (0.061 * fold + 0.049 * answer)
                angle[arm + 1].x -= 0.96 * answer
                angle[arm + 1].y -= sign * 0.29 * answer
                angle[arm + 2].x += 0.13 * answer
            }
        }
    }
}

/// Hands fitted to the rim of the shared basket, one calibration for each figure.
private struct BasketGrip {
    static let joints = [11, 12, 13, 14, 15, 16, 23, 24, 25, 26, 27, 28]
    /// Basket radii, height and centre in millimetres below Spine2, then elbow and wrist angles.
    static let measures: [String: [Double]] = [
        "anciao": [143.7, 130.6, 120.4, -280.0, 365.8, 0.0658, 0.0673, -0.0021, -0.5851, 0.1397],
        "cordoeiro": [174.5, 132.8, 107.6, -245.2, 340.1, 0.0903, 0.0942, -0.0178, -0.1977, 0.0462],
        "escriba": [129.0, 131.0, 97.0, -274.0, 392.0, 0.137, 0.1305, -0.1152, -0.3747, 0.1737],
        "feirante": [166.0, 118.9, 114.0, -254.7, 349.1, 0.0665, 0.0615, -0.0081, -0.4603, -0.0424],
        "hortela": [145.3, 114.5, 97.0, -238.9, 362.1, 0.1135, 0.1262, -0.1956, -0.4458, -0.0954],
        "oleiro": [168.7, 127.0, 97.1, -243.1, 392.4, 0.1347, 0.1467, -0.2117, 0.061, 0.0659],
        "padeira": [187.0, 132.0, 97.0, -291.3, 359.0, -0.0076, -0.0459, 0.1068, -0.5526, -0.0857],
        "pescador": [168.6, 125.4, 97.0, -247.4, 398.8, -0.2124, -0.2116, -0.0743, -0.2756, 0.0727],
        "tecela": [166.3, 121.0, 117.3, -223.7, 391.8, 0.0181, 0.0374, 0.083, -0.491, -0.104],
        "viajante": [177.4, 123.7, 106.9, -313.3, 382.5, 0.0578, 0.0315, 0.0671, -0.4874, 0.198],
    ]
    let arms: [Quat]
    let size, at: Triple

    init?(_ spec: PersonSpec) {
        guard let m = Self.measures[spec.id] else { return nil }
        var skeleton = Skeleton()
        skeleton.pose(spec.rig, BodyPose(carry: 1))
        var q = skeleton.angle.map(quaternion)
        for (j, sign, reach) in [(11, 1.0, m[5]), (23, -1.0, m[6])] {
            let upper = multiply(q[j], q[j + 1]), fore = multiply(upper, q[j + 2])
            q[j + 2] = multiply(multiply(inverse(upper), about(y: sign * reach)), fore)
            let wrist = multiply(multiply(about(y: sign * m[7]), about(x: m[9])), about(z: sign * m[8]))
            q[j + 3] = multiply(multiply(multiply(inverse(fore), wrist), fore), q[j + 3])
        }
        arms = Self.joints.map { q[$0] }
        size = Triple(m[0], m[2], m[1]) * 0.001
        at = Triple(0, m[3], m[4]) * 0.001
    }
}

/// Figure-level data shared by everybody who wears it.
public final class PersonFigure {
    public let spec: PersonSpec
    fileprivate let parents: [Int]
    fileprivate let pivots, offsets: [Triple]
    fileprivate let grip: BasketGrip?
    /// From the space of `ToolMesh` to the right hand of the mesh at rest.
    fileprivate let fist: Mat4
    /// Each finger is moved by one joint, so in a fist they are drawn shorter: the rest is folded in.
    fileprivate let fold: Mat4
    /// Recorded walks and how they fit these bones. Nil keeps the formulas.
    fileprivate let walks: (library: WalkLibrary, fit: WalkFit)?

    public init(_ spec: PersonSpec, walks library: WalkLibrary? = nil) {
        self.spec = spec
        let joints = spec.rig.joints
        let points = joints.map { Triple($0.pivot[0], $0.pivot[1], $0.pivot[2]) }
        parents = joints.map(\.parent)
        pivots = points
        walks = library.map { ($0, WalkFit($0) { points[StreetWalk.joints[$0.rawValue]] }) }
        offsets = joints.enumerated().map { $1.parent < 0 ? points[$0] : points[$0] - points[$1.parent] }
        grip = BasketGrip(spec)
        func single(_ v: Triple) -> Float3 { Float3(Float(v.x), Float(v.y), Float(v.z)) }
        let wrist = single(points[26]), knuckle = single(points[27]) - wrist, thumb = single(points[28]) - wrist
        let along = normalized(knuckle), ahead = normalized(thumb - along * dot(thumb, along)), palm = cross(ahead, along)
        let at = wrist + knuckle * 0.86 + palm * 0.024 - ahead * 0.026
        fist = Mat4(Float4(palm, 0), Float4(-along, 0), Float4(ahead, 0), Float4(at, 1))
        // About the knuckle: 0.46 of the length, and 0.66 of what they bend at rest, which is not the same in all the figures.
        let root = single(points[27])
        func folded(_ v: Float3) -> Float3 { v - along * (0.54 * dot(v, along)) - palm * (0.34 * dot(v, palm)) }
        fold = Mat4(Float4(folded(Float3(1, 0, 0)), 0), Float4(folded(Float3(0, 1, 0)), 0), Float4(folded(Float3(0, 0, 1)), 0), Float4(root - folded(root), 1))
    }
}

/// A body and what it does in one moment.
struct FigureState {
    /// Under the feet.
    var at: Point3
    var height, build, heading: Double
    var speed = 0.0, stride = 0.0, time = 0.0, phase = 0.0, look = 0.0
    var gesture = Gesture.idle, attention = 0.0, bow = 0.0
    /// Wants the finest street mesh.
    var isNear = false
    var reaction: StreetReaction?
    var load = false
    var tool: Tool?
    /// A piece of bread is in his right hand. Where he takes it and how far his hand has gone there, and how far it is at his mouth.
    var hasBread = false, takes: (at: Point3, share: Double)?, bites = 0.0
    var manner = Manner.common
    /// What he lies on leans: how much lower his right side and his front are, for each metre.
    var slant = (side: 0.0, end: 0.0)
}

/// As three.js turns one rotation into another: the short way, at an even rate.
private func slerp(_ a: Quat, _ b: Quat, _ t: Double) -> Quat {
    var dot = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w, to = b
    if dot < 0 { to = Quat(-b.x, -b.y, -b.z, -b.w); dot = -dot }
    if dot < 0.9995 {
        let theta = acos(dot), s = sin(theta)
        return a * (sin((1 - t) * theta) / s) + to * (sin(t * theta) / s)
    }
    let q = a * (1 - t) + to * t, x = q.x * q.x + q.y * q.y, y = q.z * q.z + q.w * q.w
    return q * (1 / (x + y).squareRoot())
}

/// The body of one person on screen. Keeps the blending between gestures.
public final class PersonActor {
    /// 0 is the portrait mesh; 1, 2 and 3 are the levels of the street mesh. −1 before the first update.
    public private(set) var level = -1
    /// Model space (facing +Z) to world, with the person's own height and breadth.
    public private(set) var root = Mat4.identity
    /// Skinning matrices in model space: world position = root × joints[j] × vertex, blended by weight.
    public private(set) var joints = [Mat4](repeating: .identity, count: 31)
    /// Places the shared basket mesh in model space, when the person carries one.
    public private(set) var basket: Mat4?
    /// Places the mesh of what he holds in model space.
    public private(set) var tool: Mat4?
    /// The closed right hand in the world: the palm looks to +x, the wrist is at +y and the thumb at +z.
    var fist: Mat4 { root * joints[26] * figure.fist }
    public let figure: PersonFigure

    private var skeleton = Skeleton()
    private var move = 0.0, hello = 0.0, serve = 0.0, work = 0.0, carry = 0.0, talk = 0.0, stoop = 0.0, bow = 0.0
    private var elapsed = 0.0
    private var gait: StreetWalk?
    /// How much faster than by himself he steps, so that he does not walk in step with the next one, and 0…1 since his last step while others see him walk.
    var tempo = 1.0
    /// Recordings lead his steps.
    var isLed: Bool { gait?.near?.leads == true }
    var beat: Double? {
        guard let g = gait, g.weight > 0.9, let near = g.near, near.leads else { return nil }
        return (near.phase * 2).truncatingRemainder(dividingBy: 1)
    }
    /// Where the ball of each foot is held, and how far that is from where the recording has it.
    /// `step` is 0…1 while somebody who stands puts it somewhere else, from `from`, and `lift` how far it is off the ground then, in metres.
    private struct Grip { var anchor: Vec2?, off = Vec2(0, 0), step: Double?, from = Vec2(0, 0), lift = 0.0, pivot = 3 }
    private var grips = [Grip(), Grip()]
    /// How far the hips come down so that both feet reach the ground, and how much is still missing.
    private var sink = 0.0, short = -1.0
    /// Angle and its rate of the cloth before and behind the left and the right leg.
    private var hems = [(Double, Double)](repeating: (0, 0), count: 4)
    private var local = [Quat](repeating: still, count: 31)
    private var world = [Quat](repeating: still, count: 31)
    private var place = [Triple](repeating: Triple(), count: 31)

    public init(_ figure: PersonFigure) { self.figure = figure }

    /// `distance` is from the camera, on the ground plane. `portrait` says that the close-up mesh is loaded.
    public func update(_ p: Resident, dt: Double, distance: Double, portrait: Bool) {
        update(FigureState(at: Point3(p.pos, y: p.y), height: p.height, build: p.build, heading: p.heading, speed: p.speed, stride: p.stride, time: p.time,
                           phase: p.phase, look: p.look, gesture: p.gesture, attention: p.attention, bow: p.bow, isNear: p.lod == 0, reaction: p.reaction, load: cargo(for: p) != nil,
                           tool: p.tool, hasBread: p.piece > 0, takes: p.takes > 0 ? (p.takesAt, p.takes) : nil, bites: p.bites, manner: figure.walks == nil ? .common : Manner.fitting(p)),
               dt: dt, distance: distance, portrait: portrait)
    }

    func update(_ p: FigureState, dt: Double, distance: Double, portrait: Bool) {
        let rig = figure.spec.rig
        let close = portrait && distance < (level == 0 ? 5.4 : 4.7)
        let next = close ? 0 : p.isNear ? 1 : distance < 17 ? 2 : 3
        let changed = next != level, isNew = level < 0
        level = next
        let scale = p.height / rig.height
        root = matrix(about(y: .pi - p.heading), Triple(p.at.x, p.at.y, p.at.z), Triple(scale * p.build, scale, scale * p.build))
        // Far figures are posed 18 times a second. Their phase follows the distance really walked.
        elapsed += dt
        if !changed && next == 3 && elapsed < 1.0 / 18 { return }
        let blend = 1 - exp(-8 * elapsed)
        func damp(_ v: inout Double, _ t: Double) { v = changed ? t : (1 - blend) * v + blend * t }
        damp(&move, min(1, p.speed / 0.73))
        damp(&work, p.gesture == .work ? 1 : 0)
        damp(&serve, p.gesture == .serve ? 1 : 0)
        // A back does not fold as fast as a hand rises.
        let low = p.gesture == .tend ? 1.0 : 0
        stoop = changed ? low : low + (stoop - low) * exp(-3.4 * elapsed)
        if stoop < 0.0005 { stoop = 0 }
        bow = changed ? p.bow : p.bow + (bow - p.bow) * exp(-3 * elapsed)
        if bow < 0.0005 { bow = 0 }
        damp(&carry, p.gesture == .carry ? 1 : 0)
        damp(&talk, p.gesture == .greet ? 1 : 0)
        // Nobody waves with a sickle or with his bread: he nods.
        damp(&hello, p.gesture == .greet && p.attention > 2.65 && p.tool == nil && !p.hasBread ? 1 : 0)
        var body = BodyPose(stride: p.stride, move: move, time: p.time + p.phase, look: -p.look, greeting: hello, serve: serve,
                            work: work, carry: carry, talk: talk, stoop: stoop, bow: bow, tool: p.tool)
        if let walks = figure.walks {
            body.move = 0
            var g = gait ?? StreetWalk(p.manner, seed: p.phase * 0.37)
            // Its numbers are not copied while there is only one of it.
            gait = nil
            g.become(p.manner)
            g.update(elapsed, at: p.at, heading: p.heading, leg: walks.fit.leg * scale, in: walks.library,
                     own: walks.fit, isClose: g.isClose(distance, p.isNear), isLoaded: p.load, wide: p.build, tempo: tempo)
            gait = g
            // Another mesh is no reason to let go of the ground.
            recorded(g, walks, body, reaction: p.reaction, dt: isNew ? 0 : elapsed)
        } else {
            skeleton.pose(rig, body)
            if let reaction = p.reaction { skeleton.acknowledge(reaction) }
            for j in 0..<31 { local[j] = quaternion(skeleton.angle[j]) }
        }
        elapsed = 0
        solve(load: p.load)
        // To the bread and to his mouth the hand goes from where shoulder and head are now.
        if let takes = p.takes { solve(load: p.load, reach: [reach(.init(.world, SIMD3(takes.at.x, takes.at.y, takes.at.z), pole: SIMD3(-0.5, -1, -0.2), weight: ease(takes.share)), 24, at: p, scale: scale)]) }
        else if p.bites > 0 { solve(load: p.load, reach: [reach(Self.bite(ease(p.bites)), 24, at: p, scale: scale)]) }
        tool = p.tool == nil ? nil : joints[26] * figure.fist
        if tool != nil || p.hasBread {
            // In eight of the ten figures the joint of the thumb holds some of the fingers too, so the two close as one.
            joints[27] = joints[27] * figure.fold
            joints[28] = joints[27]
        }
    }

    /// The bread at his lips.
    private static func bite(_ share: Double) -> StagePose.Spot {
        .init(.head, SIMD3(-0.028, -0.012, 0.088), fingers: SIMD3(0.75, 0.62, -0.1), palm: SIMD3(0.35, 0.1, -1), pole: SIMD3(-0.8, -1, 0.1), weight: share)
    }

    // MARK: Recorded walks

    /// The steps for the ear, as `Resident.stride` counts them. Nil for somebody who walks by the formulas.
    var steps: Double? { gait?.sound }

    /// The recorded body as he walks or waits, and on it what the formulas make of his hands, his back and his gaze.
    /// `scene` is the pose of somebody in a scene, and `own` how much of his legs and trunk it has: 0 while he walks or merely stands.
    private func recorded(_ g: StreetWalk, _ walks: (library: WalkLibrary, fit: WalkFit), _ body: BodyPose, reaction: StreetReaction?, scene: StageBody? = nil, own: Double = 0, dt: Double) {
        let w = g.weight
        var pelvis = Triple(), turns = [Quat](repeating: still, count: 31)
        func take(_ b: WalkFit.Body, _ share: Double) {
            world.withUnsafeMutableBufferPointer { world in
                for (part, j) in StreetWalk.joints.enumerated() { world[j] = b.turns[part] }
                // The recordings have two joints where the back of the figures has three.
                world[1] = slerp(world[0], world[2], 0.5)
                for j in 0..<31 {
                    let parent = figure.parents[j]
                    guard Self.isRecorded[j] else { continue }
                    let q = parent < 0 ? world[j] : multiply(inverse(world[parent]), world[j])
                    turns[j] = share >= 1 ? q : slerp(turns[j], q, share)
                }
            }
            pelvis = share >= 1 ? b.pelvis : pelvis + (b.pelvis - pelvis) * share
        }
        /// `share` 1 begins with this stride; less brings it over what is there already.
        func add(_ stride: Stride, _ share: Double) {
            let walking = w > 0.999 ? share : w < 0.001 ? 0 : share * w
            if w <= 0.999 { take(walks.fit.body(walks.library.waiting(stride.manner.waiting, at: body.time * 0.93)), share >= 1 ? 1 : 1 - (1 - share) / (1 - walking)) }
            if walking > 0 { take(g.near?.body ?? walks.fit.body(stride.pose()), walking) }
        }
        if let former = g.former, g.rest > 0 {
            add(former, 1)
            add(g.stride, 1 - ease(g.rest))
        } else {
            add(g.stride, 1)
        }

        // What the formulas do with somebody at rest, and what they add for his gestures.
        skeleton.pose(figure.spec.rig, body)
        let bent = max(body.stoop, own), hands = min(1, body.carry + body.serve + body.work + body.greeting)
        // Most people only walk or wait, and then there is nothing to add.
        let isIdle = reaction == nil && scene == nil && bent == 0 && hands < 0.002 && body.talk < 0.002 && body.bow == 0 && abs(body.look) < 0.002
        var calm = skeleton
        if !isIdle {
            calm.pose(figure.spec.rig, BodyPose(time: body.time))
            if let reaction { skeleton.acknowledge(reaction) }
            if let scene {
                skeleton.act(figure.spec.rig, scene.pose, still: own)
                if scene.tremble > 0 { skeleton.shake(scene.tremble, body.time) }
            }
        }
        let left = scene?.pose.leftArm.hold ?? 0, right = scene?.pose.rightArm.hold ?? 0
        for j in 0..<31 {
            guard Self.isRecorded[j] else { local[j] = quaternion(skeleton.angle[j]); continue }
            if isIdle { local[j] = turns[j]; continue }
            let goal = quaternion(skeleton.angle[j])
            let from = quaternion(calm.angle[j]), share = Self.isArm[j] ? max(bent, hands, j < 19 ? left : right) : bent
            let base = share > 0 ? slerp(turns[j], from, share) : turns[j]
            local[j] = multiply(base, multiply(inverse(from), goal))
        }
        skeleton.hips = pelvis + (skeleton.hips - pelvis) * bent
        if dt <= 0 || bent > 0.05 { sink = 0 }
        skeleton.hips.y -= sink
        short = -1
        for (i, j) in [7, 19].enumerated() {
            plant(i, j, g, dt, isBent: bent > 0.05)
            drape(i, j, dt)
            // On the ground the cloth lies as the pose has it.
            if own > 0 { for k in [j + 10, j + 11] { local[k] = slerp(local[k], quaternion(skeleton.angle[k]), own) } }
        }
        sink.approach(clamp(sink + max(short, -sink), 0, 0.06), 16, dt)
    }
    /// Holds the ball of a foot where it came down until the foot rolls off, and bends the leg to it. What the recording and the way of the body differ by would slide.
    private func plant(_ i: Int, _ j: Int, _ g: StreetWalk, _ dt: Double, isBent: Bool) {
        let hip = skeleton.hips + turn(local[0], figure.offsets[j]), thigh = multiply(local[0], local[j]), shin = multiply(thigh, local[j + 1]), foot = multiply(shin, local[j + 2])
        let a = turn(thigh, figure.offsets[j + 1]), b = turn(shin, figure.offsets[j + 2]), ankle = hip + a + b, near = g.near?.leads == true && g.weight > 0.6 ? g.near : nil, sole = near?.soles[i]
        var held = ankle + turn(foot, figure.offsets[j + 3])
        // The recordings tell which part of the sole carries. He rolls from the heel over the ball to the tip, and none of them slides.
        if let near, let sole {
            held = sole.pivot == 0 ? ankle + turn(foot, near.heel) : held + turn(multiply(foot, local[j + 3]), sole.pivot == 1 ? near.ball[i] : near.tip[i])
        }
        let at = root.point(Float3(Float(held.x), Float(held.y), Float(held.z))), here = Vec2(Double(at.x), Double(at.z)), pivot = sole?.pivot ?? 3
        if grips[i].pivot != pivot {
            // Where the next part is now, it stays.
            if grips[i].anchor != nil { grips[i].anchor = Vec2(here.x + grips[i].off.x, here.z + grips[i].off.z) }
            grips[i].pivot = pivot
        }
        let phase = g.stride.phase - (i == 0 ? 0 : g.stride.other), p = phase - floor(phase)
        if dt <= 0 { grips[i] = Grip() }
        let stands = g.weight <= 0.6 && !isBent && dt > 0
        if !stands {
            grips[i].step = nil
            grips[i].lift *= exp(-14 * dt)
        }
        if stands {
            stand(i, here, dt)
        } else if g.weight > 0.6, !isBent, sole?.isDown ?? (p > 0.07 && p < 0.55) {
            let anchor = grips[i].anchor ?? Vec2(here.x + grips[i].off.x, here.z + grips[i].off.z), off = Vec2(anchor.x - here.x, anchor.z - here.z)
            // Pushed or put somewhere else: he takes a new hold.
            if hypot(off.x, off.z) < 0.13 { (grips[i].anchor, grips[i].off) = (anchor, off) } else { grips[i].anchor = nil }
        } else {
            grips[i].anchor = nil
        }
        if grips[i].anchor == nil, !stands {
            let fade = exp(-11 * dt)
            grips[i].off = Vec2(grips[i].off.x * fade, grips[i].off.z * fade)
        }
        let off = grips[i].off, lift = grips[i].lift
        guard abs(off.x) + abs(off.z) + lift + sink > 0.0004 else { return }
        // The same way in the axes of the model.
        let x = root.c0, z = root.c2, dx = Double(x.x * x.x + x.z * x.z), dz = Double(z.x * z.x + z.z * z.z)
        let goal = ankle + Triple((Double(x.x) * off.x + Double(x.z) * off.z) / dx, lift / Double(root.c1.y) + sink, (Double(z.x) * off.x + Double(z.z) * off.z) / dz)
        let l1 = (a * a).sum().squareRoot(), l2 = (b * b).sum().squareRoot(), way = goal - hip, long = (way * way).sum().squareRoot()
        if g.weight < 0.95 || grips[i].anchor != nil { short = max(short, (long - 0.998 * (l1 + l2)) * long / max(0.3 * long, abs(way.y))) }
        let d = min(long, 0.9993 * (l1 + l2)), axis = way / long, along = (l1 * l1 - l2 * l2 + d * d) / (2 * d), out = max(0, l1 * l1 - along * along).squareRoot()
        let ahead = turn(foot, Triple(0, 0, 1)), side = a - axis * (a * axis).sum() + (ahead - axis * (ahead * axis).sum()) * 0.02
        let knee = axis * along + side * (out / max(1e-9, (side * side).sum().squareRoot()))
        let upper = multiply(shortest(from: a, to: knee), thigh), lower = multiply(shortest(from: b, to: axis * d - knee), shin)
        local[j] = multiply(inverse(local[0]), upper)
        local[j + 1] = multiply(inverse(upper), lower)
        local[j + 2] = multiply(inverse(lower), foot)
    }

    /// The two soles, the left one first. Empty for somebody far away, and for who does not walk as recorded.
    var soles: [Sole] {
        guard let g = gait, level >= 0, level < 3 else { return [] }
        // Near the eye a recording leads his steps, and it knows itself when a sole carries.
        let near = g.near?.leads == true ? g.near : nil
        return [(9, 0.0), (21, g.stride.other)].enumerated().map { i, foot in
            let a = joint(foot.0), b = joint(foot.0 + 1), p = g.stride.phase - foot.1, phase = p - floor(p)
            return Sole(at: Point3(x: mix(a.x, b.x, 0.6), y: Double(root.c3.y), z: mix(a.z, b.z, 0.6)), heading: atan2(b.x - a.x, a.z - b.z),
                        isDown: g.weight > 0.6 ? near?.soles[i].isDown ?? (phase > 0.07 && phase < 0.55) : grips[i].step == nil)
        }
    }

    /// The ground under him went along.
    private func shiftGrips(_ by: Vec2) {
        guard abs(by.x) + abs(by.z) > 0 else { return }
        for i in grips.indices {
            grips[i].anchor = grips[i].anchor.map { Vec2($0.x + by.x, $0.z + by.z) }
            grips[i].from = Vec2(grips[i].from.x + by.x, grips[i].from.z + by.z)
        }
    }

    /// The feet of somebody who comes to rest, turns on the spot or is moved a little: each stays where it is until it is too far from where it
    /// belongs, and then it takes a small step, never both at once.
    private func stand(_ i: Int, _ here: Vec2, _ dt: Double) {
        var grip = grips[i]
        let other = grips[1 - i], now = Vec2(here.x + grip.off.x, here.z + grip.off.z)
        if grip.step == nil {
            // One that was in the air as he stopped goes on to its place.
            let anchor = grip.anchor ?? now, far = hypot(anchor.x - here.x, anchor.z - here.z)
            if grip.anchor == nil || (far > 0.055 && (other.step == nil || far > 0.19)) {
                (grip.step, grip.from, grip.anchor) = (0, anchor, anchor)
            } else {
                grip.off = Vec2(anchor.x - here.x, anchor.z - here.z)
                grip.lift = 0
            }
        }
        if let step = grip.step {
            let far = hypot(grip.from.x - here.x, grip.from.z - here.z), t = min(1, step + dt / (0.24 + 0.5 * min(0.3, far))), k = ease(t)
            // Put somewhere else, not stepped.
            if far > 0.9 { grip = Grip(anchor: here) } else {
                let at = Vec2(mix(grip.from.x, here.x, k), mix(grip.from.z, here.z, k))
                (grip.step, grip.anchor, grip.off) = (t < 1 ? t : nil, at, Vec2(at.x - here.x, at.z - here.z))
                grip.lift = t < 1 ? min(0.034, 0.012 + 0.12 * far) * sin(.pi * t) : 0
            }
        }
        grips[i] = grip
    }

    /// The cloth before and behind a leg. The leg pushes it, never through it, and what is pushed swings back in its own time.
    private func drape(_ i: Int, _ j: Int, _ dt: Double) {
        // Angles against the pelvis, forward less than zero: of the thigh, and of the line from the hip to where the hem is on the leg.
        let q = local[j], thigh = 2 * atan2(q.x, q.w), male = figure.spec.rig.male
        let shin = turn(q, figure.offsets[j + 1] + turn(local[j + 1], figure.offsets[j + 2] * (male ? 0.35 : 0.95)))
        let line = -atan2(shin.z, -shin.y), behind = smoothstep(line, -0.12, 0.12)
        let before = min(thigh, line), after = max(line, min(thigh, 0.1))
        // Where it hangs when nothing hurries, and how near the leg it can come.
        let goals = [mix(0.8 * before, 0.42 * line, behind), mix(0.34 * line, 0.9 * after, behind)]
        for (k, goal) in goals.enumerated() {
            var (at, rate) = hems[2 * i + k]
            if dt <= 0 || dt > 0.2 { (at, rate) = (goal, 0) } else {
                let n = max(1, Int((dt * 90).rounded(.up))), h = dt / Double(n)
                for _ in 0..<n {
                    rate += ((goal - at) * 190 - rate * 13) * h
                    at += rate * h
                }
            }
            let near = k == 0 ? 0.74 * before : 0.8 * after
            if k == 0 ? at > near && before < 0 : at < near && after > 0 { (at, rate) = (near, 0) }
            hems[2 * i + k] = (at, rate)
            local[j + 10 + k] = about(x: at - thigh)
        }
    }
    private static let isRecorded = (0..<31).map { $0 == 1 || StreetWalk.joints.contains($0) }
    private static let isArm = (0..<31).map { StreetWalk.arms.contains($0) }

    // MARK: An answer from the boat (src/harbor-ride-crew.ts)

    private static let upper = [1, 2, 3, 4, 5, 6, 11, 12, 13, 14, 15, 16, 23, 24, 25, 26, 27, 28]
    private var settling: [Quat]?

    /// The joints of the upper body as they are drawn now: the answer starts from them.
    func beginAnswer() { settling = Self.upper.map { local[$0] } }

    /// A wave and a nod over the pose of `update`, without a jump when the close-up mesh comes in. `work` and `raised` are how the
    /// line and the hand were when he was called.
    func answer(work: Double, raised: Bool, age: Double, dt: Double, time: Double, look: Double, bearing: Double) {
        guard let last = settling else { return }
        func rise(_ a: Double, _ b: Double) -> Double { smoothstep(age, a, b) }
        if age < FishingCrew.answer {
            // The line leaves his hands before one of them goes up.
            let delay = work > 0.08 ? 0.16 : 0, lift = raised ? 1 : rise(delay, delay + 0.52)
            skeleton.pose(figure.spec.rig, BodyPose(time: time, look: -look, greeting: lift * (1 - rise(1.22, 1.88)), work: work * (1 - rise(0, 0.29)),
                                                    talk: raised ? 1 : rise(0, 0.2)))
        }
        let wave = rise(0.16, 0.53) * (1 - rise(1.25, 1.66)), nod = rise(0.04, 0.36) * (1 - rise(0.42, 0.74)), focus = rise(0, 0.43) * (1 - rise(1.68, 2.18))
        let turn = look * focus * smoothstep(abs(bearing), 1.12, 2.46)
        for (j, k) in [(1, 0.13), (2, 0.16), (3, 0.12), (4, 0.09)] { skeleton.angle[j].y -= k * turn }
        skeleton.angle[4].x += 0.104 * focus
        skeleton.angle[5].x += 0.117 * focus + 0.112 * nod
        skeleton.angle[25].z += 0.102 * sin((age - 0.32) * 7.75) * wave
        skeleton.angle[26].y += 0.18 * sin((age - 0.39) * 7.75) * wave
        let a = dt > 0 ? 1 - exp(-17 * dt) * (1 - rise(FishingCrew.answer, FishingCrew.settle)) : 0
        let eased = zip(Self.upper, last).map { j, q in slerp(q, quaternion(skeleton.angle[j]), a) }
        settling = eased
        for j in 0..<31 { local[j] = quaternion(skeleton.angle[j]) }
        for (j, q) in zip(Self.upper, eased) { local[j] = q }
        solve(load: false)
    }

    /// Where a joint is, in the space of the root.
    func joint(_ j: Int) -> Point3 {
        let p = root.point(Float3(Float(place[j].x), Float(place[j].y), Float(place[j].z)))
        return Point3(x: Double(p.x), y: Double(p.y), z: Double(p.z))
    }

    /// From the turns against the joint above to the matrices of the skin.
    private func solve(load: Bool, reach: [Reach] = []) {
        var swing = still
        let grip = load ? figure.grip : nil
        if let grip {
            for (i, j) in BasketGrip.joints.enumerated() { local[j] = grip.arms[i] }
            // The arms absorb part of each footfall, and the basket turns with them about the shoulder line.
            swing = about(x: skeleton.hips.y / figure.spec.rig.height - 0.525)
            local[11] = multiply(swing, local[11])
            local[23] = multiply(swing, local[23])
        }
        for j in 0..<31 {
            let parent = figure.parents[j]
            if parent < 0 {
                world[j] = local[j]
                place[j] = skeleton.hips
            } else {
                if j == 12 || j == 24, !reach.isEmpty { stretch(reach.filter { $0.joint == j }, from: parent) }
                world[j] = multiply(world[parent], local[j])
                place[j] = place[parent] + turn(world[parent], figure.offsets[j])
            }
            joints[j] = matrix(world[j], place[j] - turn(world[j], figure.pivots[j]))
        }
        guard let grip else { basket = nil; return }
        let shoulder = figure.offsets[11], pivot = turn(swing, shoulder)
        let hand = Triple(0, shoulder.y - pivot.y, shoulder.z - pivot.z) + turn(swing, grip.at)
        basket = matrix(multiply(world[3], swing), place[3] + turn(world[3], hand), grip.size)
    }

    // MARK: A person of a scene (Episodes/Stage)

    /// 31 matrices, and four for the cloth below the knees: left front and back, right front and back. See `PersonSurface.hemmed`.
    var staged: [Mat4] { joints + folds }
    private var folds: [Mat4] = []

    /// One arm that goes to a place, in the space of the mesh. `hand` is the turn of the hand, when it matters.
    private struct Reach { let joint: Int; let goal: Triple; let hand: Quat?; let weight: Double; let pole: Triple }

    /// The turns of the upper arm, the forearm and the hand that bring the palm to the goal, or as near as the arm is long.
    private func stretched(_ arm: Reach, from parent: Int) -> [Quat] {
        let j = arm.joint, above = world[parent], start = place[parent] + turn(above, figure.offsets[j]), palm = figure.offsets[j + 3] * 0.62
        let a = figure.offsets[j + 1], b = arm.hand == nil ? figure.offsets[j + 2] + palm : figure.offsets[j + 2]
        let upper = a.length, lower = b.length, way = arm.goal - (arm.hand.map { turn($0, palm) } ?? Triple()) - start, axis = way.unit
        let far = clamp(way.length, abs(upper - lower) + 0.03, upper + lower - 0.006)
        let elbow = bentJoint(start, along: axis, far, upper, lower, pole: arm.pole)
        let first = multiply(above, local[j]), raised = multiply(between(turn(first, a).unit, (elbow - start).unit), first)
        let second = multiply(raised, local[j + 1]), bent = multiply(between(turn(second, b).unit, (start + axis * far - elbow).unit), second)
        return [multiply(inverse(above), raised), multiply(inverse(raised), bent), arm.hand.map { multiply(inverse(bent), $0) } ?? local[j + 2]]
    }

    /// Several places share an arm by their weights, and what is left goes to the pose of the angles.
    private func stretch(_ arms: [Reach], from parent: Int) {
        guard let j = arms.first?.joint else { return }
        var held = max(0, 1 - arms.reduce(0) { $0 + $1.weight })
        let goals = arms.map { stretched($0, from: parent) }
        for (arm, goal) in zip(arms, goals) where arm.weight > 0 {
            held += arm.weight
            for k in 0..<3 { local[j + k] = slerp(local[j + k], goal[k], min(1, arm.weight / held)) }
        }
    }

    /// A place near a joint in the world: `up` and `ahead` are in units of the height, along the axes of the joint.
    func part(_ j: Int, up: Double = 0, ahead: Double = 0) -> Point3 {
        let h = figure.spec.rig.height, v = place[j] + turn(world[j], Triple(0, up * h, ahead * h))
        let p = root.point(Float3(Float(v.x), Float(v.y), Float(v.z)))
        return Point3(x: Double(p.x), y: Double(p.y), z: Double(p.z))
    }

    /// The arms of a pose, when chest, head and hips have their places.
    private func reaches(_ s: StageBody, at p: FigureState, scale: Double) -> [Reach] {
        var list: [Reach] = []
        for (spots, j) in [(s.pose.leftArm.spots, 12), (s.pose.rightArm.spots, 24)] {
            for spot in spots where spot.weight > 0.001 { list.append(reach(spot, j, at: p, scale: scale)) }
        }
        return list
    }
    private func reach(_ spot: StagePose.Spot, _ j: Int, at p: FigureState, scale: Double) -> Reach {
        let h = figure.spec.rig.height, away = about(y: p.heading - .pi)
        var goal = Triple(), lean = still
        switch spot.base {
        case .world:
            let d = turn(away, Triple(spot.at.x - p.at.x, spot.at.y - p.at.y, spot.at.z - p.at.z))
            goal = Triple(d.x / (scale * p.build), d.y / scale, d.z / (scale * p.build))
            lean = away
        case .ground: goal = spot.at * h
        case .hips, .chest, .head:
            let b = spot.base == .hips ? 0 : spot.base == .chest ? 3 : 5
            goal = place[b] + turn(world[b], spot.at * h)
            lean = world[b]
        }
        var hand: Quat?
        if let palm = spot.palm {
            let side = j == 12 ? -1.0 : 1.0, along = figure.offsets[j + 3].unit, thumb = figure.offsets[j + 4].across(along).unit
            let normal = thumb.cross(along) * side, fingers = spot.fingers.across(palm.unit).unit
            let rest = Rotation3(right: along, up: normal, back: along.cross(normal)), want = Rotation3(right: fingers, up: palm.unit, back: fingers.cross(palm.unit))
            let r = want * rest.inverse
            hand = multiply(lean, Quat(r.x, r.y, r.z, r.w))
            goal -= turn(lean, palm.unit) * 0.014 * h
        }
        return Reach(joint: j, goal: goal, hand: hand, weight: min(1, spot.weight), pole: turn(lean, spot.pole))
    }

    /// From a brisk walk to a run. A run of a scene takes steps that are up to 1.6 times as long.
    static func haste(_ speed: Double) -> Double { smoothstep(speed, 1.75, 2.5) }
    /// The pose of a scene over the walk: hips, legs, back and arms, resting on the ground with whatever is lowest.
    func act(_ p: FigureState, _ s: StageBody, dt: Double, distance: Double, portrait: Bool) {
        let rig = figure.spec.rig, h = rig.height
        let close = portrait && distance < (level == 0 ? 5.4 : 4.7)
        let next = close ? 0 : p.isNear ? 1 : distance < 17 ? 2 : 3
        let changed = next != level || level < 0, isNew = level < 0
        level = next
        let scale = p.height / h
        let lean = p.slant.side == 0 && p.slant.end == 0 ? still : multiply(about(x: atan(p.slant.end)), about(z: atan(p.slant.side)))
        root = matrix(multiply(about(y: .pi - p.heading), lean), Triple(p.at.x, p.at.y, p.at.z), Triple(scale * p.build, scale, scale * p.build))
        elapsed += dt
        if !changed && next == 3 && elapsed < 1.0 / 18 { return }
        let blend = changed && move == 0 ? 1 : 1 - exp(-8 * elapsed)
        let passed = elapsed
        elapsed = 0
        move += (min(1, p.speed / 0.73) - move) * blend
        if move < 0.0005 { move = 0 }
        serve += ((p.gesture == .serve ? 1 : 0) - serve) * blend
        work += ((p.gesture == .work ? 1 : 0) - work) * blend
        carry += ((p.gesture == .carry ? 1 : 0) - carry) * blend
        talk += ((p.gesture == .greet ? 1 : 0) - talk) * blend
        hello += ((p.gesture == .greet && p.attention > 0 ? 1 : 0) - hello) * blend
        var firm = 1 - move
        var body = BodyPose(stride: p.stride, move: move, time: p.time + p.phase, look: -p.look, greeting: hello, serve: serve, work: work, carry: carry, talk: talk)
        if let walks = figure.walks {
            // Whoever walks or merely stands does it as he was recorded. The pose has his legs when they carry him in another way.
            body.move = 0
            firm = s.pose.holds * (1 - smoothstep(move, 0.06, 0.42))
            var g = gait ?? StreetWalk(p.manner, seed: p.phase * 0.37)
            gait = nil
            g.become(p.manner)
            if p.speed > 0.02 {
                g.update(passed, at: p.at, heading: p.heading, leg: walks.fit.leg * scale, in: walks.library,
                         own: walks.fit, isClose: g.isClose(distance, p.isNear), isLoaded: p.load, wide: p.build, tempo: tempo)
            } else {
                // In a boat or on a mat that others carry he is moved without a step.
                shiftGrips(g.shift(passed, to: p.at, heading: p.heading))
            }
            gait = g
            // The recorded steps of an old or ailing person have their own bent back: the pose adds only a little to it.
            var scene = s
            if s.pose.tilt > 0.1, s.pose.hipsY > 0.45 {
                let goes = smoothstep(move, 0.06, 0.42)
                scene.pose.tilt *= 1 - goes
                scene.pose.back *= 1 - 0.7 * goes
                scene.pose.neck *= 1 - 0.7 * goes
            }
            recorded(g, walks, body, reaction: nil, scene: scene, own: firm, dt: isNew ? 0 : passed)
        } else {
            skeleton.pose(rig, body)
            skeleton.act(rig, s.pose, still: firm)
            if s.tremble > 0 { skeleton.shake(s.tremble, p.time + p.phase) }
            for j in 0..<31 { local[j] = quaternion(skeleton.angle[j]) }
        }
        let bare = local
        solve(load: p.load)
        // Whatever is lowest rests on the ground.
        if firm > 0 {
            let drop = lowest * firm
            skeleton.hips.y -= drop
            for j in 0..<31 { place[j].y -= drop }
        }
        // The arms are asked where hips, chest and head are now.
        let arms = reaches(s, at: p, scale: scale)
        local = bare
        solve(load: p.load, reach: arms)
        hang()
        tool = nil
    }

    /// The cloth below a bent knee goes with the shin. On straight legs it stays one piece with the cloth above.
    private func hang() {
        folds = [(17, 8), (18, 8), (29, 20), (30, 20)].map { j, knee in
            let bend = 2 * acos(min(1, abs(multiply(inverse(world[knee - 1]), world[knee]).w)))
            let follow = smoothstep(bend, 0.35, 1.05)
            if follow <= 0 { return joints[j] }
            let k = figure.pivots[knee], fold = Triple(k.x, k.y, k.z + (j == 17 || j == 29 ? 0.036 : -0.045) * figure.spec.rig.height)
            let held = place[j] + turn(world[j], fold - figure.pivots[j]), way = slerp(world[j], world[knee], follow)
            return matrix(way, held - turn(way, fold))
        }
    }

    /// How far the lowest part of the body is over the ground, negative below it. A joint lies inside the body by its own radius.
    private var lowest: Double {
        let h = figure.spec.rig.height
        var low = Double.infinity
        for (j, r) in [(0, 0.062), (3, 0.058), (5, 0.056), (8, 0.034), (20, 0.034)] { low = min(low, place[j].y - r * h) }
        for j in [9, 10, 21, 22] {
            // Flat, a foot is as high as at rest. On its toes or on its back the ankle comes nearer to the ground.
            let up = turn(world[j], Triple(0, 1, 0)).y
            low = min(low, place[j].y - figure.pivots[j].y * (0.72 + 0.28 * abs(up)))
        }
        return low
    }
}

/// The shortest turn from one direction of length 1 to another.
private func between(_ a: Triple, _ b: Triple) -> Quat {
    let r = Rotation3(from: a, to: b)
    return Quat(r.x, r.y, r.z, r.w)
}

/// What a person of a scene does on top of his walk.
struct StageBody {
    var pose = StagePose()
    /// How much he shakes.
    var tremble = 0.0
}

private extension Skeleton {
    /// Hips, legs, back and arms of a pose. While he walks only the back and the arms follow it.
    mutating func act(_ rig: PersonRig, _ p: StagePose, still: Double) {
        let h = rig.height
        hips.y = mix(hips.y, p.hipsY * h, still)
        hips.z = mix(hips.z, p.hipsZ * h, still)
        hips.x += p.hipsX * h * still
        angle[0] += Triple(p.tilt, p.turn, p.roll) * still
        for (j, share) in [(1, 0.42), (2, 0.33), (3, 0.25)] { angle[j] += Triple(p.back, p.twist, p.lean) * share }
        angle[4] += Triple(p.neck * 0.45, 0, 0)
        angle[5] += Triple(p.neck * 0.55, p.aside, p.headLean)
        angle[6].x += p.jaw
        for (leg, j, side) in [(p.left, 7, 1.0), (p.right, 19, -1.0)] {
            let a = legAngles(up: p.hipsY - 0.054 - leg.y, ahead: leg.z - p.hipsZ)
            angle[j] = angle[j] * (1 - still) + Triple(a.thigh - p.tilt, side * leg.turn, side * leg.out) * still
            angle[j + 1] = angle[j + 1] * (1 - still) + Triple(a.knee, 0, 0) * still
            angle[j + 2] = angle[j + 2] * (1 - still) + Triple(leg.sole - a.thigh - a.knee, 0, 0) * still
            angle[j + 3] = angle[j + 3] * (1 - still) + Triple(leg.toe, 0, 0) * still
            // The cloth hangs from a leg that is a little ahead, and lies on one that is bent.
            let lift = -(a.thigh - p.tilt), lies = smoothstep(lift, 0.35, 1.1), open = (rig.male ? 0.29 : 0.43) * (1 - lies)
            angle[j + 10] = angle[j + 10] * (1 - still) + Triple(lift * open + leg.cloth, 0, 0) * still
            angle[j + 11] = angle[j + 11] * (1 - still) + Triple(lift * open * 0.7, 0, 0) * still
        }
        // Free arms hang down from a bent back.
        let bowed = max(0, p.tilt + p.back) * 0.86
        for (arm, j, side) in [(p.leftArm, 11, 1.0), (p.rightArm, 23, -1.0)] {
            angle[j + 1].x -= bowed * (1 - arm.hold)
            if arm.hold <= 0 { continue }
            let k = arm.hold, ease = rig.armEase ?? (rig.male ? 0.23 : 0.166)
            func set(_ i: Int, _ to: Triple) { angle[i] = angle[i] * (1 - k) + to * k }
            set(j, Triple(arm.shrug.x, side * arm.shrug.y, side * arm.shrug.z))
            set(j + 1, Triple(arm.upper.x, side * arm.upper.y, side * (arm.upper.z - ease)))
            set(j + 2, Triple(arm.fore.x, side * arm.fore.y, side * arm.fore.z))
            set(j + 3, Triple(arm.hand.x, side * arm.hand.y, side * arm.hand.z))
            set(j + 4, Triple(-0.022, 0.032, side * (arm.curl - 0.113)))
        }
    }

    /// The uneven shaking of somebody who is not master of his body.
    mutating func shake(_ k: Double, _ t: Double) {
        func n(_ f: Double, _ q: Double) -> Double { sin(t * f + q) * sin(t * f * 0.37 + q * 2.1) }
        angle[1] += Triple(0.05 * n(9.1, 0.3), 0.07 * n(5.3, 1.7), 0.05 * n(7.7, 2.2)) * k
        angle[3] += Triple(0.04 * n(11.3, 1.1), 0.05 * n(6.1, 0.4), 0.04 * n(8.9, 3.0)) * k
        angle[5] += Triple(0.08 * n(12.7, 0.9), 0.16 * n(4.1, 2.6), 0.07 * n(10.3, 0.2)) * k
        for (j, q) in [(12, 0.0), (24, 1.4)] {
            angle[j] += Triple(0.06 * n(13.1, q), 0.03 * n(9.7, q + 1), 0.05 * n(8.3, q + 2)) * k
            angle[j + 1] += Triple(0.09 * n(14.3, q + 0.6), 0, 0) * k
        }
    }
}

/// Thigh and knee that bring the ankle to a place `up` below the hips and `ahead` of them, in units of the height.
private func legAngles(up: Double, ahead: Double) -> (thigh: Double, knee: Double) {
    let l1 = 0.23608, l2 = 0.23514, d = max(0.03, min(l1 + l2 - 0.0002, (up * up + ahead * ahead).squareRoot()))
    let upper = atan2(ahead, up) + acos(clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1))
    let bend = acos(clamp((d * d - l1 * l1 - l2 * l2) / (2 * l1 * l2), -1, 1))
    return (atan2(0.006, 0.236) - upper, bend - atan2(0.006, 0.236) - atan2(0.008, 0.235))
}

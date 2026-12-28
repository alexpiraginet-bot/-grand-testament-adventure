// How people really walk: strides of a recorded person, described by harmonics (ios/tools/andar/assar.py).
// Source: The 100STYLE Dataset - Ian Mason, Sebastian Starke, Taku Komura, CC BY 4.0.
import Foundation

/// A moment of a body: the turns of 21 joints and three places. The person of the recordings stands with the arms to the sides when all turns are nothing.
public struct WalkPose: Sendable {
    /// In the order of the recordings. Each joint turns against the one of `above`, the hips against the way that is walked.
    public enum Part: Int, CaseIterable, Sendable {
        case hips, waist, chest, neck, head, leftCollar, leftArm, leftFore, leftHand, rightCollar, rightArm, rightFore, rightHand
        case leftThigh, leftShin, leftFoot, leftToes, rightThigh, rightShin, rightFoot, rightToes
    }
    static let above = [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 15, 0, 17, 18, 19]
    /// Hip to ankle of that person, the ankle over the ground, and half the way between the hips.
    static let leg = 0.869, ankle = 0.1286, hip = 0.107

    /// x to the left, y up, z ahead.
    public var turns = [SIMD4<Double>](repeating: SIMD4(0, 0, 0, 1), count: Part.allCases.count)
    /// The part on the other side.
    static let mirrored = [0, 1, 2, 3, 4, 9, 10, 11, 12, 5, 6, 7, 8, 17, 18, 19, 20, 13, 14, 15, 16]
    /// The turns against the way instead of against the part above.
    var world: [SIMD4<Double>] {
        var out = turns
        for j in turns.indices where Self.above[j] >= 0 { out[j] = times(out[Self.above[j]], turns[j]) }
        return out
    }
    /// Over the point of the way under the body, in lengths of the leg.
    public var hips = SIMD3<Double>(0, 0, 0), left = SIMD3<Double>(0, 0, 0), right = SIMD3<Double>(0, 0, 0)

    init() {}

    /// 63 numbers of the turns as axis times angle, then the three places.
    init(_ c: (Int) -> Double) {
        for j in 0..<turns.count {
            let v = SIMD3(c(3 * j), c(3 * j + 1), c(3 * j + 2)), a = (v * v).sum().squareRoot(), s = a > 1e-9 ? sin(a / 2) / a : 0.5
            turns[j] = SIMD4(v.x * s, v.y * s, v.z * s, cos(a / 2))
        }
        func place(_ i: Int) -> SIMD3<Double> { SIMD3(c(63 + 3 * i), c(64 + 3 * i), c(65 + 3 * i)) }
        (hips, left, right) = (place(0), place(1), place(2))
    }
}

public struct WalkLibrary: Sendable {
    static let harmonics = 8, channels = 72
    struct Broken: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    /// One number of the pose over a stride: its mean and the shares of cos and sin of 1…8 turns of the phase.
    struct Curve: Sendable {
        var mean: Float = 0, waves = SIMD16<Float>(repeating: 0)
        static func + (a: Curve, b: Curve) -> Curve { Curve(mean: a.mean + b.mean, waves: a.waves + b.waves) }
        static func * (a: Curve, k: Float) -> Curve { Curve(mean: a.mean * k, waves: a.waves * k) }
    }

    /// A manner of walking. The stride begins when the left heel comes down.
    public struct Walk: Sendable {
        /// Metres per second and seconds of a stride of the person of the recordings.
        public let speed, time: Double
        let timeBySpeed: Double
        /// When the right heel comes down, 0.5 for somebody who does not limp.
        public let other: Double
        let mean, bend, bySpeed: [Curve]
    }

    /// Somebody who waits, as a loop.
    struct Stand: Sendable { let seconds: Double, count: Int, frames: [Float] }

    public let walks: [String: Walk]
    let stands: [String: Stand]
    /// The recordings as they went on, for whoever is near enough that his steps are seen one by one.
    public let motions: MotionLibrary?
    /// How the parts of that person are turned when he just stands, the same on both sides.
    let neutral: [SIMD4<Double>]

    private struct File: Decodable {
        struct Walk: Decodable { let speed, time, timeBySpeed, other: Double; let mean, bend, bySpeed: String }
        struct Stand: Decodable { let seconds: Double; let count: Int; let frames: String }
        let version, harmonics: Int, scale: Double, joints: [String], above: [Int], leg, ankle: Double, walks: [String: Walk], stands: [String: Stand]
    }

    /// `motions` is the file of the continuous recordings.
    public init(_ data: Data, motions: Data? = nil) throws {
        self.motions = try motions.map { try MotionLibrary($0) }
        let file = try JSONDecoder().decode(File.self, from: data), scale = Float(1 / file.scale), wide = 2 * Self.harmonics + 1
        guard file.version == 1, file.harmonics == Self.harmonics, file.above == WalkPose.above, file.leg == WalkPose.leg, file.ankle == WalkPose.ankle else { throw Broken("Os passos gravados são de outra versão.") }
        func numbers(_ text: String, _ count: Int) throws -> [Float] {
            guard let bytes = Data(base64Encoded: text), bytes.count == count * 2 else { throw Broken("Os passos gravados estão incompletos.") }
            return bytes.withUnsafeBytes { raw in (0..<count).map { Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self))) * scale } }
        }
        func curves(_ text: String) throws -> [Curve] {
            let n = try numbers(text, Self.channels * wide)
            return (0..<Self.channels).map { c in
                var curve = Curve(mean: n[c * wide])
                for k in 0..<16 { curve.waves[k] = n[c * wide + 1 + k] }
                return curve
            }
        }
        let walks = try file.walks.mapValues {
            Walk(speed: $0.speed, time: $0.time, timeBySpeed: $0.timeBySpeed, other: $0.other, mean: try curves($0.mean), bend: try curves($0.bend), bySpeed: try curves($0.bySpeed))
        }
        let stands = try file.stands.mapValues { Stand(seconds: $0.seconds, count: $0.count, frames: try numbers($0.frames, $0.count * Self.channels)) }
        guard Manner.allCases.allSatisfy({ m in m.steps.allSatisfy { walks[$0.replacingOccurrences(of: "-solto", with: "")] != nil } && stands[m.waiting] != nil }) else { throw Broken("Falta um passo gravado.") }
        let calm = stands["passeio"]!
        var sum = [SIMD4<Double>](repeating: .zero, count: WalkPose.Part.allCases.count)
        for i in 0..<calm.count {
            let world = WalkPose { Double(calm.frames[i * Self.channels + $0]) }.world
            for j in sum.indices { sum[j] += world[j] * (world[j].w < 0 ? -1 : 1) }
        }
        // The recorded upright walk and the old one carry their forearms bent before the belly, where the people of the street have cloth, and the heavy one
        // spreads its arms as an actor does. Theirs hang nearly as in the plain walk.
        var all = walks
        for (name, plain) in [("firme", Float(0.75)), ("pressa", 0.4), ("pesado", 0.75), ("ombros", 0.4), ("idoso", 0.8)] {
            let own = walks[name]!, loose = walks["passeio"]!, arms = 3 * WalkPose.Part.leftCollar.rawValue..<3 * WalkPose.Part.leftThigh.rawValue
            func mixed(_ a: [Curve], _ b: [Curve]) -> [Curve] { a.indices.map { arms.contains($0) ? a[$0] * (1 - plain) + b[$0] * plain : a[$0] } }
            all[name + "-solto"] = Walk(speed: own.speed, time: own.time, timeBySpeed: own.timeBySpeed, other: own.other,
                                        mean: mixed(own.mean, loose.mean), bend: mixed(own.bend, loose.bend), bySpeed: own.bySpeed)
        }
        (self.walks, self.stands) = (all, stands)
        neutral = sum.indices.map { j in
            let m = sum[WalkPose.mirrored[j]], q = sum[j] + SIMD4(m.x, -m.y, -m.z, m.w)
            return q / (q * q).sum().squareRoot()
        }
    }

    /// cos and sin of 1…8 times the phase.
    static func waves(_ phase: Double) -> SIMD16<Float> {
        var out = SIMD16<Float>(repeating: 0)
        let c = cos(2 * .pi * phase), s = sin(2 * .pi * phase)
        var x = 1.0, y = 0.0
        for k in 0..<harmonics {
            (x, y) = (x * c - y * s, x * s + y * c)
            out[2 * k] = Float(x)
            out[2 * k + 1] = Float(y)
        }
        return out
    }

    /// Somebody of that manner who has waited for so long.
    func waiting(_ name: String, at time: Double) -> WalkPose {
        guard let s = stands[name] else { return WalkPose() }
        let t = time / s.seconds, at = (t - floor(t)) * Double(s.count), i = min(s.count - 1, Int(at)), k = Float(at - Double(i)), a = i * Self.channels, b = (i + 1) % s.count * Self.channels
        // A curve through four moments would only smooth what is smooth already.
        return s.frames.withUnsafeBufferPointer { f in WalkPose { Double(f[a + $0] + (f[b + $0] - f[a + $0]) * k) } }
    }
}

/// How somebody walks, whatever his speed.
public enum Manner: String, CaseIterable, Sendable {
    case common, upright, hurried, heavy, old, bowed, quiet, cheerful, broad, bent, groping, lame, dragging, staff

    /// Recorded walks from slow to fast.
    var steps: [String] {
        switch self {
        case .common: return ["passeio", "firme-solto", "pressa-solto"]
        case .upright: return ["firme-solto", "pressa-solto"]
        case .hurried: return ["firme-solto", "pressa-solto"]
        case .heavy: return ["pesado-solto", "pressa-solto"]
        case .old: return ["idoso-solto", "pesado-solto"]
        case .bowed: return ["abatido", "passeio", "pressa-solto"]
        case .quiet: return ["recolhido", "passeio", "pressa-solto"]
        case .cheerful: return ["passeio", "alegre", "pressa-solto"]
        case .broad: return ["ombros-solto", "firme-solto", "pressa-solto"]
        case .bent: return ["curvado", "pressa-solto"]
        case .groping: return ["tateando", "passeio"]
        case .lame: return ["manco"]
        case .dragging: return ["arrasta"]
        case .staff: return ["cajado", "pressa-solto"]
        }
    }
    /// Metres per second beyond which nobody of that manner walks.
    public var fastest: Double {
        switch self {
        case .old, .dragging: return 0.75
        case .lame, .groping: return 0.85
        case .bent, .staff: return 1.7
        default: return 2.4
        }
    }
    var waiting: String {
        switch self {
        case .upright: return "firme"
        case .old, .bent: return "idoso"
        case .bowed: return "abatido"
        case .staff: return "cajado"
        default: return "passeio"
        }
    }
}

/// The stride of one body. Its phase follows the ground that it covers, so the foot on the ground stays where it is.
public struct Stride: Sendable {
    public let manner: Manner
    /// 0…1 from one strike of the left heel to the next.
    public private(set) var phase: Double
    /// Seconds and metres of the whole stride at the present speed.
    public private(set) var time = 1.3, length = 0.0
    /// The share of the phase at which the right heel comes down.
    public private(set) var other = 0.5
    private var curves = [WalkLibrary.Curve](repeating: .init(), count: WalkLibrary.channels), swing: Float = 1
    private var bend = 0.0
    /// The walks of the manner, looked up once.
    private var steps: [WalkLibrary.Walk] = []
    /// How fast one recorded walk passes into the next when the speed changes, per second; 0 at once. Somebody who starts quickly would
    /// otherwise cross from one to the other within three pictures.
    public var easing = 0.0
    private var hasWalked = false

    public init(_ manner: Manner, phase: Double = 0) { (self.manner, self.phase) = (manner, phase - floor(phase)) }

    /// `speed` in metres per second, `turning` in radians per second, to the left positive, `leg` from the hip to the ankle in metres. `moved` is the way
    /// really covered in `dt`, negative for a step backwards: the feet follow it exactly.
    public mutating func advance(_ dt: Double, speed: Double, moved: Double? = nil, turning: Double = 0, leg: Double, in library: WalkLibrary) {
        // Bodies of another size walk alike when speed grows with the root of the leg, and the time of a stride too.
        let size = (leg / WalkPose.leg).squareRoot(), v = clamp(speed, 0, manner.fastest) / size
        if steps.isEmpty { steps = manner.steps.map { library.walks[$0]! } }
        var i = 0
        while i + 2 < steps.count, v > steps[i + 1].speed { i += 1 }
        let a = steps[i], b = i + 1 < steps.count ? steps[i + 1] : a
        let k = b.speed > a.speed ? clamp((v - a.speed) / (b.speed - a.speed)) : 0
        // Where the recorded speeds end, the stride grows or shrinks as people do it: more in length than in time.
        let near = clamp(v, a.speed - 0.15, max(a.speed, b.speed) + 0.25), known = clamp(near, a.speed, max(a.speed, b.speed))
        let da = Float(clamp(known - a.speed, -0.2, 0.2) + (near < a.speed ? near - a.speed : 0)) * Float(1 - k), db = Float(clamp(known - b.speed, -0.2, 0.2) + (near > b.speed ? near - b.speed : 0)) * Float(k)
        // Between two recordings the length of the stride goes evenly from one to the other, so a faster walk never has shorter steps.
        let own = mix(a.time * a.speed, b.time * b.speed, k), pace = mix(a.speed, b.speed, k)
        let seconds = own / pace * pow(pace / max(0.12, v), v < pace ? 0.38 : 0.45)
        time = seconds * size
        length = v * seconds * leg / WalkPose.leg
        swing = Float(clamp(v * seconds / own, 0, 1.35))
        other = mix(a.other, b.other, k)
        bend.approach(clamp(turning * time, -1.1, 1.1), 7, dt)
        let wa = Float(1 - k), wb = Float(k), turn = Float(bend), before = easing > 0 ? curves : []
        for c in 0..<curves.count {
            var sum = a.mean[c] * wa + a.bend[c] * (turn * wa) + a.bySpeed[c] * da
            if wb > 0 { sum = sum + b.mean[c] * wb + b.bend[c] * (turn * wb) + b.bySpeed[c] * db }
            curves[c] = sum
        }
        if easing > 0 {
            let share = Float(1 - exp(-easing * dt))
            if hasWalked { for c in 0..<curves.count { curves[c] = before[c] * (1 - share) + curves[c] * share } }
            hasWalked = true
        }
        phase += moved.map { length > 0.05 ? $0 / length : 0 } ?? dt / max(0.3, time)
        phase -= floor(phase)
    }

    /// He goes on from another moment of his stride.
    mutating func goOn(at p: Double) { phase = p - floor(p) }

    /// The body in the middle of all that moves: how somebody of that manner holds himself while he walks.
    public var middle: WalkPose { WalkPose { Double(curves[$0].mean) } }

    /// The body at the present phase, or `later` parts of a stride from it.
    public func pose(later: Double = 0) -> WalkPose {
        let w = WalkLibrary.waves(phase + later) * swing
        return curves.withUnsafeBufferPointer { c in WalkPose { Double(c[$0].mean + (c[$0].waves * w).sum()) } }
    }
}

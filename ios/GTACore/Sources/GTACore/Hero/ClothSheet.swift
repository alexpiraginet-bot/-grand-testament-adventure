// The robe as woven cloth. The character workshop gives skirt and hanging ends of the mantle as grids of joints,
// `cloth_tunic_CC_R` and `cloth_mantle_back_CC_R`: column CC around the body, row R from the belt down. Between them this
// file holds the threads: stiff along the cloth, soft across a cell, hardly any against bending, with the weight of wool and
// the pleats of a tunic that is a straight tube gathered by the belt. Nothing pulls the cloth to a shape: it hangs, lies on
// his legs, is dragged by the air and slides. Fixed steps of 1/60 s in eight parts and no functions but the root: the same
// frames give the same cloth on every machine. `ios/tools/oficina/personagens/pano.py` is the twin that bakes the clips.
import Foundation

/// How the body takes its cloth along. A wall, a shoulder or the stick thrown to the other side changes his way within one frame,
/// which the mass of no man allows, and a robe that keeps its speed then flies up in front of him. The cloth feels what a man
/// could do, for a moment longer than it lasted, and simply goes along with the rest. Within the limits nothing is touched.
struct Carriage {
    /// Metres a second squared and radians a second. His own steps ask for 8 and 4.4 at most, in a bend at a run.
    static let push = 10.0, spin = 4.5
    /// Metres a second that it may still have to feel. More would let it lean for half a second on a man who stands.
    static let late = 2.0
    /// Metres a second: how he goes, and how the cloth believes that he goes.
    private(set) var way = Triple(), felt = Triple()
    private let most, over, fall: Double
    init(_ way: Triple = Triple(), push: Double = Self.push, late: Double = Self.late, fall: Double = .infinity) { (self.way, felt, most, over, self.fall) = (way, way, push, late, fall) }

    /// One step in which he goes as fast as `now`. Returns what the cloth is given in addition to its own speed.
    mutating func step(_ now: Triple, _ h: Double) -> Triple {
        let jump = now - way, x = now.x - felt.x, z = now.z - felt.z, long = (x * x + z * z).squareRoot(), room = most * h
        // Upwards he may take it along as hard as he likes. Downwards he only falls: hips that stop faster than that at the top of a vault would throw the robe over his knees.
        let y = min(0, jump.y + fall * h)
        way = now
        if long <= room { felt = now; return Triple(jump.x - x, y, jump.z - z) }
        let k = room / long, left = min(long - room, over) / long
        felt = Triple(now.x - x * left, now.y, now.z - z * left)
        return Triple(jump.x - x * k, y, jump.z - z * k)
    }

    /// Of a turn of the hips in radians a second, the part that the cloth does not feel and simply goes along with.
    static func unfelt(_ rate: Double, _ most: Double = spin) -> Double { rate - max(-most, min(most, rate)) }
    /// Clockwise as seen from below: the angle of the way he faces.
    static func yaw(_ turn: Rotation3) -> Double { let f = turn.turning(.back); return atan2(f.x, f.z) }
    static func between(_ a: Double, _ b: Double) -> Double { let d = b - a; return d > .pi ? d - 2 * .pi : d < -.pi ? d + 2 * .pi : d }
}

final class ClothSheet {
    private typealias Reals = UnsafeMutablePointer<Double>
    private typealias Places = UnsafeMutablePointer<Int>
    /// What holds some columns of a grid: a joint of the body, and its way back to the bind pose.
    private struct Holder { let joint: Joint, back: Placement, columns: Range<Int> }
    /// One grid. Row 0 is held by the body and has no joint; `first` is its first node. A wide mantle leaves the body on a slant,
    /// from the ribs to the hip, and each of its columns goes with the joint that is the parent of its own.
    private struct Sheet {
        let first, columns, rows: Int, closed: Bool, holders: [Holder]
        var carrier: Joint { holders[0].joint }
        var back: Placement { holders[0].back }
    }
    /// A part of the body under the cloth: a tapered capsule between two joints or a step from one, and the joint that turns it.
    /// One thread, close together in memory: its ends, the lengths beyond which it pulls and pushes, what it gives then and between them
    /// (the pleats of the skirt close softly, the others do nothing), and how light its ends are.
    private struct Thread { var i, j: Int32, far, low, wide, short, loose, wi, wj: Float }
    private struct Part { let a, b: Joint, stepA, stepB: Triple, ra, rb: Double, turner: Joint, unturn: Rotation3, isFoot: Bool }

    /// Wool. Lengths in metres, masses in kilograms, compliances in metres a newton.
    private enum Wool {
        /// Drag of the air on a loose end that points against it.
        static let buckle = 1.0
        /// Metres a second: as fast as an end of the mantle may rise. With twice as much, a hand in a quick turn sends it to the belt.
        static let toss = 0.8
        static let area = 0.35, air = 1.2, windward = 0.40, lee = 0.14, own = 1.1, bow = 0.76, wake = 0.36, grip = 0.20
        static let warp = 2e-6, weft = 2e-5, squeeze = 1e-2, shear = 1e-2, drape = 2e-1, bend = 0.3, round = 0.15
        /// A pleat of the skirt that a stride has opened closes again: without this the robe stays as wide as the longest step, a balloon around legs that pass each other.
        static let fold = 0.02
        /// A pleat is a small beam from belt to hem, as straight as it was cut: below the knee that pushes it, it falls and takes the hem along. Bent by `crease` metres more it gives way. Too stiff, it spreads the bend of the knee over the whole robe, which then stands in a bow ahead of the shin.
        static let flute = 0.03, crease = 0.12
        static let loss = 4.4, margin = 0.012, tether = 1.03, pleatTop = 0.06, pleat = 0.60, half = 0.6, back = 0.003
        /// Metres beyond its reach at which a leg that has passed through the skirt is still felt.
        static let passed = 0.05
        /// Metres that an end of the mantle is lifted off the skirt at once: with less, a knee that comes forward pokes the tunic through it.
        static let press = 0.012
        /// From this row of joints on the mantle hangs loose behind him.
        static let tail = 5
        /// Metres: so far behind the joints of the mantle the skirt is shown at least, for its own folds go in as deep as that; so far beside its free edge that ends, and a skirt farther out than this is not under it.
        static let under = 0.045, brim = 0.04, burst = 0.18
        /// The skirt is wider than the way around him, and the belt lays what is over in folds: so deep at the hem, metres, and nothing at the belt.
        /// A third of it stands out and the rest lies in: laid in alone, the hem hangs so near the shins that a quick foot steps through it.
        static let deep = 0.034, proud = 0.35, crimp = 0.02
        /// The finer folds that only the picture has: from one to the next, the share of the cloth that lies in them, and how deep they can be.
        static let wave = 0.11, ease = 0.50, ripple = 0.022, ironed = 0.70
        /// The ends of the mantle hang on him by a few threads and are long: a turn that the robe feels in full would lay them flat on the air.
        static let tailPush = 2.0, tailLate = 0.5, tailSpin = 1.0
        /// Metres that an arm moves the mantle in one part of a step.
        static let brush = 0.003
        /// His own left arm swings further back in the run, and the mantle has to be gone before it.
        static let shove = 0.006
    }
    /// What two skirts have different. The robes of the four are wool on a coarse grid. His is linen: a fine grid with all of its cloth in it,
    /// four columns to a fold, so that the folds are those of the mesh and every one of them moves.
    struct Weave: Codable {
        /// How far the cloth opens beyond the cut: at the belt, down from row `open` on, and what then pulls it closed again.
        var pleatTop = Wool.pleatTop, pleat = Wool.pleat, open = 3.0, fold = Wool.fold
        /// Against being pushed together, on the bias, bent along the threads and around him.
        var squeeze = Wool.squeeze, shear = Wool.shear, flute = Wool.flute, crimp = Wool.crimp
        /// Share of the speed lost in a second.
        var loss = Wool.loss, own = Wool.own, grip = Wool.grip
        /// How much of a jolt the skirt has still to feel when it is over (`Carriage.late`). All of its cloth swings ahead of him at a wall, and wide as it is it then stands open.
        var late = Carriage.late
        /// Metres a second squared at which he may drop away from under the skirt (`Carriage`): a little more than a man falls, so that no jump is touched.
        var fall = 1e9
        /// Folds that the cut gets beside those of the mesh, metres at the hem, and how deep the ones are that only the picture has.
        var deep = Wool.deep, ripple = Wool.ripple
        /// Rows from the belt that lie on his belly. Rows from the hem up whose threads are felt in the middle too, down the cloth and around it, since a heel is small enough to come out between two joints. In a coarse grid (-1) all of them are.
        var belly = 3, heel = -1, toe = 0
        /// The rows around him that are felt when he leaps, and how fast his hips go up then, metres a second. A calf that shoots up at 12 m/s passes between two joints; one that he lifts slowly would carry the skirt up through the mantle.
        var fast = 0, rise = 1.5
        /// How much wider the cloth may get around him when his knees are far apart to the sides. He sits astride with more way around his knees than
        /// the robe has there; in life it is hitched up first, here a leg would step out through it and stay outside.
        var astride = 0.0
        /// How much easier its folds give way on a man who lies.
        var limp = 0.0
        /// How much of its softness it loses on a man who sits down on the ground: what lies well on the thigh of a walker slips between the knees of one who draws them up.
        var brace = 0.0
        /// How much of the air the mantle feels, and how much thicker his arms are under it: a sleeve is wider than an arm.
        var sail = 1.0, sleeve = 0.0
        /// The same as `loss` for the end in front of his thigh: it hangs free from the belt, and at a run or at a wall it would fly out level.
        var apron = Wool.loss
        /// How far that end may stand off the skirt before the cloth clings to it again. Without this it swings out beside him, and one sees it from behind.
        var cling = Double.infinity
        /// Metres that a joint of the mantle may lie above the skirt. Folds that are in the mesh go down as far as that between two joints. `close` is the same for the end in front, which one sees beside him from behind as soon as it stands off, and for the last rows on his back, which a heel would throw the skirt over.
        var lie = 0.03, close = 0.03
        /// Metres that a place of the skirt may lie above the one it hangs from, seen along the leg under it. A crease does. Farther up the robe turns over: in a vault all of it stood round his belt, inside out.
        var turn = Double.infinity
        /// How hard the wind of his own way presses the cloth on him.
        var windward = Wool.windward
        /// Columns to either side over which the mantle feels the skirt under it. With one, the wall of a fold turns it aside, its edge slips into the fold and the two never come apart again.
        var broad = 1
        /// How far the skirt gives way where an end of the mantle presses on it: with much of it a pleat rolls over the edge of the mantle.
        var yields = 0.5
        /// `flute` and `grip` in a run. There the calf throws the hem up faster than it can fall. A soft pleat then buckles, and what is slack goes out to both sides
        /// like wide trousers: so the pleats behind and beside him are held, and slide off the calf. Those over the thigh stay soft, fall from the knee and keep their grip: without it they leave his knees when he tucks them for a vault.
        var held = Wool.flute, slip = Wool.grip
        static let wool = Weave()
        /// It folds easily down its length, so that it lies on the thigh and falls from the knee, and it clings to the heel a little before it falls. A variable only for the film of the workshop, which tries others.
        static nonisolated(unsafe) var linen = Weave(pleatTop: 0.3, pleat: 0, open: 4, fold: 0.015, squeeze: 1e-2, shear: 0.01, flute: 0.07, crimp: 0.3, loss: 4, own: 1.1, grip: 0.5, late: 1, fall: 12, deep: 0, ripple: 0, belly: 4, heel: 4, toe: 1, fast: 4, astride: 0.6, limp: 40, brace: 0.7, sail: 0.3, sleeve: 0.040, apron: 15, cling: 0.045, lie: 0.09, close: 0.05, turn: 0.04, windward: 1, broad: 2, yields: 0.15, held: 0.007, slip: 0.2)
    }
    /// Of twenty pleats, those that stand out, and how deep the fold after each is cut. Not even: no two folds of a robe are.
    private static let crests = [0, 4, 9, 13, 16, 20], folded = [1.0, 0.8, 1.1, 0.75, 0.9]
    static let step = 1.0 / 60, parts = 8, batch = 10
    private static let legParts = 9, trunkParts = 10, balls = [3, 7]

    private let weave: Weave
    private let sheets: [Sheet], nodes: Int, skirt: Int, body: [Part], scale: Double
    /// The first node of the end in front of his thigh.
    private let apron: Int
    private let joints: [(joint: Joint, parent: Joint, node: Int, base: Rotation3)]
    private let block: Reals, whole: Places
    // Nodes: place, speed, place before the step, what is kept while a frame is shown, both ways of the held row, bind pose.
    private let x, v, old, keepX, keepV, held, heldNow, still: Reals
    private let light, mass, long, push, more, calm, sign: Reals
    private let up, down, left, right, top, near: Places
    private let lie: Reals
    /// How each pleat of the skirt was cut: its bend at each node, and the same turned with him.
    private let cutBend, bend: Reals
    /// The same around the body: the folds as they were laid.
    private let cutBow, bow: Reals
    /// How long the cloth is from the pleat before to the one after.
    private let girth: Reals
    /// How long a leg has been under each place, from 0 to 1.
    private let smooth: Reals
    /// How far each pleat is from his front, from 0 to 1.
    private let hind: Reals
    // Threads.
    private let threads: Int, folds: Range<Int>, net: UnsafeMutablePointer<Thread>
    // Middles of threads, those of the skirt first.
    private let middles, skirtMiddles, steady: Int, mi, mj: Places
    // For each sample and each part of the body: how near it was cut, and on which side.
    private let samples: Int, room, out: Reals
    // Where the samples are while the parts push them one after the other, and the square of the distance at which each part (first) feels each sample.
    private let qx, qy, qz, over, felt: Reals
    /// Around each small patch of the samples a box: a leg in front of him is soon done with the cloth behind.
    private let boxes: Reals
    // Parts of the body at the last step, now, and within a step: ends, radii, turn (3 + 3 + 9), the way of both ends in this part of a step, and one over the length squared.
    private let was, now, cap: Reals
    /// From how far each part can be felt at most.
    private let grasp: Reals
    /// Both ends of each part in the bind pose.
    private let bindPart: [(a: Triple, b: Triple)]
    private var rest = 0.0, isFresh = true, facing = Rotation3(), hips = Triple(), floor = 0.0
    /// For each column of the skirt the way from the belt to the side of the knee and foot under it, and how much of that is the right leg.
    private let falls: Reals
    /// Threads around the skirt, how long they were made, and how much longer they may be now.
    private let around: [Range<Int>], cutFar: [Double], knees: (left: Joint, right: Joint)
    private var opened = 1.0
    /// How many times easier than while it hangs the folds give way.
    private var soft = 1.0
    /// From 0 at a walk to 1 in a run, and 1 in the saddle.
    private var haste = 0.0
    /// 1 when his hips have just gone up as only a jump or a vault takes them, and 0 half a second later (`Weave.fast`).
    private var leap = 0.0
    /// How far he sits on the ground, 0...1. The skirt then has nothing to hang from: as firm and as wide as in the saddle it stood over his knees like a cushion and hid his hands. No wider than on his feet, a knee came through it.
    var seated = 0.0
    /// The ground under him then: its height where he sits, and how it falls away to both sides.
    var ground = (at: Triple(), x: 0.0, z: 0.0)
    /// Then the skirt is laid over his legs, see `SeatedRobe`, and the threads only say how it comes there.
    private let lap: SeatedRobe, laid: Reals, ahead: Triple
    private var cover = 0.0
    /// Where the end of the mantle in front of his thigh lies on the skirt: over which place, and how far from it in the frame of the cloth there.
    private let pins: [(node: Int, over: Int, off: Triple)]
    private var pinned: [Triple]
    /// The skirt feels more of his way than the ends of the mantle do.
    private var carriage = Carriage(), tails = ClothSheet.loose(), yaw = 0.0
    private static func loose(_ way: Triple = Triple()) -> Carriage { Carriage(way, push: Wool.tailPush, late: Wool.tailLate) }

    /// Nil when the model has no grid: older models keep their chains.
    init?(_ rig: Rig, bind: Rig) {
        guard rig["cloth_tunic_00_3"] != nil, rig.joints.count == bind.joints.count else { return nil }
        bind.root.refresh()
        var made: [Sheet] = [], place: [Triple] = [], shown: [(Joint, Joint, Int, Rotation3)] = []
        for name in ["cloth_tunic", "cloth_mantle_back", "cloth_mantle_front"] {
            func joint(_ r: Rig, _ c: Int, _ row: Int) -> Joint? { r[String(format: "\(name)_%02d_%d", c, row)] }
            var columns = 0, rows = 0
            while joint(rig, columns, 1) != nil { columns += 1 }
            while joint(rig, 0, rows + 1) != nil { rows += 1 }
            guard columns > 2, rows > 1 else { continue }
            let first = place.count
            var grid: [Triple] = [], holders: [Holder] = []
            for c in 0..<columns {
                guard let held = joint(rig, c, 1)?.parent, let kept = joint(bind, c, 1)?.parent else { return nil }
                if let last = holders.last, last.joint === held { holders[holders.count - 1] = Holder(joint: held, back: last.back, columns: last.columns.lowerBound..<(c + 1)) }
                else { holders.append(Holder(joint: held, back: kept.world.inverse, columns: c..<(c + 1))) }
            }
            for r in 1...rows {
                for c in 0..<columns {
                    guard let j = joint(rig, c, r), let b = joint(bind, c, r), let p = j.parent else { return nil }
                    shown.append((j, p, first + r * columns + c, b.world.turn))
                    grid.append(b.world.position)
                }
            }
            // The held row goes on where the first two rows point.
            place += (0..<columns).map { grid[$0] * 2 - grid[$0 + columns] } + grid
            made.append(Sheet(first: first, columns: columns, rows: rows, closed: name == "cloth_tunic", holders: holders))
        }
        guard let robe = made.first, robe.closed, robe.columns % 4 == 0 else { return nil }
        let weave = robe.columns > 24 ? Weave.linen : .wool
        // The body. Sizes are those of a man with a thigh of 40 cm.
        guard let hipL = bind["LeftUpLeg"], let kneeL = bind["LeftLeg"], let hipR = bind["RightUpLeg"], let rigKneeL = rig["LeftLeg"], let rigKneeR = rig["RightLeg"] else { return nil }
        let size = hipL.world.position.distance(to: kneeL.world.position) / 0.40
        var ahead = Triple()
        for side in ["Left", "Right"] { if let a = bind[side + "Foot"], let t = bind[side + "ToeBase"] { ahead += (t.world.position - a.world.position).across(.up).unit } }
        ahead = ahead.length > 0.1 ? ahead.unit : .back
        var body: [Part] = []
        func part(_ a: String, _ b: String, _ ra: Double, _ rb: Double, by turner: String, from: Triple = Triple(), to: Triple = Triple(), foot: Bool = false) -> Bool {
            guard let ja = rig[a], let jb = rig[b], let t = rig[turner], let ba = bind[a], let bb = bind[b], let bt = bind[turner] else { return false }
            body.append(Part(a: ja, b: jb, stepA: ba.world.turn.inverse.turning(from), stepB: bb.world.turn.inverse.turning(to), ra: ra * size, rb: rb * size,
                             turner: t, unturn: bt.world.turn.inverse, isFoot: foot))
            return true
        }
        for s in ["Left", "Right"] {
            let heel = (ahead * -0.045 - .up * 0.050) * size, ball = (ahead * 0.105 - .up * 0.060) * size
            let thigh = bind.legs[s + "UpLeg"], shin = bind.legs[s + "Leg"], a = thigh.map { ($0.upper, $0.lower) } ?? (1, 1), b = shin.map { ($0.upper, $0.lower) } ?? (1, 1), off = thigh?.aside ?? Triple(), low = shin?.aside ?? Triple()
            guard part(s + "UpLeg", s + "Leg", 0.086 * a.0, 0.068 * a.1, by: s + "UpLeg", from: off, to: off), part(s + "Leg", s + "Foot", 0.068 * b.0, 0.056 * b.1, by: s + "Leg", from: low, to: low),
                  part(s + "Foot", s + "Foot", 0.054, 0.042, by: s + "Leg", to: heel, foot: true),
                  part(s + "Foot", s + "Foot", 0.036, 0.034, by: s + "Leg", from: heel, to: ball, foot: true) else { return nil }
        }
        guard hipR.parent != nil, part("LeftUpLeg", "RightUpLeg", 0.100, 0.100, by: "Hips") else { return nil }
        guard part("Spine", "Spine2", 0.105, 0.115, by: "Spine1") || part("Hips", "Hips", 0.105, 0.105, by: "Hips", to: .up * 0.3 * size) else { return nil }
        for s in ["Left", "Right"] {
            guard let elbow = bind[s + "ForeArm"], let wrist = bind[s + "Hand"], part(s + "Arm", s + "ForeArm", 0.052 + weave.sleeve, 0.046 + weave.sleeve, by: s + "Arm"), part(s + "ForeArm", s + "Hand", 0.046 + weave.sleeve, 0.040 + weave.sleeve, by: s + "ForeArm"),
                  part(s + "Hand", s + "Hand", 0.038, 0.028, by: s + "Hand", to: (wrist.world.position - elbow.world.position) * 0.72) else { return nil }
        }

        // Neighbours, lengths, threads: groups in which no node comes twice, so that the order within a group says nothing.
        let n = place.count
        var above = Array(0..<n), below = above, before = above, after = above, tops = above, reach = Array(repeating: 0.0, count: n)
        var pleated = 0..<0, arcs = 0..<0
        var list: [(Int, Int, Double, Double, Double, Double)] = [], pairs: [(Int, Int)] = [], tailPairs: [(Int, Int)] = [], always = 0
        // The cut: the robe of the bind pose with its folds laid between the pleats that stand out.
        var cut = place
        for r in 1...robe.rows {
            let row = robe.first + r * robe.columns, C = robe.columns, middle = (0..<C).reduce(Triple()) { $0 + place[row + $1] } * (1 / Double(C))
            for (k, depth) in Self.folded.enumerated() where weave.deep > 0 {
                let a = Self.crests[k] * C / 20, b = Self.crests[k + 1] * C / 20
                for c in a..<b {
                    var out = (place[row + (c + 1) % C] - place[row + (c + C - 1) % C]).cross(.up).unit
                    if out.dot(place[row + c] - middle) < 0 { out = out * -1 }
                    let share = 0.5 - 0.5 * cos(Double(c - a) / Double(b - a) * 2 * .pi)
                    cut[row + c] = place[row + c] - out * ((share - Wool.proud) * depth * weave.deep * size * Double(r) / Double(robe.rows))
                }
            }
        }
        func span(_ i: Int, _ j: Int) -> Double { cut[i].distance(to: cut[j]) }
        for s in made {
            let (C, R) = (s.columns, s.rows), last = s.closed ? C : C - 1
            func at(_ r: Int, _ c: Int) -> Int { s.first + r * C + c % C }
            func pleat(_ r: Int) -> Double {
                if !s.closed { return Wool.pleatTop }
                let k = min(1, Double(r) / weave.open)
                return weave.pleatTop + (weave.pleat - weave.pleatTop) * k * k * (3 - 2 * k)
            }
            func arc(_ r: Int, _ c: Int, _ many: Int) -> Double { (0..<many).reduce(0) { $0 + span(at(r, c + $1), at(r, c + $1 + 1)) } }
            for r in 0...R {
                for c in 0..<C {
                    let i = at(r, c)
                    tops[i] = at(0, c)
                    if r > 0 { above[i] = at(r - 1, c); reach[i] = reach[at(r - 1, c)] + span(i, at(r - 1, c)) }
                    if r < R { below[i] = at(r + 1, c) }
                    if s.closed || c > 0 { before[i] = at(r, c + C - 1) }
                    if s.closed || c < C - 1 { after[i] = at(r, c + 1) }
                }
            }
            func thread(_ i: Int, _ j: Int, open: Double = 0, _ wide: Double, _ short: Double) { let k = span(i, j); list.append((i, j, k, k * (1 + open), wide, short)) }
            func limit(_ i: Int, _ j: Int, _ far: Double, _ wide: Double) { list.append((i, j, 0, far, wide, wide)) }
            for p in 0..<2 { for r in stride(from: p, to: R, by: 2) { for c in 0..<C { thread(at(r, c), at(r + 1, c), Wool.warp, s.closed ? weave.squeeze : Wool.squeeze) } } }
            let across = list.count
            for p in 0..<2 { for r in 1...R { for c in stride(from: p, to: last, by: 2) { thread(at(r, c), at(r, c + 1), open: pleat(r), Wool.weft, s.closed ? weave.squeeze : Wool.squeeze) } } }
            if s.closed { pleated = across..<list.count }
            let askew = s.closed ? weave.shear : Wool.drape   // the narrow ends of the mantle are looser on the bias: as firm as the robe they fly up like a board at a run
            for (a, b) in [(0, 1), (1, 0)] { for p in 0..<2 { for r in stride(from: p, to: R, by: 2) { for c in 0..<last { thread(at(r, c + a), at(r + 1, c + b), askew, askew) } } } }
            // The pleats of the skirt are beams, see `hang`; the ends of the mantle are soft.
            if !s.closed { for p in 0..<2 { for r in 0..<(R - 1) where r / 2 % 2 == p { for c in 0..<C { thread(at(r, c), at(r + 2, c), Wool.bend, Wool.bend) } } } }
            if !s.closed { for p in 0..<2 { for r in 1...R { for c in 0..<(C - 2) where c / 2 % 2 == p { thread(at(r, c), at(r, c + 2), open: pleat(r), Wool.round * 4, Wool.round) } } } }
            // Long threads pull only when all the pleats between their ends are open: they carry a pull around the body at once.
            let far = list.count
            for many in s.closed ? [C / 4, C / 10] : [2] {
                for p in 0..<2 { for r in 1...R { for c in 0..<(s.closed ? C : C - many) where c / many % 2 == p { limit(at(r, c), at(r, c + many), arc(r, c, many) * (1 + pleat(r)), Wool.weft) } } }
            }
            if s.closed { arcs = far..<list.count }
            for p in 0..<2 { for r in 0..<(R - 1) where r / 2 % 2 == p { for c in 0..<C { limit(at(r, c), at(r + 2, c), span(at(r, c), at(r + 1, c)) + span(at(r + 1, c), at(r + 2, c)), Wool.warp) } } }
            var own: [(Int, Int)] = []
            let fine = s.closed && weave.heel >= 0
            for r in 0..<R where !fine || r >= R - weave.heel { for c in 0..<C { own.append((at(r, c), at(r + 1, c))) } }
            for r in 1...R where !fine || r > R - weave.toe { for c in 0..<last { own.append((at(r, c), at(r, c + 1))) } }
            if s.closed { always = own.count }
            if fine { for r in max(1, R - max(weave.fast, weave.toe) + 1)..<max(1, R - weave.toe + 1) { for c in 0..<last { own.append((at(r, c), at(r, c + 1))) } } }
            if s.closed { pairs += own } else { tailPairs += own }
        }

        // One block for all numbers.
        let m = pairs.count + tailPairs.count, k = n + m, parts = body.count, tn = list.count
        let sizes = [3 * n, 3 * n, 3 * n, 3 * n, 3 * n, 3 * n, 3 * n, 3 * n, n, n, n, 3 * n, 3 * n, 3 * n, made.count, n, k * parts, 3 * k * parts, 17 * parts, 17 * parts, 24 * parts, 3 * n, 3 * n, 3 * n, 3 * n, n, n, parts, k, k, k, k, k * parts, 6 * ((k + Self.batch - 1) / Self.batch), n, 4 * robe.columns, 3 * robe.columns * (robe.rows + 1)]
        block = .allocate(capacity: sizes.reduce(0, +))
        block.initialize(repeating: 0, count: sizes.reduce(0, +))
        var at = block, piece: [Reals] = []
        for s in sizes { piece.append(at); at += s }
        (x, v, old, keepX, keepV, held, heldNow, still) = (piece[0], piece[1], piece[2], piece[3], piece[4], piece[5], piece[6], piece[7])
        (light, mass, long, push, more, calm, sign, lie) = (piece[8], piece[9], piece[10], piece[11], piece[12], piece[13], piece[14], piece[15])
        (room, out, was, now, cap) = (piece[16], piece[17], piece[18], piece[19], piece[20])
        (cutBend, bend, cutBow, bow, girth, smooth, grasp) = (piece[21], piece[22], piece[23], piece[24], piece[25], piece[26], piece[27])
        (qx, qy, qz, over, felt, boxes) = (piece[28], piece[29], piece[30], piece[31], piece[32], piece[33])
        (hind, falls, laid) = (piece[34], piece[35], piece[36])
        net = .allocate(capacity: tn)
        whole = .allocate(capacity: 6 * n + 2 * m)
        whole.initialize(repeating: 0, count: 6 * n + 2 * m)
        (up, down, left, right, top, near) = (whole, whole + n, whole + 2 * n, whole + 3 * n, whole + 4 * n, whole + 5 * n)
        (mi, mj) = (whole + 6 * n, whole + 6 * n + m)
        apron = made.count > 2 ? made[2].first : n
        (nodes, skirt, threads, middles, skirtMiddles, steady, samples) = (n, robe.columns * (robe.rows + 1), tn, m, pairs.count, always, k)
        (sheets, self.body, scale, folds, self.weave) = (made, body, size, pleated, weave)
        (around, cutFar, knees) = ([pleated, arcs], list.map { $0.3 }, (rigKneeL, rigKneeR))
        for i in 0..<n {
            (up[i], down[i], left[i], right[i], top[i], long[i]) = (above[i], below[i], before[i], after[i], tops[i], reach[i])
            Self.put(place[i], still, i); Self.put(place[i], x, i)
        }
        (lap, self.ahead) = (SeatedRobe(still, columns: robe.columns, rows: robe.rows, parts: Self.legParts, ahead: ahead, scale: size), ahead)
        for i in robe.columns..<(skirt - robe.columns) { Self.put(cut[i - robe.columns] + cut[i + robe.columns] - cut[i] * 2, cutBend, i) }
        for i in robe.columns..<skirt {
            Self.put(cut[before[i]] + cut[after[i]] - cut[i] * 2, cutBow, i)
            girth[i] = cut[i].distance(to: cut[before[i]]) + cut[i].distance(to: cut[after[i]])
        }
        for (i, e) in (pairs + tailPairs).enumerated() { (mi[i], mj[i]) = e }
        // Mass, the side that looks outwards, and the turn of each joint against its place in the cloth.
        for (q, s) in made.enumerated() {
            let own = s.first..<(s.first + s.columns * (s.rows + 1))
            let middle = own.reduce(Triple()) { $0 + place[$1] } * (1 / Double(own.count))
            var outwards = 0.0
            for i in own {
                let c = (place[below[i]] - place[above[i]]).cross(place[after[i]] - place[before[i]])
                outwards += c.unit.dot((place[i] - middle).across(.up)) > 0 ? 1 : -1
                mass[i] = max(1e-4, c.length * 0.5) * Wool.area
                light[i] = i < s.first + s.columns ? 0 : 1 / mass[i]
            }
            sign[q] = outwards > 0 ? 1 : -1
        }
        for i in 0..<skirt {
            let ring = i / robe.columns * robe.columns, middle = (ring..<(ring + robe.columns)).reduce(Triple()) { $0 + place[$1] } * (1 / Double(robe.columns))
            hind[i] = 1 - smoothstep((place[i] - middle).across(.up).unit.dot(ahead), 0.1, 0.6)
        }
        var laps: [(node: Int, over: Int, off: Triple)] = []
        if made.count > 2 {
            for i in (made[2].first + made[2].columns)..<n {
                let k = (0..<(robe.columns * (robe.rows + 1))).min { place[$0].distance(to: place[i]) < place[$1].distance(to: place[i]) }!
                let off = Self.frame(still, above[k], below[k], before[k], after[k], sign[0]).inverse.turning(place[i] - place[k])
                laps.append((i, k, Triple(off.x, off.y, -max(0.026, min(0.05, -off.z)))))
            }
        }
        (pins, pinned) = (laps, laps.map { _ in Triple() })
        for (e, t) in list.enumerated() {
            (net + e).initialize(to: Thread(i: Int32(3 * t.0), j: Int32(3 * t.1), far: Float(t.3), low: Float(t.2), wide: Float(t.4), short: Float(t.5), loose: pleated.contains(e) ? Float(weave.fold) : .infinity, wi: Float(light[t.0]), wj: Float(light[t.1])))
        }
        var links: [(joint: Joint, parent: Joint, node: Int, base: Rotation3)] = []
        for (j, p, i, turn) in shown {
            let q = made.lastIndex { $0.first <= i }!
            links.append((j, p, i, Self.frame(still, above[i], below[i], before[i], after[i], sign[q]).inverse * turn))
        }
        joints = links
        let (l, r) = (bind.joints[rig.joints.firstIndex { $0 === rigKneeL }!].world.position, bind.joints[rig.joints.firstIndex { $0 === rigKneeR }!].world.position), across = r - l
        for c in 0..<robe.columns { falls[4 * c + 3] = clamp((place[c] - l).dot(across) / across.dot(across)) }
        // How near and on which side of each part every sample was cut.
        var cutParts: [(a: Triple, b: Triple)] = []
        for (c, e) in body.enumerated() {
            let ba = bind.joints[rig.joints.firstIndex { $0 === e.a }!].world, bb = bind.joints[rig.joints.firstIndex { $0 === e.b }!].world
            let a = ba.position + ba.turn.turning(e.stepA), b = bb.position + bb.turn.turning(e.stepB), way = b - a
            cutParts.append((a, b))
            for i in 0..<k {
                let p = i < n ? place[i] : (place[mi[i - n]] + place[mj[i - n]]) * 0.5
                let f = clamp((p - a).dot(way) / max(1e-9, way.dot(way))), off = p - (a + way * f), flat = (e.isFoot ? p - a : off).across(.up)
                room[i * parts + c] = min(e.ra + (e.rb - e.ra) * f + Wool.margin, off.length - 0.002)
                grasp[c] = max(grasp[c], room[i * parts + c] + Wool.passed)
                // What the body holds is not pushed.
                let reach = room[i * parts + c] + (i < skirt || (i >= n && i < n + skirtMiddles) ? Wool.passed : 0)
                felt[c * k + i] = i < n && light[i] == 0 ? 0 : reach * reach
                Self.put(flat * (1 / (flat.length + 1e-9)), out, i * parts + c)
            }
        }
        bindPart = cutParts
        for i in skirt..<max(skirt, n) {
            near[i] = nearest(i)
            var normal = Triple()
            // The end in front of his thigh keeps off it: his knee comes up under it with every step.
            let row = weave.heel >= 0 && i >= apron ? (i - apron) / made[2].columns : 0
            let isLoose = i >= apron || (i - skirt) / made[1].columns >= Wool.tail
            lie[i] = min(isLoose ? weave.close : weave.lie, max(row > 0 ? min(0.024, 0.014 + 0.005 * Double(row - 1)) : 0.006, gap(i, &normal)))
        }
    }

    deinit { block.deallocate(); whole.deallocate(); net.deallocate() }

    /// Forget what moved before: after a jump to another place.
    func reset() { isFresh = true }

    var names: [String] { joints.map(\.joint.name) }
    /// Where the cloth was last shown.
    var places: [Triple] { joints.map { $0.joint.world.position } }
    /// Threads around the skirt that are longer than their open pleats allow, by more than a share of their length, and all of them.
    func strained(beyond much: Double) -> (over: Int, all: Int) {
        (folds.filter { Self.get(x, Int(net[$0].i) / 3).distance(to: Self.get(x, Int(net[$0].j) / 3)) > Double(net[$0].far) * (1 + much) }.count, folds.count)
    }

    // MARK: a frame

    /// The rig stands as this frame shows it, and is refreshed. `wind` in the world, metres a second.
    func update(_ dt: Double, wind: Triple) {
        measure(dt)
        let turn = sheets[0].carrier.world.turn, place = sheets[0].carrier.world.position
        let alike = abs(turn.x * facing.x + turn.y * facing.y + turn.z * facing.z + turn.w * facing.w)
        let isFar = isFresh || place.distance(to: hips) > 0.9
        defer { (facing, isFresh) = (turn, false) }
        if isFar { settle(going: Triple()); lay(over: 1) } else if alike < 0.82 {
            // Turned round within a frame: he is shown so, and goes on from the next.
            settle(going: dt > 0 ? (place - hips) * (1 / (rest + dt)) : Triple())
            lay(over: 1)
            return write()
        }
        rest = min(rest + max(0, dt), 6 * Self.step)
        let count = Int(rest / Self.step + 1e-9), whole = rest, ahead = Carriage.yaw(turn), swing = Carriage.between(yaw, ahead)
        let way = whole > 0 ? (place - hips) * (1 / whole) : carriage.way
        let spin = whole > 0 ? (robe: Carriage.unfelt(swing / whole), ends: Carriage.unfelt(swing / whole, Wool.tailSpin)) : (0, 0)
        if count > 0 {
            for s in 0..<count {
                carry(carriage.step(way, Self.step), 0..<skirt); carry(tails.step(way, Self.step), skirt..<nodes)
                advance(Double(s) * Self.step / whole, min(1, Double(s + 1) * Self.step / whole), Self.step, Self.parts, wind, spin: spin, to: place)
                lay(over: 1)
                iron()
            }
            let gone = min(1, Double(count) * Self.step / whole)
            for i in 0..<(17 * body.count) { was[i] += (now[i] - was[i]) * gone }
            for s in sheets { for i in (3 * s.first)..<(3 * (s.first + s.columns)) { held[i] += (heldNow[i] - held[i]) * gone } }
            hips += (place - hips) * gone
            yaw = Carriage.between(0, yaw + swing * gone)
            rest = max(0, whole - Double(count) * Self.step)
        }
        // A frame is seldom shown at the end of a step. What is left of the time is shown and then forgotten.
        if rest > 1e-6 {
            keepX.update(from: x, count: 3 * nodes); keepV.update(from: v, count: 3 * nodes)
            let kept = (carriage, tails, leap)
            carry(carriage.step(way, rest), 0..<skirt); carry(tails.step(way, rest), skirt..<nodes)
            advance(0, 1, rest, max(1, Int(rest / Self.step * Double(Self.parts) + 0.999)), wind, spin: spin, to: place)
            (carriage, tails, leap) = kept
            lay(over: rest / Self.step)
            write()
            x.update(from: keepX, count: 3 * nodes); v.update(from: keepV, count: 3 * nodes)
        } else {
            write()
        }
    }

    /// What he did more suddenly than the cloth may feel, it does with him.
    private func carry(_ push: Triple, _ own: Range<Int>) {
        if push.x == 0 && push.y == 0 && push.z == 0 { return }
        for i in own where light[i] > 0 { v[3 * i] += push.x; v[3 * i + 1] += push.y; v[3 * i + 2] += push.z }
    }
    private func carry(turning angle: Double, around c: Triple, _ own: Range<Int>) {
        if angle == 0 { return }
        let s = sin(angle), k = cos(angle), g = carriage.way
        for i in own where light[i] > 0 {
            let a = 3 * i, b = a + 2, px = x[a] - c.x, pz = x[b] - c.z, vx = v[a] - g.x, vz = v[b] - g.z
            (x[a], x[b]) = (c.x + px * k + pz * s, c.z - px * s + pz * k)
            (v[a], v[b]) = (g.x + vx * k + vz * s, g.z - vx * s + vz * k)
        }
    }

    /// Where the body is now.
    private func measure(_ dt: Double) {
        floor = .infinity
        var legs = (Triple(), Triple())
        for (c, e) in body.enumerated() {
            let a = e.a.world.position + e.a.world.turn.turning(e.stepA), b = e.b.world.position + e.b.world.turn.turning(e.stepB), turn = e.turner.world.turn * e.unturn, p = now + 17 * c
            Self.put(a, p, 0); Self.put(b, p, 1)
            Self.put(turn.turning(.right), p, 2); Self.put(turn.turning(.up), p, 3); Self.put(turn.turning(.back), p, 4)
            (p[15], p[16]) = (e.ra, e.rb)
            // Whatever he does, the ground is not above any part of him. Taken from his feet alone it was, whenever he dived: it lifted the whole robe off his legs.
            floor = min(floor, a.y - e.ra, b.y - e.rb)
            if c < 2 { legs.0 += b * 0.5 } else if c == 4 || c == 5 { legs.1 += b * 0.5 }
        }
        let belt = sheets[0].carrier.world
        // The knees count as much as the feet: tucked for a vault, his feet are behind him, and the cloth in front is not to go there through his thighs.
        let lean = belt.position + (belt.turn * sheets[0].back.turn).turning(.up) * 0.4
        for c in 0..<sheets[0].columns {
            let w = falls[4 * c + 3], way = legs.0 * (1 - w) + legs.1 * w - lean
            Self.put(way * (1 / max(0.01, way.length)), falls + c, c)
        }
        // Folds stand by themselves only because they hang. On a man who lies on his back the same firmness holds the skirt up over his shins like a hoop.
        // It gives way only when he is nearly down: limp any sooner, it slips between his knees while they are still on their way.
        let lain = smoothstep(seated, 0.6, 1)
        if weave.limp > 0 { soft = (1 - weave.brace * smoothstep(seated, 0, 0.15)) * (1 + weave.limp * max(lain, smoothstep((belt.turn * sheets[0].back.turn).turning(.back).y, 0.5, 0.85))) }
        if weave.astride > 0 {
            // A stride has them 25 cm apart to the sides at most, a saddle 60.
            let apart = abs((knees.left.world.position - knees.right.world.position).dot((belt.turn * sheets[0].back.turn).turning(.right))) / scale
            // It closes slowly: drawn in as fast as he gets off, it would slip to the inner side of the leg.
            let more = max(1 + weave.astride * (1 - 0.5 * lain) * clamp((apart - 0.30) / 0.25), min(opened, isFresh ? 1 : opened - 0.4 * dt))
            if abs(more - opened) > 0.004 || (more == 1 && opened != 1) {
                opened = more
                for own in around { for e in own { net[e].far = Float(cutFar[e] * more) } }
            }
        }
        for s in sheets {
            for h in s.holders {
                let to = h.joint.world * h.back
                for i in (s.first + h.columns.lowerBound)..<(s.first + h.columns.upperBound) { Self.put(to.point(Self.get(still, i)), heldNow, i) }
            }
        }
        // Cloth hangs plumb: its cut turns with him and does not lean.
        let robe = sheets[0], level = Rotation3(yaw: Carriage.yaw(robe.carrier.world.turn * robe.back.turn))
        for i in robe.columns..<(skirt - robe.columns) { Self.put(level.turning(Self.get(cutBend, i)), bend, i) }
        for i in robe.columns..<skirt { Self.put(level.turning(Self.get(cutBow, i)), bow, i) }
        // He stands on one knee when it lies: from there on nothing of his legs may be left to a thread.
        cover = smoothstep(seated, 0.02, 0.16)
        if cover > 0 { lap.lay(belt: heldNow, parts: now, soles: Self.balls, ground: { [ground] in ground.at.y + ($0 - ground.at.x) * ground.x + ($1 - ground.at.z) * ground.z }, ahead: level.turning(ahead), to: laid); laid.update(from: heldNow, count: 3 * robe.columns) }
    }

    /// Brings the skirt to where it lies on his legs, by a share of the way.
    private func lay(over much: Double) {
        guard cover > 0 else { return }
        let much = cover < 1 ? cover * much : 1
        for i in (3 * sheets[0].columns)..<(3 * skirt) { x[i] += (laid[i] - x[i]) * much; v[i] *= 1 - much }
        pinMantle()
        for (p, to) in zip(pins, pinned) {
            let i = 3 * p.node
            (x[i], x[i + 1], x[i + 2]) = (mix(x[i], to.x, much), mix(x[i + 1], to.y, much), mix(x[i + 2], to.z, much))
            for k in i..<(i + 3) { v[k] *= 1 - much }
        }
    }

    /// Where the end of the mantle lies on the skirt that was laid. A knee stands out between its few joints: there both are lifted, or the robe comes through it.
    private func pinMantle() {
        guard let s = sheets.last, !pins.isEmpty else { return }
        for (q, p) in pins.enumerated() { pinned[q] = Self.get(laid, p.over) + Self.frame(laid, up[p.over], down[p.over], left[p.over], right[p.over], sign[0]).turning(p.off) }
        for _ in 0..<2 { for a in pins.indices {
            let isEnd = (a + 1) % s.columns == 0, isLast = a + s.columns >= pins.count
            if !isEnd { lift(a, a + 1) }
            if !isLast { lift(a, a + s.columns) }
            if !isEnd && !isLast { lift(a, a + s.columns + 1); lift(a + 1, a + s.columns) }
        } }
    }
    private func lift(_ a: Int, _ b: Int) {
        let C = sheets[0].columns, q = (pinned[a] + pinned[b]) * 0.5, from = pins[a].over, r0 = from / C, r1 = pins[b].over / C, c0 = from % C
        let across = (pins[b].over % C - c0 + C + C / 2) % C - C / 2
        var best = Double.infinity, k = from
        for r in max(1, min(r0, r1) - 1)...min(sheets[0].rows, max(r0, r1) + 1) {
            for c in (min(0, across) - 1)...(max(0, across) + 1) {
                let j = r * C + (c0 + c + C) % C, l = Self.get(laid, j).distance(to: q)
                if l < best { (best, k) = (l, j) }
            }
        }
        let n = Self.frame(laid, up[k], down[k], left[k], right[k], sign[0]).turning(.back) * -1, more = 0.012 * scale - (q - Self.get(laid, k)).dot(n)
        if more > 0 { pinned[a] = pinned[a] + n * more; pinned[b] = pinned[b] + n * more }
    }

    /// The robe as it was cut, on legs that go from there to where they are, until it hangs.
    private func settle(going way: Triple) {
        for s in sheets {
            for h in s.holders {
                let to = h.joint.world * h.back
                for r in 0...s.rows { for c in h.columns { let i = s.first + r * s.columns + c; Self.put(to.point(Self.get(still, i)), x, i) } }
            }
        }
        for i in 0..<(3 * nodes) { v[i] = 0 }
        held.update(from: heldNow, count: 3 * nodes)
        let robe = sheets[0], to = robe.carrier.world * robe.back
        for (c, e) in body.enumerated() {
            let p = was + 17 * c, q = bindPart[c]
            Self.put(to.point(q.a), p, 0); Self.put(to.point(q.b), p, 1)
            Self.put(to.turn.turning(.right), p, 2); Self.put(to.turn.turning(.up), p, 3); Self.put(to.turn.turning(.back), p, 4)
            (p[15], p[16]) = (e.ra, e.rb)
        }
        (carriage, tails) = (Carriage(late: weave.late, fall: weave.fall), Self.loose())
        (rest, leap) = (0, 0)
        for s in 0..<48 { advance(min(1, Double(s) / 24), min(1, Double(s + 1) / 24), Self.step, 4, Triple()) }
        // Turned round in one frame he goes on, and the robe with him.
        for i in 0..<nodes where light[i] > 0 { v[3 * i] += way.x; v[3 * i + 1] += way.y; v[3 * i + 2] += way.z }
        (carriage, tails) = (Carriage(way, late: weave.late, fall: weave.fall), Self.loose(way))
        yaw = Carriage.yaw(robe.carrier.world.turn)
        was.update(from: now, count: 17 * body.count)
        hips = robe.carrier.world.position
    }

    private func write() {
        let isUnder = tuck()
        for s in sheets.indices {
            let e = sheets[s], first = e.first + e.columns, shown = s == 0 && isUnder ? old : x
            var holder = e.carrier, up0 = holder.world.inverse
            for j in joints where j.node >= first && j.node < e.first + e.columns * (e.rows + 1) {
                if j.parent !== holder { holder = j.parent; up0 = holder.world.inverse }
                let i = j.node, turn = Self.frame(x, up[i], down[i], left[i], right[i], sign[s]) * j.base
                j.joint.position = up0.point(Self.get(shown, i))
                j.joint.turn = (up0.turn * turn).normalized
                j.joint.refreshAlone()
                if s == 0 && weave.ripple > 0 { j.joint.fold = wrinkle(i) }
            }
        }
    }

    /// A fold of the skirt that a heel throws up can stand out through the end of the mantle until the threads have it back, some frames later.
    /// Nobody sees what lies under red wool, so there the skirt is shown behind it. The next step knows nothing of this: pushed for good, the two
    /// would hook into each other. The places go to `old`, which only a step uses.
    private func tuck() -> Bool {
        // Where he sits on the ground the end of the mantle lies on the skirt already (`lay`), and what went in there would go into the ground.
        guard weave.heel >= 0, sheets.count > 1, cover < 1 else { return false }
        let e = sheets[1], C = e.columns, R = e.rows, columns = sheets[0].columns
        let inner = (e.first + C)..<(e.first + C * (R + 1))
        old.update(from: x, count: 3 * skirt)
        for j in columns..<skirt { calm[j] = 0 }
        for i in inner {
            let r0 = near[i] / columns, c0 = near[i] % columns
            for r in max(1, r0 - 1)...min(sheets[0].rows, r0 + 1) { for c in (c0 + columns - 6)...(c0 + columns + 6) { calm[r * columns + c % columns] = 1 } }
        }
        for j in columns..<skirt where calm[j] > 0 {
            let p = Self.get(x, j)
            var n = Triple()
            _ = gap(p, j, &n, broad: 9)
            // Seen along the way out of the skirt: the nearest joint of the mantle, and of the faces around it the one before this place.
            var best = 0.04, i = -1
            for k in inner {
                let dx = x[3 * k] - p.x, dy = x[3 * k + 1] - p.y, dz = x[3 * k + 2] - p.z, h = dx * n.x + dy * n.y + dz * n.z, l = dx * dx + dy * dy + dz * dz - 0.8 * h * h
                if l < best { best = l; i = k }
            }
            guard i >= 0 else { continue }
            let row = (i - e.first) / C, column = (i - e.first) % C, o = Self.get(x, i), q = p - o
            func flat(_ a: Triple) -> Triple { a - n * a.dot(n) }
            var beyond = Wool.brim, high = 0.0
            for side in [-1, 1] where (0..<C).contains(column + side) {
                for low in [-C, C] where low < 0 || row < R {
                    let a = Self.get(x, i + side) - o, b = Self.get(x, i + low) - o, fa = flat(a), fb = flat(b), fq = flat(q)
                    let aa = fa.dot(fa), ab = fa.dot(fb), bb = fb.dot(fb), qa = fq.dot(fa), qb = fq.dot(fb), m = 1 / (aa * bb - ab * ab + 1e-9)
                    var u = max(0, (qa * bb - qb * ab) * m), w = max(0, (qb * aa - qa * ab) * m)
                    if u + w > 1 { let k = 1 / (u + w); u *= k; w *= k }
                    let off = q - a * u - b * w, h = off.dot(n), away = (off - n * h).length
                    if away < beyond { (beyond, high) = (away, h) }
                }
            }
            high += Wool.under
            guard high > 0, high < Wool.burst else { continue }
            Self.put(p - n * (high * (1 - beyond / Wool.brim) * clamp(3 - 3 * high / Wool.burst) * (1 - cover)), old, j)
        }
        return true
    }

    /// A robe has more folds than joints. What is over of the cloth lies in them, and an even fold of `Wool.wave` metres that takes up a share of it is so deep:
    /// `wave / pi * sqrt(share)`. A thigh that presses on the cloth smooths them, and below and behind it they hang: so they come and go with his steps.
    private func wrinkle(_ i: Int) -> Float {
        let here = Self.get(x, i), way = here.distance(to: Self.get(x, left[i])) + here.distance(to: Self.get(x, right[i])), columns = sheets[0].columns
        let share = max(0, 1 + Wool.ease - way / girth[i]) * max(0, 1 - Wool.ironed * smooth[i]) * Double(i / columns) / Double(sheets[0].rows)
        return Float(min(Wool.wave / .pi * share / (share.squareRoot() + 0.05), weave.ripple) * scale)
    }
    private func iron() {
        for i in 0..<skirt { more[i] = push[3 * i] == 0 && push[3 * i + 2] == 0 ? 0 : 1 }
        // Under an end of the mantle there is no room for a fold: it would come out through the red cloth.
        for i in skirt..<nodes { let k = near[i]; (more[k], more[left[k]], more[right[k]]) = (1 / Wool.ironed, 1 / Wool.ironed, 1 / Wool.ironed) }
        for i in 0..<skirt { smooth[i] += (more[i] - smooth[i]) * 0.2 }
    }

    private static func put(_ p: Triple, _ to: Reals, _ i: Int) { (to[3 * i], to[3 * i + 1], to[3 * i + 2]) = (p.x, p.y, p.z) }
    private static func get(_ from: Reals, _ i: Int) -> Triple { Triple(from[3 * i], from[3 * i + 1], from[3 * i + 2]) }
    /// The turn of the cloth at a node: up along its threads, back out of its face.
    private static func frame(_ x: Reals, _ u: Int, _ d: Int, _ l: Int, _ r: Int, _ sign: Double) -> Rotation3 {
        let a = get(x, u) - get(x, d), n = (a.cross(get(x, r) - get(x, l)) * sign).unit, up = a.unit
        return Rotation3(right: up.cross(n), up: up, back: n)
    }

    // MARK: a step

    /// The node of the skirt under a node of the mantle.
    private func nearest(_ i: Int) -> Int {
        var best = Double.infinity, found = 0
        let (px, py, pz) = (x[3 * i], x[3 * i + 1], x[3 * i + 2])
        var j = 0
        while j < skirt {
            let dx = x[3 * j] - px, dy = x[3 * j + 1] - py, dz = x[3 * j + 2] - pz, l = dx * dx + dy * dy + dz * dz
            if l < best { best = l; found = j }
            j += 1
        }
        return found
    }

    /// The same on the fine grid, where to look at all of it costs more than all threads of the mantle: only around the place of the step before.
    private func nearby(_ i: Int) -> Int {
        let C = sheets[0].columns, R = sheets[0].rows, r0 = near[i] / C, c0 = near[i] % C
        let (px, py, pz) = (x[3 * i], x[3 * i + 1], x[3 * i + 2])
        var best = Double.infinity, found = near[i]
        for r in max(0, r0 - 1)...min(R, r0 + 1) {
            for c in (c0 - 3)...(c0 + 3) {
                let j = r * C + (c + C) % C, dx = x[3 * j] - px, dy = x[3 * j + 1] - py, dz = x[3 * j + 2] - pz, l = dx * dx + dy * dy + dz * dz
                if l < best { best = l; found = j }
            }
        }
        return found
    }

    /// How far a node of the mantle is outside the skirt, and which way out is.
    private func gap(_ i: Int, _ normal: inout Triple) -> Double { gap(Self.get(x, i), near[i], &normal) }
    private func gap(_ p: Triple, _ k: Int, _ normal: inout Triple, broad: Int = 0) -> Double {
        var l = left[k], r = right[k]
        for _ in 1..<max(weave.broad, broad) { l = left[l]; r = right[r] }
        l *= 3; r *= 3
        let u = 3 * up[k], d = 3 * down[k]
        let ax = x[d] - x[u], ay = x[d + 1] - x[u + 1], az = x[d + 2] - x[u + 2], bx = x[r] - x[l], by = x[r + 1] - x[l + 1], bz = x[r + 2] - x[l + 2]
        var nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx
        let m = sign[0] / ((nx * nx + ny * ny + nz * nz).squareRoot() + 1e-12)
        nx *= m; ny *= m; nz *= m
        normal = Triple(nx, ny, nz)
        return (p.x - x[3 * k]) * nx + (p.y - x[3 * k + 1]) * ny + (p.z - x[3 * k + 2]) * nz
    }

    /// The part of a frame between two shares of it, in `many` small steps: air and weight, threads, mantle on skirt, body, ground.
    private func advance(_ from: Double, _ to: Double, _ dt: Double, _ many: Int, _ wind: Triple, spin: (robe: Double, ends: Double) = (0, 0), to place: Triple = Triple()) {
        let h = dt / Double(many), hh = 1 / (h * h), slow = 1 - Wool.loss * h, robe = 1 - weave.loss * h, parts = body.count
        // So they are on a man astride: the leg that he has just swung over the saddle would keep a hem that is as short as his rolled up behind the calf.
        haste = max(smoothstep(carriage.felt.across(.up).length, 2.2, 4.0), smoothstep(opened, 1.1, 1.4))
        leap = max(smoothstep(carriage.way.y, weave.rise, 2 * weave.rise), leap - dt / 0.5)
        if weave.heel >= 0 && !isFresh { for i in skirt..<max(skirt, nodes) { near[i] = nearby(i) } } else { for i in skirt..<max(skirt, nodes) { near[i] = nearest(i) } }
        for s in 0..<many {
            let t0 = from + (to - from) * Double(s) / Double(many), t1 = from + (to - from) * Double(s + 1) / Double(many)
            if spin.ends != 0 {
                let middle = hips.mixed(with: place, t0)
                carry(turning: spin.robe * h, around: middle, 0..<skirt); carry(turning: spin.ends * h, around: middle, skirt..<nodes)
            }
            blow(h, slow, robe, wind)
            old.update(from: x, count: 3 * nodes)
            var i = 0
            while i < 3 * nodes { x[i] += v[i] * h; i += 1 }
            for e in sheets {
                i = 3 * e.first
                while i < 3 * (e.first + e.columns) { x[i] = held[i] + (heldNow[i] - held[i]) * t1; i += 1 }
            }
            pull(hh)
            i = 0
            while i < 3 * nodes { calm[i] = 0; i += 1 }
            if nodes > skirt { lay() }
            for c in 0..<parts {
                let a = was + 17 * c, b = now + 17 * c, p = cap + 24 * c
                for k in 0..<17 { p[k] = a[k] + (b[k] - a[k]) * t1 }
                for k in 0..<6 { p[17 + k] = (b[k] - a[k]) * (t1 - t0) }
                let wx = p[3] - p[0], wy = p[4] - p[1], wz = p[5] - p[2]
                p[23] = 1 / (wx * wx + wy * wy + wz * wz + 1e-9)   // once here, not for every sample
            }
            touch()
            i = 0
            while i < nodes {
                if light[i] == 0 {
                    (v[3 * i], v[3 * i + 1], v[3 * i + 2]) = (0, 0, 0)
                } else {
                    x[3 * i + 1] = max(x[3 * i + 1], floor + Wool.margin)
                    for k in (3 * i)..<(3 * i + 3) { v[k] = (x[k] - old[k] - calm[k]) / h }
                    // A hand or a knee that sweeps through an end of the mantle in a quick turn does not toss heavy wool to his breast.
                    if i >= skirt { v[3 * i + 1] = min(v[3 * i + 1], carriage.way.y + Wool.toss) }
                }
                i += 1
            }
        }
    }

    /// Weight, and the air: what blows on the cloth and what it has to push aside when it swings.
    private func blow(_ h: Double, _ ends: Double, _ robe: Double, _ wind: Triple) {
        let (gx, gy, gz) = (carriage.way.x, carriage.way.y, carriage.way.z), (x, v, light) = (self.x, self.v, self.light), (up, down, left, right) = (self.up, self.down, self.left, self.right)
        let floor = floor, weave = weave
        for (q, e) in sheets.enumerated() {
            let side = sign[q], free = !e.closed, felt = free ? tails.felt : carriage.felt, slow = e.first == apron ? 1 - weave.apron * h : free ? ends : robe
            var i = e.first + e.columns
            let end = e.first + e.columns * (e.rows + 1)
            while i < end {
                let u = 3 * up[i], d = 3 * down[i], l = 3 * left[i], r = 3 * right[i], k = 3 * i
                let ax = x[d] - x[u], ay = x[d + 1] - x[u + 1], az = x[d + 2] - x[u + 2], bx = x[r] - x[l], by = x[r + 1] - x[l + 1], bz = x[r + 2] - x[l + 2]
                var nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx
                let m = (nx * nx + ny * ny + nz * nz).squareRoot() + 1e-12, f = side / m
                nx *= f; ny *= f; nz *= f
                // Near the ground the wind is weaker. What he makes himself by walking is not.
                let low = 0.25 + 0.35 * clamp((x[k + 1] - floor) / 1.5)
                let ox = wind.x * low - felt.x, oy = wind.y * low - felt.y, oz = wind.z * low - felt.z
                let flow = ox * nx + oy * ny + oz * nz, own = -((v[k] - gx) * nx + (v[k + 1] - gy) * ny + (v[k + 2] - gz) * nz)
                var force = own * abs(own) * weave.own + flow * abs(flow) * (flow < 0 ? weave.windward : Wool.lee)
                if free {   // an end of the mantle meets the air of his way and of its own swing at once, and less of it behind the body
                    let met = own + flow * (flow < 0 ? Wool.bow : Wool.wake)
                    force = met * abs(met) * Wool.own * weave.sail
                }
                let most = abs(flow + own) * 0.5
                let dv = max(-most, min(most, 0.5 * Wool.air * m * 0.5 * force * light[i] * h))
                if free {
                    // An end that points into the wind buckles and is pushed back along its own threads; one that streams with it is not.
                    let rx = ox - (v[k] - gx), ry = oy - (v[k + 1] - gy), rz = oz - (v[k + 2] - gz), speed = (rx * rx + ry * ry + rz * rz).squareRoot()
                    let against = -(ax * rx + ay * ry + az * rz) / ((ax * ax + ay * ay + az * az).squareRoot() * speed + 1e-9)
                    if against > 0 {
                        let across = rx * nx + ry * ny + rz * nz, share = min(0.5, 0.5 * Wool.air * m * 0.5 * Wool.buckle * weave.sail * against * speed * light[i] * h)
                        v[k] += (rx - across * nx) * share; v[k + 1] += (ry - across * ny) * share; v[k + 2] += (rz - across * nz) * share
                    }
                }
                v[k] = gx + (v[k] + nx * dv - gx) * slow
                v[k + 1] = gy + (v[k + 1] + ny * dv - 9.81 * h - gy) * slow
                v[k + 2] = gz + (v[k + 2] + nz * dv - gz) * slow
                i += 1
            }
        }
    }

    /// Every thread once: too long is pulled, too short is pushed a little, and an open pleat of the skirt closes softly.
    private func pull(_ hh: Double) {
        // Every thread is worked the same way, whether it pulls or not: a branch that is taken now and then costs more than the root.
        let (x, net) = (self.x, self.net)
        var e = 0
        while e < threads {
            let t = net[e], i = Int(t.i), j = Int(t.j), dx = x[i] - x[j], dy = x[i &+ 1] - x[j &+ 1], dz = x[i &+ 2] - x[j &+ 2]
            let l = (dx * dx + dy * dy + dz * dz).squareRoot() + 1e-12, far = Double(t.far), low = Double(t.low), isLong = l > far
            let eased = l < low ? t.short : t.loose, give = Double(isLong ? t.wide : eased), a = Double(t.wi), b = Double(t.wj)
            let k = (l - (isLong ? far : low)) / ((a + b + give * hh) * l), ka = k * a, kb = k * b
            x[i] -= dx * ka; x[i &+ 1] -= dy * ka; x[i &+ 2] -= dz * ka
            x[j] += dx * kb; x[j &+ 1] += dy * kb; x[j &+ 2] += dz * kb
            e &+= 1
        }
        hang(hh)
        gather(hh)
        let (light, top, long, falls, skirt, nodes) = (self.light, self.top, self.long, self.falls, self.skirt, self.nodes), columns = sheets[0].columns
        var i = columns
        // Fine linen on a man who tucks his knees would turn inside out over the belt and stay there. Creases are left alone: smoothed away they push the cloth through his knee.
        // It goes no faster than cloth comes back over a leg, or it would go through his knee.
        while weave.turn < 1 && i < skirt {
            let k = 3 * i, u = 3 * (i - columns), w = falls + 4 * (i % columns)
            let above = (x[k] - x[u]) * w[0] + (x[k + 1] - x[u + 1]) * w[1] + (x[k + 2] - x[u + 2]) * w[2] + weave.turn
            if above < 0 { let less = min(-above, Wool.back); x[k] += w[0] * less; x[k + 1] += w[1] * less; x[k + 2] += w[2] * less }
            i += 1
        }
        // No place is farther from the belt than the cloth above it is long.
        i = 0
        while i < nodes {
            if light[i] > 0 {
                let t = 3 * top[i], k = 3 * i, most = long[i] * Wool.tether, dx = x[k] - x[t], dy = x[k + 1] - x[t + 1], dz = x[k + 2] - x[t + 2], ll = dx * dx + dy * dy + dz * dz
                if ll > most * most { let f = most / ll.squareRoot(); x[k] = x[t] + dx * f; x[k + 1] = x[t + 1] + dy * f; x[k + 2] = x[t + 2] + dz * f }
            }
            i += 1
        }
    }

    /// The pleats of the skirt hang as straight as they were cut, each place between the one above and the one below.
    private func hang(_ hh: Double) {
        let columns = sheets[0].columns, give = 1 / (Wool.crease * Wool.crease), stiff = weave.flute * soft * hh, more = (weave.held - weave.flute) * haste * soft * hh, (x, light, bend, hind, skirt) = (self.x, self.light, self.bend, self.hind, self.skirt)
        var i = columns
        while i < skirt - columns {
            let u = 3 * (i - columns), m = 3 * i, d = 3 * (i + columns), wu = light[i - columns], wm = 2 * light[i], wd = light[i + columns]
            let ex = x[u] + x[d] - 2 * x[m] - bend[m], ey = x[u + 1] + x[d + 1] - 2 * x[m + 1] - bend[m + 1], ez = x[u + 2] + x[d + 2] - 2 * x[m + 2] - bend[m + 2]
            let k = 1 / ((wu + wd + 2 * wm + stiff + more * hind[i]) * (1 + (ex * ex + ey * ey + ez * ez) * give))
            x[u] -= ex * k * wu; x[u + 1] -= ey * k * wu; x[u + 2] -= ez * k * wu
            x[m] += ex * k * wm; x[m + 1] += ey * k * wm; x[m + 2] += ez * k * wm
            x[d] -= ex * k * wd; x[d + 1] -= ey * k * wd; x[d + 2] -= ez * k * wd
            i += 1
        }
    }

    /// The folds go back to where the belt laid them, each place between its neighbours around the body. A leg that comes forward opens those before it.
    private func gather(_ hh: Double) {
        let columns = sheets[0].columns, give = 1 / (Wool.crease * Wool.crease), stiff = weave.crimp * soft * hh, (x, light, bow, left, right, skirt) = (self.x, self.light, self.bow, self.left, self.right, self.skirt)
        for p in 0..<2 {
            var i = columns + p
            while i < skirt {
                let u = 3 * left[i], m = 3 * i, d = 3 * right[i], wu = light[left[i]], wm = 2 * light[i], wd = light[right[i]]
                let ex = x[u] + x[d] - 2 * x[m] - bow[m], ey = x[u + 1] + x[d + 1] - 2 * x[m + 1] - bow[m + 1], ez = x[u + 2] + x[d + 2] - 2 * x[m + 2] - bow[m + 2]
                let k = 1 / ((wu + wd + 2 * wm + stiff) * (1 + (ex * ex + ey * ey + ez * ez) * give))
                x[u] -= ex * k * wu; x[u + 1] -= ey * k * wu; x[u + 2] -= ez * k * wu
                x[m] += ex * k * wm; x[m + 1] += ey * k * wm; x[m + 2] += ez * k * wm
                x[d] -= ex * k * wd; x[d + 1] -= ey * k * wd; x[d + 2] -= ez * k * wd
                i += 2
            }
        }
    }

    /// The ends of the mantle lie on the skirt, and the skirt feels them.
    private func lay() {
        for i in skirt..<nodes where light[i] > 0 {
            var n = Triple()
            let space = lie[i] - gap(i, &n)
            var over = 0.0
            // A fold of the skirt beside the node under it can stand out farther.
            if weave.heel >= 0 {
                let k = near[i]
                for j in [left[k], right[k], left[left[k]], right[right[k]], up[k], down[k]] { over = max(over, (Self.get(x, j) - Self.get(x, k)).dot(n)) }
            }
            let deep = min(space + over, Wool.press)
            if i >= apron, space < -weave.cling {
                let back = min(0.15 * (-space - weave.cling), 0.004)
                for a in 0..<3 { x[3 * i + a] -= n[a] * back }
            }
            guard deep > 0 else { continue }
            let j = near[i], k = deep / (light[i] + light[j])
            for a in 0..<3 {
                x[3 * i + a] += n[a] * k * light[i]
                x[3 * j + a] -= n[a] * k * light[j] * weave.yields
                calm[3 * i + a] = n[a] * k * light[i] * 0.9
            }
        }
        if weave.heel >= 0 && sheets.count > 2 { layMiddles(sheets[2]) }
    }

    /// Between two joints of the end in front there is room for a knee, and under the belt for a hip.
    private func layMiddles(_ s: Sheet) {
        for i in (s.first + s.columns)..<(s.first + s.columns * s.rows) {
            let b = i + s.columns, p = (Self.get(x, i) + Self.get(x, b)) * 0.5
            var n = Triple(), k = near[b], best = Double.infinity
            for j in [near[b], up[near[b]], near[i], down[near[i]]] {
                let l = (Self.get(x, j) - p).length
                if l < best { best = l; k = j }
            }
            let deep = min(0.5 * (lie[i] + lie[b]) - gap(p, k, &n), Wool.press)
            guard deep > 0 else { continue }
            let q = deep / (0.25 * (light[i] + light[b]) + light[k])
            for a in 0..<3 {
                x[3 * i + a] += n[a] * q * light[i] * 0.5
                x[3 * b + a] += n[a] * q * light[b] * 0.5
                x[3 * k + a] -= n[a] * q * light[k] * 0.5
            }
        }
    }

    /// Nodes and middles of threads stay outside the body and slide on it with friction. Skirt: legs and hips; mantle: the arms too.
    private func touch() {
        let (x, push, more, light, mi, mj, qx, qy, qz) = (self.x, self.push, self.more, self.light, self.mi, self.mj, self.qx, self.qy, self.qz), (nodes, skirt, middles) = (self.nodes, self.skirt, self.middles)
        var i = 0
        while i < 3 * nodes { more[i] = 0; i += 1 }
        i = 0
        while i < nodes { qx[i] = x[3 * i]; qy[i] = x[3 * i + 1]; qz[i] = x[3 * i + 2]; i += 1 }
        i = 0
        while i < middles {
            let a = 3 * mi[i], b = 3 * mj[i], s = nodes + i
            qx[s] = (x[a] + x[b]) * 0.5; qy[s] = (x[a + 1] + x[b + 1]) * 0.5; qz[s] = (x[a + 2] + x[b + 2]) * 0.5
            i += 1
        }
        for b in 0..<((samples + Self.batch - 1) / Self.batch) {
            let box = boxes + 6 * b
            var s = b * Self.batch, (x0, x1, y0, y1, z0, z1) = (qx[s], qx[s], qy[s], qy[s], qz[s], qz[s])
            let end = min(s + Self.batch, samples)
            while s < end {
                let (x, y, z) = (qx[s], qy[s], qz[s])
                x0 = x < x0 ? x : x0; x1 = x > x1 ? x : x1; y0 = y < y0 ? y : y0; y1 = y > y1 ? y : y1; z0 = z < z0 ? z : z0; z1 = z > z1 ? z : z1
                s &+= 1
            }
            (box[0], box[1], box[2], box[3], box[4], box[5]) = (x0, x1, y0, y1, z0, z1)
        }
        let belly = weave.belly * sheets[0].columns
        for c in 0..<body.count {
            if c < Self.legParts {
                // Between the hips and the belt is his belly. Without it the upper rings, dragged over the hips by a leg, would lie down on them and stay there.
                if c == Self.legParts - 1 { for s in sheets[0].columns..<belly { reach(s, c, true) } }
                reach(c == Self.legParts - 1 ? belly : sheets[0].columns, nodes + (leap > 0 ? skirtMiddles : steady), c)
            } else {
                reach(skirt, nodes, c)
            }
            reach(nodes + skirtMiddles, nodes + middles, c)
        }
        i = 0
        while i < nodes { push[3 * i] = qx[i] - x[3 * i]; push[3 * i + 1] = qy[i] - x[3 * i + 1]; push[3 * i + 2] = qz[i] - x[3 * i + 2]; i += 1 }
        // A middle that is still inside moves both its ends.
        i = 0
        while i < middles {
            let a = 3 * mi[i], b = 3 * mj[i], s = nodes + i
            let hx = qx[s] - (x[a] + x[b]) * 0.5, hy = qy[s] - (x[a + 1] + x[b + 1]) * 0.5, hz = qz[s] - (x[a + 2] + x[b + 2]) * 0.5
            if hx != 0 || hy != 0 || hz != 0 {
                let nx = hx - (push[a] + push[b]) * 0.5, ny = hy - (push[a + 1] + push[b + 1]) * 0.5, nz = hz - (push[a + 2] + push[b + 2]) * 0.5
                if nx * hx + ny * hy + nz * hz > 0 {
                    let half = i >= steady && i < skirtMiddles ? Wool.half * leap : Wool.half
                    if light[mi[i]] > 0 { more[a] += nx * half; more[a + 1] += ny * half; more[a + 2] += nz * half }
                    if light[mj[i]] > 0 { more[b] += nx * half; more[b + 1] += ny * half; more[b + 2] += nz * half }
                }
            }
            i += 1
        }
        i = 0
        while i < 3 * nodes { x[i] += push[i] + more[i]; i += 1 }
    }

    /// Part `c` against the samples from `first` on. Nearly all of them are out of its reach: first how far each one is, without a branch, then the few that it touches.
    private func reach(_ first: Int, _ end: Int, _ c: Int) {
        let (qx, qy, qz, over, boxes) = (self.qx, self.qy, self.qz, self.over, self.boxes), felt = felt + c * samples, p = cap + 24 * c
        let ax = p[0], ay = p[1], az = p[2], wx = p[3] - ax, wy = p[4] - ay, wz = p[5] - az, perLength = p[23]
        // A place that another part has just pushed has left its box, but not by more than this.
        let room = grasp[c] + 0.03, x0 = min(ax, p[3]) - room, x1 = max(ax, p[3]) + room, y0 = min(ay, p[4]) - room, y1 = max(ay, p[4]) + room, z0 = min(az, p[5]) - room, z1 = max(az, p[5]) + room
        var next = first
        while next < end {
            let b = next / Self.batch, box = boxes + 6 * b, from = next, to = min(end, (b + 1) * Self.batch)
            next = to
            if box[2] > y1 || box[3] < y0 || box[0] > x1 || box[1] < x0 || box[4] > z1 || box[5] < z0 { continue }
            var s = from
            while s < to {
                let ox = qx[s] - ax, oy = qy[s] - ay, oz = qz[s] - az, along = (ox * wx + oy * wy + oz * wz) * perLength
                let more = along > 0 ? along : 0, t = more < 1 ? more : 1, dx = ox - wx * t, dy = oy - wy * t, dz = oz - wz * t
                over[s] = dx * dx + dy * dy + dz * dz - felt[s]
                s &+= 1
            }
            s = from
            while s < to { if over[s] < 0 { reach(s, c, false) }; s &+= 1 }
        }
    }

    /// One sample against one part of the body: how far it has to move, and how much of that must not become speed.
    private func reach(_ sample: Int, _ c: Int, _ isBelly: Bool) {
        let isSkirt = sample < skirt || (sample >= nodes && sample < nodes + skirtMiddles), k = sample * body.count + c, p = cap + 24 * c, limit = room[k]
        var qx = self.qx[sample], qy = self.qy[sample], qz = self.qz[sample]
        let wx = p[3] - p[0], wy = p[4] - p[1], wz = p[5] - p[2], perLength = p[23]
        let t = max(0, min(1, ((qx - p[0]) * wx + (qy - p[1]) * wy + (qz - p[2]) * wz) * perLength))
        var dx = qx - p[0] - wx * t, dy = qy - p[1] - wy * t, dz = qz - p[2] - wz * t
        if isBelly {
            // It goes up along his trunk and not towards the sky: in bed the skirt would stand on him like a box.
            let rise = dx * p[9] + dy * p[10] + dz * p[11]
            if rise > 0 { dx -= p[9] * rise; dy -= p[10] * rise; dz -= p[11] * rise }
        }
        let ll = dx * dx + dy * dy + dz * dz, wide = limit + (isSkirt ? Wool.passed : 0), isNear = limit > 0 && ll < limit * limit
        guard ll < wide * wide else { return }
        // To which side it was cut.
        var sx = 0.0, sy = 0.0, sz = 0.0
        if isSkirt {
            let o0 = out[3 * k], o1 = out[3 * k + 1], o2 = out[3 * k + 2]
            sx = p[6] * o0 + p[9] * o1 + p[12] * o2; sy = p[7] * o0 + p[10] * o1 + p[13] * o2; sz = p[8] * o0 + p[11] * o1 + p[14] * o2
            let along = (sx * wx + sy * wy + sz * wz) * perLength
            sx -= wx * along; sy -= wy * along; sz -= wz * along
        }
        // Most of the skirt is near a leg, on its own side of it and free.
        let across = dx * sx + dy * sy + dz * sz
        guard isNear || across < 0 else { return }
        let l = ll.squareRoot() + 1e-12
        var deep = limit - l, isLost = false
        dx /= l; dy /= l; dz /= l
        if across < 0 {
            // Cloth that a fast leg has passed comes back to the side that it was cut for.
            let clear = (sx * sx + sy * sy + sz * sz).squareRoot()
            if clear > 0.4 {
                isLost = true
                deep = min(limit - across / clear, Wool.back)
                dx = sx / clear; dy = sy / clear; dz = sz / clear
            }
        }
        let isNode = sample < nodes, a = 3 * (isNode ? sample : mi[sample - nodes]), b = isNode ? a : 3 * mj[sample - nodes]
        if c >= Self.trunkParts {
            // Arms hang outside the mantle and move it gently. What a hand has overtaken goes back in, to the side of the body, and never out through the fingers.
            let belt = cap + 24 * (Self.legParts - 1)
            var sx = (belt[0] + belt[3]) * 0.5 - p[0] - wx * t, sz = (belt[2] + belt[5]) * 0.5 - p[2] - wz * t
            // His own mantle lies over the left shoulder and the back of that arm: there it goes back behind the arm. The end in front does not.
            if weave.sleeve > 0 && c < Self.trunkParts + 3 && a < 3 * apron { sx = -belt[12]; sz = -belt[14] }
            let far = (sx * sx + sz * sz).squareRoot() + 1e-9, side = (dx * sx + dz * sz) * l / far
            sx /= far; sz /= far
            if side < 0 { deep = limit - side; dx = sx; dz = sz }
            // Aside, not up: a hand that comes from below would lift the end to its own height.
            dy = 0
            deep = min(deep, weave.sleeve > 0 ? Wool.shove : Wool.brush)
        }
        guard deep > 0 else { return }
        qx += dx * deep; qy += dy * deep; qz += dz * deep
        // What it slides against the skin in this step, less the grip.
        var gx = qx - (old[a] + old[b]) * 0.5 - (p[17] + (p[20] - p[17]) * t), gy = qy - (old[a + 1] + old[b + 1]) * 0.5 - (p[18] + (p[21] - p[18]) * t)
        var gz = qz - (old[a + 2] + old[b + 2]) * 0.5 - (p[19] + (p[22] - p[19]) * t)
        let n = gx * dx + gy * dy + gz * dz
        gx -= n * dx; gy -= n * dy; gz -= n * dz
        let g = (gx * gx + gy * gy + gz * gz).squareRoot() + 1e-12, f = min((isSkirt ? weave.grip + (weave.slip - weave.grip) * haste * hind[a / 3] : Wool.grip) * deep / g, 1)
        // An arm moves the cloth aside, it does not throw it; and what comes back to its side comes without a jerk.
        if isNode, isLost || c >= Self.trunkParts { calm[a] += dx * deep * 0.9; calm[a + 1] += dy * deep * 0.9; calm[a + 2] += dz * deep * 0.9 }
        self.qx[sample] = qx - gx * f; self.qy[sample] = qy - gy * f; self.qz[sample] = qz - gz * f
    }
}

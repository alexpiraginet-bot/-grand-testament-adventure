// Plays the recordings of MotionLibrary back: at every moment the stretch goes on that suits best what the feet do just now and where the way leads
// (motion matching, after Simon Clavet, GDC 2016). Nobody sees the same two steps twice, because no step is an average.
import Foundation

/// The recordings that somebody walks with, and from which to which speed, in metres per second of a leg as long as the recorded one. Those of a start and
/// of a stop are for who becomes much faster or slower just now: into a run and out of it, or into a walk (`setoff`) and out of it (`halt`). `corner` is for
/// who goes round one, `turn` for who stands and turns on his place.
struct MotionChoice: Sendable {
    enum Kind: Sendable {
        case walk, run, start, stop, setoff, halt, corner, turn
        var isRun: Bool { self == .run || self == .start || self == .stop }
        /// How he leans as he sets off or straightens as he stands is in the recording.
        var isWhole: Bool { self == .setoff || self == .halt || self == .turn }
    }
    let take: String, from, to: Double
    var kind = Kind.walk
}

struct MotionWalk: Sendable {
    /// One foot. Its own count goes on over the seams between two recordings.
    struct Foot: Sendable {
        var isDown = true
        /// 0…1 of its time on the ground, or of its time in the air.
        var done = 0.0
        /// Seconds that the recorded foot does something else already.
        var late = 0.0
    }

    private typealias Choice = (take: Int, from: Double, to: Double, slowest: Double, fastest: Double, kind: MotionChoice.Kind)
    private let library: MotionLibrary, choices: [Choice]
    private(set) var feet = [Foot(), Foot()]
    /// 0…1 since the left foot came down; the right one comes down at a half.
    private(set) var phase = 0.0
    private(set) var strides = 0
    /// How much longer the steps are than the recorded ones, and how much faster time goes in the recording.
    private(set) var reach = 1.0, rate = 1.0
    private(set) var isMirrored = false, choice = 0
    private var piece = 0, frame = 0.0
    private(set) var jumps = 0
    /// The frame of the file that is shown.
    var at: Int { Int(frame) }

    /// How fast the feet on the ground go back under him, in lengths of the leg a second.
    private(set) var going = 0.0

    /// What he played lately, so that he does not play it again.
    private var played: [(from: Int, to: Int, isMirrored: Bool, until: Double)] = []
    private var clock = 0.0, look = 0.0, since = 0.0, began = 0, noise: UInt32
    private var asked = (speed: 0.0, turning: 0.0)
    /// `push` is `change` as it is right now.
    private var pace = 0.0, change = 0.0, push = 0.0, aim: Double?
    /// Radians to the left until he faces where he wants to go.
    private var rest = 0.0
    /// Seconds since a foot came down.
    private var walked = 0.0
    /// Strides a second that were wanted last.
    private var rhythm = 0.0, haste = 0.0
    private static let evens = 0.85
    /// How much time may give way on a steady walk.
    private static let bend = 0.13
    /// Frames before the end of a piece from which on he looks for a way out, and into which nobody comes in any more. The steps of a runner are shorter in time,
    /// and who stops stays until he stands.
    private static func leave(_ kind: MotionChoice.Kind) -> Double { switch kind { case .walk: return 24; case .run, .start, .setoff, .corner: return 12; case .stop, .halt, .turn: return 0 } }
    private static func enter(_ kind: MotionChoice.Kind) -> Int { switch kind { case .walk: return 44; case .run: return 30; case .start, .stop, .setoff, .halt, .corner, .turn: return 36 } }
    /// Time and length that a person of the game asks of a recorded start or stop: he is quicker than they were.
    private static func bold(_ kind: MotionChoice.Kind) -> (rate: Double, reach: Double) {
        switch kind { case .start: return (1.10, 1.05); case .stop: return (1.25, 1.10); case .setoff: return (1.35, 1.08); case .halt: return (1.45, 1.05); case .corner: return (1.25, 1); default: return (1, 1) }
    }

    var mean: [SIMD4<Double>] { library.takes[choices[choice].take].mean }
    var take: String { library.takes[choices[choice].take].name }
    var kind: MotionChoice.Kind { choices[choice].kind }

    init?(_ library: MotionLibrary, _ wanted: [MotionChoice], seed: UInt32) {
        var found: [Choice] = []
        for w in wanted {
            guard let t = library.take(w.take) else { return nil }
            var speeds: [Double] = []
            for p in library.takes[t].pieces { let q = library.pieces[p]; for i in stride(from: q.start, to: q.start + q.count, by: 6) { speeds.append(library.way(i).speed) } }
            speeds.sort()
            guard let a = speeds.first, !speeds.isEmpty else { return nil }
            found.append((t, w.from, w.to, max(a, speeds[speeds.count / 5]), speeds[speeds.count * 7 / 8], w.kind))
        }
        guard !found.isEmpty else { return nil }
        self.library = library
        choices = found
        noise = seed &* 2_654_435_761 | 1
        played.reserveCapacity(24)
        piece = library.takes[found[0].take].pieces.lowerBound
        frame = Double(library.pieces[piece].start)
    }

    /// The body at this moment, and `ahead` seconds of the recording later.
    func sample(ahead: Double = 0, into pose: inout WalkPose) { library.sample(frame + ahead * MotionLibrary.rate, library.pieces[piece], mirrored: isMirrored, into: &pose) }

    /// For a foot in the air: the seconds until it comes down, how far the hips go until then, and where the ankle is by then, in lengths of the leg.
    func landing(_ k: Int) -> (time: Double, hips: SIMD3<Double>, ankle: SIMD3<Double>)? {
        guard !feet[k].isDown else { return nil }
        let p = library.pieces[piece], beat = library.beat(min(Int(frame), p.start + p.count - 1), mirrored: isMirrored)
        let rest = beat.isDown(k) ? max(0, 0.07 - feet[k].late) : beat.strike[k], then = frame + rest * MotionLibrary.rate
        func place(_ at: Double, _ j: Int) -> SIMD3<Double> { library.place(at, p, j, mirrored: isMirrored) }
        return (rest / max(0.1, rate * (1 + 0.9 * haste)), place(then, 0) - place(frame, 0), place(then, k + 1))
    }

    /// How a person of this size goes at that speed: strides per second. Fast walkers take longer steps and more of them, in the same measure.
    /// Runners take hardly more steps when they are faster: 146 a minute at 2.6 m/s and 185 at 5, as measured on the recorded ones.
    static func cadence(_ speed: Double, leg: Double, runs: Bool = false) -> Double {
        let size = (leg / WalkPose.leg).squareRoot()
        return runs ? (1.65 + 0.30 * speed / size) / 2 / size : speed / (2 * (0.39 * max(0.05, speed)).squareRoot() * size)
    }

    /// Decides whether another moment of the recordings fits better from here on, `speed` in metres per second and `turning` in radians per second to the left.
    /// True when the body jumped there, which the caller hides.
    mutating func seek(_ dt: Double, speed: Double, turning: Double, leg: Double, aim: Double? = nil, rest: Double = 0) -> Bool {
        clock += dt
        (self.aim, self.rest) = (aim, rest)
        look -= dt
        if dt > 0 { let now = clamp((speed - pace) / dt, -8, 8); change.approach(now, 9, dt); push.approach(now, 22, dt) }
        pace = speed
        let size = (leg / WalkPose.leg).squareRoot(), v = speed / size, p = library.pieces[piece], left = Double(p.start + p.count - 1) - frame
        // The stick went elsewhere: at once. Otherwise a few times a second.
        let isNew = abs(v - asked.speed) > 0.25 || abs(turning - asked.turning) > 0.9
        if isNew { asked = (v, turning) }
        since += dt
        // Near the end of a piece he leaves at the first moment that allows it: right before a foot comes down nothing else looks like him.
        let isOver = left < Self.leave(kind), next = suited(v)
        // Who breaks into a run does it with the first step, and so does who stops or turns off.
        let breaksOut = next != choice && (choices[next].kind == .start || choices[next].kind == .halt || choices[next].kind == .corner)
        guard look <= 0 || isOver || isNew && look < 0.10 || breaksOut else { return false }
        // Not while a foot is about to come down or to leave: that moment belongs to the recording that led to it.
        guard left < 3 || feet.allSatisfy({ $0.done > ($0.isDown ? 0.04 : 0.02) && $0.done < ($0.isDown ? 0.86 : 0.80) }) else { return false }
        // Until both have the same feet on the ground he asks again soon.
        look = next == choice ? 0.15 : 0.03
        let goal = way(v, turning, next)
        let now = min(library.features.count - 1, Int(frame) / MotionLibrary.hop)
        var here = library.features[now]
        if isMirrored { here = here.mirrored }
        var query = here
        query.way = goal
        if steady(next) { query.body[15] = Float(1 / max(0.5, Self.cadence(v, leg: WalkPose.leg, runs: choices[next].kind == .run))) * MotionLibrary.bodyScale[15] }
        // To go on is worth something, because every seam costs a little life, and right after one most of all. Before a piece ends he looks for the best way out.
        let grain = library.takes[choices[next].take].grain, ends = kind == .stop || kind == .halt ? 0 : Float(max(0, 1 - (left - Self.leave(kind)) / 24)) * 6 * grain, worth = (steady(next) ? 2 + 8 * Float(max(0, 1 - since)) : 14) * grain
        let stay = isOver || next != choice ? Float.infinity : MotionLibrary.distance(here, query) + ends + (penalty(now, isMirrored) * 0.5 + delay(now, isMirrored)) * grain - (isNew && steady(next) ? grain : worth)
        guard let best = search(query, next, below: stay) else { return false }
        jump(to: best.index, best.isMirrored, next)
        return true
    }

    /// The first step from standing: that foot is in the air already.
    mutating func begin(left: Bool, done: Double, speed: Double, leg: Double, aim: Double? = nil, rest: Double = 0) {
        // How he stopped before is over.
        choice = choice < choices.count && kind == .walk ? choice : 0
        (pace, change, push, look, rhythm, walked) = (0, 0, 0, 0.3, 0, 0)
        (self.aim, self.rest) = (aim, rest)
        let v = speed / (leg / WalkPose.leg).squareRoot()
        // Whoever comes down from a jump at a run never stood.
        if speed > 1 { pace = speed } else if done < 0.05, aim ?? 1 < 2.3, setOff(left: left, speed: (aim ?? 1.4) / leg) { return }
        let next = suited(v)
        feet = [Foot(isDown: !left, done: left ? done : 0.3), Foot(isDown: left, done: left ? 0.3 : done)]
        // Both feet under him, and nothing that moves.
        var query = MotionLibrary.Feature()
        let ankle = Float(WalkPose.ankle / WalkPose.leg), aside = Float(0.11)
        query.body[0] = aside; query.body[1] = ankle; query.body[3] = -aside; query.body[4] = ankle
        query.body[15] = Float(1 / max(0.5, Self.cadence(v, leg: WalkPose.leg)))
        query.body = MotionLibrary.scaled(query).body
        query.way = way(max(v, 0.8), 0, next)
        phase = left ? 0.5 + 0.25 : 0.25
        if let best = search(query, next, below: .infinity) { jump(to: best.index, best.isMirrored, next) }
    }

    /// Whoever comes down at a run has both feet in the air, and that one touches the ground in `time` seconds: a moment of the recorded run between two steps.
    mutating func comeDown(left: Bool, in time: Double, speed: Double, leg: Double) {
        choice = choice < choices.count && steady(choice) ? choice : 0
        (pace, change, push, look, rhythm, walked) = (speed, 0, 0, 0.3, 0, 0)
        (aim, rest) = (nil, 0)
        let v = speed / (leg / WalkPose.leg).squareRoot(), next = suited(v), first = left ? 0 : 1
        var best = Double.infinity, found: (index: Int, isMirrored: Bool)?
        for p in library.takes[choices[next].take].pieces {
            let q = library.pieces[p]
            for i in (q.start + 1) / 2..<max((q.start + 1) / 2, (q.start + q.count) / 2 - 30) {
                let f = i * MotionLibrary.hop, way = library.way(f)
                for isMirrored in [false, true] {
                    let b = library.beat(f, mirrored: isMirrored)
                    guard !b.isDown(first), b.strike[first] < b.strike[1 - first] || b.isDown(1 - first) else { continue }
                    // He comes down with his whole weight: a foot that hardly touches does not carry him.
                    let then = f + Int(b.strike[first] * MotionLibrary.rate) + 1, stays = library.beat(min(then, q.start + q.count - 1), mirrored: isMirrored).lift[first]
                    let off = b.strike[first] - time, cost = 12 * abs(off) + 10 * max(0, 0.15 - stays) + abs(way.speed - speed / leg) + 0.5 * abs(way.bend) + 0.25 * Double(penalty(i, isMirrored)) + 0.1 * Double(chance(i))
                    if cost < best { best = cost; found = (i, isMirrored) }
                }
            }
        }
        guard let found else { return begin(left: left, done: 0, speed: speed, leg: leg) }
        jump(to: found.index, found.isMirrored, next)
        let b = library.beat(Int(frame), mirrored: isMirrored)
        // The other one left the ground when he jumped, whatever the recorded foot does.
        for k in 0..<2 { feet[k] = Foot(isDown: false, done: clamp(1 - (b.isDown(k) ? 0.6 * b.stride : b.strike[k]) / (0.65 * b.stride), 0.05, 0.95)) }
        phase = (left ? 1 : 0.5) - clamp(b.strike[first] / b.stride, 0.0001, 0.49)
        reach = clamp(speed / leg / max(0.3, library.way(Int(frame)).speed), 0.4, 1.3)
        rate = clamp(b.strike[first] / max(0.02, time), 0.75, 1.3)
    }

    /// From standing as somebody was recorded who stood: his weight goes over to the other leg before the first foot leaves the ground.
    private mutating func setOff(left: Bool, speed: Double) -> Bool {
        guard let c = choices.firstIndex(where: { $0.kind == .setoff }) else { return false }
        var best = Double.infinity, found: (frame: Int, isMirrored: Bool)?
        for p in library.takes[choices[c].take].pieces {
            let q = library.pieces[p], b = library.beat(q.start, mirrored: false), isMirrored = (b.lift[0] < b.lift[1]) != left, up = min(b.lift[0], b.lift[1])
            var turned = 0.0, fast = 0.0
            for i in q.start..<q.start + q.count { let w = library.way(i); if i < q.start + 60 { turned += w.bend / MotionLibrary.rate }; fast = max(fast, w.speed) }
            let frame = q.start + max(0, Int((up - Self.shift) * MotionLibrary.rate)), off = clamp(rest, -1.5, 1.5) - (isMirrored ? -turned : turned)
            let used = 0.25 * Double(penalty(frame / MotionLibrary.hop, isMirrored)) + 0.1 * Double(chance(frame / MotionLibrary.hop))
            let cost = 2 * abs(off) + 0.7 * abs(fast - 1.12 * speed) + used
            if cost < best { best = cost; found = (frame, isMirrored) }
        }
        guard let found else { return false }
        feet = [Foot(done: 0.5), Foot(done: 0.5)]
        phase = left ? 0.75 : 0.25
        jump(to: found.frame / MotionLibrary.hop, found.isMirrored, c)
        (rate, reach) = (Self.bold(.setoff).rate, 1)
        return true
    }
    /// Seconds of the recording between that and the first foot in the air.
    private static let shift = 0.15

    /// His place does not move any more, but the last step of who stops there is still to be done.
    var isSettling: Bool {
        guard kind == .halt else { return false }
        let p = library.pieces[piece], last = p.start + p.count - 1, i = Int(frame)
        return i < last && !(feet[0].isDown && feet[1].isDown && library.way(min(i, last)).speed < 0.12)
    }

    /// How much farther he turns on his place than the recorded person did, and whether something else came in between.
    private var share = 1.0, isOver = false
    /// The frame in which that turn ends.
    private var end: Int { let p = library.pieces[piece]; return p.start + p.count - 1 }
    var isTurning: Bool { kind == .turn && !isOver && Int(frame) < end }
    mutating func stopTurning() { isOver = true }
    private func around(_ x: Double) -> Double {
        let i = min(end, Int(x)), a = Double(library.around[i]), b = Double(library.around[min(end, i + 1)])
        return (a + (b - a) * (x - Double(i))) * (isMirrored ? -1 : 1)
    }

    /// Somebody who stands turns to the left by that `angle`, one foot after the other, as it was recorded. False when it was not.
    mutating func turnRound(_ angle: Double) -> Bool {
        guard let c = choices.firstIndex(where: { $0.kind == .turn }) else { return false }
        // The recorded person took his time.
        let seconds = 0.55 + 0.45 * abs(angle)
        var best = Double.infinity, found: (start: Int, isMirrored: Bool)?
        for p in library.takes[choices[c].take].pieces {
            let q = library.pieces[p], all = Double(library.around[q.start + q.count - 1]), first = (q.start + 1) / MotionLibrary.hop, isMirrored = (all > 0) != (angle > 0)
            let used = 0.03 * Double(penalty(first, isMirrored)) + 0.1 * Double(chance(first))
            let cost = abs(log(abs(angle / all))) + 0.5 * abs(log(Double(q.count) / MotionLibrary.rate / seconds / 1.8)) + used
            if cost < best { best = cost; found = (first, isMirrored) }
        }
        guard let found else { return false }
        feet = [Foot(done: 0.5), Foot(done: 0.5)]
        jump(to: found.start, found.isMirrored, c)
        (isOver, share, reach) = (false, 1, 1)
        rate = clamp(Double(library.pieces[piece].count) / MotionLibrary.rate / seconds, 1.2, 2.4)
        return true
    }
    /// How far he goes round to the left in the next moment, with `left` radians still to go. Nothing when he is as good as there, or does not want to any more.
    mutating func round(_ dt: Double, left: Double) -> Double? {
        let rest = around(Double(end)) - around(frame)
        guard isTurning, abs(rest) > 0.04, left * rest > -0.02 else { isOver = true; return nil }
        // Whoever turns him may want more of him on the way, or less.
        share.approach(clamp(left / rest, 0.15, 2.2), since < 0.05 ? 1000 : 12, dt)
        return (around(min(Double(end), frame + dt * rate * MotionLibrary.rate)) - around(frame)) * share
    }
    /// Radians to the left of where he faces now at which that foot is going to stand, with `left` of them still to go.
    func landing(_ foot: Int, left: Double) -> Double {
        let beat = library.beat(Int(frame), mirrored: isMirrored), t = feet[foot].isDown ? 3 : beat.strike[foot]
        guard t < 1.99 else { return left }
        // A hip turns only so far, and a leg that opens the way comes down where the body has still to go.
        let there = (around(min(Double(end), frame + t * MotionLibrary.rate)) - around(frame)) * share
        return clamp(left, there - 0.75, there + 0.75)
    }

    /// He walks already, and somebody else counted his steps: he goes on from that `phase` with those feet. `look` has their places, speeds and the time of a stride.
    mutating func join(phase now: Double, feet: [Foot], _ look: MotionLibrary.Feature, speed: Double, turning: Double, leg: Double) {
        let v = speed / (leg / WalkPose.leg).squareRoot(), next = suited(v)
        (phase, self.feet, asked, pace, change, push) = (now, feet, (v, turning), speed, 0, 0)
        walked = now.truncatingRemainder(dividingBy: 0.5) * Double(look.body[15])
        // The next look at another moment than those of the others who came near with him.
        self.look = 0.15 + 0.15 * Double(noise >> 16) / 65536
        var query = MotionLibrary.scaled(look)
        query.way = way(v, turning, next)
        if let best = search(query, next, below: .infinity) ?? search(query, next, below: .infinity, anyFeet: true) { jump(to: best.index, best.isMirrored, next) }
        reach = clamp(speed / leg / max(0.3, library.way(Int(frame)).speed), 0.4, 1.3)
        rate = 1
    }

    private func steady(_ i: Int) -> Bool { choices[i].kind == .walk || choices[i].kind == .run }
    /// A run, if it is known what he wants.
    private func means(_ v: Double, _ looksLike: Bool) -> Bool { looksLike && aim.map { $0 > max(2.3, v + 0.3) } ?? true }
    /// The choice for that speed. The present one holds a little longer.
    private func suited(_ v: Double) -> Int {
        let c = choices[choice]
        // Nobody pushes off like this who only wants to walk, and nobody who walks brakes like that.
        let hard = 5.1 - (v < 1.9 ? 1.2 * v : 1.4 * v - 0.38)
        if let i = choices.firstIndex(where: { $0.kind == .start }), means(v, i == choice ? change > 0.9 && v < c.to : push > (aim == nil ? hard : 1.5) && v < choices[i].to - 0.9) { return i }
        if let i = choices.firstIndex(where: { $0.kind == .stop }), i == choice ? push < -1 : push < -2.8 && v > 2.2 { return i }
        if let aim, aim < 0.2, let i = choices.firstIndex(where: { $0.kind == .halt }), i == choice || v > 0.3 && v < 2.2 { return i }
        // As he was recorded until he goes as fast as he wants, and round the corner until he faces the way.
        if kind == .setoff, since < 1.1, v < 2.2 { return choice }
        if let i = choices.firstIndex(where: { $0.kind == .corner }), v < 2.4, i == choice ? abs(rest) > 0.12 || since < 0.4 : abs(rest) > 0.6 && v > 0.6 { return i }
        if steady(choice), v > c.from - 0.08, v < c.to + 0.08 { return choice }
        return choices.firstIndex { ($0.kind == .walk || $0.kind == .run) && v < $0.to } ?? 0
    }

    private func way(_ v: Double, _ turning: Double, _ next: Int) -> SIMD8<Float> {
        let c = choices[next], bold = Self.bold(c.kind), own = clamp(v / WalkPose.leg / (bold.rate * bold.reach), c.slowest, c.fastest), gain = change / WalkPose.leg * 0.12
        var f = MotionLibrary.Feature(), k = 0
        // A turn of the stick is over after a moment.
        for t in MotionLibrary.times {
            let fade = 0.3 * (1 - exp(-t / 0.3)), isSteady = steady(next)
            // Whoever knows where he wants to go turns until he faces it.
            let yaw = c.kind == .corner ? min(abs(rest), 4.0 * t / bold.rate) * (rest < 0 ? -1 : 1) : clamp(turning, -2.5, 2.5) * fade / max(0.6, rate)
            // Who sets off or stops goes on doing it.
            let far = isSteady || c.kind == .corner ? own * t + gain * (t - fade) : max(0, own * t + push / WalkPose.leg / (bold.rate * bold.rate * bold.reach) * t * t / 2)
            f.way[2 * k] = Float(far * sin(yaw * 0.6))
            f.way[2 * k + 1] = Float(far * cos(yaw * 0.6))
            if k > 0 { f.way[5 + k] = Float(yaw) }
            k += 1
        }
        return MotionLibrary.scaled(f).way
    }

    /// What was seen lately must not come back soon.
    private func penalty(_ i: Int, _ mirrored: Bool) -> Float {
        var sum: Float = 0
        for p in played where i > p.from - 10 && i < p.to + 10 && p.until > clock { sum = max(sum, Float(p.until - clock) * (mirrored == p.isMirrored ? 1.6 : 0.8)) }
        return sum
    }

    private func search(_ query: MotionLibrary.Feature, _ next: Int, below limit: Float, anyFeet: Bool = false) -> (index: Int, isMirrored: Bool)? {
        var best = limit, found: (index: Int, isMirrored: Bool)?
        let grain = library.takes[choices[next].take].grain, enter = Self.enter(choices[next].kind), other = query.mirrored, need: UInt8 = (feet[0].isDown ? 1 : 0) | (feet[1].isDown ? 2 : 0), swapped: UInt8 = (need & 1) << 1 | need >> 1
        library.features.withUnsafeBufferPointer { features in
            library.states.withUnsafeBufferPointer { states in
                for p in library.takes[choices[next].take].pieces {
                    let q = library.pieces[p]
                    for i in (q.start + 1) / 2..<max((q.start + 1) / 2, (q.start + q.count - enter) / 2) {
                        let state = states[i]
                        if state & 4 != 0 { continue }
                        if state == need || anyFeet {
                            let d = MotionLibrary.distance(features[i], query)
                            if d < best { let c = d + (penalty(i, false) + chance(i) + delay(i, false)) * grain; if c < best { best = c; found = (i, false) } }
                        }
                        if state == swapped || anyFeet {
                            let d = MotionLibrary.distance(features[i], other)
                            if d < best { let c = d + (penalty(i, true) + chance(i &+ 77_777) + delay(i, true)) * grain; if c < best { best = c; found = (i, true) } }
                        }
                    }
                }
            }
        }
        return found
    }
    /// The next foot should come down when it is time for it.
    private func delay(_ i: Int, _ mirrored: Bool) -> Float {
        guard rhythm > 0 else { return 0 }
        let rest = library.beat(i * MotionLibrary.hop, mirrored: mirrored).strike[phase < 0.5 ? 1 : 0], off = rest - max(0.02, 0.5 / rhythm - walked) * rate
        return Float(min(6, 400 * off * off))
    }
    /// Two people choose differently among what suits them equally well.
    private func chance(_ i: Int) -> Float {
        let mixed = (UInt32(truncatingIfNeeded: i / 16) &* 2_246_822_519 ^ noise) &* 3_266_489_917
        return Float(mixed >> 20) / 4096
    }

    private mutating func jump(to i: Int, _ mirrored: Bool, _ next: Int) {
        remember()
        frame = Double(i * MotionLibrary.hop)
        isMirrored = mirrored
        choice = next
        piece = library.takes[choices[next].take].pieces.first { let q = library.pieces[$0]; return q.start <= Int(frame) && Int(frame) < q.start + q.count } ?? piece
        began = i
        since = 0
        jumps += 1
    }
    private mutating func remember() {
        played.removeAll { $0.until <= clock }
        if played.count > 20 { played.removeFirst() }
        if jumps > 0 { played.append((began, Int(frame) / MotionLibrary.hop, isMirrored, clock + 14)) }
    }

    /// The next moment. `strideRate` strides a second are wanted; time and length of the recorded ones give way for it, each by little.
    /// `fresh` is 1 for who has just set off: his first steps are short. With `tempo` he hurries or lingers for the sake of somebody beside him.
    /// `hurry` is 1 while the foot in the air has to come down sooner than recorded.
    mutating func advance(_ dt: Double, speed: Double, strideRate: Double, leg: Double, fresh: Double = 0, tempo: Double = 1, hurry: Double = 0) {
        let strideRate = strideRate * tempo
        haste.approach(hurry, hurry > haste ? 30 : 8, dt)
        let p = library.pieces[piece], i = min(Int(frame), p.start + p.count - 1), beat = library.beat(i, mirrored: isMirrored), own = library.way(i).speed
        // As many strides as a person of his size takes, as long as that does not stretch the recorded ones: a leg has no more length to give.
        let faster = max(0.3, speed / leg / max(0.3, own)), isBraking = change < -0.8
        // The recorded person hurried and lingered from one step to the next more than anybody does on a free way: a part of that is evened out.
        let next = phase < 0.5 ? 1 : 0, even = beat.strike[next] / max(0.1, 0.5 / max(0.3, strideRate) - walked), usual = strideRate * beat.stride
        walked += dt
        rhythm = isBraking || !steady(choice) ? 0 : strideRate
        // Slower or faster than this a recorded body looks heavy or hasty, and the length of the steps gives way first.
        let calm = isBraking || fresh > 0.3 ? usual : clamp(usual / tempo, 1 - Self.bend, 1 + Self.bend) * tempo
        let wanted = clamp(mix(calm, clamp(even, 0.75 * calm, 1.3 * calm), isBraking ? 0 : Self.evens), faster / 1.10, faster / (isBraking ? 0.45 : 0.8 - 0.45 * fresh))
        // Much faster than anything that was recorded only the count of the steps is used, and that one follows what is asked for.
        if kind == .turn {
            // It has its own time.
        } else if !steady(choice) {
            // A start and a stop go as they were recorded, a little quicker. Where he is ahead of the recording or behind it in his speed, time makes good for it.
            let bold = Self.bold(kind), off = faster / (bold.rate * bold.reach)
            rate.approach(clamp(bold.rate * (kind == .corner ? max(1, off).squareRoot() * (1 + 0.15 * smoothstep(change, 1, 2.5)) : kind == .stop || kind == .halt ? 1 / max(0.3, off).squareRoot() : off.squareRoot()), 0.85, 1.6), 12, dt)
        } else {
        rate.approach(faster > 1.6 ? clamp(usual, 0.6, 2) : clamp(wanted, 0.6 + 0.4 * fresh, 1.4), 10, dt)
        }
        // Whoever slows down makes his steps shorter at once, so that his feet are together when he stands.
        let long = clamp(faster / max(0.3, rate), 0.3, 1.3)
        if kind != .turn { reach.approach(long, long < reach && isBraking || !steady(choice) ? 14 : 4, dt) }
        let t = dt * rate * (1 + 0.9 * haste)
        going = own * rate * reach
        frame = min(frame + t * MotionLibrary.rate, Double(p.start + p.count - 1))
        // The phase of the whole goes evenly from one strike to the next.
        let half = phase < 0.5 ? 1 : 0, begin = phase < 0.5 ? 0.0 : 0.5, rest = max(0.02, beat.strike[half])
        phase = min(begin + 0.4999, phase + (begin + 0.5 - phase) * min(1, t / rest))
        for k in 0..<2 {
            let ends: Bool
            if feet[k].isDown == beat.isDown(k) {
                let rest = feet[k].isDown ? beat.lift[k] : beat.strike[k]
                feet[k].done += (1 - feet[k].done) * min(1, t / max(0.001, rest))
                feet[k].late = 0
                ends = t >= rest
            } else {
                // The recording is further than he, or a seam brought another foot: he follows it at once, or as soon as that is no stumble.
                let rest = 0.07 - feet[k].late
                feet[k].done += (1 - feet[k].done) * clamp(t / max(0.001, rest))
                feet[k].late += t
                ends = feet[k].done > 0.9 || t >= rest
            }
            if ends {
                feet[k] = Foot(isDown: !feet[k].isDown, done: 0)
                if feet[k].isDown { strike(k) }
            }
        }
    }
    private mutating func strike(_ k: Int) {
        if k == 0 { strides += 1 }
        phase = k == 0 ? 0 : 0.5
        walked = 0
    }
}

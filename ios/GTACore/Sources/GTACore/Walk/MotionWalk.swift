// Plays the recordings of MotionLibrary back: at every moment the stretch goes on that suits best what the feet do just now and where the way leads
// (motion matching, after Simon Clavet, GDC 2016). Nobody sees the same two steps twice, because no step is an average.
import Foundation

/// The recordings that somebody walks with, and from which to which speed, in metres per second of a leg as long as the recorded one.
struct MotionChoice: Sendable { let take: String, from, to: Double }

struct MotionWalk: Sendable {
    /// One foot. Its own count goes on over the seams between two recordings.
    struct Foot: Sendable {
        var isDown = true
        /// 0…1 of its time on the ground, or of its time in the air.
        var done = 0.0
        /// Seconds that the recorded foot does something else already.
        var late = 0.0
    }

    private let library: MotionLibrary, choices: [(take: Int, from: Double, to: Double, slowest: Double, fastest: Double)]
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

    /// What he played lately, so that he does not play it again.
    private var played: [(from: Int, to: Int, isMirrored: Bool, until: Double)] = []
    private var clock = 0.0, look = 0.0, since = 0.0, began = 0, noise: UInt32
    private var asked = (speed: 0.0, turning: 0.0)
    private var pace = 0.0, change = 0.0
    /// Seconds since a foot came down.
    private var walked = 0.0
    /// Strides a second that were wanted last.
    private var rhythm = 0.0
    private static let evens = 0.85
    /// How much time may give way on a steady walk.
    private static let bend = 0.13
    /// Frames before the end of a piece from which on he looks for a way out, and into which nobody comes in any more.
    private static let leave = 24.0, enter = 44

    var mean: [SIMD4<Double>] { library.takes[choices[choice].take].mean }
    var take: String { library.takes[choices[choice].take].name }

    init?(_ library: MotionLibrary, _ wanted: [MotionChoice], seed: UInt32) {
        var found: [(take: Int, from: Double, to: Double, slowest: Double, fastest: Double)] = []
        for w in wanted {
            guard let t = library.take(w.take) else { return nil }
            var speeds: [Double] = []
            for p in library.takes[t].pieces { let q = library.pieces[p]; for i in stride(from: q.start, to: q.start + q.count, by: 6) { speeds.append(library.way(i).speed) } }
            speeds.sort()
            guard let a = speeds.first, !speeds.isEmpty else { return nil }
            found.append((t, w.from, w.to, max(a, speeds[speeds.count / 5]), speeds[speeds.count * 7 / 8]))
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

    /// How a person of this size goes at that speed: strides per second. Fast walkers take longer steps and more of them, in the same measure.
    static func cadence(_ speed: Double, leg: Double) -> Double { speed / (2 * (0.39 * max(0.05, speed) * leg / WalkPose.leg).squareRoot()) }

    /// Decides whether another moment of the recordings fits better from here on, `speed` in metres per second and `turning` in radians per second to the left.
    /// True when the body jumped there, which the caller hides.
    mutating func seek(_ dt: Double, speed: Double, turning: Double, leg: Double) -> Bool {
        clock += dt
        look -= dt
        if dt > 0 { change.approach(clamp((speed - pace) / dt, -8, 8), 9, dt) }
        pace = speed
        let size = (leg / WalkPose.leg).squareRoot(), v = speed / size, p = library.pieces[piece], left = Double(p.start + p.count - 1) - frame
        // The stick went elsewhere: at once. Otherwise a few times a second.
        let isNew = abs(v - asked.speed) > 0.25 || abs(turning - asked.turning) > 0.9
        if isNew { asked = (v, turning) }
        since += dt
        // Near the end of a piece he leaves at the first moment that allows it: right before a foot comes down nothing else looks like him.
        let isOver = left < Self.leave
        guard look <= 0 || isOver || isNew && look < 0.10 else { return false }
        // Not while a foot is about to come down or to leave: that moment belongs to the recording that led to it.
        guard left < 3 || feet.allSatisfy({ $0.done > ($0.isDown ? 0.04 : 0.02) && $0.done < ($0.isDown ? 0.86 : 0.80) }) else { return false }
        look = 0.15
        let next = suited(v)
        let goal = way(v, turning, next)
        let now = min(library.features.count - 1, Int(frame) / MotionLibrary.hop)
        var here = library.features[now]
        if isMirrored { here = here.mirrored }
        var query = here
        query.way = goal
        query.body[15] = Float(1 / max(0.5, Self.cadence(v, leg: WalkPose.leg))) * MotionLibrary.bodyScale[15]
        // To go on is worth something, because every seam costs a little life, and right after one most of all. Before a piece ends he looks for the best way out.
        let grain = library.takes[choices[next].take].grain, ends = Float(max(0, 1 - (left - Self.leave) / 24)) * 6 * grain, worth = (2 + 8 * Float(max(0, 1 - since))) * grain
        let stay = isOver || next != choice ? Float.infinity : MotionLibrary.distance(here, query) + ends + (penalty(now, isMirrored) * 0.5 + haste(now, isMirrored)) * grain - (isNew ? grain : worth)
        guard let best = search(query, next, below: stay) else { return false }
        jump(to: best.index, best.isMirrored, next)
        return true
    }

    /// The first step from standing: that foot is in the air already.
    mutating func begin(left: Bool, done: Double, speed: Double, leg: Double) {
        let v = speed / (leg / WalkPose.leg).squareRoot(), next = suited(v)
        feet = [Foot(isDown: !left, done: left ? done : 0.3), Foot(isDown: left, done: left ? 0.3 : done)]
        (pace, change, look, rhythm, walked) = (speed, 0, 0.3, 0, 0)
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

    /// The choice for that speed. The present one holds a little longer.
    private func suited(_ v: Double) -> Int {
        let c = choices[choice]
        if v > c.from - 0.08, v < c.to + 0.08 { return choice }
        return choices.firstIndex { v < $0.to } ?? choices.count - 1
    }

    private func way(_ v: Double, _ turning: Double, _ next: Int) -> SIMD8<Float> {
        let c = choices[next], own = clamp(v / WalkPose.leg, c.slowest, c.fastest), gain = change / WalkPose.leg * 0.12
        var f = MotionLibrary.Feature(), k = 0
        // A turn of the stick is over after a moment.
        for t in MotionLibrary.times {
            let fade = 0.3 * (1 - exp(-t / 0.3)), yaw = clamp(turning, -2.5, 2.5) * fade / max(0.6, rate), far = own * t + gain * (t - fade)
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

    private func search(_ query: MotionLibrary.Feature, _ next: Int, below limit: Float) -> (index: Int, isMirrored: Bool)? {
        var best = limit, found: (index: Int, isMirrored: Bool)?
        let grain = library.takes[choices[next].take].grain, other = query.mirrored, need: UInt8 = (feet[0].isDown ? 1 : 0) | (feet[1].isDown ? 2 : 0), swapped: UInt8 = (need & 1) << 1 | need >> 1
        library.features.withUnsafeBufferPointer { features in
            library.states.withUnsafeBufferPointer { states in
                for p in library.takes[choices[next].take].pieces {
                    let q = library.pieces[p]
                    for i in (q.start + 1) / 2..<max((q.start + 1) / 2, (q.start + q.count - Self.enter) / 2) {
                        let state = states[i]
                        if state & 4 != 0 { continue }
                        if state == need {
                            let d = MotionLibrary.distance(features[i], query)
                            if d < best { let c = d + (penalty(i, false) + chance(i) + haste(i, false)) * grain; if c < best { best = c; found = (i, false) } }
                        }
                        if state == swapped {
                            let d = MotionLibrary.distance(features[i], other)
                            if d < best { let c = d + (penalty(i, true) + chance(i &+ 77_777) + haste(i, true)) * grain; if c < best { best = c; found = (i, true) } }
                        }
                    }
                }
            }
        }
        return found
    }
    /// The next foot should come down when it is time for it.
    private func haste(_ i: Int, _ mirrored: Bool) -> Float {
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
    /// `fresh` is 1 for who has just set off: his first steps are short.
    mutating func advance(_ dt: Double, speed: Double, strideRate: Double, leg: Double, fresh: Double = 0) {
        let p = library.pieces[piece], i = min(Int(frame), p.start + p.count - 1), beat = library.beat(i, mirrored: isMirrored), own = library.way(i).speed
        // As many strides as a person of his size takes, as long as that does not stretch the recorded ones: a leg has no more length to give.
        let faster = max(0.3, speed / leg / max(0.3, own)), isBraking = change < -0.8
        // The recorded person hurried and lingered from one step to the next more than anybody does on a free way: a part of that is evened out.
        let next = phase < 0.5 ? 1 : 0, even = beat.strike[next] / max(0.1, 0.5 / max(0.3, strideRate) - walked), usual = strideRate * beat.stride
        walked += dt
        rhythm = isBraking ? 0 : strideRate
        // Slower or faster than this a recorded body looks heavy or hasty, and the length of the steps gives way first.
        let calm = isBraking || fresh > 0.3 ? usual : clamp(usual, 1 - Self.bend, 1 + Self.bend)
        let wanted = clamp(mix(calm, clamp(even, 0.75 * calm, 1.3 * calm), isBraking ? 0 : Self.evens), faster / 1.10, faster / (isBraking ? 0.45 : 0.8 - 0.45 * fresh))
        // Much faster than anything that was recorded only the count of the steps is used, and that one follows what is asked for.
        rate.approach(faster > 1.6 ? clamp(usual, 0.6, 2) : clamp(wanted, 0.6 + 0.4 * fresh, 1.4), 10, dt)
        // Whoever slows down makes his steps shorter at once, so that his feet are together when he stands.
        let long = clamp(faster / max(0.3, rate), 0.3, 1.3)
        reach.approach(long, long < reach && isBraking ? 14 : 4, dt)
        let t = dt * rate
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

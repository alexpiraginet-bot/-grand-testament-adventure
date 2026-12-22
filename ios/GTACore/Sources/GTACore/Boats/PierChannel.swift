// The marked water of the first pier: port of src/first-pier-gates.ts and of src/first-pier-channel.ts for the three boats
// that are tied there. One path for each, run forwards or backwards with the stick.
import Foundation

enum FirstPier {
    static let names = ["Poente", "Enseada", "Madrugada"]
    struct Gate { let side: Double, post: Int, z, rail, v: Double }
    /// The post is the one at the far end of the opening in the rope.
    static let gates = [Gate(side: -1, post: 7, z: 355.04, rail: -0.42, v: -1), Gate(side: 1, post: 4, z: 348.52, rail: 0.84, v: -1), Gate(side: 1, post: 9, z: 358.77, rail: -0.42, v: 1)]
    /// The boat that is boarded between this post and the one before it.
    static func opening(side: Double, post: Int) -> Int? { gates.firstIndex { $0.side == side && $0.post == post } }

    struct Key { let t, x, z, yaw: Double }
    private static func origin(_ id: Int) -> Key { let b = Fleet.plans[id]; return Key(t: 0, x: b.x, z: b.z, yaw: b.rot) }
    private static func keys(_ list: [(Double, Double, Double, Double)]) -> [Key] { list.map { Key(t: $0.0, x: $0.1, z: $0.2, yaw: $0.3) } }
    /// Places with the time at which they are passed, at rest at both ends. The first boat goes west of the circle where
    /// the net is thrown; the second one goes astern to the east of the third.
    static let paths: [[Key]] = [
        [origin(0)] + keys([(1.75, -7.70, 356.12, -2.06), (4.54, -10.25, 360.49, -2.015), (6.67, -11.99, 364.53, -1.78), (8.65, -12.37, 367.33, -.pi / 2)]),
        [origin(1)] + keys([(1.94, 0.46, 349.59, 2.14), (4.82, 2.82, 353.42, 1.992), (7.27, 3.66, 357.64, 1.59), (11.32, 3.72, 365, .pi / 2), (13.12, 3.72, 366.86, .pi / 2)]),
        [origin(2)] + keys([(2.23, 0.09, 361.32, -1.43), (3.88, 0.56, 364.65, -1.474), (5.55, 0.69, 366.88, -.pi / 2)]),
    ]
    static func gate(_ id: Int) -> HullPlace { let k = paths[id].last!; return HullPlace(x: k.x, z: k.z, heading: .pi / 2 - k.yaw) }

    struct Capture { let gate: HullPlace, range: Double, isSlow, isReady: Bool }
    static func capture(_ id: Int, _ p: FreeBoatPilot) -> Capture {
        let gate = gate(id), range = distance(gate.at, p.place.at), slow = hypot(p.speed, p.sway) <= 0.52 && abs(p.turn) <= 0.28
        return Capture(gate: gate, range: range, isSlow: slow, isReady: range <= 2 && slow && p.heading.isFinite)
    }
}

public final class PierChannel {
    public enum Stage: String, Sendable { case ready, moving, stopped, blocked, free, tied }
    typealias Guard = (HullPlace, HullPlace) -> HullContact?
    /// Ropes, oars and pole during the passage.
    public struct Tackle: Equatable, Sendable {
        /// The ropes are still on the posts.
        public let isAttached: Bool
        /// Where along the hull the rope that is let go last is tied, and how much it still holds.
        public let spring, hold: Double
        /// The second boat has room for its oars only outside of the posts.
        public let hasLongOars: Bool
        public let poleSide, oars, stroke: Double
    }

    public let id: Int
    let isFromLake: Bool
    /// The stick goes forward to leave, except for the boat that goes out astern.
    private let outward: Double
    private let stageLength: Double, gate: HullPlace, approach: HullPlace, turnBy, align, length: Double
    private var progress: Double
    private var demand = 0.0, isChecked = false, retry = 0.0, last = 0.0
    public private(set) var stage = Stage.ready
    private(set) var place = HullPlace(x: 0, z: 0, heading: 0)
    private(set) var hit: HullContact?
    private(set) var speed = 0.0, sway = 0.0, turn = 0.0, travelled = 0.0, stroke = 0.0

    private static func angle(_ a: Double) -> Double { atan2(sin(a), cos(a)) }

    private init(_ id: Int, _ t: Double, from p: HullPlace?) {
        self.id = id
        isFromLake = p != nil
        outward = id == 1 ? -1 : 1
        gate = FirstPier.gate(id)
        stageLength = FirstPier.paths[id].last!.t
        approach = p ?? gate
        turnBy = Self.angle(approach.heading - gate.heading)
        align = abs(turnBy) * 1.78
        length = stageLength + align + 1.65 * distance(approach.at, gate.at)
        progress = p == nil ? 0 : length
        place = at(progress, t)
    }
    static func launch(_ id: Int, _ t: Double) -> PierChannel { PierChannel(id, t, from: nil) }
    static func dock(_ id: Int, _ p: FreeBoatPilot, _ t: Double) -> PierChannel? {
        FirstPier.capture(id, p).isReady ? PierChannel(id, t, from: p.place) : nil
    }

    private func halt() { (speed, sway, turn, demand) = (0, 0, 0, 0) }
    /// Only before the boat moved. After that the same way leads back.
    func cancel() -> Bool {
        guard isAtStart else { return false }
        halt()
        hit = nil
        stage = isFromLake ? .free : .tied
        return true
    }

    var isFinished: Bool { stage == .tied || stage == .free }
    var isAtStart: Bool { !isFinished && progress == (isFromLake ? length : 0) }
    public var fraction: Double { clamp(progress / stageLength) }
    /// How far the pole is back in its place.
    public var stowed: Double { clamp(1 + (progress - (id == 1 ? 11.55 : stageLength) + 0.32) / (id == 1 ? 1.64 : 2.04)) }
    var ratio: Double { clamp(progress / length) }
    /// Where he pushes the stick to go on.
    var inputSign: Double { isFromLake ? -outward : outward }
    public var tackle: Tackle {
        let s = progress
        return Tackle(isAttached: s < 0.0001, spring: id == 1 ? 0.366 : -0.366, hold: 1 - ease((s - 0.72) / 0.78), hasLongOars: id == 1 && s > 11.55,
                      poleSide: id == 2 ? 1 : -1, oars: id == 1 ? ease((s - 11.55) / 1.28) : 0, stroke: stroke)
    }

    private func at(_ q: Double, _ clock: Double) -> HullPlace {
        if q > stageLength {
            let k = q - stageLength, portion = ease((k - align) / max(0.001, length - stageLength - align))
            return HullPlace(x: mix(gate.x, approach.x, portion), z: mix(gate.z, approach.z, portion), heading: gate.heading + turnBy * ease(k / max(0.001, align)))
        }
        let bob = 0.016 * sin(clock * 0.47 + Double(id) * 2.09) * (1 - ease(q / 1.75)), data = FirstPier.paths[id]
        var i = 1
        while i < data.count - 1 && q > data[i].t { i += 1 }
        let a = data[i - 1], b = data[i], dt = b.t - a.t, u = clamp((q - a.t) / dt)
        func sample(_ k: KeyPath<FirstPier.Key, Double>) -> Double {
            func slope(_ j: Int) -> Double { j == 0 || j >= data.count - 1 ? 0 : (data[j + 1][keyPath: k] - data[j - 1][keyPath: k]) / (data[j + 1].t - data[j - 1].t) }
            let bend = (1 - u) * slope(i - 1) - u * slope(i)
            return mix(a[keyPath: k], b[keyPath: k], ease(u)) + u * (1 - u) * dt * bend
        }
        return HullPlace(x: sample(\.x), z: sample(\.z), heading: .pi / 2 - sample(\.yaw) - bob)
    }

    /// The whole way, before the ropes are let go.
    func probe(_ clock: Double, _ guarded: Guard) -> HullContact? {
        let end = isFromLake ? 0 : length, count = max(1, Int(ceil(abs(end - progress) * 8)))
        var a = place
        for i in 1...count {
            let q = mix(progress, end, Double(i) / Double(count)), b = at(q, clock + abs(q - progress))
            if let h = guarded(a, b) { return h }
            a = b
        }
        return nil
    }
    private func hold(_ h: HullContact) {
        stage = .blocked
        hit = h
        halt()
    }

    func tick(_ input: Helm, _ delta: Double, _ clock: Double, _ guarded: Guard) {
        guard !isFinished, delta > 0, (delta + clock).isFinite else { return }
        let frame = min(0.5, delta), n = Int(ceil(frame * 60)), dt = frame / Double(n), y = input.y.isFinite ? input.y : 0
        let power = outward * (y == 0 ? 0 : y < 0 ? -1 : 1) * clamp((abs(y) - 0.1) / 0.9) * (input.run ? 1 : 0.79)
        retry = max(0, retry - frame)
        if progress == 0 && demand == 0 {
            let home = at(0, clock)
            if guarded(place, home) == nil { place = home }
        }
        if !isChecked && power * (isFromLake ? -1 : 1) > 0 {
            if retry > 0 { return }
            if let blocker = probe(clock, guarded) {
                retry = 0.22
                hold(blocker)
                return
            }
            isChecked = true
        }
        if power == 0 && demand == 0 && hit != nil { return }
        hit = nil
        for i in 1...n {
            demand += clamp(power - demand, -3.1 * dt, 3.1 * dt)
            let q = clamp(progress + demand * dt, 0, length), b = at(q, q == 0 ? clock : clock - frame + dt * Double(i)), a = place
            if let h = guarded(a, b) { hold(h); return }
            let x = b.x - a.x, z = b.z - a.z, s = sin(b.heading), c = cos(b.heading)
            speed = (x * s - z * c) / dt
            sway = (x * c + z * s) / dt
            turn = Self.angle(b.heading - a.heading) / dt
            travelled += hypot(x, z)
            stroke = (stroke + 2 * .pi * dt * 0.68 * abs(demand)).truncatingRemainder(dividingBy: 2 * .pi)
            stage = demand != 0 ? .moving : isChecked ? .stopped : .ready
            place = b
            progress = q
            if demand < 0 && q == 0 || demand > 0 && q == length {
                stage = q == 0 ? .tied : .free
                halt()
                return
            }
        }
    }

    func sync(_ p: FreeBoatPilot, _ t: Double) {
        (p.x, p.z, p.heading) = (place.x, place.z, place.heading)
        (p.time, p.speed, p.sway, p.turn) = (t, speed, sway, turn)
        (p.trim, p.windHeel, p.effort, p.stroke, p.hit) = (0, 0, abs(demand), stroke, hit)
        p.travelled += travelled - last
        last = travelled
    }
}

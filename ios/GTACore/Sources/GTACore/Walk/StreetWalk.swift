// The walk of the people in the street: which manner suits whom, and how a recorded body joins what the hands and the back are doing.
import Foundation

extension Manner {
    /// Nobody walks as his neighbour does, and everybody always walks as himself.
    public static func fitting(_ r: Resident) -> Manner {
        let seed = Int((r.phase * 1000).rounded(.down)) &* 7 &+ r.id &* 13 &+ r.model
        func pick(_ list: [Manner]) -> Manner { list[abs(seed) % list.count] }
        let who = Wardrobe.all[r.model]
        // Two who travel together keep one pace, so their walks must be able to.
        if r.loop { return who.senior ? pick([.heavy, .bent, .common]) : pick([.common, .hurried, .broad, .heavy, .common, .cheerful]) }
        if who.senior { return pick(cargo(for: r) == nil ? [.old, .heavy, .quiet, .bent, .old] : [.heavy, .bent]) }
        if r.pace > 1.13 { return pick([.hurried, .cheerful, .common, .hurried]) }
        return who.female ? pick([.common, .quiet, .hurried, .common, .cheerful, .heavy]) : pick([.common, .broad, .hurried, .heavy, .common, .quiet, .broad])
    }
    /// What this manner makes of somebody's pace.
    func pace(_ wanted: Double) -> Double { self == .old ? min(wanted, 0.36 + 0.22 * wanted) : min(wanted, fastest * 0.92) }
}

/// The recorded part of one person: his stride, how he waits, and how far he is from one to the other.
struct StreetWalk {
    /// Joints of the 31-joint figures for each part.
    static let joints: [Int] = [0, 2, 3, 4, 5, 11, 12, 13, 14, 23, 24, 25, 26, 7, 8, 9, 10, 19, 20, 21, 22]
    static let legs = [7, 8, 9, 10, 19, 20, 21, 22], arms = [11, 12, 13, 14, 23, 24, 25, 26]

    private(set) var stride: Stride
    /// 0 for somebody who stands, 1 for somebody who walks.
    private(set) var weight = 0.0
    private(set) var speed = 0.0
    /// How he walked before, and how much of that is left: 1 at the change, 0 when it is gone.
    private(set) var former: Stride?, rest = 0.0
    private var last: Point3?, heading = 0.0, turning = 0.0

    init(_ manner: Manner, seed: Double) { stride = Stride(manner, phase: seed) }

    /// He takes another manner from this step on, as somebody does who is healed on the way.
    mutating func become(_ manner: Manner) {
        guard manner != stride.manner else { return }
        (former, rest) = (stride, 1)
        stride = Stride(manner, phase: stride.phase)
    }

    mutating func update(_ dt: Double, at p: Point3, heading h: Double, leg: Double, in library: WalkLibrary) {
        defer { (last, heading) = (p, h) }
        rest = max(0, rest - dt / 1.1)
        if rest == 0 { former = nil }
        guard let last, dt > 0 else { return }
        let dx = p.x - last.x, dz = p.z - last.z, way = hypot(dx, dz)
        // Put somewhere else, not walked.
        guard way < max(0.4, 5 * dt) else { return }
        let ahead = dx * sin(h) - dz * cos(h), moved = ahead < -0.5 * way ? -way : way
        speed.approach(way / dt, 9, dt)
        weight.approach(smoothstep(way / dt, 0.03, 0.28), way > 0 ? 9 : 4.5, dt)
        turning.approach(-remainder(h - heading, 2 * .pi) / dt, 5, dt)
        stride.advance(dt, speed: speed, moved: moved, turning: clamp(turning, -2.5, 2.5), leg: leg, in: library)
        former?.advance(dt, speed: speed, moved: moved, turning: clamp(turning, -2.5, 2.5), leg: leg, in: library)
    }

    /// He stands, and what he stands on may move: a boat, a mat that others carry. Returns how far it took him.
    mutating func shift(_ dt: Double, to p: Point3, heading h: Double) -> Vec2 {
        defer { (last, heading) = (p, h) }
        rest = max(0, rest - dt / 1.1)
        if rest == 0 { former = nil }
        speed.approach(0, 9, dt)
        weight.approach(0, 4.5, dt)
        turning.approach(0, 5, dt)
        guard let last else { return Vec2(0, 0) }
        return Vec2(p.x - last.x, p.z - last.z)
    }

    /// As `Resident.stride` counts: half a turn for each step, and a sound at every strike of a heel.
    var sound: Double {
        let p = stride.phase, o = stride.other
        return .pi / 2 + (p < o ? p / o : 1 + (p - o) / (1 - o)) * .pi
    }
}

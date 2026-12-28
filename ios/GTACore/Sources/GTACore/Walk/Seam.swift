// Where one moment of a recording passes into another: what the two bodies differ by fades away, with the speed that it had (inertialisation, after David
// Bollo, GDC 2018). Nothing is blended, so nothing of the movement is washed out.
import Foundation

/// Something that is off by so much, with a speed, and comes to rest softly: a spring that never swings over.
struct Settling {
    var off = Triple(), speed = Triple()
    /// Seconds until half of it is gone.
    private var half = 0.13
    init() {}
    init(_ off: Triple, _ speed: Triple, half: Double = 0.13) { (self.off, self.speed, self.half) = (off, speed, half) }
    mutating func fade(_ dt: Double, half: Double? = nil) {
        let y = 2 * 0.6931 / (half ?? self.half), j = speed + off * y, e = exp(-y * dt)
        off = (off + j * dt) * e
        speed = (speed - j * y * dt) * e
    }
}

/// The turns of the parts, the pelvis and the ankles at one moment, in the axes of the recordings.
struct WalkMoment { var body: WalkFit.Body, feet: [Triple] }

struct Seam {
    private var turns: [Settling], pelvis = Settling(), feet = [Settling(), Settling()]

    init(parts: Int) { turns = [Settling](repeating: Settling(), count: parts) }

    mutating func clear() {
        for i in turns.indices { turns[i] = Settling() }
        (pelvis, feet[0], feet[1]) = (Settling(), Settling(), Settling())
    }

    /// `shown` is seen now and `last` was `seconds` ago. From here on `plain` leads, which will be `soon` after another `step`, `rate` times as fast.
    mutating func hide(_ shown: WalkMoment, _ last: WalkMoment, _ seconds: Double, _ plain: WalkMoment, _ soon: WalkMoment, _ step: Double, rate: Double = 1) {
        for i in turns.indices {
            let now = Rotation3(part: shown.body.turns[i]), there = Rotation3(part: plain.body.turns[i])
            let was = (now * Rotation3(part: last.body.turns[i]).inverse).spin / seconds, will = (Rotation3(part: soon.body.turns[i]) * there.inverse).spin / step * rate
            // An arm that has far to go takes a little longer, or the hand at its end would flick.
            let off = (now * there.inverse).spin, isArm = i >= WalkPose.Part.leftCollar.rawValue && i < WalkPose.Part.leftThigh.rawValue
            turns[i] = Settling(off, was - will, half: isArm ? 0.13 + 0.07 * smoothstep(off.length, 0.25, 0.8) : 0.13)
        }
        pelvis = Settling(shown.body.pelvis - plain.body.pelvis, (shown.body.pelvis - last.body.pelvis) / seconds - (soon.body.pelvis - plain.body.pelvis) / step * rate)
        for i in 0..<2 { feet[i] = Settling(shown.feet[i] - plain.feet[i], (shown.feet[i] - last.feet[i]) / seconds - (soon.feet[i] - plain.feet[i]) / step * rate) }
    }

    /// What will be left of the pelvis and of an ankle in `t` seconds.
    func left(in t: Double, foot i: Int) -> (pelvis: Triple, foot: Triple) {
        var (p, f) = (pelvis, feet[i])
        p.fade(t)
        f.fade(t, half: Self.soon)
        return (p.off, f.off)
    }
    var pelvisNow: Triple { pelvis.off }
    /// The ankles settle sooner than the body.
    private static let soon = 0.09

    /// The next moment, with what is left.
    mutating func cover(_ m: inout WalkMoment, _ dt: Double) {
        for i in turns.indices {
            turns[i].fade(dt)
            m.body.turns[i] = times(Rotation3(spin: turns[i].off).part, m.body.turns[i])
        }
        pelvis.fade(dt)
        m.body.pelvis += pelvis.off
        for i in 0..<2 { feet[i].fade(dt, half: Self.soon); m.feet[i] += feet[i].off }
    }
}

extension Rotation3 {
    init(part q: SIMD4<Double>) { self.init(x: q.x, y: q.y, z: q.z, w: q.w) }
    var part: SIMD4<Double> { SIMD4(x, y, z, w) }
    /// The axis times the angle.
    init(spin v: Triple) {
        let a = v.length, s = a > 1e-9 ? sin(a / 2) / a : 0.5
        self.init(x: v.x * s, y: v.y * s, z: v.z * s, w: cos(a / 2))
    }
    var spin: Triple {
        let v = w < 0 ? Triple(-x, -y, -z) : Triple(x, y, z), s = v.length
        return v * (s > 1e-9 ? 2 * atan2(s, abs(w)) / s : 2)
    }
}

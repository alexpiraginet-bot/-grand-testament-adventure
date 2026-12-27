// The steps of a man with a mass: what the ground can push him with when he starts, brakes and turns, instead of the
// immediate steps of the web version. Only the walk that the stick leads goes this way. A guided walk ends at an exact place.
import Foundation

public struct Weight: Equatable, Sendable {
    /// Metres a second: the calm walk that most of the stick gives, the quick one of a stick pushed all the way, and with the run button.
    public var calm = 1.45, walk = 1.9, run = Motion.runSpeed
    /// Metres a second squared. A push grows weaker the faster he already is, because the foot has less time on the ground.
    public var start = 4.4, sprint = 6.2, brake = 5.4, side = 5.6
    /// Radians a second, standing and at a run, and how fast that builds up.
    public var turn = 4.4, runningTurn = 3.2, twist = 32.0

    public init() {}

    /// How fast the stick lets him walk. It rests on the calm walk around four fifths of its way, so that a thumb holds that pace by itself.
    func walking(_ push: Double) -> Double {
        push < 0.8 ? calm * sin(.pi / 2 * max(0, push) / 0.8) : mix(calm, walk, smoothstep(push, 0.8, 0.95))
    }

    /// How a slope changes his pace: after Tobler's walks, a little faster on a light way down.
    static func pace(grade: Double) -> Double { clamp(exp(-3.5 * abs(grade + 0.05)) / exp(-3.5 * 0.05), 0.42, 1.06) }

    /// What he can push with along his way at a speed.
    func push(_ speed: Double, runs: Bool) -> Double {
        let most = runs ? run : walk
        return (runs ? sprint : start) * (1 - 0.72 * clamp(speed / most))
    }

    /// One step of the physics towards a velocity. Along his way and across it the ground carries a different load, and both
    /// together stay within one ellipse: who brakes hard cannot turn hard.
    func step(_ vx: Double, _ vz: Double, to tx: Double, _ tz: Double, heading: Double, runs: Bool, _ h: Double) -> (vx: Double, vz: Double) {
        let speed = hypot(vx, vz), dx = tx - vx, dz = tz - vz, change = hypot(dx, dz)
        guard change > 1e-9 else { return (tx, tz) }
        // Hardly moving, his way is where he looks.
        let fx = speed > 0.15 ? vx / speed : sin(heading), fz = speed > 0.15 ? vz / speed : -cos(heading)
        let along = dx * fx + dz * fz, across = dx * -fz + dz * fx
        // The first step waits until the body faces the way: until then his feet step round on the spot.
        let goal = hypot(tx, tz), faces = goal > 0.01 ? (tx * sin(heading) - tz * cos(heading)) / goal : 1
        let ready = mix(0.02, 1, smoothstep(faces, 0.1, 0.8)), brakes = along <= 0 && (speed > 0.15 || goal <= 0.01)
        // Who only walks stops with his last step and does not brace himself.
        let ahead = brakes ? brake * mix(0.68, 1, smoothstep(speed, 1.9, 3.6)) : max(1.1, push(speed, runs: runs)) * ready
        let need = hypot(along / ahead, across / (side * mix(ready, 1, smoothstep(speed, 0.15, 1)))), k = min(1, h / max(need, 1e-9))
        return (vx + dx * k, vz + dz * k)
    }

    /// The turn of the body: it takes a moment to begin and to end, and a runner turns with his way.
    func turn(_ heading: Double, _ rate: Double, towards goal: Double?, speed: Double, _ h: Double) -> (heading: Double, rate: Double) {
        var wanted = 0.0
        if let goal {
            let most = mix(turn, runningTurn, clamp(speed / run)), left = turnBetween(heading, goal)
            wanted = clamp(left * 11, -most, most)
        }
        let next = rate + clamp(wanted - rate, -twist * h, twist * h)
        return (heading + next * h, next)
    }
}

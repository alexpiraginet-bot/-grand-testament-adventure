// A stone, a trough or the corner of a bench before his feet does not hold him: he walks round it and goes on where the stick points.
import Foundation

struct Rounding {
    /// How far he goes aside for it. A wall is longer, and there he stops.
    static let reach = 1.15
    /// What has to be free behind it.
    static let beyond = 0.75

    private var pressed = 0.0, time = 0.0, rests = 0.0
    private var turn = 0.0, way = Vec2(0, 1), side = Vec2(0, 1)
    /// Where he tried it last, and how often there. In a corner it leads nowhere, and the third time the player finds the way himself.
    private var place = Vec2(.infinity, 0), tries = 0

    var isActive: Bool { turn != 0 }

    mutating func reset() { (pressed, time, turn) = (0, 0, 0) }

    /// Another way for the stick, or nil. `went` is how far he came in the last frame, and `walk` tries a way from a place without going it.
    mutating func steer(_ stick: Vec2, went: Double, _ dt: Double, from p: Vec2, walk: (Vec2, Vec2, Double) -> Vec2) -> Vec2? {
        let size = hypot(stick.x, stick.z)
        rests = max(0, rests - dt)
        guard size > 0.35 else { reset(); return nil }
        let wish = Vec2(stick.x / size, stick.z / size)
        func gain(_ a: Vec2, _ b: Vec2) -> Double { (b.x - a.x) * wish.x + (b.z - a.z) * wish.z }
        func aside(_ angle: Double) -> Vec2 { Vec2(wish.x * cos(angle) - wish.z * sin(angle), wish.x * sin(angle) + wish.z * cos(angle)) }
        if isActive {
            time += dt
            // Past it, or it is longer than it looked, or the player wants something else. Who steers for a near spot turns a little on the way round.
            if gain(p, walk(p, wish, Self.beyond)) > Self.beyond - 0.05 { reset(); return nil }
            if wish.x * way.x + wish.z * way.z < 0.5 || wish.x * side.x + wish.z * side.z < -0.2 || time > 2.2 { reset(); rests = 0.8; return nil }
            return Vec2(side.x * size, side.z * size)
        }
        // Whoever turns the stick or the camera is finding the way himself. This is for one who goes on pushing straight at it.
        if went >= 0.3 * size * dt || wish.x * way.x + wish.z * way.z < 0.97 { (pressed, way) = (0, wish) }
        pressed += dt
        guard pressed > 0.4, rests == 0 else { return nil }
        pressed = 0
        rests = 0.3
        if distance(p, place) > 1.5 { (place, tries) = (p, 0) }
        guard tries < 2, gain(p, walk(p, wish, 0.45)) < 0.3 else { return nil }
        var best = Double.infinity
        for degrees in [40.0, 65, 90] {
            for hand in [1.0, -1] {
                let angle = hand * degrees * .pi / 180, v = aside(angle)
                var at = p, gone = 0.0
                while gone < Self.reach {
                    let next = walk(at, v, 0.15)
                    gone += 0.15
                    // Here something holds him as well.
                    if (next.x - at.x) * v.x + (next.z - at.z) * v.z < 0.1 { break }
                    at = next
                    if gain(at, walk(at, wish, Self.beyond)) > Self.beyond - 0.05 {
                        if gone < best - 0.01 { best = gone; turn = angle }
                        break
                    }
                }
            }
            if best < .infinity { break }
        }
        guard isActive else { return nil }
        (way, side, time, tries) = (wish, aside(turn), 0, tries + 1)
        return Vec2(side.x * size, side.z * size)
    }
}

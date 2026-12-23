// The net with a skeleton on the clock of `CastRound`: which clip, and where its middle is. The clips have the net around its own middle, with
// +z towards where it is thrown, so the real distances of the shore are kept.
import Foundation

public struct SoftCast: Sendable {
    /// Height of the hands above the ground in the clip `monte`.
    static let hands = 1.14

    public private(set) var from = SoftPlay.rest, to = SoftPlay.rest, share = 0.0
    /// For the instance.
    public private(set) var place = Point3(x: 0, y: 0, z: 0), yaw = 0.0

    /// `hands` is between the hands of the thrower, `aim` where it comes down, `d` the direction of the throw.
    init?(_ net: SoftPiece, _ round: CastRound, hands grip: Point3, aim: Vec2, toward d: Vec2, surface: Double, bed: (Double, Double) -> Double) {
        guard let held = net.clip("reunida"), let thrown = net.clip("lançar"), let sinking = net.clip("cair"), let hauled = net.clip("puxar"), let heap = net.clip("monte") else { return nil }
        let hands = Point3(x: grip.x, y: grip.y + 0.03, z: grip.z), low = bed(aim.x, aim.z), age = round.dropped?.age ?? 0
        yaw = atan2(d.x, d.z)
        // Once it is out of the hands nobody can stop it: a net let go in the air still comes down.
        let falling = round.dropped != nil && round.clock > CastRound.thrown && round.clock < CastRound.pull
        let clock = falling ? min(round.clock + age, CastRound.pull) : round.clock
        if clock < CastRound.hold {
            (from, to, share) = (SoftPlay(hauled, 99), SoftPlay(held, clock - CastRound.hold), ease(clock / 0.45))
            place = hands
        } else if clock < CastRound.landed {
            (from, to, share) = (SoftPlay(held, clock - CastRound.hold), SoftPlay(thrown, clock - CastRound.hold), ease((clock - CastRound.hold) / 0.12))
            place = hands
            if clock > CastRound.thrown {
                let u = (clock - CastRound.thrown) / CastRound.flight, a = round.release ?? hands
                place = Point3(x: mix(a.x, aim.x, u), y: mix(a.y, surface + 0.02, u) + 0.5 * 9.81 * CastRound.flight * CastRound.flight * u * (1 - u), z: mix(a.z, aim.z, u))
            }
        } else if clock <= CastRound.pull {
            from = SoftPlay(sinking, clock - CastRound.landed)
            place = Point3(x: aim.x, y: low + 0.02 + Self.read(net.clips[sinking].height, clock - CastRound.landed) * max(0, surface - low), z: aim.z)
        } else {
            let t = clock - CastRound.pull, way = Self.read(net.clips[hauled].way, t), up = Self.read(net.clips[hauled].height, t)
            from = SoftPlay(hauled, t)
            let x = mix(aim.x, hands.x, way), z = mix(aim.z, hands.z, way)
            place = Point3(x: x, y: mix(bed(x, z) + 0.02, hands.y, up), z: z)
        }
        guard let left = round.dropped, !falling else { return }
        // Where it left the hands: they may be far away by now.
        place = left.form.center
        let ground = bed(place.x, place.z)
        if clock > CastRound.pull, place.y < ground + 0.5 {
            // Hardly begun: it lies down again where it is.
            (to, share) = (SoftPlay(sinking, 99), ease(age / 0.6))
            place.y = mix(place.y, ground + 0.02, ease(age / 0.6))
        } else {
            (from, to, share) = (share > 0.5 ? to : from, SoftPlay(heap, age), ease(age / 0.2))
            place.y = mix(place.y, ground + Self.hands, ease(age / 0.5))
        }
    }

    private static func read(_ track: [Float], _ time: Double) -> Double {
        guard let end = track.last else { return 0 }
        let f = max(0, time * SoftFile.rate), i = Int(f)
        return i + 1 < track.count ? mix(Double(track[i]), Double(track[i + 1]), f - Double(i)) : Double(end)
    }
}

// He sits on the ground with his legs crossed, wherever it is firm. His weight is carried on the whole way, so that the back stays long
// and upright: he goes down on the right knee with a hand on the other one, sits back on his heel, sets the right hand on the ground and
// comes down beside it, while his feet cross before him. At last both hands rest on the knees. He gets up the same way.
import Foundation

final class GroundSeatPose {
    private struct Leg {
        let side: Double
        let thigh, calf, foot, toe: StandingJoint
        let upperAxis, lowerAxis: Triple, upper, lower: Double
        init?(_ f: StandingFigure, _ side: Double) {
            let name = side > 0 ? "Right" : "Left"
            guard let thigh = f[name + "UpLeg"], let calf = f[name + "Leg"], let foot = f[name + "Foot"], let toe = f[name + "ToeBase"] else { return nil }
            (self.side, self.thigh, self.calf, self.foot, self.toe) = (side, thigh, calf, foot, toe)
            let a = calf.point - thigh.point, b = foot.point - calf.point
            (upperAxis, lowerAxis, upper, lower) = (a.unit, b.unit, a.length, b.length)
        }
        var joints: [Joint] { [thigh.joint, calf.joint, foot.joint, toe.joint] }
    }
    private struct Side { let arm: StandingArm, palm: Rotation3, links: [(joint: Joint, turn: Rotation3)] }

    private let root, hips, spine, mid, chest, neck, head: Joint
    /// How the trunk is turned while he stands: upright, and he keeps it.
    private let trunk: [(joint: Joint, turn: Rotation3)]
    private let legs: [Leg], arms: [Side]
    private var below: KeptTurns, isActive = false

    /// From the middle of his hips to the ground, with his clothes under him.
    private static let deep = 0.125

    /// On the standing pose.
    init?(_ rig: Rig) {
        let figure = StandingFigure(rig)
        guard let hips = rig["Hips"], let spine = rig["Spine"], let mid = rig["Spine1"], let chest = rig["Spine2"], let neck = rig["Neck", under: chest], let head = rig["Head", under: neck],
              let left = Leg(figure, -1), let right = Leg(figure, 1) else { return nil }
        func side(_ sign: Double) -> Side? {
            guard let arm = StandingArm(figure, side: sign) else { return nil }
            let open = arm.opened(curl: [0.12, 0.3, 0.46], spread: 0.045, thumb: [(-0.30, -0.44), (-0.06, -0.2), (0.12, 0)])
            return Side(arm: arm, palm: open.palm, links: open.links)
        }
        guard let one = side(-1), let two = side(1) else { return nil }
        root = rig.root
        (self.hips, self.spine, self.mid, self.chest, self.neck, self.head) = (hips, spine, mid, chest, neck, head)
        trunk = [hips, spine, mid, chest, neck, head].map { ($0, $0.turn) }
        (legs, arms) = ([left, right], [one, two])
        below = KeptTurns([hips, spine, mid, chest, neck, head] + legs.flatMap(\.joints) + arms.flatMap(\.arm.joints))
    }

    func restore() { below.giveBack(&isActive, under: root) }

    /// Shares of the way to the ground: on one knee, on his heel.
    private static let kneels = 0.36, heels = 0.62

    /// `u`: 0 on his feet, 1 on the ground.
    func apply(_ u: Double) {
        restore()
        guard u > 0 else { return }
        isActive = true
        below.keep()
        root.refresh()
        let u = clamp(u), step = smoothstep(u, 0, Self.kneels * 0.86), open = smoothstep(u, Self.heels - 0.06, 0.94)
        for (joint, turn) in trunk { joint.turn = joint.turn.slerp(to: turn, min(1, u * 5)) }
        root.refresh()
        let away = root.world.inverse, floor = away.point(Triple(root.world.position)).y, hip = away.point(hips.livePosition)
        let before = legs.map { away.point($0.foot.joint.livePosition) }
        // Where his right foot stands behind him and its knee on the ground. Over that knee he sinks back until he sits on the heel.
        let behind = Triple(0.1, floor + 0.155, 0.145), low = 0.085
        let knee = Triple(0.1, behind.y - low, behind.z - (legs[1].lower * legs[1].lower - low * low).squareRoot())
        let joint = away.point(legs[1].thigh.joint.livePosition) - hip
        let over = [0, 0.34, 0.68, 1].enumerated().map { i, a in
            (at: Self.kneels + (Self.heels - Self.kneels) * Double(i) / 3, place: Triple(0, knee.y + cos(a) * legs[1].upper * 0.995 - joint.y, knee.z + sin(a) * legs[1].upper - joint.z))
        }
        let now = Self.course(u, [(0, hip)] + over + [(1, Triple(0, floor + Self.deep, 0))])
        root.position = root.position + root.world.turn.turning(now - hip)
        root.refresh()
        let moved = hip - now, hold = min(1, u * 6)
        for (leg, start) in zip(legs, before) {
            var ankle: Triple, pitch = 0.0
            if leg.side < 0 {
                // The left foot goes ahead and stands there until he sits on his heel. Then it slides in under the other knee.
                ankle = start.mixed(with: Triple(-0.115, start.y, -0.56), step).mixed(with: Triple(0.075, floor + 0.08, -0.34), smoothstep(u, Self.heels, 0.93))
                ankle.y += 0.055 * sin(.pi * step)
                pitch = 0.16 * sin(.pi * step)
            } else {
                // The right one rises on its toes behind him, is sat upon, and comes forward under him to lie in front of the left.
                ankle = start.mixed(with: behind, smoothstep(u, 0.03, Self.kneels))
                if u > Self.heels { ankle = Self.course(u, [(Self.heels, behind), (0.7, Triple(0.09, floor + 0.085, 0.06)), (0.8, Triple(0.06, floor + 0.075, -0.16)), (0.89, Triple(0.01, floor + 0.08, -0.34)), (0.97, Triple(-0.075, floor + 0.08, -0.45))]) }
                pitch = -1.12 * smoothstep(u, 0.08, Self.kneels)
            }
            // The right knee opens low to its side and does not come up before his breast.
            var pole = Triple(0, 0.25, -1)
            if leg.side > 0 { pole = pole.mixed(with: Triple(0.8, -0.28, -0.75), smoothstep(u, Self.heels - 0.07, 0.83)) }
            pole = pole.mixed(with: Triple(leg.side * 0.75, 0.16, -0.55), leg.side < 0 ? open : smoothstep(u, 0.82, 0.98))
            place(leg, ankle + moved, pole: pole, open: open, pitch: pitch, hold)
        }
        root.refresh()
        // The left hand comes down on the knee from above: the end of the mantle lies there.
        let down = smoothstep(u, 0.18, Self.kneels)
        lay(arms[0], on: legs[0], down, above: 0.1 * (1 - down) + 0.022 * (1 - open))
        // The fingers of the right hand find the ground and bear him until he sits. Then the hand goes to its knee.
        lean(arms[1], away: moved, floor, smoothstep(u, 0.44, 0.64) * (1 - smoothstep(u, 0.9, 0.99)))
        lay(arms[1], on: legs[1], smoothstep(u, 0.87, 1))
        root.refresh()
    }

    /// A way through places at given times, without a halt at any of them and without swinging out over them.
    static func course(_ t: Double, _ keys: [(at: Double, place: Triple)]) -> Triple {
        guard let k = keys.indices.dropLast().last(where: { keys[$0].at <= t }) else { return keys[0].place }
        guard t < keys[keys.count - 1].at else { return keys[keys.count - 1].place }
        func along(_ of: (Triple) -> Double) -> Double {
            func rise(_ i: Int) -> Double { (of(keys[i + 1].place) - of(keys[i].place)) / (keys[i + 1].at - keys[i].at) }
            func slope(_ i: Int) -> Double {
                guard i > 0, i < keys.count - 1 else { return 0 }
                let a = rise(i - 1), b = rise(i)
                return a * b <= 0 ? 0 : 2 * a * b / (a + b)
            }
            let h = keys[k + 1].at - keys[k].at, s = (t - keys[k].at) / h, p = of(keys[k].place), q = of(keys[k + 1].place), ss = s * s, sss = ss * s
            return p * (2 * sss - 3 * ss + 1) + slope(k) * h * (sss - 2 * ss + s) + q * (3 * ss - 2 * sss) + slope(k + 1) * h * (sss - ss)
        }
        return Triple(along(\.x), along(\.y), along(\.z))
    }

    /// The ankle at a place in the frame of `root`, and the knee on the side of `pole`: forward while he comes down, then out to its side.
    private func place(_ leg: Leg, _ ankle: Triple, pole: Triple, open: Double, pitch: Double, _ w: Double) {
        let away = root.world.inverse, start = away.point(leg.thigh.joint.livePosition), way = ankle - start, axis = way.unit
        let d = clamp(way.length, abs(leg.upper - leg.lower) + 0.01, leg.upper + leg.lower - 0.002)
        let knee = bentJoint(start, along: axis, d, leg.upper, leg.lower, pole: pole)
        let a = (knee - start).unit, b = (start + axis * d - knee).unit
        let raised = Rotation3(from: leg.upperAxis, to: a), shin = Rotation3(from: raised.turning(leg.lowerAxis), to: b) * raised
        // On its outer edge the foot lies along the ground under the other knee.
        let flat = Rotation3(yaw: leg.side * 0.95) * Rotation3.aroundZ(leg.side * 0.9) * Rotation3.aroundX(-0.25)
        let one = raised * leg.thigh.rest, two = shin * leg.calf.rest, three = Rotation3.aroundX(pitch).slerp(to: flat, open) * leg.foot.rest
        leg.thigh.joint.blend((away.turn * leg.thigh.joint.parent!.liveTurn).inverse * one, w)
        leg.calf.joint.blend(one.inverse * two, w)
        leg.foot.joint.blend(two.inverse * three, w)
        leg.toe.joint.blend(leg.foot.rest.inverse * leg.toe.rest, w)
    }

    /// The hand beside his hips, as far down as a long back lets it: with straight fingers on their tips, the flatter the lower he is.
    private func lean(_ s: Side, away moved: Triple, _ floor: Double, _ w: Double) {
        guard w > 0 else { return }
        let start = root.world.inverse.point(s.arm.upper.joint.livePosition), at = Triple(s.arm.side * 0.39, 0, 0.13) + moved
        let reach = s.arm.upperLength + s.arm.lowerLength - 0.012, down = start.y - max(0, reach * reach - pow(at.x - start.x, 2) - pow(at.z - start.z, 2)).squareRoot()
        let a = asin(clamp((down - moved.y - floor - 0.03) / 0.17, 0, 0.976)), f = Triple(0.16, -sin(a), -cos(a)).unit, palm = Triple(0, -cos(a), sin(a)), out = palm.across(f).unit * -1, over = f.cross(out).unit
        let wrist = Triple(at.x, moved.y + floor + 0.03 + 0.17 * sin(a), at.z)
        s.arm.place(wrist, grip: Rotation3(right: over, up: f, back: out) * s.palm, pole: Triple(s.arm.side * 0.5, 0.1, 1), slack: (0.01, 0.004), .init(upper: 0.42, lower: 0.76, haste: 0.2), w, in: root)
        for link in s.links { link.joint.blend(link.turn, w) }
        root.refresh()
    }

    /// The palm comes to rest on the thigh, just above the knee.
    private func lay(_ s: Side, on leg: Leg, _ w: Double, above: Double = 0) {
        guard w > 0 else { return }
        root.refresh()
        let away = root.world.inverse, k = s.arm.side
        let hip = away.point(leg.thigh.joint.livePosition), knee = away.point(leg.calf.joint.livePosition), along = (knee - hip).unit
        let palm = Triple(k * -0.1, -1, 0.05).unit, out = palm * -1, f = (along + Triple(-k * 0.35, 0, -0.3)).across(out).unit, over = f.cross(out).unit
        let grip = Rotation3(right: over, up: f, back: out) * s.palm, wrist = hip.mixed(with: knee, 0.86) + Triple(0, 0.135 + above, 0) - f * 0.07
        s.arm.place(wrist, grip: grip, pole: Triple(k * 0.9, -0.5, 0.5), slack: (0.01, 0.004), .init(upper: 0.42, lower: 0.76, haste: 0.2), w, in: root)
        for link in s.links { link.joint.blend(link.turn, w) }
    }
}

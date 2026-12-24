// How one of the four waits: the arms hang beside the robe with loose fingers, and now and then a hand goes to the belt, takes the other wrist
// or lies on the breast, and the gaze wanders. Each has habits and a time of his own. Jesus has his own bearing and none of this.
import Foundation

final class RestingPose {
    enum Habit: Equatable { case hanging, belt(Double), clasped, breast }
    /// What one hand does: places from the figure as it stands, directions in its frame.
    private struct Hold {
        /// `low` is how much it goes with the hips instead of the ribs.
        var wrist: Triple, fingers: Triple, palm: Triple, pole: Triple, low: Double, grip: Int
    }
    private struct Arm {
        let arm: StandingArm, fingers: [Joint]
        /// Undoes the open palm, and the turns of the fingers when loose, hooked and flat.
        let palm: Rotation3, shapes: [[Rotation3]]
        var from: Hold, to: Hold
    }

    private let root: Joint, hips, chest, neck, head: StandingJoint
    private var arms: [Arm] = []
    private var kept: KeptTurns, isOn = false
    private let habits: [Habit]
    private(set) var habit = Habit.hanging, weight = 0.0
    private var random: SeededRandom, passing = 1.0, next: Double
    private var gaze = (yaw: 0.0, pitch: 0.0), goal = (yaw: 0.0, pitch: 0.0), glance: Double
    private let belt: Double, skin: [Triple]

    /// On the standing figure. `skin` is what neither arm nor hand moves.
    init?(_ rig: Rig, skin: [Triple], _ manner: Manner) {
        let figure = StandingFigure(rig)
        guard let hips = figure["Hips"], let waist = figure["Spine"], let chest = figure["Spine2"], let neck = figure["Neck"], let head = figure["Head"],
              let left = StandingArm(figure, side: -1), let right = StandingArm(figure, side: 1), !skin.isEmpty else { return nil }
        root = rig.root
        (self.hips, self.chest, self.neck, self.head, self.skin) = (hips, chest, neck, head, skin)
        belt = waist.point.y + 0.03
        switch manner {
        case .heavy: habits = [.belt(1), .hanging, .clasped, .hanging]
        case .hurried: habits = [.hanging, .belt(-1), .hanging, .clasped]
        case .cheerful: habits = [.breast, .hanging, .clasped, .hanging]
        default: habits = [.clasped, .hanging, .belt(-1), .hanging]
        }
        random = SeededRandom(UInt32(Manner.allCases.firstIndex(of: manner)!) &* 977 &+ 5)
        next = 0.8 + 2.4 * random.next()
        glance = 1 + 3 * random.next()
        kept = KeptTurns([neck.joint, head.joint] + left.joints.dropFirst() + right.joints.dropFirst())
        for arm in [left, right] {
            let open: [([Double], [(curl: Double, spread: Double)])] = [([0.24, 0.62, 0.95], [(0.16, 0.5), (0.3, 0.3), (0.42, 0.2)]),
                                                                       ([0.5, 1.5, 2.4], [(0.2, 0.7), (0.3, 0.5), (0.4, 0.4)]), ([0.12, 0.3, 0.5], [(0.1, 0.6), (0.2, 0.45), (0.25, 0.4)])]
            let made = open.map { arm.opened(curl: $0.0, spread: 0.05, thumb: $0.1) }
            let hold = hanging(arm)
            arms.append(Arm(arm: arm, fingers: made[0].links.map(\.joint), palm: made[0].palm, shapes: made.map { $0.links.map(\.turn) }, from: hold, to: hold))
        }
    }

    /// How far the robe stands out before him there, and beside him.
    private func front(_ y: Double, _ x: ClosedRange<Double>) -> Double { skin.reduce(-0.10) { abs($1.y - y) < 0.035 && x.contains($1.x) ? min($0, $1.z) : $0 } }
    private func flank(_ y: Double, _ side: Double) -> Double { skin.reduce(0.12) { abs($1.y - y) < 0.04 && abs($1.z) < 0.10 ? max($0, $1.x * side) : $0 } }

    /// The upper arm nearly straight down, the elbow a little bent, the hand beside the thigh with the thumb ahead.
    private func hanging(_ arm: StandingArm) -> Hold {
        let s = arm.side, out = 7.0.radians, elbow = arm.upper.point + Triple(s * sin(out), -cos(out), 0.03).unit * arm.upperLength
        var wrist = elbow + Triple(0, -cos(17.0.radians), -sin(17.0.radians)) * arm.lowerLength
        // Beside the robe and not in it.
        wrist.x = s * max(wrist.x * s, flank(wrist.y - 0.05, s) + 0.042)
        return Hold(wrist: wrist, fingers: Triple(-0.06 * s, -0.96, -0.26), palm: Triple(-s, 0, 0.30), pole: Triple(0.55 * s, 0, 1), low: 0, grip: 0)
    }
    private func holds(_ habit: Habit, _ arm: StandingArm) -> Hold {
        let s = arm.side
        switch habit {
        case .hanging: return hanging(arm)
        case .belt(let side):
            guard side == s else { return hanging(arm) }
            let x = 0.155, z = front(belt, (s > 0 ? 0.05 : -0.2)...(s > 0 ? 0.2 : -0.05))
            return Hold(wrist: Triple(s * (x + 0.035), belt + 0.035, z + 0.012), fingers: Triple(-0.72 * s, -0.62, -0.18), palm: Triple(-0.25 * s, -0.1, 1), pole: Triple(s, -0.25, 0.75), low: 1, grip: 1)
        case .clasped:
            let z = front(belt - 0.07, -0.14...0.14)
            return s < 0 ? Hold(wrist: Triple(-0.070, belt - 0.045, z - 0.030), fingers: Triple(0.80, -0.60, -0.02), palm: Triple(0.05, 0, 1), pole: Triple(-1, -0.2, 0.7), low: 1, grip: 1)
                         : Hold(wrist: Triple(0.062, belt - 0.035, z - 0.062), fingers: Triple(-0.90, -0.42, 0.10), palm: Triple(0.10, -0.15, 1), pole: Triple(1, -0.2, 0.7), low: 1, grip: 0)
        case .breast:
            guard s > 0 else { return hanging(arm) }
            let y = chest.point.y - 0.045
            return Hold(wrist: Triple(0.105, y - 0.02, front(y, -0.12...0.12) - 0.026), fingers: Triple(-0.86, 0.48, 0.10), palm: Triple(-0.05, -0.08, 1), pole: Triple(1, -0.74, 0.22), low: 0, grip: 2)
        }
    }

    func restore() { kept.giveBack(&isOn) }

    /// `allowed` while he only stands there and nothing else has his hands, `free` how much no walk moves him.
    func apply(_ dt: Double, allowed: Bool, free: Double) {
        weight.approach(allowed ? 1 : 0, allowed ? 2.6 : 9, dt)
        if !allowed, weight < 0.02 { settle() }
        guard weight * free > 0.002 else { return }
        live(dt)
        kept.keep()
        isOn = true
        root.refresh()
        let w = weight * free, k = ease(passing), away = root.world.inverse
        for (part, share) in [(neck, 0.42), (head, 0.58)] { part.joint.bend(pitch: gaze.pitch * share * w, yaw: gaze.yaw * share * w, in: root) }
        // Where what stood still then has come to since.
        func moved(_ j: StandingJoint) -> Placement {
            let turn = away.turn * j.joint.world.turn * j.rest.inverse
            return Placement(position: away.point(j.joint.world.position) - turn.turning(j.point), turn: turn)
        }
        let low = moved(hips), high = moved(chest)
        for a in arms {
            var end = a.from.wrist.mixed(with: a.to.wrist, k)
            let share = mix(a.from.low, a.to.low, k), s = a.arm.side, far = a.from.wrist.distance(to: a.to.wrist)
            // On its way the hand goes round the robe.
            let arch = sin(.pi * k) * min(0.09, far * 0.35)
            end.x += s * arch
            end.z -= arch
            let turn = high.turn.slerp(to: low.turn, share)
            func way(_ of: KeyPath<Hold, Triple>) -> Triple { turn.turning(a.from[keyPath: of].unit.mixed(with: a.to[keyPath: of].unit, k)).unit }
            let up = way(\.fingers), across = way(\.palm).cross(up).unit
            let grip = Rotation3(right: across, up: up, back: across.cross(up)) * a.palm
            a.arm.place(high.point(end).mixed(with: low.point(end), share), grip: grip, pole: way(\.pole), slack: (0.002, 0.004), .init(upper: 0.12, lower: 0.62, haste: 0), w, in: root)
            for (i, j) in a.fingers.enumerated() { j.blend(a.shapes[a.from.grip][i].slerp(to: a.shapes[a.to.grip][i], k), w) }
        }
        root.refresh()
    }

    /// Time goes on: another habit, another look.
    private func live(_ dt: Double) {
        passing = min(1, passing + dt / 1.25)
        next -= dt
        if next <= 0, passing >= 1 {
            let others = habits.filter { $0 != habit }
            habit = others[min(others.count - 1, Int(random.next() * Double(others.count)))]
            for i in arms.indices { (arms[i].from, arms[i].to) = (arms[i].to, holds(habit, arms[i].arm)) }
            passing = 0
            next = 7 + 9 * random.next()
        }
        glance -= dt
        if glance <= 0 {
            // Mostly to him, now and then over the land.
            goal = random.next() < 0.55 ? (0, 0) : ((random.next() < 0.5 ? -1 : 1) * (14 + 20 * random.next()).radians, (-3 + 7 * random.next()).radians)
            glance = goal == (0, 0) ? 3 + 5 * random.next() : 1.6 + 2.6 * random.next()
        }
        gaze.yaw.approach(goal.yaw, 3.4, dt)
        gaze.pitch.approach(goal.pitch, 3.4, dt)
    }
    /// Unseen, the hands go back to where they begin.
    private func settle() {
        guard habit != .hanging else { return }
        habit = .hanging
        for i in arms.indices { arms[i].to = hanging(arms[i].arm); arms[i].from = arms[i].to }
        (passing, next, gaze, goal) = (1, 1 + 3 * random.next(), (0, 0), (0, 0))
    }
}

extension SkinnedModel {
    /// The skin and the cloth that neither arm nor hand moves, in the frame of the root of `rig` as it was last refreshed.
    func trunk(_ rig: Rig) -> [Triple] {
        let moves = joints.map { let n = rig.joints[$0].name; return n.contains("Arm") || n.contains("Hand") }, away = rig.root.world.inverse
        return vertices.compactMap { v in
            var sum = Triple(), whole = 0.0
            for k in 0..<4 {
                let w = Double([v.weights.x, v.weights.y, v.weights.z, v.weights.w][k]), j = Int(v.joints[k])
                guard w > 0 else { continue }
                if moves[j], w > 0.05 { return nil }
                let p = inverseBind[j].point(Float3(v.px, v.py, v.pz))
                sum += rig.joints[joints[j]].world.point(Triple(Double(p.x), Double(p.y), Double(p.z))) * w
                whole += w
            }
            return whole > 0 ? away.point(sum * (1 / whole)) : nil
        }
    }
}

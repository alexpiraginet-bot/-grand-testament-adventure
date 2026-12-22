// The bones of the private hero for what his walk does not show: his hand on the neck of the donkey and his body on its back.
// Port of the bones in src/pat-pose.ts and src/rider-pose.ts. `SkinnedModel` keeps his walk and his vertices.
import Foundation

/// He on the donkey, or on the way there.
struct RiderPose {
    let frame: RiderFrame, seat: RidingSeat
    /// Share of the way into the saddle.
    let mount: Double
    let isClimbing: Bool
    /// 0 sits still, 1 moves with the steps.
    let riding: Double
    /// How he leans into the turn; it follows the reins with a delay.
    let steer: Double

    init(_ frame: RiderFrame, _ seat: RidingSeat, mount: Double, isClimbing: Bool, after last: RiderPose? = nil, _ dt: Double = 0) {
        let s = seat.stride
        (self.frame, self.seat, self.mount, self.isClimbing) = (frame, seat, mount, isClimbing)
        riding = isClimbing ? 0 : max(clamp(s.trot), smoothstep(abs(s.speed), 0.04, 0.95))
        let command = min(1.7, max(-1.7, s.turn)) * riding
        steer = isClimbing ? 0 : last.map { damped($0.steer, command, 11, dt) } ?? command
    }
}

public final class HeroRig {
    /// Takes the place of what the renderer draws from `SkinnedModel`, with the same vertices.
    public struct Figure {
        public let place: Mat4
        public let joints: [Mat4]
        /// The vertices of `HeroTunic` that rest on the saddle.
        public internal(set) var tunic: [HeroTunic.Fold] = []
    }
    struct Body { var at: Frame3, bones: [Frame3] }

    private struct Limb {
        let a, b, end: Int
        let first, second: Double3
        let upper, lower: Double
    }
    private struct Arm {
        let side: Double, shoulder: Int, limb: Limb
        /// The open hand on a coat and the closed hand around the rope: turns of the palm and of its fingers.
        let palm, grip: Rotation3, wrist: Double3
        let open, close: [(bone: Int, turn: Rotation3)]
    }
    private struct Leg { let side: Double, limb: Limb, toe: Int }

    private let rig: AnimalRig, joints: [Int], inverseBind: [Mat4]
    let tunic: HeroTunic
    /// His standing pose, as seen from the parents and from himself.
    private let standing, neutral: [Frame3]
    private let hips: Int, trunk: [Int]
    private let arms: [Arm], legs: [Leg]

    /// Only the reviewed hero has these bones. `model` was read from the same file.
    public init(_ model: SkinnedModel, glb: Data) throws {
        let (g, file) = try FigureFile.open(glb)
        guard model.vertices.count == 13003, model.jointCount == 65, let source = g.animations.first(where: { $0.name?.lowercased() == "walk" }) else { throw ModelError.invalid("not the reviewed hero") }
        // The delivered hero looks to +z; here he looks to -z and stands on the ground.
        let parents = g.parents, turned = Frame3(at: Double3(0, Double(model.standingOffset), 0), turn: Rotation3(yaw: .pi))
        let rest = g.nodes.enumerated().map { i, node -> Frame3 in
            let t = node.translation ?? [0, 0, 0], r = node.rotation ?? [0, 0, 0, 1]
            let own = Frame3(at: Double3(t[0], t[1], t[2]), turn: Rotation3(x: r[0], y: r[1], z: r[2], w: r[3]).unit, size: node.scale?[0] ?? 1)
            return parents[i] < 0 ? turned * own : own
        }
        let walk = try g.clip(file, source), end = walk.duration
        // He stands in the mean of 24 moments of his walk.
        let idle = walk.tracks.map { track -> AnimalRig.Track in
            var mean = track.at(0)
            for i in 1..<24 { mean = AnimalRig.Track.mixed(mean, track.at(end * Double(i) / 24), 1 / Double(i + 1), turns: track.turns) }
            return AnimalRig.Track(bone: track.bone, turns: track.turns, times: [0], values: [mean])
        }
        let names = g.nodes.map { ($0.name ?? "").replacingOccurrences(of: "mixamorig:", with: "") }
        let rig = AnimalRig(names: names, parents: parents, rest: rest, walk: walk, idle: AnimalRig.Clip(duration: 1, tracks: idle))
        let standing = rig.pose(walking: 0, 0, idle: 0), neutral = rest.indices.map { rig.frame($0, standing) }
        guard let trunk = rig.bones(["Spine", "Spine1", "Spine2", "Neck", "Head"]), let hips = rig.bone("Hips") else { throw ModelError.invalid("bones of the hero") }

        func limb(_ names: [String]) throws -> Limb {
            guard let b = rig.bones(names), parents[b[1]] == b[0], parents[b[2]] == b[1] else { throw ModelError.invalid("bones of the hero") }
            let first = neutral[b[1]].at - neutral[b[0]].at, second = neutral[b[2]].at - neutral[b[1]].at
            return Limb(a: b[0], b: b[1], end: b[2], first: first.unit, second: second.unit, upper: first.length, lower: second.length)
        }
        arms = try [-1.0, 1.0].map { side in
            let key = side > 0 ? "Right" : "Left", chains = ["Index", "Middle", "Ring", "Pinky", "Thumb"].map { f in (1...4).map { key + "Hand" + f + String($0) } }
            let fingers = chains.compactMap(rig.bones), limb = try limb(["Arm", "ForeArm", "Hand"].map { key + $0 })
            guard fingers.count == 5, let shoulder = rig.bone(key + "Shoulder") else { throw ModelError.invalid("hands of the hero") }
            return HeroRig.arm(side, shoulder, limb, fingers, neutral)
        }
        legs = try [-1.0, 1.0].map { side in
            let key = side > 0 ? "Right" : "Left"
            guard let toe = rig.bone(key + "ToeBase") else { throw ModelError.invalid("feet of the hero") }
            return Leg(side: side, limb: try limb(["UpLeg", "Leg", "Foot"].map { key + $0 }), toe: toe)
        }
        (self.rig, self.standing, self.neutral, self.trunk, self.hips) = (rig, standing, neutral, trunk, hips)
        joints = g.skins[0].joints
        inverseBind = try g.inverseBinds(file)
        tunic = HeroTunic(model.vertices, joints: joints.map { names[$0] })
    }

    private static func arm(_ side: Double, _ shoulder: Int, _ limb: Limb, _ fingers: [[Int]], _ neutral: [Frame3]) -> Arm {
        let hand = neutral[limb.end], root = fingers.map { neutral[$0[0]].at }
        let middle = (root[0] + root[1] + root[2] + root[3]) * 0.25 - hand.at, width = root[3] - root[0] + root[2] - root[1]

        let along = middle.unit, away = along.cross(width.unit * side).unit, span = away.cross(along)
        var open: [(bone: Int, turn: Rotation3)] = []
        for (digit, row) in fingers.enumerated() {
            let isThumb = digit == 4, curl = isThumb ? [-0.47, -0.19, 0.07] : [0.035, 0.135, 0.26], wide = isThumb ? [-0.58, -0.23, 0.01] : [Double](repeating: (Double(digit) - 1.5) * 0.070, count: 3)
            var change = Rotation3(), parent = hand.turn
            for i in 0..<3 {
                let axis = change.turned((neutral[row[i + 1]].at - neutral[row[i]].at).unit)
                let goal = (along + away * curl[i] + span * (wide[i] * side)).unit
                change = Rotation3(from: axis, to: goal) * change
                let end = change * neutral[row[i]].turn
                open.append((row[i], (parent.inverse * end).unit))
                parent = end
            }
        }

        // A rope of 28 mm runs across the hand. Every finger bends around it in turn.
        let across = (width * side).unit, up = (-middle).cross(across).unit, back = across.cross(up)
        let change = Rotation3.aroundX(-0.32) * Rotation3(axes: across, up, back).inverse, wrist = Double3(0, 0.034, -0.008) - change.turned(middle)
        var close: [(bone: Int, turn: Rotation3)] = []
        for (digit, row) in fingers.enumerated() {
            var swing = change, parent = change * hand.turn, at = change.turned(neutral[row[0]].at - hand.at) + wrist
            let lateral = at.x
            for i in 0..<3 {
                let bone = swing.turned(neutral[row[i + 1]].at - neutral[row[i]].at)
                let goal = digit == 4 ? Double3(-side * [0.028, 0.042, 0.049][i], [0.022, -0.010, -0.029][i], [0.048, 0.028, 0.007][i])
                    : Double3(lateral, [0.006, -0.022, -0.030][i], [-0.033, -0.022, 0.007][i])
                let way = (goal - at).unit
                at += way * bone.length
                swing = (Rotation3(from: bone.unit, to: way) * swing).unit
                let end = swing * neutral[row[i]].turn
                close.append((row[i], (parent.inverse * end).unit))
                parent = end
            }
        }
        return Arm(side: side, shoulder: shoulder, limb: limb, palm: Rotation3(axes: span, along, -away).inverse, grip: change * hand.turn, wrist: wrist, open: open, close: close)
    }

    /// In the street, `walking` 0 stands and 1 walks: the same pose as that of `SkinnedModel`.
    func street(_ at: Frame3, walking: Double, _ time: Double) -> Body {
        Body(at: at, bones: rig.pose(walking: walking, time.truncatingRemainder(dividingBy: rig.walk.duration), idle: 0))
    }
    func figure(_ body: Body) -> Figure {
        Figure(place: body.at.matrix, joints: joints.indices.map { rig.frame(joints[$0], body.bones).matrix * inverseBind[$0] })
    }
    /// A bone in the world.
    func bone(_ name: String, _ body: Body) -> Double3? { rig.bone(name).map { body.at.point(rig.frame($0, body.bones).at) } }

    // MARK: Single bones, always in his own frame

    private func orient(_ i: Int, _ turn: Rotation3, _ b: inout [Frame3]) { b[i].turn = (rig.parentFrame(i, b).turn.inverse * turn).unit }
    private func pull(_ i: Int, to turn: Rotation3, _ share: Double, _ b: inout [Frame3]) { b[i].turn = b[i].turn.slerped(to: turn, share) }

    private func bend(_ i: Int, pitch: Double, yaw: Double, roll: Double, _ b: inout [Frame3]) {
        let parent = rig.parentFrame(i, b).turn, swing = Rotation3(yaw: yaw) * .aroundX(pitch) * .aroundZ(roll)
        b[i].turn = (parent.inverse * swing * parent * b[i].turn).unit
    }
    /// Away from his standing pose, whatever the parents do.
    private func swivel(_ i: Int, _ pitch: Double, _ yaw: Double, _ roll: Double, _ b: inout [Frame3]) {
        orient(i, .aroundZ(roll) * Rotation3(yaw: yaw) * .aroundX(pitch) * neutral[i].turn, &b)
    }

    /// Where the elbow or the knee goes when the end is at `goal`, and how far the end really reaches.
    private func joint(_ l: Limb, from start: Double3, to goal: Double3, pole: Double3, slack: (Double, Double)) -> (bend: Double3, end: Double3) {
        let way = goal - start, d = min(l.upper + l.lower - slack.1, max(abs(l.upper - l.lower) + slack.0, way.length)), dir = way.unit
        var side = pole - dir * pole.dot(dir)
        if side.dot(side) < 1e-8 { side = Double3(0, 0, -1) + dir * dir.z }
        if side.dot(side) < 1e-8 { side = Double3(1, 0, 0) - dir * dir.x }
        let along = (l.upper * l.upper - l.lower * l.lower + d * d) / (2 * d), out = max(0, l.upper * l.upper - along * along).squareRoot()
        return (start + dir * along + side.unit * out, start + dir * d)
    }

    // MARK: The hand on the neck

    func stroke(_ r: PatReach, _ body: inout Body) {
        func double(_ p: Point3) -> Double3 { Double3(p.x, p.y, p.z) }
        func turn(_ list: [Bend]) { for t in list { if let i = rig.bone(t.bone) { bend(i, pitch: t.pitch, yaw: t.yaw, roll: t.roll, &body.bones) } } }
        turn(r.body)
        turn(r.look(from: rig.frame(trunk[4], body.bones).at.point))
        turn(r.fold.map { [$0] } ?? [])

        let arm = arms[r.side > 0 ? 1 : 0], l = arm.limb, start = rig.frame(l.a, body.bones).at
        let place = joint(l, from: start, to: double(r.wrist), pole: double(r.elbow), slack: (0.003, 0.0015))
        let a = (place.bend - start).unit, b = (place.end - place.bend).unit
        let hand = Rotation3(axes: double(r.across), double(r.fingers), double(r.away)) * arm.palm
        // The hand turns the forearm around its length, and the forearm a part of the upper arm.
        let first = Rotation3(from: l.first, to: a), free = Rotation3(from: first.turned(l.second), to: b) * first, held = Rotation3(from: hand.turned(l.second), to: b) * hand
        let twist = held * free.inverse
        var angle = 2 * atan2(Double3(twist.x, twist.y, twist.z).dot(b), twist.w)
        if angle > .pi { angle -= 2 * .pi }
        if angle < -.pi { angle += 2 * .pi }
        let upper = Rotation3(around: a, angle * 0.44) * first * neutral[l.a].turn, lower = free.slerped(to: held, 0.79) * neutral[l.b].turn
        pull(l.a, to: rig.parentFrame(l.a, body.bones).turn.inverse * upper, r.arm * (1 + 0.26 * (1 - r.arm)), &body.bones)
        pull(l.b, to: upper.inverse * lower, r.arm, &body.bones)
        pull(l.end, to: lower.inverse * (hand * neutral[l.end].turn), r.arm, &body.bones)
        for f in arm.open { pull(f.bone, to: f.turn, r.opening, &body.bones) }
        if r.carry != 0 { bend(l.a, pitch: 0, yaw: 0, roll: r.carry, &body.bones) }
    }

    // MARK: On the donkey

    /// Takes him from his pose in the street to that of `pose`.
    func ride(_ pose: RiderPose, _ body: inout Body) {
        let f = pose.frame, seat = pose.seat, s = seat.stride, scale = seat.place.size, weight = f.blend
        guard weight > 0 else { return }
        let phase = s.phase * 2 * .pi, trot = clamp(s.trot), riding = pose.riding
        let lean = f.lean + riding * (0.045 * trot + 0.018 * cos(2 * phase - 0.65)), sway = riding * sin(phase - 0.46), turn = pose.steer
        let bank = f.roll + 0.021 * sway - 0.041 * turn * min(1, max(-1, s.speed)), lift = riding * (0.005 + 0.020 * trot) * (0.5 - 0.5 * cos(phase * 2 - 0.32))
        var at = Frame3(turn: seat.place.turn * Rotation3(yaw: f.yaw)), b = standing
        at.at = seat.place.point(f.pelvis) + at.turn.turned(Double3(0.006 * sway, lift, 0.004 * riding * sin(2 * phase)) - neutral[hips].at)
        func inside(_ p: Double3) -> Double3 { at.inside(seat.place.point(p)) }

        // A small donkey brings the rope nearer to his belly: the wrists roll forward around it.
        let angle = 0.06 + 0.38 * (1 - smoothstep(scale, 0.85, 0.995)), saddle = Rotation3(yaw: -f.yaw) * RiderFrame.saddle(seat.grip) * .aroundX(-angle)
        swivel(hips, -0.30 * lean, -0.009 * sway, 0.35 * bank, &b)
        swivel(trunk[0], -0.77 * lean, -0.020 * sway, 0.77 * bank, &b)
        swivel(trunk[1], -lean, -0.022 * sway, bank, &b)
        swivel(trunk[2], -0.92 * lean, 0.015 * sway, bank, &b)
        swivel(trunk[3], -0.28 * lean, -0.051 * turn, -0.19 * bank, &b)
        swivel(trunk[4], 0.014 - 0.09 * lean + 0.011 * riding * sin(2 * phase - 0.82), -0.12 * turn - 0.013 * sway, -0.35 * bank, &b)

        func aim(_ i: Int, _ axis: Double3, _ p: Double3, isForearm: Bool = false) {
            let way = (p - rig.frame(i, b).at).unit, front = Double3(0, 0, -1)
            // A forearm straight up is opposite to its rest: through the front it does not flip the sleeve.
            let turn = isForearm ? Rotation3(from: front, to: way) * Rotation3(from: axis, to: front) : Rotation3(from: axis, to: way)
            orient(i, turn * neutral[i].turn, &b)
        }
        func solve(_ l: Limb, _ goal: Double3, pole: Double3, isArm: Bool) {
            aim(l.a, l.first, joint(l, from: rig.frame(l.a, b).at, to: goal, pole: pole, slack: (0.001, 0.0003)).bend)
            aim(l.b, l.second, goal, isForearm: isArm)
        }
        for leg in legs {
            let side = leg.side, goal = side < 0 ? f.left : f.right, l = leg.limb, heel = goal.heel + side * 0.041 * sway
            // Without stirrups a loose heel follows every shift of his weight.
            solve(l, inside(goal.foot) + Double3(0.004 * sway, 0, side * 0.010 * sway), pole: inside(goal.knee) - rig.frame(l.a, b).at, isArm: false)
            swivel(l.end, -heel, side * -0.025, side * -0.025, &b)
            swivel(leg.toe, -heel * 0.7, side * -0.025, side * -0.025, &b)
        }
        let brace = pose.isClimbing ? smoothstep(pose.mount, 0.075, 0.23) * (1 - smoothstep(pose.mount, 0.70, 0.87)) : 0
        for arm in arms {
            let side = arm.side, goal = side < 0 ? f.left : f.right, l = arm.limb, grip = clamp(goal.grip), palm = min(1 - grip, max(0, goal.palm))
            swivel(arm.shoulder, -f.lean, side * 0.09, -side * 0.09, &b)
            let wrist = inside(goal.hand) + saddle.turned(arm.wrist) * grip + Double3(0, 0.052, 0.102) * palm
            solve(l, wrist, pole: Double3(side * (0.81 + 0.49 * grip), -0.70 + 0.64 * brace, 0.77 - 0.265 * grip - 0.91 * brace), isArm: true)
            var hand = saddle * arm.grip
            if palm > 0 { hand = hand.slerped(to: .aroundX(0.20) * Rotation3(axes: Double3(-side, 0, 0), Double3(0, 0, -1), Double3(0, -side, 0)), palm / (grip + palm)) }
            orient(l.end, neutral[l.end].turn.slerped(to: hand, grip + palm), &b)
            for c in arm.close { b[c.bone].turn = standing[c.bone].turn.slerped(to: c.turn, grip) }
        }
        func blend(_ new: Frame3, _ old: Frame3) -> Frame3 { weight < 1 ? Frame3(at: new.at.mixed(old.at, 1 - weight), turn: new.turn.slerped(to: old.turn, 1 - weight), size: new.size) : new }
        body = Body(at: blend(at, body.at), bones: b.indices.map { blend(b[$0], body.bones[$0]) })
    }
}

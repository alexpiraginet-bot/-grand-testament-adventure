// A living face: he blinks, looks at whoever speaks to him, his jaw and the corners of his mouth go with the words, his brows with their weight.
// Uses the joints `face_…` of the character workshop. Nothing here is random: the same seed blinks at the same moments.
import Foundation

public final class Face {
    /// How a face is while nothing moves it, from the pose of its file on. The sculptures stare: the upper lid leaves the iris bare, the inner ends of the brows are
    /// pressed down and the corners of the mouth hang.
    public struct Rest: Sendable, Equatable {
        /// Degrees that the upper lids come down, and how many more for each degree that he looks down.
        public var lids = 0.0, follow = 0.5
        /// Millimetres that the brows go up, degrees that their inner ends turn up, and millimetres that the corners of the mouth go up. The skin takes only a part of it.
        public var brows = 0.0, turn = 0.0, corners = 0.0
        /// Degrees that each eye stands farther out and that both look higher while he looks at nothing near: towards the horizon. With the whites
        /// bright outside and in the shade of the nose inside, straight eyes look crossed.
        public var wide = 0.0, high = 0.0
        public init(lids: Double = 0, follow: Double = 0.5, brows: Double = 0, turn: Double = 0, corners: Double = 0, wide: Double = 0, high: Double = 0) {
            (self.lids, self.follow, self.brows, self.turn, self.corners, self.wide, self.high) = (lids, follow, brows, turn, corners, wide, high)
        }
        /// The same on a body for the distance, whose eyes are painted on the skin: they are half closed already, and lower lids make them squint.
        var painted: Rest { Rest(brows: brows, turn: turn, corners: corners) }
        /// As it was sculpted.
        public static let sculpted = Rest()
        /// Jesus: calm, kind and awake.
        public static let calm = Rest(lids: 7, follow: 1, brows: 3.5, turn: 10, corners: 3, wide: 3, high: 2)
    }
    private struct Part { let joint: Joint, position: Triple, turn: Rotation3, axis: Triple, ahead: Triple, up: Triple, side: Double }
    private let jaw: Part?, lids: [Part], brows: [Part], corners: [Part], eyes: [Part]
    private let seed: Double, size: Double
    let rest: Rest
    private let head: (joint: Joint, position: Triple, turn: Rotation3), neck: Double
    /// How far the skin around the eyes stays behind the head, as the head sees it.
    private var lag = Rotation3()
    private var clock = 0.0, nextBlink: Double, blinks = 0, open = 0.0, lift = 0.0, spoken = 0.0, yaw = 0.0, pitch = 0.0, wide = 0.0

    /// Nil when the model has no face joints. `bind` is a rig of the same model that no clip has touched. `neck` is how much of the skin around the eyes goes with
    /// the neck (`SkinnedModel.neckAtEyes`).
    public init?(_ rig: Rig, bind: Rig, seed: Int = 0, rest: Rest = .sculpted, neck: Double = 0) {
        let eyelids = ["face_lid_L", "face_lid_R"].compactMap { bind[$0] }, above = ["face_brow_L", "face_brow_R"].compactMap { bind[$0] }
        guard let head = bind["Head"], let moving = rig["Head"], eyelids.count == 2, above.count == 2 else { return nil }
        bind.root.refresh()
        // The lids turn inside the head, the brows lie on it: from the middle of those to the middle of these is ahead. One side alone points five degrees past.
        let ahead = (above[0].world.position + above[1].world.position - eyelids[0].world.position - eyelids[1].world.position).across(.up).unit, right = Triple.up.cross(ahead).unit
        func part(_ name: String, _ side: Double) -> Part? {
            guard let joint = rig[name], let still = bind[name], let parent = still.parent else { return nil }
            let back = parent.world.turn.inverse
            return Part(joint: joint, position: still.position, turn: still.turn, axis: back.turning(right).unit, ahead: back.turning(ahead).unit, up: back.turning(.up).unit, side: side)
        }
        jaw = part("face_jaw", 0)
        lids = [part("face_lid_L", 1), part("face_lid_R", -1)].compactMap { $0 }
        brows = [part("face_brow_L", 1), part("face_brow_R", -1)].compactMap { $0 }
        corners = [part("face_mouth_L", 1), part("face_mouth_R", -1)].compactMap { $0 }
        // Only the near model has eyeballs of its own.
        eyes = [part("face_eye_L", 1), part("face_eye_R", -1)].compactMap { $0 }
        size = 1 / max(1e-6, head.world.scale)
        self.seed = Double(seed)
        self.rest = rest
        self.head = (moving, head.position, head.turn)
        self.neck = neck
        nextBlink = 0
        nextBlink = pause(0)
    }

    /// How loud a speaking man is at `t`: syllables, four or so a second, in phrases with a breath between them.
    static func murmur(_ t: Double) -> Double {
        let phrase = smoothstep(sin(t * 1.9) + 0.45 * sin(t * 0.83 + 1), -0.75, -0.35)
        return phrase * (0.28 + 0.72 * abs(sin(t * 12.6 + 1.3 * sin(t * 3.1)))) * (0.72 + 0.28 * sin(t * 2.3))
    }

    /// Seconds from one blink to the next, 2.4 to 5.6. Now and then two come together.
    private func pause(_ n: Int) -> Double {
        let q = sin((Double(n) + seed * 7.31) * 12.9898 + 4.1414) * 43758.5453, r = q - q.rounded(.down)
        return r > 0.88 ? 0.28 : 2.4 + 3.6 * r
    }
    /// Degrees from the pose of the file to where a blink ends.
    static let closed = 33.0
    /// How far the lids are closed, `t` seconds after a blink began: down in 70 ms, up in 150.
    static func lid(_ t: Double) -> Double { t < 0 || t > 0.24 ? 0 : t < 0.07 ? smoothstep(t, 0, 0.07) : 1 - smoothstep(t, 0.09, 0.24) }

    /// `speech` 0…1 is how loud he is just now. `closed` keeps the eyes shut, as in a prayer. `gaze` is a place in the world that
    /// he looks at; without one the eyes look ahead. After the layers of the body, with the rig refreshed.
    public func update(_ dt: Double, speech: Double, closed: Double = 0, gaze: Point3? = nil) {
        let step = dt.isFinite ? min(max(0, dt), 0.25) : 0, loud = speech.isFinite ? clamp(speech) : 0
        clock += step
        if clock > nextBlink + 0.24 {
            blinks += 1
            nextBlink += pause(blinks)
            if nextBlink < clock { nextBlink = clock }
        }
        open.approach(loud, 24, step)
        lift.approach(loud > 0.62 ? 1 : 0, 5, step)
        spoken.approach(loud > 0.04 ? 1 : 0, 3, step)
        let shut = max(Self.lid(clock - nextBlink), clamp(closed)), sway = 0.5 + 0.5 * sin(clock * 1.7 + seed)
        lag = Rotation3().slerp(to: (head.joint.turn.inverse * head.turn).normalized, neck)
        look(at: gaze, step)
        // About 7° when he speaks up; the beard hides more.
        if let jaw { jaw.joint.turn = (Rotation3(axis: jaw.axis, open * 7.0.radians) * jaw.turn).normalized }
        // From the rest to closed. The lids go up a little when he looks up, and down with the eyes when he looks down.
        let lid = rest.lids + open * 1.5 - (pitch < 0 ? rest.follow : 0.5) * pitch
        for l in lids { l.joint.turn = (Rotation3(axis: l.axis, mix(lid, Self.closed, shut).radians) * l.turn).normalized }
        for e in eyes {
            // Where the ball would be if the head had not turned on the neck: the skin around it stays behind by a part of that way.
            let unmoved = head.joint.turn.inverse.turning(head.position + head.turn.turning(e.position) - head.joint.position)
            e.joint.position = e.position.mixed(with: unmoved, neck)
            let turn = Rotation3(axis: e.up, (yaw + e.side * wide).radians) * Rotation3(axis: e.axis, -pitch.radians)
            e.joint.turn = (lag * turn * e.turn).normalized
        }
        for b in brows {
            b.joint.position = b.position + b.up * ((rest.brows * 0.001 + lift * (0.0011 + 0.0007 * sway) - shut * 0.0006) * size)
            b.joint.turn = (Rotation3(axis: b.ahead, (-b.side * rest.turn).radians) * b.turn).normalized
        }
        for c in corners { c.joint.position = c.position + (c.up * (rest.corners * 0.001 + spoken * 0.0004 - open * 0.0010) - c.ahead * (open * 0.0008)) * size }
    }

    /// Degrees to his left and up. Eyes go 24° to the side and 14° up or down; the head has to do the rest. Between two words
    /// they never stand quite still.
    private func look(at gaze: Point3?, _ step: Double) {
        guard let eye = eyes.first, let head = eye.joint.parent else { return }
        var left = 0.0, high = rest.high, apart = rest.wide
        if let gaze, eyes.count == 2 {
            let middle = (eyes[0].joint.world.position + eyes[1].joint.world.position) * 0.5
            let way = lag.inverse.turning(head.world.turn.inverse.turning(Triple(gaze) - middle))
            let ahead = way.dot(eye.ahead), side = way.dot(eye.axis), up = way.dot(eye.up)
            // What is behind him he does not follow with his eyes.
            if way.length > 0.05, ahead > 0 {
                apart = 0
                left = min(24, max(-24, atan2(side, ahead) * 180 / .pi))
                high = min(14, max(-14, atan2(up, (ahead * ahead + side * side).squareRoot()) * 180 / .pi))
            }
        }
        let beat = (clock * 0.8 + seed * 0.37).rounded(.down)
        left += 1.3 * sin(beat * 12.9898 + seed)
        high += 0.7 * sin(beat * 78.233 + seed * 3)
        yaw.approach(left, 26, step)
        pitch.approach(high, 26, step)
        wide.approach(apart, 26, step)
    }
}

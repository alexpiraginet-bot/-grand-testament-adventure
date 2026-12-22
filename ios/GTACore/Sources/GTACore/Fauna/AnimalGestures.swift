// How a hen pecks and a donkey drinks, looks at him and accepts his hand: port of src/fauna-gestures.ts and src/donkey-nuzzle.ts.
import Foundation

private let right = Double3(1, 0, 0), up = Double3(0, 1, 0), back = Double3(0, 0, 1)

/// Rises to 1 at `peak` and falls again.
private func pulse(_ u: Double, _ peak: Double, _ rise: Double, _ fall: Double) -> Double {
    u < peak ? ease(1 + (u - peak) / rise) : ease(1 - (u - peak) / fall)
}

/// Additions to the clips of one animal. It remembers how attentive the animal is and where it looks.
struct AnimalGesture {
    private let isHen: Bool, bones: [Int]
    private var attention = 0.0, gaze = 0.0

    init?(_ kind: AnimalKind, _ rig: AnimalRig) {
        isHen = kind == .chicken
        let names = isHen ? ["tripo::Root", "bone_1", "bone_6", "bone_3", "bone_4", "tripo::Head_0", "bone_13", "bone_14"] : ["tripo::Head_0", "tripo::Head_1", "tripo::Head_2"]
        guard let found = rig.bones(names) else { return nil }
        bones = found
    }

    /// The hen's root sits below its hip, so the breast turns around the hip and the legs keep the contacts of the walk.
    private func bow(_ weight: Double, _ rig: AnimalRig, _ pose: inout [Frame3]) {
        let body = bones[0], pitch = -0.82 * weight, before = pose[body], pivot = Double3(0, 0.188, -0.004)
        var p = pivot + Rotation3.aroundX(pitch).turned(rig.frame(body, pose).at - pivot)
        p.y -= 0.023 * weight
        p.z += 0.065 * weight * (1 - weight)
        pose[body].at = rig.parentFrame(body, pose).inside(p)
        rig.turn(body, right, pitch, &pose)
        let change = pose[body].inverse * before
        for leg in bones[1...2] { pose[leg] = change * pose[leg] }
        rig.turn(bones[3], right, -1.02 * weight, &pose)
        rig.turn(bones[4], right, -0.29 * weight, &pose)
        rig.turn(bones[5], right, 0.82 * weight, &pose)
        rig.turn(bones[6], back, -0.11 * weight, &pose)
        rig.turn(bones[7], back, 0.11 * weight, &pose)
    }

    mutating func apply(_ a: Animal, near p: Vec2, _ dt: Double, _ rig: AnimalRig, _ pose: inout [Frame3]) {
        let cue = a.cue, u = cue?.elapsed ?? 0, clock = a.time + Double(a.seed % 140) / 17, isAttentive = cue?.isAttentive == true
        let look = isAttentive ? turnBetween(a.heading, GTACore.heading(from: a.pos, to: cue?.offeredFrom ?? p)) : 0
        attention = damped(attention, isAttentive ? 1 : 0, 7, dt)
        gaze = damped(gaze, clamp(-look, -0.33, 0.33), 9, dt)
        let calm = cue?.response == .calm ? sin(u * 5.7) * pulse(u, 1, 1, 1) : 0
        if isHen {
            var peck = 0.0
            if cue?.response == .grain { peck = max(pulse(u, 1.22, 0.30, 0.22), pulse(u, 1.74, 0.28, 0.22), pulse(u, 2.27, 0.29, 0.27)) }
            else if !a.isMoving && !isAttentive { peck = 0.57 * pulse(clock.truncatingRemainder(dividingBy: 5), 2.5, 0.46, 0.38) }
            if peck > 0.0001 { bow(peck, rig, &pose) }
            let tilt: Double = attention * 0.09 + sin(clock * 2.6) * 0.035 + calm * 0.15
            rig.turn(bones[3], right, tilt * (1 - peck), &pose)
            rig.turn(bones[4], up, (gaze + sin(clock * 1.9) * 0.078) * (1 - peck), &pose)
            rig.turn(bones[5], back, cos(clock * 2.1) * 0.065 * (1 - peck), &pose)
        } else {
            let drinking = cue?.response == .water ? ease((u - 0.45) / 0.65) * ease((3.12 - u) / 0.64) : 0, sway = sin(clock * 2.2) * 0.012
            let lift: Double = (0.08 * attention + 0.105 * calm + sway) * (1 - drinking)
            rig.turn(bones[0], up, (gaze * 0.62 + sway) * (1 - drinking), &pose)
            rig.turn(bones[0], right, -0.78 * drinking + lift, &pose)
            rig.turn(bones[1], right, drinking * (0.39 + 0.039 * sin(u * 11)) - 0.085 * calm, &pose)
            rig.turn(bones[1], up, 0.34 * gaze * (1 - drinking), &pose)
            rig.turn(bones[2], back, sin(clock * 1.14) * 0.03, &pose)
        }
    }
}

// MARK: What he offers

/// Grain on the ground or the bowl, in the frame of the animal. The shapes "Bicho / Trigo", "Bicho / Vasilha" and
/// "Bicho / Água" come from `ios/tools/cenario/animais.mjs`.
public struct AnimalFood: Equatable, Sendable {
    public var grains: [Grain] = []
    public var bowl: Bowl?
    public struct Grain: Equatable, Sendable { public let place: Mat4; /// Grey that multiplies the colour of the wheat.
        public let tone: Float }
    /// The water is a disc at this height above the foot of the bowl.
    public struct Bowl: Equatable, Sendable { public let at: Float3; public let water: Float }

    init?(_ a: Animal) {
        guard let cue = a.cue, let from = cue.offeredFrom, cue.elapsed >= 0 else { return nil }
        let u = cue.elapsed, hand = max(0.25, min(1.65, distance(a.pos, from) - 0.38) / a.scale)
        if a.kind == .chicken {
            let picked = Int(clamp(1 + (u - 1.22) / 0.525, 0, 3))
            for i in (5 * picked)..<max(15, 5 * picked) {
                let n = Double(i), t = u - 0.11 - 0.019 * n
                if t < 0 { break }
                let around = n * 2.39996, r = i % 5 == 0 ? 0.004 : 0.03 + 0.015 * Double(i % 5)
                let x = 0.029 + sin(around) * r, z = -0.193 + cos(around) * r, flight = 0.52 + 0.016 * Double(i % 3), s = min(1, t / flight)
                let arc: Double = (1 - s) * 0.98 / a.scale + 4.905 * flight * flight * s * (1 - s) / a.scale
                let y: Double = 0.004 + arc + 0.016 * sin(clamp((t - flight) * 7) * .pi)
                let place = Double3(0.21 * (1 - s) + s * x, y, -hand * (1 - s) + s * z)
                grains.append(Grain(place: Frame3(at: place, turn: Rotation3(yaw: around) * .aroundX(0.7 * (1 - s))).matrix, tone: 0.64 + 0.18 * Float(i % 3)))
            }
            if grains.isEmpty { return nil }
        } else {
            let arc = 1 - ease(u / 0.68) * ease((cue.duration - u) / 0.52)
            bowl = Bowl(at: Double3(-0.213 + 0.26 * arc, 0.61 * arc / a.scale, -0.594 + arc * (0.594 - hand)).float3,
                        water: Float(0.436 - 0.012 * ease((u - 1.15) / 1.25) + 0.0025 * sin(u * 16)))
        }
    }
}

// MARK: The hand on the neck

/// Turns the neck of the donkey to his hand and finds the coat under the palm. It knows the vertices of the reviewed mesh.
struct NeckRig {
    private let bones: [Int]
    private static let neckIdle = Rotation3(x: 0.16461215, y: -0.03035824, z: -0.22203063, w: 0.96056422).unit
    private static let pollIdle = Rotation3(x: 0.08461819, y: 0.01439429, z: 0.03497984, w: 0.99569522).unit
    /// Crossings of the edges of the mesh along the neck: how far along the stroke, two vertices and the share of the second.
    private typealias Edge = (at: Double, a: Int, b: Int, share: Double)
    private static let leftCoat: [Edge] = [
        (-0.03157, 1561, 1471, 0.47296), (0.07265, 1471, 1458, 0.68605), (0.14020, 1322, 1458, 0.78032),
        (0.39655, 1322, 1276, 0.81541), (0.42677, 1243, 1276, 0.83609), (0.46589, 1245, 1276, 0.80572),
        (0.82007, 1245, 1159, 0.86376), (0.83997, 1167, 1159, 0.88844)]
    private static let rightCoat: [Edge] = [
        (-0.07786, 5506, 5143, 0.41473), (0.03980, 5515, 5506, 0.34235), (0.09367, 5515, 5896, 0.16150),
        (0.21107, 5763, 5896, 0.10402), (0.28183, 5935, 5896, 0.15747), (0.30186, 5935, 6067, 0.16743),
        (0.32053, 5935, 6223, 0.18561), (0.50187, 6305, 6223, 0.05240), (0.50694, 6360, 6305, 0.91611),
        (0.52165, 6305, 6530, 0.09858), (0.60641, 6305, 6648, 0.42170), (0.73062, 6399, 6648, 0.88043),
        (0.77823, 6922, 6648, 0.85977), (0.94966, 6923, 6928, 0.64871), (1.16884, 7116, 6928, 0.15871)]

    init?(_ model: AnimalModel) {
        guard model.vertices.count == 11073, model.indices.count == 53064,
              let found = model.rig.bones(["tripo::Head_0", "tripo::Head_1", "tripo::Head_2", "bone_6"]) else { return nil }
        bones = found
    }

    func apply(_ touch: NeckTouch, _ rig: AnimalRig, _ pose: inout [Frame3]) {
        let t = touch.t, side = touch.side, isLeft = side < 0
        let weight = clamp(touch.scale) * smoothstep(t, 0.025, 0.68) * (1 - smoothstep(t, 2.93, 3.6))
        if weight <= 0 { return }
        func wave(_ a: Double, _ b: Double, _ c: Double) -> Double { smoothstep(t, a, b) * (1 - smoothstep(t, b, c)) }
        let lean = wave(0.7, 1.28, 1.91) + 0.81 * wave(2.03, 2.53, 3.29), nod = wave(0.85, 1.63, 2.16) + 0.77 * wave(2.31, 2.86, 3.45)
        let neck = bones[0], poll = bones[1], neckBefore = pose[neck].turn, pollBefore = pose[poll].turn
        // The idle clip already looks left, so it turns farther to the right, and the left ear stays above his elbow.
        pose[neck].turn = Self.neckIdle
        rig.turn(neck, right, (isLeft ? 0.34 : 0.338) - 0.034 * nod, &pose)
        rig.turn(neck, up, isLeft ? 0.052 + 0.01 * lean : -0.268 - 0.028 * lean, &pose)
        rig.turn(neck, back, isLeft ? 0.089 + 0.016 * lean : -0.04 - 0.019 * lean, &pose)
        pose[neck].turn = pose[neck].turn.slerped(to: neckBefore, 1 - weight)
        pose[poll].turn = Self.pollIdle
        rig.turn(poll, right, (isLeft ? -0.28 : -0.235) - 0.068 * nod + 0.039 * lean, &pose)
        rig.turn(poll, up, isLeft ? -0.275 + 0.012 * lean : -0.19 - 0.038 * lean, &pose)
        rig.turn(poll, back, isLeft ? -0.135 + 0.019 * lean : -0.018 - 0.069 * lean, &pose)
        pose[poll].turn = pose[poll].turn.slerped(to: pollBefore, 1 - weight)
        rig.turn(bones[2], right, weight * ((isLeft ? -0.104 : 0) + 0.032 * lean - 0.036 * nod), &pose)
        let listen = wave(0.10, 0.38, 0.77) + 0.72 * wave(1.74, 1.96, 2.27)
        rig.turn(bones[3], back, -side * weight * 0.166 * listen, &pose)
        rig.turn(bones[3], right, -weight * 0.085 * listen, &pose)
    }

    /// Where the palm lies and the way out of the coat there. `skin` answers for one vertex.
    func palm(_ touch: NeckTouch, skin: (Int) -> Double3) -> (point: Double3, normal: Double3) {
        let t = touch.t, isLeft = touch.side < 0, path = isLeft ? Self.leftCoat : Self.rightCoat
        func edge(_ e: Edge) -> Double3 { skin(e.a).mixed(skin(e.b), e.share) }
        // The return follows the same patch of coat and ends a little short of the first pass.
        let stroke = smoothstep(t, 0.70, 1.50) - 0.86 * smoothstep(t, 1.50, 2.08) + 0.78 * smoothstep(t, 2.08, 2.88)
        let u = isLeft ? 0.188 + 0.622 * stroke : stroke, i = path.indices.dropFirst().first { path[$0].at >= u } ?? path.count - 1
        let a = path[i - 1], b = path[i]
        let across = skin(isLeft ? 1276 : 5935) - skin(isLeft ? 1243 : 5896), along = edge(path[path.count - 1]) - edge(path[0])
        return (edge(a).mixed(edge(b), (u - a.at) / (b.at - a.at)), across.cross(along).unit * touch.side)
    }
}

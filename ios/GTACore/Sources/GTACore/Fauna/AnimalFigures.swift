// The drawn animals: how their bones stand and what lies around them. Port of the scene in src/fauna-renderer.ts. The app
// draws the pictures with the shader of the hero.
import Foundation

/// One animal of a frame. The joints move the vertices of its `AnimalModel`, and those of the pad.
public struct AnimalPicture {
    public let id: String, kind: AnimalKind
    /// From the metres of the animal to the world.
    public let place: Mat4
    public let joints: [Mat4]
    public let food: AnimalFood?
    /// The blanket lies on this donkey: how far the rope is lifted from its neck.
    public let rope: Double?
}

/// What the rider needs of the animal under him.
struct RidingSeat {
    let place: Frame3, grip: PadGrip, stride: DonkeyStride

    /// `origin` is where he stood in the street, in the frame of the animal; nil in the saddle.
    func rider(mount: Double, from origin: Double3?) -> RiderState {
        var r = RiderState(position: place.at.point, turn: place.turn, scale: place.size, seat: grip.seat.point, hands: [grip.leftHand.point, grip.rightHand.point],
                           knees: [grip.leftKnee.point, grip.rightKnee.point], mount: mount)
        (r.phase, r.speed, r.rein, r.trot, r.street) = (stride.phase, stride.speed, stride.turn, stride.trot, origin?.point)
        return r
    }
}

public final class AnimalFigures {
    /// Beyond this the last pose stays.
    private static let lively = 45.0

    private struct Figure {
        let animal: Animal, model: AnimalModel
        var gesture: AnimalGesture?, neck: NeckRig?, gait: DonkeyGait?
        var weight = 0.0, walk = 0.0, idle = 0.0
        var joints: [Mat4]
        var food: AnimalFood?, rope: Double?
    }
    public let models: [AnimalKind: AnimalModel]
    private var figures: [Figure] = []
    public private(set) var pictures: [AnimalPicture] = []
    /// Where the palm lies on the neck, in the world.
    private(set) var palm: (point: Double3, normal: Double3)?
    private(set) var seat: RidingSeat?

    public init(_ models: [AnimalModel]) { self.models = Dictionary(models.map { ($0.kind, $0) }, uniquingKeysWith: { a, _ in a }) }

    /// After the herd changed. One without its mesh is left out.
    func sync(_ herd: [Animal]) {
        figures = herd.compactMap { a in
            if let known = figures.first(where: { $0.animal === a }) { return known }
            guard let model = models[a.kind] else { return nil }
            return Figure(animal: a, model: model, gesture: AnimalGesture(a.kind, model.rig), neck: NeckRig(model),
                          joints: model.matrices(model.rig.pose(walking: 0, 0, idle: 0)))
        }
    }

    /// `riding` carries the share of the way into the saddle.
    func update(_ dt: Double, _ life: AnimalLife, near p: Vec2, isVisiting: Bool, touch: NeckTouch?, riding: (animal: Animal, mount: Double)?) {
        (palm, seat) = (nil, nil)
        for i in figures.indices {
            var f = figures[i]
            let a = f.animal, d = distance(a.pos, p), rig = f.model.rig
            guard d <= Self.lively else { (figures[i].food, figures[i].rope) = (nil, nil); continue }
            let isRidden = riding?.animal === a, isMet = life.hasMet(a)
            f.weight = isRidden ? 0 : damped(f.weight, a.isMoving && a.speed > 0.02 ? 1 : 0, 12, dt)
            // The clips were made at the pace at which each kind strolls.
            f.walk = (f.walk + dt * clamp(a.speed / (a.kind.pace * a.scale), 0, 3)).truncatingRemainder(dividingBy: rig.walk.duration)
            f.idle = (f.idle + dt).truncatingRemainder(dividingBy: rig.idle.duration)
            var bones = rig.pose(walking: f.weight, f.walk, idle: f.idle)
            f.rope = isMet && f.model.pad != nil && (isVisiting || isRidden) && d < 26 ? 0 : nil
            f.food = nil
            if isRidden, isMet, let riding {
                if f.gait == nil { f.gait = DonkeyGait(rig) }
                f.gait?.apply(dt, at: a.frame, { life.ground.physics.heightAt($0, $1) }, rig, &bones)
                if let stride = f.gait?.stride {
                    let lift = smoothstep(riding.mount, 0.46, 0.645)
                    f.rope = lift
                    seat = RidingSeat(place: a.frame, grip: DonkeyPad.grip(stride.body, lift: lift), stride: stride)
                }
            } else {
                f.gait = nil
                if d < 18 {
                    f.gesture?.apply(a, near: p, dt, rig, &bones)
                    f.food = AnimalFood(a)
                }
                if isVisiting, isMet, let touch, touch.animal == a.id, let neck = f.neck {
                    neck.apply(touch, rig, &bones)
                    let joints = f.model.matrices(bones), at = a.frame, found = neck.palm(touch) { f.model.vertices[$0].moved(by: joints) }
                    palm = (at.point(found.point), at.turn.turning(found.normal))
                }
            }
            f.joints = f.model.matrices(bones)
            figures[i] = f
        }
        pictures = figures.filter { f in life.visible.contains { $0 === f.animal } }.map {
            AnimalPicture(id: $0.animal.id, kind: $0.animal.kind, place: $0.animal.frame.matrix, joints: $0.joints, food: $0.food, rope: $0.rope)
        }
    }
}

extension SkinnedVertex {
    /// Where the joints put it, in the metres of the animal.
    func moved(by matrices: [Mat4]) -> Double3 {
        let w = [weights.x, weights.y, weights.z, weights.w], p = Float4(px, py, pz, 1)
        var out = Double3()
        for k in 0..<4 where w[k] != 0 {
            let q = matrices[Int(joints[k])] * p
            out += Double3(Double(q.x), Double(q.y), Double(q.z)) * Double(w[k])
        }
        return out
    }
}

// The drawn animals: which are near enough, how their bones stand and what lies around them. Port of the scene in
// src/fauna-renderer.ts. The app draws the pictures with the shader of the hero.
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
}

public final class AnimalFigures {
    private static let sight = 90.0, lively = 45.0

    private struct Figure {
        let animal: Animal, model: AnimalModel
        var gesture: AnimalGesture?, neck: NeckRig?
        /// He has been near enough for this donkey to be touched and mounted.
        var isMet = false
        var gait: DonkeyGait?
        var isVisible = false, weight = 0.0, walk = 0.0, idle = 0.0
        var joints: [Mat4]
        var food: AnimalFood?, rope: Double?, seat: RidingSeat?
    }
    private let models: [AnimalKind: AnimalModel]
    private var figures: [Figure] = []
    /// The animals within sight. Only these are heard, stand in the way and can be cared for.
    public private(set) var visible: [Animal] = []
    /// Where the palm lies on the neck, in the world.
    private(set) var palm: (point: Double3, normal: Double3)?

    public init(_ models: [AnimalModel]) { self.models = Dictionary(models.map { ($0.kind, $0) }, uniquingKeysWith: { a, _ in a }) }
    public var kinds: Set<AnimalKind> { Set(models.keys) }

    /// After the herd changed. One without its mesh is left out.
    public func sync(_ herd: [Animal]) {
        figures = herd.compactMap { a in
            if let known = figures.first(where: { $0.animal === a }) { return known }
            guard let model = models[a.kind] else { return nil }
            return Figure(animal: a, model: model, gesture: AnimalGesture(a.kind, model.rig), neck: a.kind == .donkey ? NeckRig(model.rig) : nil,
                          joints: model.matrices(model.rig.pose(walking: 0, 0, idle: 0)))
        }
        visible = figures.filter(\.isVisible).map(\.animal)
    }

    private func figure(_ a: Animal) -> Figure? { figures.first { $0.animal === a && $0.isVisible } }
    /// Whether his hand can lie on it.
    func canPat(_ a: Animal) -> Bool { figure(a).map { $0.isMet && $0.neck != nil } ?? false }
    /// Whether it carries the blanket, so that he can ride it.
    func isSaddled(_ a: Animal) -> Bool { figure(a).map { $0.isMet && $0.model.pad != nil } ?? false }
    func seat(of a: Animal) -> RidingSeat? { figure(a)?.seat }

    /// At the end of the frame, when everybody has moved. `isVisiting` while he is on foot in the village; `riding` carries the
    /// share of the way into the saddle.
    func update(_ dt: Double, near p: Vec2, isVisiting: Bool, floor: DonkeyGait.Floor, touch: NeckTouch?, riding: (animal: Animal, mount: Double)?) {
        guard dt > 0 else { return }
        let dt = min(dt, 0.1)
        palm = nil
        for i in figures.indices {
            var f = figures[i]
            let a = f.animal, d = distance(a.pos, p), rig = f.model.rig
            f.isVisible = d <= Self.sight
            f.seat = nil
            guard d <= Self.lively else { (f.food, f.rope) = (nil, nil); figures[i] = f; continue }
            if isVisiting && d < 23 && a.kind == .donkey { f.isMet = true }
            let isRidden = riding?.animal === a
            f.weight = isRidden ? 0 : damped(f.weight, a.isMoving && a.speed > 0.02 ? 1 : 0, 12, dt)
            // The clips were made at the pace at which each kind strolls.
            f.walk = (f.walk + dt * clamp(a.speed / (a.kind.pace * a.scale), 0, 3)).truncatingRemainder(dividingBy: rig.walk.duration)
            f.idle = (f.idle + dt).truncatingRemainder(dividingBy: rig.idle.duration)
            var bones = rig.pose(walking: f.weight, f.walk, idle: f.idle)
            let hasPad = f.isMet && f.model.pad != nil && (isVisiting || isRidden) && d < 26
            f.rope = hasPad ? 0 : nil
            f.food = nil
            if isRidden, let riding, f.gait != nil || f.isMet {
                if f.gait == nil { f.gait = DonkeyGait(rig) }
                f.gait?.apply(dt, at: a.frame, floor, rig, &bones)
                if let stride = f.gait?.stride {
                    let lift = smoothstep(riding.mount, 0.46, 0.645)
                    f.rope = lift
                    f.seat = RidingSeat(place: a.frame, grip: DonkeyPad.grip(stride.body, lift: lift), stride: stride)
                }
            } else {
                f.gait = nil
                if d < 18 {
                    f.gesture?.apply(a, near: p, dt, rig, &bones)
                    f.food = AnimalFood(a)
                }
                if isVisiting, let touch, touch.animal == a.id, f.isMet, let neck = f.neck {
                    neck.apply(touch, rig, &bones)
                    let joints = f.model.matrices(bones), at = a.frame, found = neck.palm(touch) { f.model.point($0, joints) }
                    palm = (at.point(found.point), at.turn.turned(found.normal))
                }
            }
            f.joints = f.model.matrices(bones)
            figures[i] = f
        }
        visible = figures.filter(\.isVisible).map(\.animal)
    }

    public var pictures: [AnimalPicture] {
        figures.filter(\.isVisible).map {
            AnimalPicture(id: $0.animal.id, kind: $0.animal.kind, place: $0.animal.frame.matrix, joints: $0.joints, food: $0.food, rope: $0.rope)
        }
    }
}

extension AnimalModel {
    /// Where a vertex is, in the metres of the animal.
    func point(_ i: Int, _ matrices: [Mat4]) -> Double3 {
        let v = vertices[i], w = [v.weights.x, v.weights.y, v.weights.z, v.weights.w], p = Float4(v.px, v.py, v.pz, 1)
        var out = Double3()
        for k in 0..<4 where w[k] != 0 {
            let q = matrices[Int(v.joints[k])] * p
            out += Double3(Double(q.x), Double(q.y), Double(q.z)) * Double(w[k])
        }
        return out
    }
}

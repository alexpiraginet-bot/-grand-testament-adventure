// The skeleton of a figure as nodes with a parent, and the maths every pose layer shares. It takes the place of the scene
// graph of three.js: a node knows where it was in the world at its last refresh, and a layer reads that until it asks again.
import Foundation

extension SIMD3 where Scalar == Double {
    init(_ p: Point3) { self.init(p.x, p.y, p.z) }
    func dot(_ b: Self) -> Double { x * b.x + y * b.y + z * b.z }
    func cross(_ b: Self) -> Self { Self(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
    var length: Double { dot(self).squareRoot() }
    /// Length 1. A vector of length 0 stays as it is.
    var unit: Self { let l = length; return l > 0 ? self / l : self }
    func distance(to b: Self) -> Double { (self - b).length }
    /// What is left of it across `axis`, which has length 1.
    func across(_ axis: Self) -> Self { self - axis * dot(axis) }
    func mixed(with b: Self, _ t: Double) -> Self { self + (b - self) * t }
}

extension Point3 { init(_ v: Triple) { self.init(x: v.x, y: v.y, z: v.z) } }

extension Triple {
    static let right = Triple(1, 0, 0), up = Triple(0, 1, 0), back = Triple(0, 0, 1), ahead = Triple(0, 0, -1)
}

extension Rotation3 {
    /// Around `axis`, which has length 1.
    init(axis a: Triple, _ angle: Double) {
        let s = sin(angle / 2)
        self.init(x: a.x * s, y: a.y * s, z: a.z * s, w: cos(angle / 2))
    }
    /// The shortest turn from one direction of length 1 to another.
    init(from a: Triple, to b: Triple) {
        let w = a.dot(b) + 1
        if w < 1e-8 {
            self = abs(a.x) > abs(a.z) ? Rotation3(x: -a.y, y: a.x, z: 0, w: 0) : Rotation3(x: 0, y: -a.z, z: a.y, w: 0)
        } else {
            let c = a.cross(b)
            self.init(x: c.x, y: c.y, z: c.z, w: w)
        }
        self = normalized
    }
    /// The turn that carries x, y and z to three directions at right angles.
    init(right r: Triple, up u: Triple, back b: Triple) {
        let trace = r.x + u.y + b.z
        if trace > 0 {
            let s = 0.5 / (trace + 1).squareRoot()
            self.init(x: (u.z - b.y) * s, y: (b.x - r.z) * s, z: (r.y - u.x) * s, w: 0.25 / s)
        } else if r.x > u.y && r.x > b.z {
            let s = 2 * (1 + r.x - u.y - b.z).squareRoot()
            self.init(x: 0.25 * s, y: (u.x + r.y) / s, z: (b.x + r.z) / s, w: (u.z - b.y) / s)
        } else if u.y > b.z {
            let s = 2 * (1 + u.y - r.x - b.z).squareRoot()
            self.init(x: (u.x + r.y) / s, y: 0.25 * s, z: (b.y + u.z) / s, w: (b.x - r.z) / s)
        } else {
            let s = 2 * (1 + b.z - r.x - u.y).squareRoot()
            self.init(x: (b.x + r.z) / s, y: (b.y + u.z) / s, z: 0.25 * s, w: (r.y - u.x) / s)
        }
    }

    var normalized: Rotation3 {
        let l = (x * x + y * y + z * z + w * w).squareRoot()
        return l > 0 ? Rotation3(x: x / l, y: y / l, z: z / l, w: w / l) : Rotation3()
    }
    func turning(_ v: Triple) -> Triple {
        let q = Triple(x, y, z), t = q.cross(v) * 2
        return v + t * w + q.cross(t)
    }
    /// Even speed along the short way, as Quaternion.slerp of three.js.
    func slerp(to b: Rotation3, _ t: Double) -> Rotation3 {
        let d = x * b.x + y * b.y + z * b.z + w * b.w, near = abs(d)
        var s = 1 - t, u = t
        if near < 0.9995 {
            let a = acos(near), k = sin(a)
            s = sin(s * a) / k
            u = sin(u * a) / k
        }
        if d < 0 { u = -u }
        let q = Rotation3(x: x * s + b.x * u, y: y * s + b.y * u, z: z * s + b.z * u, w: w * s + b.w * u)
        return near < 0.9995 ? q : q.normalized
    }
}

/// Turn, one scale for all directions, and place.
struct Placement {
    var position = Triple(), turn = Rotation3(), scale = 1.0

    func point(_ p: Triple) -> Triple { position + turn.turning(p) * scale }
    var inverse: Placement {
        let back = turn.inverse
        return Placement(position: back.turning(position) * (-1 / scale), turn: back, scale: 1 / scale)
    }
    /// `b` first, then `a`.
    static func * (a: Placement, b: Placement) -> Placement {
        Placement(position: a.point(b.position), turn: a.turn * b.turn, scale: a.scale * b.scale)
    }
    var matrix: Mat4 {
        Mat4(translation: Float3(Float(position.x), Float(position.y), Float(position.z)), rotation: turn.float4,
             scale: Float3(repeating: Float(scale)))
    }
}

public final class Joint {
    public let name: String
    private(set) unowned var parent: Joint?
    private(set) var children: [Joint] = []
    /// Relative to the parent.
    var position: Triple, turn: Rotation3, scale: Double
    /// Where it was at the last refresh.
    private(set) var world = Placement()
    /// Of a joint of a robe: how deep the cloth lies in folds around it, metres.
    var fold: Float = 0

    init(_ name: String, position: Triple = Triple(), turn: Rotation3 = Rotation3(), scale: Double = 1) {
        self.name = name; self.position = position; self.turn = turn; self.scale = scale
    }
    func add(_ child: Joint) { child.parent = self; children.append(child) }

    /// This node alone, on the parent as last seen.
    func refreshAlone() {
        let local = Placement(position: position, turn: turn, scale: scale)
        world = parent.map { $0.world * local } ?? local
    }
    /// This node and all below it.
    func refresh() {
        refreshAlone()
        for child in children { child.refresh() }
    }
    /// All above it and this node.
    func refreshFromTop() {
        parent?.refreshFromTop()
        refreshAlone()
    }

    /// Where it is now, refreshed from the top.
    var livePosition: Triple { refreshFromTop(); return world.position }
    var liveTurn: Rotation3 { refreshFromTop(); return world.turn }
    /// Adds a turn given in the axes of the parent.
    func turnBy(_ q: Rotation3) { turn = (q * turn).normalized }
    /// Gives it a turn in the world.
    func face(_ q: Rotation3) { turn = (parent!.liveTurn.inverse * q).normalized }
}

/// The turns of some joints before a layer changed them.
struct KeptTurns {
    private var turns: [(joint: Joint, turn: Rotation3)]
    init(_ joints: [Joint]) { turns = joints.map { ($0, $0.turn) } }
    mutating func keep() { for i in turns.indices { turns[i].turn = turns[i].joint.turn } }
    var kept: [Rotation3] { turns.map(\.turn) }
    func giveBack() { for (joint, turn) in turns { joint.turn = turn } }
    /// For a pose that lies over another one: what was there before, if it is on.
    func giveBack(_ isOn: inout Bool, under root: Joint? = nil) {
        guard isOn else { return }
        giveBack()
        root?.refresh()
        isOn = false
    }
    /// Moves every joint back towards the kept turn: all the way with 1.
    func pull(_ amount: Double) { for (joint, turn) in turns { joint.turn = joint.turn.slerp(to: turn, amount) } }
}

/// All nodes of one figure under `root`, which stands in the world, and `visual`, which a layer may shift without touching
/// the place that the physics gave.
public final class Rig {
    public struct Node {
        public var name: String
        /// Index in the same list, or -1.
        public var parent: Int
        public var position: SIMD3<Double>, turn: Rotation3, scale: Double
        public init(name: String, parent: Int, position: SIMD3<Double>, turn: Rotation3, scale: Double = 1) {
            self.name = name; self.parent = parent; self.position = position; self.turn = turn; self.scale = scale
        }
    }
    let root = Joint("root"), visual = Joint("visual")
    /// In the order of the list that built it.
    public let joints: [Joint]
    private let names: [String: Joint]
    /// Legs of the mesh that are not where the cloth expects them, for the robe.
    var legs: [String: RobeLining.Limb] = [:]

    public init(_ nodes: [Node]) {
        joints = nodes.map { Joint($0.name, position: $0.position, turn: $0.turn, scale: $0.scale) }
        root.add(visual)
        for (node, joint) in zip(nodes, joints) { (node.parent < 0 ? visual : joints[node.parent]).add(joint) }
        names = Dictionary(joints.map { (Self.plain($0.name), $0) }, uniquingKeysWith: { first, _ in first })
        root.refresh()
    }

    private static func plain(_ name: String) -> String {
        guard name.hasPrefix("mixamorig") else { return name }
        return String(name.dropFirst(name.hasPrefix("mixamorig:") ? 10 : 9))
    }
    /// By its name, without the prefix of Mixamo.
    subscript(_ name: String) -> Joint? { names[name] }
    /// The same, only when it hangs directly from `parent`.
    subscript(_ name: String, under parent: Joint?) -> Joint? {
        guard let joint = names[name], let parent, joint.parent === parent else { return nil }
        return joint
    }
}

/// The elbow or knee between `start` and a point `distance` away along `axis`, on the side of `pole`.
func bentJoint(_ start: Triple, along axis: Triple, _ distance: Double, _ upper: Double, _ lower: Double, pole: Triple) -> Triple {
    let along = (upper * upper - lower * lower + distance * distance) / (2 * distance)
    return start + axis * along + pole.across(axis).unit * max(0, upper * upper - along * along).squareRoot()
}

extension Double {
    /// Closes in on `target` at `rate` per second, as MathUtils.damp.
    mutating func approach(_ target: Double, _ rate: Double, _ dt: Double) { self = mix(self, target, 1 - exp(-rate * dt)) }
    var radians: Double { self * .pi / 180 }
}

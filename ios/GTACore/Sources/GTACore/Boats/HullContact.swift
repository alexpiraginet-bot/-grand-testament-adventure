// Hulls that touch other hulls, piers and stones: port of src/boat-contact.ts and of the shapes of src/free-boat-water.ts.
import Foundation

/// A place on the lake and where the bow points, clockwise from north.
struct HullPlace: Equatable {
    var x, z, heading: Double
    var at: Vec2 { Vec2(x, z) }
}

/// What a hull touches: the way out of it and how deep it is inside.
struct HullContact: Equatable {
    enum Kind: String, Sendable { case fleet, pier, rock, bed, edge }
    let kind: Kind
    let nx, nz, depth: Double
    var boat: Int?
}

public struct HullImpact: Equatable, Sendable {
    let kind: HullContact.Kind
    public let speed: Double
    let boat: Int?
    /// What it sounds like.
    public var sound: String { kind.rawValue }
}

protocol MovingHull: AnyObject {
    var heading: Double { get set }
    var speed: Double { get set }
    var sway: Double { get set }
}

/// The boats that someone took from their place, in the order they were taken.
final class BoatPool {
    private(set) var all: [FreeBoatPilot] = []
    subscript(_ id: Int) -> FreeBoatPilot? { all.first { $0.id == id } }
    func add(_ p: FreeBoatPilot) { all.append(p) }
    func remove(_ id: Int) { all.removeAll { $0.id == id } }
}

/// Only the speed with which they come together is lost, along the direction of the touch. Boats on their ropes and piers
/// take the push without moving.
final class BoatContacts {
    var time = 0.0
    var notify: ((HullImpact) -> Void)?
    private(set) var count = 0
    private var last = -Double.infinity
    private let boats: BoatPool

    init(_ boats: BoatPool) { self.boats = boats }

    private static func axis(_ a: Double, _ nx: Double, _ nz: Double) -> (f: Double, r: Double) { (sin(a) * nx - cos(a) * nz, cos(a) * nx + sin(a) * nz) }

    /// False when it is not something that pushes back.
    func resolve(_ p: MovingHull, kg: Double, _ h: HullContact, heading: Double? = nil) -> Bool {
        guard h.kind == .fleet || h.kind == .pier else { return false }
        let other = h.kind == .fleet ? h.boat.flatMap { boats[$0] } : nil
        // An anchor that has finished biting keeps its place; the hull can still roll.
        let q = other.flatMap { $0.anchored && hypot($0.speed, $0.sway) > 0.015 ? $0 : nil }
        let a = Self.axis(heading ?? p.heading, h.nx, h.nz), b = q.map { Self.axis($0.heading, h.nx, h.nz) } ?? (f: 0, r: 0)
        let closing = (q.map { $0.speed * b.f + $0.sway * b.r } ?? 0) - p.speed * a.f - p.sway * a.r
        if closing <= 0 { return true }
        let elastic = (h.kind == .pier ? 0.19 : 0.24) * clamp((closing - 0.18) / 0.5)
        let impulse = (1 + elastic) * closing / (1 / kg + (q.map { 1 / $0.response.massKg } ?? 0))
        p.speed += impulse * a.f / kg
        p.sway += impulse * a.r / kg
        if let q {
            q.speed -= impulse * b.f / q.response.massKg
            q.sway -= impulse * b.r / q.response.massKg
        }
        if let other, other.anchored, closing > 0.18 { other.heel(-impulse * (h.nx * cos(other.heading) + h.nz * sin(other.heading))) }
        if closing > 0.38 && time - last > 0.375 {
            last = time
            count += 1
            notify?(HullImpact(kind: h.kind, speed: closing, boat: h.boat))
        }
        return true
    }
}

/// A convex outline that is the same when turned half around: half of its corners and sides are enough.
final class HullShape {
    private struct Corner { let u, v, a, b: Double; var x = 0.0, z = 0.0, nx = 0.0, nz = 0.0, r = 0.0 }

    /// The rail of a boat, with more corners at the curved ends.
    static let rim: [Vec2] = (0..<13).map { let p = Fleet.hull(-cos(Double($0) * .pi / 12), 1, 1); return Vec2(p.x, p.z) }
    static func box(_ hx: Double, _ hz: Double) -> [Vec2] { [Vec2(-hx, hz), Vec2(hx, hz), Vec2(hx, -hz)] }

    let kind: HullContact.Kind
    let boat: Int?
    private(set) var x = 0.0, z = 0.0, radius = 0.0
    private var corners: [Corner]

    init(_ line: [Vec2], _ kind: HullContact.Kind, boat: Int? = nil) {
        self.kind = kind
        self.boat = boat
        corners = zip(line, line.dropFirst()).map { p, q in
            let dx = q.x - p.x, dz = q.z - p.z, d = hypot(dx, dz)
            return Corner(u: p.x, v: p.z, a: -dz / d, b: dx / d)
        }
    }

    /// `c` and `s` are the cosine and the sine of its turn.
    @discardableResult
    func set(_ x: Double, _ z: Double, _ c: Double, _ s: Double, scale: Double = 1) -> HullShape {
        self.x = x
        self.z = z
        var far = 0.0
        for i in corners.indices {
            var p = corners[i]
            p.x = (p.u * c + p.v * s) * scale
            p.z = (p.v * c - p.u * s) * scale
            p.nx = p.a * c + p.b * s
            p.nz = p.b * c - p.a * s
            p.r = abs(p.x * p.nx + p.z * p.nz)
            far = max(far, p.x * p.x + p.z * p.z)
            corners[i] = p
        }
        radius = far.squareRoot()
        return self
    }
    @discardableResult
    func set(_ p: HullPlace, scale: Double) -> HullShape { set(p.x, p.z, sin(p.heading), cos(p.heading), scale: scale) }

    /// How far it reaches in a direction.
    func extent(_ nx: Double, _ nz: Double) -> Double {
        var r = 0.0
        for p in corners { r = max(r, abs(p.x * nx + p.z * nz)) }
        return r
    }

    func touch(_ other: HullShape, _ pad: Double) -> HullContact? {
        let x = self.x - other.x, z = self.z - other.z, near = radius + other.radius + pad
        if x * x + z * z > near * near { return nil }
        var depth = Double.infinity, nx = 0.0, nz = 0.0
        func separated(_ sides: [Corner], _ shape: HullShape) -> Bool {
            for side in sides {
                let q = x * side.nx + z * side.nz, d = side.r + shape.extent(side.nx, side.nz) + pad - abs(q)
                if d <= 0 { return true }
                if d < depth { (depth, nx, nz) = (d, q < 0 ? -side.nx : side.nx, q < 0 ? -side.nz : side.nz) }
            }
            return false
        }
        if separated(corners, other) || separated(other.corners, self) { return nil }
        return HullContact(kind: other.kind, nx: nx, nz: nz, depth: depth, boat: other.boat)
    }
}

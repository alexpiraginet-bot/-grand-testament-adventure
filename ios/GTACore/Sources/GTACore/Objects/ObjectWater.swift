// Port of src/physics/water.ts: floating, sinking and skipping on the lake the hero swims in.
import Foundation

public final class ObjectWater {
    struct Contact { var wet = false, bounces = 0, afloat = false }
    public struct Lake {
        /// Height of the surface now, and of the bed.
        public var wave: (_ x: Double, _ z: Double) -> Double
        public var bed: (_ x: Double, _ z: Double) -> Double
        public init(wave: @escaping (Double, Double) -> Double, bed: @escaping (Double, Double) -> Double) { self.wave = wave; self.bed = bed }
    }
    public struct Splash: Equatable, Sendable {
        public let at: Vec2
        /// From 0 to 1.
        public let power: Double
        public let heading: Double
    }

    public var lake: Lake?
    public var onSplash: ((Splash) -> Void)?
    public private(set) var entries = 0, skips = 0, afloat = 0, submerged = 0

    /// Floating and nearly still.
    func atRest(_ o: LooseObject, _ world: SolidWorld) -> Bool {
        guard let c = o.water, c.afloat, c.wet, let body = o.body else { return false }
        let v = world.state(body).velocity
        return v.x * v.x + v.y * v.y + v.z * v.z < 0.014
    }

    private func tally(_ c: Contact) { if c.afloat { afloat += 1 } else { submerged += 1 } }

    func count(_ current: [LooseObject]) {
        guard lake != nil else { return }
        afloat = 0
        submerged = 0
        for o in current where !o.carried && !o.anchored { if let c = o.water, c.wet { tally(c) } }
    }

    func step(_ all: ObjectPhysics, _ dt: Double) {
        guard let lake else { return }
        afloat = 0
        submerged = 0
        for o in all.current where !o.carried && !o.anchored {
            if o.settled {
                if let c = o.water, c.wet { tally(c) }
                continue
            }
            let s = all.world.state(o.body!), a = s.position
            if a.y > 1.15 || lake.bed(a.x, a.z) > -0.017 { o.water = nil; continue }
            let stone = o.kind == .stone, q = s.rotation, h = o.half
            let half = stone ? h.y : abs(2 * (q.x * q.y + q.z * q.w)) * h.x + abs(1 - 2 * (q.x * q.x + q.z * q.z)) * h.y +
                abs(2 * (q.y * q.z - q.x * q.w)) * h.z
            let depth = lake.wave(a.x, a.z) - a.y + half
            var c = o.water ?? Contact()
            defer { o.water = c }
            if depth < -0.015 { c.wet = false }
            if depth <= 0 { continue }
            let v = s.velocity, speed = hypot(v.x, v.z)
            if !c.wet && v.y <= 0 {
                c.wet = true
                entries += 1
                onSplash?(Splash(at: Vec2(x: a.x, z: a.z), power: min(1, 0.17 + speed * 0.052 - v.y * 0.098), heading: atan2(v.x, -v.z)))
                // Only a flat, fast stone bounces.
                if stone && v.y < -0.18 && speed > 4.6 && -v.y < speed * 0.62 && depth < 0.087 && c.bounces < 3 {
                    all.world.setVelocity(o.body!, Point3(x: v.x * 0.69, y: min(2.26, 0.48 - v.y * 0.405), z: v.z * 0.69), s.spin)
                    c.bounces += 1
                    skips += 1
                    continue
                }
            }
            let density = o.kind.goods.density
            c.wet = true
            c.afloat = density < 1000
            tally(c)
            if !s.awake { continue }
            // At rest the displaced water weighs as much as the thing. Drag grows with the part under water.
            let fraction = min(1, depth / (2 * half))
            let support = 9.81 * fraction * (1000 / density)
            let drag = exp(-dt * (stone ? 4.8 : 3.4) * fraction)
            let heave = exp(-dt * (c.afloat ? 9.3 : 4.2) * fraction.squareRoot())
            let roll = exp(-dt * 3.2 * fraction)
            all.world.setVelocity(o.body!, Point3(x: v.x * drag, y: v.y * heave + support * dt, z: v.z * drag),
                                  Point3(x: s.spin.x * roll, y: s.spin.y * roll, z: s.spin.z * roll))
        }
    }
}

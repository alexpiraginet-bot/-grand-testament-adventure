// What stands where. Everything that is laid in the world asks here first and then takes its place.
import Foundation

struct Plot {
    let terrain: Terrain
    /// Trunks and rocks that grow around the player and are known only by asking.
    var grows: ((_ x: Double, _ z: Double, _ r: Double) -> Bool)?
    private var boxes: [Footprint] = [], lanes: [Segment] = []
    private var boxCells: [Int: [Int32]] = [:], laneCells: [Int: [Int32]] = [:]

    init(_ terrain: Terrain) { self.terrain = terrain }

    private static let size = 8.0
    private static func bin(_ v: Double) -> Int { Int((v / size).rounded(.down)) }
    private static func key(_ x: Int, _ z: Int) -> Int { x &+ z &* 65536 }
    private static func cells(_ x: Double, _ z: Double, _ r: Double, _ use: (Int) -> Void) {
        for j in bin(z - r)...bin(z + r) { for i in bin(x - r)...bin(x + r) { use(key(i, j)) } }
    }

    mutating func take(_ f: Footprint) {
        let id = Int32(boxes.count)
        boxes.append(f)
        Self.cells(f.x, f.z, hypot(f.hx, f.hz)) { boxCells[$0, default: []].append(id) }
    }
    mutating func take(_ o: Obstacle, _ pad: Double = 0) { take(Footprint(x: o.x, z: o.z, hx: o.hx + pad, hz: o.hz + pad, rot: o.rot)) }

    /// A way that stays open.
    mutating func keep(_ s: Segment) {
        let id = Int32(lanes.count), length = hypot(s.bx - s.ax, s.bz - s.az), n = max(1, Int(length / Self.size))
        lanes.append(s)
        var seen = Set<Int>()
        for i in 0...n {
            let k = Double(i) / Double(n)
            Self.cells(mix(s.ax, s.bx, k), mix(s.az, s.bz, k), s.r + Self.size / 2) { seen.insert($0) }
        }
        for c in seen { laneCells[c, default: []].append(id) }
    }

    func isFree(_ f: Footprint, _ pad: Double = 0.05) -> Bool {
        let reach = hypot(f.hx, f.hz) + pad
        for j in Self.bin(f.z - reach)...Self.bin(f.z + reach) {
            for i in Self.bin(f.x - reach)...Self.bin(f.x + reach) {
                let c = Self.key(i, j)
                for id in boxCells[c] ?? [] where collide(f, boxes[Int(id)], pad) { return false }
                for id in laneCells[c] ?? [] where pathIntersects(lanes[Int(id)], f) { return false }
            }
        }
        return !(grows?(f.x, f.z, max(f.hx, f.hz)) ?? false)
    }

    /// Lowest and highest ground under its corners and middle.
    func ground(_ f: Footprint) -> (min: Double, max: Double) {
        let c = cos(f.rot), s = sin(f.rot)
        var low = terrain.heightAt(f.x, f.z), high = low
        for (u, v) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)] {
            let x = u * f.hx, z = v * f.hz, y = terrain.heightAt(f.x + x * c + z * s, f.z - x * s + z * c)
            low = min(low, y)
            high = max(high, y)
        }
        return (low, high)
    }

    /// How the ground leans there, over `reach` metres to each side.
    func slope(_ p: Vec2, _ reach: Double) -> Rotation3 {
        let east = (terrain.heightAt(p.x + reach, p.z) - terrain.heightAt(p.x - reach, p.z)) / (2 * reach)
        let south = (terrain.heightAt(p.x, p.z + reach) - terrain.heightAt(p.x, p.z - reach)) / (2 * reach)
        return .aroundX(atan(south)) * .aroundZ(atan(east))
    }
}

/// Lays the things of the world, place after place. Each kind of place has its file. The same world is always the same.
struct Furnisher {
    let terrain: Terrain
    var plot: Plot
    var dressing = Dressing()
    var stations: [Station] = []
    /// Boats drawn up on the sand.
    var boats: [Vec2] = []
    var random: SeededRandom
    /// How high over the lake the ground of a thing has to be, where that is not left to each kind of thing.
    var dry: Double?

    init(_ terrain: Terrain, seed: UInt32) {
        (self.terrain, plot, random) = (terrain, Plot(terrain), SeededRandom(seed))
    }

    /// A thing on the ground, leaning with it.
    mutating func rest(_ shape: String, _ p: Vec2, _ yaw: Double, scale: Double = 1, tone: UInt32 = 0xffffff, lift: Double = 0, far: Double = 48, level: Bool = false) {
        dressing.lay(shape, at: Point3(p, y: terrain.heightAt(p) + lift), level ? Rotation3(yaw: yaw) : plot.slope(p, 0.4) * Rotation3(yaw: yaw), scale: scale, tone: tone, far: far)
    }

    /// The dark at the foot of a thing.
    mutating func shade(_ p: Vec2, _ yaw: Double, _ w: Double, _ d: Double) {
        let turn = plot.slope(p, min(w, d) / 2) * Rotation3(yaw: yaw), h = max(terrain.heightAt(p), 0.012) + 0.012
        dressing.lay("Ofício / Contato", at: Point3(p, y: h), turn, size: Float3(Float(w), 1, Float(d)), far: 50)
    }

    /// Takes the place if it is free and its ground flat enough. `top` is above the lowest ground; 0 leaves it to be walked on.
    mutating func claim(_ f: Footprint, top: Double, fall: Double = 0.3, pad: Double = 0.05) -> (min: Double, max: Double)? {
        guard plot.isFree(f, pad) else { return nil }
        let g = plot.ground(f)
        guard g.min > dry ?? 0.3, g.max - g.min <= fall else { return nil }
        plot.take(f)
        if top > 0 { dressing.stop(Obstacle(x: f.x, z: f.z, hx: max(0.08, f.hx - 0.05), hz: max(0.08, f.hz - 0.05), rot: f.rot, bottom: g.min - 0.2, top: g.max + top)) }
        return g
    }
}

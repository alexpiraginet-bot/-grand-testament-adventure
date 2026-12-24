// What people or the lake planted: reeds along the water, wheat beside the threshing floors, vegetables on the mounds of the plots
// and vines on their stakes. And the wild ones of the open ground: the thorny burnet of those hills and the mustard of the spring. Each plant is one place with its size; `plantedVertex` of Shaders.metal grows the leaves.
import Foundation

/// Plants of one kind close together, drawn or left out as a whole.
public struct PlantBed: Sendable {
    public enum Kind: Int, CaseIterable, Sendable { case reed, wheat, leek, bean, vine, thorn, mustard
        /// Tall enough for a shadow that one sees.
        public var isTall: Bool { self != .wheat && self != .leek && self != .bean }
    }
    public let kind: Kind
    public let center: Float3
    public let radius: Float
    /// Where its plants are in `Dressing.planted`.
    public let first, count: Int
}

extension Dressing {
    /// The place and the size of every plant, and the beds in that order. The neighbours of a bed are shuffled, so that any first part
    /// of them is spread over all of it: from afar fewer are drawn.
    /// `file`: the shrubs of the web version, whose places the wild plants take, except where a synagogue stands now.
    public func planted(_ file: SceneryFile? = nil) -> (plants: [SIMD4<Float>], beds: [PlantBed]) {
        struct Cell: Hashable { let kind, x, z: Int }
        var cells: [Cell: [SIMD4<Float>]] = [:]
        let isUnder = Hall.cover(of: halls)
        for (kind, list) in plants.merging(file.map(Self.shrubs) ?? [:], uniquingKeysWith: +) {
            for p in list where !isUnder(Vec2(Double(p.x), Double(p.z))) { cells[Cell(kind: kind.rawValue, x: Int((p.x / 14).rounded(.down)), z: Int((p.z / 14).rounded(.down))), default: []].append(p) }
        }
        var all: [SIMD4<Float>] = [], beds: [PlantBed] = []
        for (cell, own) in cells.sorted(by: { ($0.key.kind, $0.key.x, $0.key.z) < ($1.key.kind, $1.key.x, $1.key.z) }) {
            var list = own, dice = SeededRandom(UInt32(truncatingIfNeeded: cell.x &* 7919 &+ cell.z &* 104_729 &+ cell.kind))
            for i in stride(from: list.count - 1, to: 0, by: -1) { list.swapAt(i, Int(dice.next() * Double(i + 1))) }
            var low = Float3(repeating: .infinity), high = Float3(repeating: -.infinity)
            for p in list {
                low = Float3(min(low.x, p.x), min(low.y, p.y), min(low.z, p.z))
                high = Float3(max(high.x, p.x), max(high.y, p.y + 2.6), max(high.z, p.z))
            }
            let half = (high - low) / 2
            beds.append(PlantBed(kind: PlantBed.Kind(rawValue: cell.kind)!, center: low + half, radius: dot(half, half).squareRoot() + 0.6, first: all.count, count: list.count))
            all += list
        }
        return (all, beds)
    }

    /// The clumps of thick upright leaves of the web version look like the prickly pear, which came from America fifteen centuries later.
    /// Burnet grows there instead, and mustard where the ground is richer.
    static func isShrub(_ c: SceneryChunk) -> Bool { c.name.hasPrefix("bush-") }
    static func shrubs(_ file: SceneryFile) -> [PlantBed.Kind: [SIMD4<Float>]] {
        struct Place: Hashable { let x, z: Float }
        var seen = Set<Place>(), out: [PlantBed.Kind: [SIMD4<Float>]] = [:]
        file.body.withUnsafeBytes { raw in
            for c in file.chunks where isShrub(c) {
                for i in c.instanceStart..<c.instanceStart + c.instanceCount {
                    let one = raw.loadUnaligned(fromByteOffset: file.instances.lowerBound + i * SceneryFile.instanceStride, as: SceneryInstance.self)
                    guard seen.insert(Place(x: one.x, z: one.z)).inserted else { continue }
                    let rich = Meadow.noise(Vec2(Double(one.x), Double(one.z)), 0.043, 137)
                    out[rich > 0.58 ? .mustard : .thorn, default: []].append(SIMD4(one.x, one.y, one.z, max(0.5, halfValue(one.scale.x))))
                }
            }
        }
        return out
    }
}

extension Furnisher {
    mutating func plant(_ kind: PlantBed.Kind, _ p: Vec2, _ size: Double, lift: Double = 0) {
        dressing.grow(kind, SIMD4(Float(p.x), Float(renderedGroundHeight(terrain, p.x, p.z) + lift), Float(p.z), Float(size)))
    }

    /// Reeds in patches along the edge of the lake, from the damp sand to where the water reaches a knee. `thick` is how much of the
    /// shore they take. Whoever walks there finds the ways and the boats free.
    mutating func reeds(_ line: [Vec2], thick: Double, clear: [Vec2] = [], away: Double = 0) {
        for (a, b) in zip(line, line.dropFirst()) {
            let length = distance(a, b)
            guard length > 0.5, length < 40 else { continue }
            let along = Vec2((b.x - a.x) / length, (b.z - a.z) / length)
            for _ in 0..<Int(length * 11) {
                let t = random.next() * length, off = (random.next() - 0.5) * 11, p = Vec2(a.x + along.x * t - along.z * off, a.z + along.z * t + along.x * off)
                let drift = Meadow.noise(p, 0.071, 211) * 0.62 + Meadow.noise(p, 0.29, 47) * 0.38, h = terrain.heightAt(p)
                guard drift > 1 - thick, h > -0.62, h < 0.24, random.next() < ease((drift - 1 + thick) / 0.14) else { continue }
                if clear.contains(where: { distance($0, p) < away }) { continue }
                guard plot.isFree(Footprint(x: p.x, z: p.z, hx: 0.16, hz: 0.16, rot: 0), 0.12) else { continue }
                plant(.reed, p, 0.72 + 0.42 * drift + 0.2 * random.next(), lift: -0.03)
            }
        }
    }

    /// A field of wheat ready for the sickle, as wide as `radius`, with a torn edge.
    mutating func wheat(_ c: Vec2, _ radius: Double) {
        let n = Int(radius * radius * .pi * 9)
        for _ in 0..<n {
            let a = random.next() * 2 * .pi, r = radius * random.next().squareRoot(), p = Vec2(c.x + cos(a) * r, c.z + sin(a) * r)
            guard r < radius * (0.72 + 0.4 * Meadow.noise(p, 0.21, 87)), terrain.heightAt(p) > dry ?? 0.8 else { continue }
            guard plot.isFree(Footprint(x: p.x, z: p.z, hx: 0.12, hz: 0.12, rot: 0), 0.1) else { continue }
            plant(.wheat, p, 0.84 + 0.3 * random.next())
        }
    }

    /// How the ground leans under a frame, for the mounds of a plot.
    func tilt(_ f: Building) -> Tilt {
        func h(_ u: Double, _ v: Double) -> Double { renderedGroundHeight(terrain, buildingPoint(f, u, v).x, buildingPoint(f, u, v).z) - f.y }
        let e = 3.0
        return Tilt(middle: (h(e, e) + h(-e, e) + h(e, -e) + h(-e, -e)) / 4, x: (h(e, 0) - h(-e, 0)) / (2 * e), z: (h(0, e) - h(0, -e)) / (2 * e))
    }

    /// What grows on the mounds or on the stakes: one crop to every two or three rows.
    mutating func sow(_ m: Monument) {
        let rows = Monument.rows(m.kind), isVine = m.kind == .vineyard, first = Int(random.next() * 3)
        for (k, z) in rows.enumerated() {
            let kind: PlantBed.Kind = isVine ? .vine : [.leek, .bean, .bean][(k / 3 + first) % 3], step = isVine ? 0.62 : kind == .leek ? 0.24 : 0.36
            for u in stride(from: -4.75, through: 4.75, by: step) where random.next() < (isVine ? 0.94 : 0.9) {
                let x = u + (random.next() - 0.5) * step * 0.5, v = z + (random.next() - 0.5) * 0.09, p = buildingPoint(m.frame, x, v)
                dressing.grow(kind, SIMD4(Float(p.x), Float(m.frame.y + m.tilt.at(x, v) + (isVine ? 0 : 0.07)), Float(p.z), Float(0.78 + 0.4 * random.next())))
            }
        }
    }

    /// Low walls that follow the slope, one above the other, with the earth of a narrow field behind each.
    mutating func terraces(_ c: Vec2, from near: Double, to far: Double, count: Int) {
        var made = 0
        let terrain = self.terrain
        func fall(_ p: Vec2) -> Vec2 {
            let e = 3.0
            return Vec2((terrain.heightAt(p.x + e, p.z) - terrain.heightAt(p.x - e, p.z)) / (2 * e), (terrain.heightAt(p.x, p.z + e) - terrain.heightAt(p.x, p.z - e)) / (2 * e))
        }
        for i in 0..<count * 14 where made < count {
            let a = Double(i) * 2.39996, r = mix(near, far, (Double(i) + 0.5) / Double(count * 14)), start = Vec2(c.x + cos(a) * r, c.z + sin(a) * r), g = fall(start), steep = hypot(g.x, g.z)
            guard steep > 0.07, steep < 0.42 else { continue }
            var built = 0
            for level in 0..<4 {
                // Up the slope by the height of a wall.
                let up = Double(level) * min(8, 0.95 / steep), from = Vec2(start.x + g.x / steep * up, start.z + g.z / steep * up)
                built += terrace(from, fall, 6 + Int(random.next() * 7), isSown: (made + level) % 3 == 1)
            }
            if built > 9 { made += 1 }
        }
    }

    private mutating func terrace(_ from: Vec2, _ fall: (Vec2) -> Vec2, _ count: Int, isSown: Bool) -> Int {
        var p = from, built = 0
        for i in 0..<count {
            let g = fall(p), l = hypot(g.x, g.z)
            guard l > 0.05 else { return built }
            // Along the slope, with the broken face downhill.
            let dx = -g.z / l, dz = g.x / l, mid = Vec2(p.x + dx, p.z + dz), h = terrain.heightAt(mid), yaw = atan2(-dz, dx), f = Footprint(x: mid.x, z: mid.z, hx: 0.96, hz: 0.3, rot: yaw)
            p = Vec2(p.x + dx * 1.98, p.z + dz * 1.98)
            guard h > 0.8, plot.isFree(f, i == 0 ? 0.1 : -0.02) else { return built }
            plot.take(f)
            let isEnd = i == 0 || i == count - 1, name = isEnd ? "Feira / muro ponta" : "Feira / muro \(1 + Int(random.next() * 2.99))"
            dressing.layBoth(name, at: Point3(mid, y: h - 0.06), Rotation3(yaw: yaw + (i == 0 ? .pi : 0)), size: Float3(1.02, Float(0.86 + 0.14 * random.next()), 1), tone: [0xb9b4ae, 0xc8c0b6, 0xa9a59f][Int(random.next() * 2.99)], change: 46, far: 420)
            dressing.stop(Obstacle(x: mid.x, z: mid.z, hx: 1, hz: 0.27, rot: yaw, bottom: h - 0.8, top: h + (isEnd ? 0.45 : 0.8)))
            built += 1
            // The narrow field above it: on one step in three, so that the walls are seen from below.
            if isSown, i % 2 == 0 { wheatStrip(Vec2(mid.x + g.x / l * 1.9, mid.z + g.z / l * 1.9), Vec2(dx, dz)) }
        }
        return built
    }

    private mutating func wheatStrip(_ c: Vec2, _ along: Vec2) {
        for _ in 0..<30 {
            let u = (random.next() - 0.5) * 4, v = (random.next() - 0.5) * 2.4, p = Vec2(c.x + along.x * u - along.z * v, c.z + along.z * u + along.x * v)
            guard plot.isFree(Footprint(x: p.x, z: p.z, hx: 0.12, hz: 0.12, rot: 0), 0.1) else { continue }
            plant(.wheat, p, 0.8 + 0.3 * random.next())
        }
    }
}

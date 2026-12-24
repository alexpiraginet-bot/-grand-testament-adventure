// Which animals live around the hero: port of src/fauna-population.ts for the two species that have a mesh.
import Foundation

/// The village is cut into squares of 128 m. Each always holds the same animals; a square far away is forgotten and made again.
final class AnimalHerd {
    struct Yard { let at: Vec2; let radius: Double; let kind: AnimalKind; let facing: Double }
    private struct Sector: Hashable { let x, z: Int; var name: String { "\(x):\(z)" } }
    private static let size = 128.0, reach = 96.0, step = 16.0, seed = 92471, loadedSectors = 9, cachedSectors = 24, loadsPerUpdate = 2

    let ground: AnimalGround
    private(set) var yards: [Yard]
    private let routes: [Segment], buildings: [Building], kinds: [AnimalKind], limit: Int
    private let world: Double
    private(set) var animals: [Animal] = []
    /// Oldest first.
    private var cache: [(sector: Sector, animals: [Animal])] = []
    /// Donkeys that have walked with him keep their place, wherever that is. Oldest first.
    private var moved: [Animal] = []
    private var cell: Sector?, desired: [Sector] = []

    /// Hens and a donkey beside the first market street.
    static func yards(start: Vec2) -> [Yard] {
        [Yard(at: Vec2(start.x - 3.2, start.z + 6.8), radius: 1.2, kind: .chicken, facing: 0.48),
         Yard(at: Vec2(start.x - 4.3, start.z + 9.9), radius: 1.7, kind: .donkey, facing: 1.14)]
    }

    /// The donkey of whoever rests at a well of the long roads.
    static func yards(at stations: [Station]) -> [Yard] {
        stations.filter { $0.kind == .well && $0.district == "Estrada" }.map { Yard(at: tether((Vec2($0.x, $0.z), $0.rot)), radius: 1.2, kind: .donkey, facing: $0.rot + 2.1) }
    }
    static func tether(_ well: (at: Vec2, rot: Double)) -> Vec2 { buildingPoint(Frame(x: well.at.x, z: well.at.z, rot: well.rot), 5.2, 1.2) }

    init(_ ground: AnimalGround, routes: [Segment], buildings: [Building], yards: [Yard], kinds: Set<AnimalKind>, limit: Int = 24) {
        (self.ground, self.routes, self.buildings, self.yards, self.limit) = (ground, routes, buildings, yards, limit)
        self.kinds = AnimalKind.allCases.filter(kinds.contains)
        // With the region around it the village has no edge: every town has its hens and its donkeys.
        world = ground.physics.terrain.region != nil ? .infinity : ground.physics.terrain.size / 2 - GameSimulation.margin
    }

    /// Animals also live here from now on, such as those of people who camp away from any house.
    func add(_ yard: Yard) {
        if yards.contains(where: { $0.kind == yard.kind && distance($0.at, yard.at) < 0.1 }) { return }
        yards.append(yard)
        cache.removeAll { $0.sector == Sector(x: Self.floors(yard.at.x, Self.size), z: Self.floors(yard.at.z, Self.size)) }
        cell = nil
    }

    /// Animals also live here from now on, such as those of people who camp away from any house.
    func add(_ yard: Yard) {
        if yards.contains(where: { $0.kind == yard.kind && distance($0.at, yard.at) < 0.1 }) { return }
        yards.append(yard)
        cache.removeAll { $0.sector == Sector(x: Self.floors(yard.at.x, Self.size), z: Self.floors(yard.at.z, Self.size)) }
        cell = nil
    }

    private static func hash(_ s: String) -> UInt32 { s.utf16.reduce(2166136261) { ($0 ^ UInt32($1)) &* 16777619 } }
    private static func floors(_ v: Double, _ step: Double) -> Int { Int((v / step).rounded(.down)) }

    /// Chooses again whenever he enters another patch of 16 m. True when the animals around him may have changed.
    @discardableResult
    func update(_ player: Vec2, occupied: AnimalGround.Occupied?) -> Bool {
        guard player.x.isFinite, player.z.isFinite else { return false }
        let here = Sector(x: Self.floors(player.x, Self.step), z: Self.floors(player.z, Self.step)), changed = here != cell
        let centre = Vec2((Double(here.x) + 0.5) * Self.step, (Double(here.z) + 0.5) * Self.step), r2 = Self.reach * Self.reach
        if changed { cell = here; desired = sectors(around: centre) }
        var loads = 0
        for s in desired {
            if let i = cache.firstIndex(where: { $0.sector == s }) { cache.append(cache.remove(at: i)); continue }
            if loads < Self.loadsPerUpdate { cache.append((s, generate(s))); loads += 1 }
        }
        guard changed || loads > 0 else { return false }
        while cache.count > Self.cachedSectors, let i = cache.firstIndex(where: { !desired.contains($0.sector) }) { cache.remove(at: i) }
        remember()
        let away = Set(moved.map(\.id))
        let local = desired.flatMap { s in cache.first { $0.sector == s }?.animals ?? [] }
        let candidates = (moved + local.filter { !away.contains($0.id) }).filter { squared($0.pos, centre) <= r2 }
            .sorted { (squared($0.pos, centre), $0.id) < (squared($1.pos, centre), $1.id) }
        // The one that walks with him has left its birthplace: it stays, and never twice.
        let reserved = animals.filter { $0.cue?.isAccompanied == true && squared($0.pos, player) <= r2 }
        let leading = reserved.filter { $0.cue!.isLeading } + reserved.filter { !$0.cue!.isLeading }
        var next: [Animal] = []
        let previous = Set(animals.map(\.id))
        for a in leading + candidates where next.count < limit {
            // Nobody appears inside a person who stands in the street.
            if !previous.contains(a.id), occupied?(a.pos.x, a.pos.z, a.radius) == true { continue }
            if next.contains(where: { $0.id == a.id || distance(a.pos, $0.pos) < a.radius + $0.radius + 0.03 }) { continue }
            next.append(a)
        }
        animals = next
        return true
    }

    private func sectors(around c: Vec2) -> [Sector] {
        var list: [(sector: Sector, d: Double)] = []
        let size = Self.size, reach = Self.reach
        for z in Self.floors(c.z - reach, size)...Self.floors(c.z + reach, size) {
            for x in Self.floors(c.x - reach, size)...Self.floors(c.x + reach, size) {
                let s = Sector(x: x, z: z), x0 = Double(x) * size, z0 = Double(z) * size
                guard isInWorld(s) else { continue }
                let dx = max(x0 - c.x, 0, c.x - x0 - size), dz = max(z0 - c.z, 0, c.z - z0 - size)
                if dx * dx + dz * dz <= reach * reach { list.append((s, squared(Vec2(x0 + size / 2, z0 + size / 2), c))) }
            }
        }
        return list.sorted { ($0.d, $0.sector.x, $0.sector.z) < ($1.d, $1.sector.x, $1.sector.z) }.prefix(Self.loadedSectors).map(\.sector)
    }

    private func isInWorld(_ s: Sector) -> Bool {
        let x0 = Double(s.x) * Self.size, z0 = Double(s.z) * Self.size
        return x0 < world && z0 < world && x0 + Self.size > -world && z0 + Self.size > -world
    }

    private func remember() {
        for a in animals where a.kind == .donkey && (a.cue?.isAccompanied == true || moved.contains { $0 === a }) {
            moved.removeAll { $0.id == a.id }
            moved.append(a)
        }
        while moved.count > limit {
            let a = moved.removeFirst(), born = Sector(x: Self.floors(a.birthplace.x, Self.size), z: Self.floors(a.birthplace.z, Self.size))
            if let i = cache.firstIndex(where: { $0.sector == born }), let k = cache[i].animals.firstIndex(where: { $0 === a }) { cache[i].animals[k] = a.reborn() }
        }
    }

    // MARK: The animals of one square

    private func generate(_ sector: Sector) -> [Animal] {
        guard isInWorld(sector) else { return [] }
        let size = Self.size, x0 = Double(sector.x) * size, z0 = Double(sector.z) * size
        func touches(_ x: Double, _ z: Double, _ rx: Double, _ rz: Double) -> Bool {
            Self.floors(x - rx, size) <= sector.x && Self.floors(x + rx, size) >= sector.x && Self.floors(z - rz, size) <= sector.z && Self.floors(z + rz, size) >= sector.z
        }
        let houses = buildings.filter { b in let r = hypot(b.w, b.d) / 2 + 40; return touches(b.x, b.z, r, r) }
        let yards = self.yards.filter { touches($0.at.x, $0.at.z, $0.radius, $0.radius) }
        let routes = self.routes.filter { touches(($0.ax + $0.bx) / 2, ($0.az + $0.bz) / 2, abs($0.ax - $0.bx) / 2 + 25, abs($0.az - $0.bz) / 2 + 25) }
        func inSector(_ p: Vec2, _ r: Double) -> Bool {
            p.x >= x0 + r + 0.05 && p.x < x0 + size - r - 0.05 && p.z >= z0 + r + 0.05 && p.z < z0 + size - r - 0.05
        }
        func isValid(_ p: Vec2, _ r: Double) -> Bool {
            guard inSector(p, r) else { return false }
            var low = Double.infinity, high = -Double.infinity, points: [Vec2] = []
            for (dx, dz) in [(0.0, 0.0), (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)] {
                let q = Vec2(p.x + dx * r, p.z + dz * r)
                guard ground.isInside(q.x, q.z) else { return false }
                let y = ground.height(q.x, q.z)
                low = min(low, y); high = max(high, y)
                points.append(q)
            }
            if low < 0.25 || high - low > max(0.18, r * 0.9) { return false }
            // No grazing at the edge of a drop.
            let ex = ground.height(p.x + 2, p.z) - ground.height(p.x - 2, p.z), ez = ground.height(p.x, p.z + 2) - ground.height(p.x, p.z - 2)
            if hypot(ex, ez) / 4 > 0.45 { return false }
            if routes.contains(where: { distanceToSegment(p.x, p.z, $0) < $0.r + r + 0.5 }) { return false }
            for b in houses {
                let q = localPoint(b, p.x, p.z)
                if abs(q.x) < b.w / 2 + r + 0.3 && abs(q.z) < b.d / 2 + r + 0.3 { return false }
            }
            return !ground.isBlocked(p.x, p.z, r) && !points.contains { ground.isBlocked($0.x, $0.z) }
        }
        var list: [Animal] = []
        func add(_ kind: AnimalKind, _ slot: Int, _ p: Vec2, facing: Double?) -> Bool {
            let id = "fauna:\(Self.seed):\(sector.name):\(kind.rawValue):\(slot)"
            var random = SeededRandom(Self.hash(id))
            let scale = 0.85 + random.next() * 0.3, r = kind.radius * scale
            guard isValid(p, r), !list.contains(where: { distance($0.pos, p) < $0.radius + r + 0.08 }) else { return false }
            _ = random.next()
            let heading = random.next() * 2 * .pi, seed = Int(random.next() * Double(0x7fffffff))
            list.append(Animal(id: id, kind: kind, scale: scale, seed: seed, pos: p, y: ground.height(p.x, p.z), heading: facing ?? heading))
            return true
        }
        for kind in kinds {
            var random = SeededRandom(Self.hash("\(Self.seed):\(sector.name):\(kind.rawValue):homes"))
            // They live in front of the houses.
            let anchors = houses.map { buildingPoint($0, 0, $0.d / 2 + 4) }.filter { inSector($0, 2) }.sorted { ($0.x, $0.z) < ($1.x, $1.z) }
            let preferred = yards.filter { $0.kind == kind && inSector($0.at, 1) }
            if anchors.isEmpty && preferred.isEmpty { continue }
            let count = kind == .chicken ? 3 : 1, r = kind.radius * 1.15
            for group in 0..<min(kind == .chicken ? 4 : 2, anchors.count + preferred.count) {
                let yard = group < preferred.count ? preferred[group] : nil
                var home: Vec2?
                for attempt in 0..<48 where home == nil {
                    if let yard, attempt < 24 {
                        let radius = yard.radius * (Double(attempt) / 23).squareRoot(), yaw = Double(attempt) * 2.39996323
                        let p = Vec2(yard.at.x + sin(yaw) * radius, yard.at.z + cos(yaw) * radius)
                        if isValid(p, r), list.allSatisfy({ distance($0.pos, p) > r + $0.radius + 0.18 }) { home = p }
                        continue
                    }
                    if anchors.isEmpty { break }
                    let anchor = anchors[Int(random.next() * Double(anchors.count))]
                    let x = anchor.x + (random.next() - 0.5) * 7, z = anchor.z + (random.next() - 0.5) * 7
                    if isValid(Vec2(x, z), r) { home = Vec2(x, z) }
                }
                guard let home else { continue }
                for member in 0..<count {
                    for _ in 0..<24 {
                        let theta = random.next() * 2 * .pi, spread = member == 0 ? 0 : random.next().squareRoot() * 2.5
                        let p = Vec2(home.x + sin(theta) * spread, home.z + cos(theta) * spread)
                        if add(kind, group * count + member, p, facing: yard.map { $0.facing + Double(member - 1) * 0.32 }) { break }
                    }
                }
            }
        }
        return list
    }
}

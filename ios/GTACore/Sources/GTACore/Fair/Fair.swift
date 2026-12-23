// The market of the reference film: counters against the walls of the houses on both sides of the way to the beach, under awnings
// stretched from the wall, with their baskets and sacks on the ground, and carts at rest. The web version only has the stalls in the
// gaps between the houses.
import Foundation

enum Market {
    static let tabletop = 0.864
    static let lots: [(x: Double, z: Double)] = [-0.666, 0, 0.672].enumerated().map { ($1, 0.023 + cos(Double($0) * 4) * 0.033) }
    /// Undyed wool, saffron, madder and the ochres between them.
    static let dyes: [UInt32] = [0xe6a05a, 0xf0d9ae, 0xd98a52, 0xf3e6cb, 0xe9c06c, 0xcf7f5f, 0xe8cfae]
    /// What each trade is for the physics, and half its size.
    static let kinds: [Service: (kind: ObjectKind, half: Point3)] = [
        .bakery: (.bread, Point3(x: 0.302, y: 0.095, z: 0.302)), .fish: (.fish, Point3(x: 0.302, y: 0.068, z: 0.302)), .fruit: (.fruit, Point3(x: 0.302, y: 0.126, z: 0.302)),
        .grains: (.grain, Point3(x: 0.288, y: 0.126, z: 0.288)), .potter: (.pitcher, Point3(x: 0.175, y: 0.245, z: 0.17))]
    static let goods: [Service: String] = [.bakery: "Mesa do pão", .fish: "Mesa de pescados", .fruit: "Banca de frutas", .grains: "Banca de grãos", .potter: "Oficina de cerâmica"]

    /// Beside the line of the way, for him and whoever comes with him.
    static let lane = 1.12
}

extension Furnisher {
    /// Metres from the line of the way, and how far along it.
    private func beside(_ way: [Segment], _ p: Vec2) -> (away: Double, along: Double) {
        var best = (away: Double.infinity, along: 0.0), gone = 0.0
        for s in way {
            let dx = s.bx - s.ax, dz = s.bz - s.az, l = hypot(dx, dz)
            guard l > 0 else { continue }
            let k = max(0, min(l, ((p.x - s.ax) * dx + (p.z - s.az) * dz) / l)), d = hypot(p.x - s.ax - k * dx / l, p.z - s.az - k * dz / l)
            if d < best.away { best = (d, gone + k) }
            gone += l
        }
        return best
    }

    /// Counters against the walls beside `way`. `dense` metres from its beginning every wall may have one, then those of every other stretch of 32 m.
    mutating func market(_ homes: [Building], along way: [Segment], dense: Double, district: String) {
        let kinds: [Service] = [.fish, .bakery, .fruit, .fish, .grains, .potter, .fish, .fruit, .bakery]
        // From the beginning of the way, so that the first ones choose first.
        let all = homes.map { (b: $0, side: beside(way, Vec2($0.x, $0.z))) }
        let near = all.filter { $0.side.away < 11 }.sorted { $0.side.along < $1.side.along }
        var step = 0
        for (b, side) in near {
            // Dense at first, then in groups down to the lake.
            guard side.along < dense || Int(side.along / 32) % 2 == 1 else { continue }
            for wall in 0..<4 {
                let turn = b.rot + Double(wall) * .pi / 2, isSide = wall % 2 == 1, long = isSide ? b.d : b.w, deep = (isSide ? b.w : b.d) / 2
                let to = Frame(x: b.x, z: b.z, rot: turn)
                guard beside(way, buildingPoint(to, 0, deep + 0.6)).away < 6.2 else { continue }
                var t = -long / 2 + 1.12
                while t <= long / 2 - 1.12 {
                    let p = buildingPoint(to, t, deep + 0.5), away = beside(way, p).away
                    if random.next() > 0.1, stall(kinds[step % kinds.count], p, turn, district, room: away - Market.lane, wall: b.y + b.h) {
                        step += 1
                        t += 2.75
                    } else if away - Market.lane > 0.42, counter(kinds[step % kinds.count], buildingPoint(to, t, deep + 0.36), turn) {
                        step += 1
                        t += 1.5
                    } else { t += 0.22 }
                }
            }
        }
    }

    mutating func carts(along way: [Segment], every: Double) {
        var gone = 0.0, next = 12.0
        for s in way {
            let length = hypot(s.bx - s.ax, s.bz - s.az)
            guard length > 1 else { continue }
            let dx = (s.bx - s.ax) / length, dz = (s.bz - s.az) / length
            var d = 1.0
            while d < length - 2.5 {
                if gone + d > next, pause(s.ax + dx * d, s.az + dz * d, dx, dz) { next = gone + d + every * (0.8 + 0.4 * random.next()) }
                d += 0.6
            }
            gone += length
        }
    }

    /// The back of the counter is against a wall whose top is `wall`; `rot` turns its front away from it. `room` is how far the poles may stand before it.
    mutating func stall(_ kind: Service, _ p: Vec2, _ rot: Double, _ district: String, room: Double, wall: Double) -> Bool {
        let (x, z) = (p.x, p.z), frame = Frame(x: x, z: z, rot: rot)
        let depth = max(1.16, min(1.95, room + 0.42)), ahead = depth - 0.46
        let middle = buildingPoint(frame, 0, (ahead - 0.4) / 2), area = Footprint(x: middle.x, z: middle.z, hx: 1.12, hz: (ahead + 0.4) / 2, rot: rot)
        guard plot.isFree(area, 0.03) else { return false }
        let range = footprintHeightRange(terrain, Building(x: x, z: z, w: 1.9, d: 0.8, rot: rot))
        guard range.min > 0.4, range.max - range.min < 0.36 else { return false }
        let y = range.max + 0.012, foot = range.min, size = Float3(0.86, 0.93, 0.84), top = Market.tabletop * 0.93
        // The merchant stands at one end of the counter.
        var end = 0.0
        for side in random.next() < 0.5 ? [-1.0, 1] : [1.0, -1] where end == 0 {
            let q = buildingPoint(frame, side * 1.36, 0.02)
            if plot.isFree(Footprint(x: q.x, z: q.z, hx: 0.3, hz: 0.3, rot: rot), 0) { end = side }
        }
        guard end != 0 else { return false }
        func solid(_ u: Double, _ v: Double, _ hx: Double, _ hz: Double, _ top: Double) -> Obstacle {
            let p = buildingPoint(frame, u, v)
            return Obstacle(x: p.x, z: p.z, hx: hx, hz: hz, rot: rot, bottom: foot - 0.1, top: top)
        }
        var colliders = [solid(0, 0, 0.95, 0.39, y + top)]
        for u in [-1.1, 1.1] { colliders.append(solid(u, ahead - 0.05, 0.05, 0.05, y + 2.2)) }
        let id = stations.count
        stations.append(Station(id: id, kind: kind, frame: frame, y: y, merchant: buildingPoint(frame, end * 1.36, 0.02), approach: buildingPoint(frame, 0, 1.0), colliders: colliders,
                                canopy: true, district: district))
        let whole = buildingPoint(frame, end * 0.2, (ahead - 0.4) / 2)
        plot.take(Footprint(x: whole.x, z: whole.z, hx: 1.42, hz: (ahead + 0.5) / 2, rot: rot))
        for c in colliders { dressing.stop(c) }

        // ---- the furniture
        let turn = Rotation3(yaw: rot), dye = Market.dyes[(id * 3 + Int(random.next() * 2)) % Market.dyes.count]
        func on(_ u: Double, _ v: Double, _ h: Double) -> Point3 { Point3(buildingPoint(frame, u, v), y: h) }
        func ground(_ u: Double, _ v: Double) -> Point3 { let p = buildingPoint(frame, u, v); return Point3(p, y: terrain.heightAt(p)) }
        dressing.lay("Mercado / table", at: on(0, 0, y), turn, size: size, far: 80)
        dressing.lay("Mercado / cloth", at: on(0, 0, y), turn, size: size, tone: id % 3 == 0 ? 0xe8d9bd : id % 3 == 1 ? 0xf4ecdc : 0xd9b38c, far: 66)
        // From just under the top of the wall down to two poles.
        let high = max(0.86, min(1.12, (wall - 0.1 - y) / 2.72)), cover = Float3(0.71, Float(high), Float(depth / 2.75)), across = ahead - depth / 2
        dressing.hang(id, at: on(0, across, y + (random.next() - 0.5) * 0.08), turn, size: cover, tone: dye, change: 34, far: 190)
        dressing.lay("Feira / estacas", at: on(0, across, y), turn, size: cover, far: 80)
        let cloth = buildingPoint(frame, 0, across)
        dressing.screen(Obstacle(x: cloth.x, z: cloth.z, hx: 1.2, hz: depth / 2, rot: rot, bottom: y + 1.95 * high, top: y + 2.72 * high))
        let name = Market.goods[kind]!
        for (i, lot) in Market.lots.enumerated() {
            let twist = (random.next() - 0.5) * 0.3
            let (what, half) = Market.kinds[kind]!
            dressing.set(what, at: on(lot.x * 0.86, lot.z, y + top), yaw: rot + twist, half: Point3(x: half.x * 0.86, y: half.y * 0.86, z: half.z * 0.86), stops: false,
                         [Dressing.Part(name: "\(name) · \(i + 1)", scale: 0.86)])
        }

        // ---- on the ground at the ends of the counter
        for side in [-end] {
            let roll = random.next(), spin = random.next() * 6.28
            func low(_ what: ObjectKind, _ u: Double, _ v: Double, _ half: Point3, _ parts: [Dressing.Part]) {
                dressing.set(what, at: ground(side * u, v), yaw: spin + u * 7 + v * 5, half: half, parts)
            }
            func basket(_ u: Double, _ v: Double, _ content: String, _ lift: Double = 0.215) {
                low(kind == .fish ? .fish : kind == .grains ? .grain : .fruit, u, v, Point3(x: 0.27, y: 0.155, z: 0.27),
                    [Dressing.Part(name: "Feira / cesto", scale: 1.12), Dressing.Part(name: content, lift: lift, scale: 0.8, far: 30)])
            }
            func sack(_ u: Double, _ v: Double, isOpen: Bool, _ scale: Double, _ tone: UInt32) {
                low(.sack, u, v, isOpen ? Point3(x: 0.26 * scale, y: 0.28 * scale, z: 0.26 * scale) : Point3(x: 0.42 * scale, y: 0.19 * scale, z: 0.32 * scale),
                    [Dressing.Part(name: isOpen ? "Feira / saco aberto" : id % 2 == 0 ? "Feira / saco" : "Feira / saco 2", scale: scale, tone: tone)])
            }
            func coil(_ u: Double, _ v: Double) {
                low(.coil, u, v, Point3(x: 0.36, y: 0.03, z: 0.31), [Dressing.Part(name: "Rolos de corda", lift: 0.02, scale: 1.2)])
            }
            switch kind {
            case .grains where roll < 0.75, .bakery where roll < 0.45:
                sack(1.24, 0.42, isOpen: true, 1, 0xffffff)
                sack(1.27, -0.2, isOpen: false, 0.8, 0xe9dcc4)
            case .potter:
                for (i, v) in [-0.5, 0.05, 0.58].enumerated() {
                    low(.pitcher, 1.22 + 0.06 * Double(i % 2), v * 0.8, Point3(x: 0.19, y: 0.25, z: 0.18), [Dressing.Part(name: "Oficina de cerâmica · \((i + id) % 3 + 1)", scale: 1.12)])
                }
            case .fish:
                basket(1.27, 0.32, "Mesa de pescados · \(id % 3 + 1)")
                if roll < 0.6 { basket(1.26, -0.3, "Mesa de pescados · \((id + 1) % 3 + 1)") } else { coil(1.25, -0.24) }
            default:
                basket(1.27, 0.36, "\(name) · \(id % 3 + 1)", 0.2)
                if roll < 0.5 { basket(1.27, -0.26, "\(name) · \((id + 1) % 3 + 1)", 0.2) } else { sack(1.27, -0.28, isOpen: false, 0.72, 0xe2cda8) }
            }
        }
        return true
    }

    /// A narrow table against a wall where no merchant fits, with two baskets of the house on it.
    mutating func counter(_ kind: Service, _ p: Vec2, _ rot: Double) -> Bool {
        guard let g = claim(Footprint(x: p.x, z: p.z, hx: 0.66, hz: 0.34, rot: rot), top: 0, fall: 0.3, pad: 0.03) else { return false }
        let y = g.max + 0.01, turn = Rotation3(yaw: rot), size = Float3(0.6, 0.86, 0.68), top = Market.tabletop * 0.86, frame = Frame(x: p.x, z: p.z, rot: rot)
        dressing.lay("Mercado / table", at: Point3(p, y: y), turn, size: size, far: 60)
        if random.next() < 0.7 { dressing.lay("Mercado / cloth", at: Point3(p, y: y), turn, size: size, tone: Market.dyes[Int(random.next() * 6.99)], far: 60) }
        dressing.stop(Obstacle(x: p.x, z: p.z, hx: 0.6, hz: 0.3, rot: rot, bottom: g.min - 0.1, top: y + top))
        let (what, half) = Market.kinds[kind]!, name = Market.goods[kind]!, first = Int(random.next() * 2.99), scale = 0.84
        for (i, u) in [-0.29, 0.29].enumerated() {
            dressing.set(what, at: Point3(buildingPoint(frame, u, 0), y: y + top), yaw: rot + random.next() - 0.5, half: Point3(x: half.x * scale, y: half.y * scale, z: half.z * scale), stops: false,
                         [Dressing.Part(name: "\(name) · \((first + i) % 3 + 1)", scale: scale)])
        }
        return true
    }

    /// A cart beside the lane, loaded, with its shafts on the ground.
    mutating func pause(_ x: Double, _ z: Double, _ dx: Double, _ dz: Double) -> Bool {
        for side in random.next() < 0.5 ? [-1.0, 1] : [1.0, -1] {
            for off in stride(from: 2.05, through: 5.4, by: 0.19) {
                let p = Vec2(x + side * off * dz, z - side * off * dx), rot = atan2(-dx, -dz) + side * 0.16 + (side > 0 ? .pi : 0)
                let area = Footprint(x: p.x, z: p.z, hx: 0.86, hz: 2.1, rot: rot)
                guard plot.isFree(area, 0.12) else { continue }
                let y = terrain.heightAt(p), ahead = buildingPoint(Frame(x: p.x, z: p.z, rot: rot), 0, -1.4), behind = buildingPoint(Frame(x: p.x, z: p.z, rot: rot), 0, 1.0)
                let slope = atan2(terrain.heightAt(ahead) - terrain.heightAt(behind), 2.4), lean = 0.16
                let turn = Rotation3(yaw: rot) * .aroundX(slope - lean), base = Point3(p, y: y - 0.02)
                dressing.lay("Feira / carroça", at: base, turn, far: 120)
                func load(_ shape: String, _ u: Double, _ v: Double, _ h: Double, _ spin: Double, scale: Double = 1, tone: UInt32 = 0xffffff) {
                    let q = turn.turning(Point3(x: u, y: h, z: v))
                    dressing.lay(shape, at: Point3(x: base.x + q.x, y: base.y + q.y, z: base.z + q.z), turn * Rotation3(yaw: spin), scale: scale, tone: tone, far: 60)
                }
                load("Feira / saco", -0.12, 0.42, 0.715, 0.3)
                load("Feira / saco 2", 0.1, 0.02, 0.715, 2.8, tone: 0xe6d3b2)
                load("Feira / saco", 0, 0.24, 1.0, 1.2, scale: 0.86, tone: 0xf0e4cc)
                load("Feira / cesto", -0.18, -0.5, 0.715, 0.8, scale: 1.05)
                load("Banca de frutas · 2", -0.18, -0.5, 0.92, 0, scale: 0.8)
                plot.take(Footprint(x: p.x, z: p.z, hx: 0.95, hz: 2.25, rot: rot))
                dressing.stop(Obstacle(x: p.x, z: p.z, hx: 0.74, hz: 0.88, rot: rot, bottom: y - 0.3, top: y + 1.12))
                dressing.stop(Obstacle(x: ahead.x, z: ahead.z, hx: 0.38, hz: 0.95, rot: rot, bottom: y - 0.3, top: y + 0.5))
                return true
            }
        }
        return false
    }
}

extension StreetPlan {
    /// The same street with the stalls of the fair, their merchants and buyers.
    public init(_ plan: StreetPlan, in world: Cafarnaum) {
        let floors = world.dressing.floors, solids = world.dressing.footing.filter { o in !floors.contains { $0.x == o.x && $0.z == o.z && $0.top == o.top } }
        (terrain, homes, routes) = (plan.terrain, plan.homes, plan.routes)
        market = plan.market + world.stalls.enumerated().map { $1.numbered(plan.market.count + $0) }
        obstacles = plan.obstacles + solids
        exterior = plan.exterior + solids
        (work, worktops, story, harbor, teaching, region) = (plan.work, plan.worktops, plan.story, plan.harbor, plan.teaching, plan.region)
        (fairs, firstOfFair) = (world.furnishing?.fairs ?? [], plan.market.count)
        (labours, self.floors) = (world.dressing.labours, floors)
    }
}

extension Station {
    func numbered(_ id: Int) -> Station {
        Station(id: id, kind: kind, frame: Frame(x: x, z: z, rot: rot), y: y, merchant: merchant, approach: approach, colliders: colliders, canopy: canopy, district: district)
    }
}

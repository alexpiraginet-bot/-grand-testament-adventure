// The whole world furnished: which places there are and in what order they take their ground. The beach and the market of the story
// come first, then the houses, then the other towns and the roads between them.
import Foundation

struct Furnishing {
    let stations: [Station], boats: [Vec2], fairs: [Fairway]
    var dressing: Dressing

    init(_ t: Terrain, _ s: SceneryFile.Solids, homes: [Building], routes: [Segment], free: [Segment] = [], dwellings: [Dwelling] = [], galilee: Galilee?, home: Dwelling? = nil) {
        var f = Furnisher(t, seed: 1163)
        let points = t.meta.points, start = WorldMeta.point(points.start), beach = WorldMeta.point(points.beach)
        func boxes(_ lists: [[[Double]]]) -> [Obstacle] { lists.flatMap { $0.map(Obstacle.init(baked:)) } }

        // ---- what stands in Capernaum
        for o in boxes([s.homes, s.village, s.harbor, s.loose, s.later]) {
            // Behind and before the tables of the village stand their merchants and buyers.
            let isTable = abs(o.hx - 1.107) < 0.01 && abs(o.hz - 0.464) < 0.01
            f.plot.take(Footprint(x: o.x, z: o.z, hx: o.hx, hz: o.hz + (isTable ? 0.95 : 0), rot: o.rot))
        }
        for o in boxes([s.doors]) { f.plot.take(Footprint(x: o.x, z: o.z, hx: o.hx + 0.16, hz: o.hz + 0.3, rot: o.rot)) }
        for r in s.roots { f.plot.take(Footprint(x: r[0], z: r[1], hx: r[2] + 0.1, hz: r[2] + 0.1, rot: 0)) }
        for y in AnimalHerd.yards(start: start) { f.plot.take(Footprint(x: y.at.x, z: y.at.z, hx: y.radius, hz: y.radius, rot: 0)) }
        f.plot.take(Footprint(x: start.x, z: start.z, hx: 3, hz: 3, rot: 0))
        let story = s.story.map { Segment(ax: $0[0], az: $0[1], bx: $0[2], bz: $0[3], r: $0[4]) }
        for l in routes + story + districtStreets { f.plot.keep(Segment(ax: l.ax, az: l.az, bx: l.bx, bz: l.bz, r: min(l.r, Market.lane))) }
        for l in free { f.plot.keep(l) }
        // The roads of the region begin inside the village.
        for l in galilee?.lanes ?? [] {
            for (a, b) in zip(l.points, l.points.dropFirst()) { f.plot.keep(Segment(ax: a.x, az: a.z, bx: b.x, bz: b.z, r: min(1.5, l.width / 2))) }
        }
        // An animal that can be ridden gets out of its yard.
        for y in AnimalHerd.yards(start: start) {
            let feet = routes.map { l -> Vec2 in
                let dx = l.bx - l.ax, dz = l.bz - l.az, long = dx * dx + dz * dz
                let k = clamp(((y.at.x - l.ax) * dx + (y.at.z - l.az) * dz) / max(long, 1e-9), 0, 1)
                return Vec2(l.ax + dx * k, l.az + dz * k)
            }
            let out = feet.min { squared($0, y.at) < squared($1, y.at) }
            if let out { f.plot.keep(Segment(ax: y.at.x, az: y.at.z, bx: out.x, bz: out.z, r: 1.3)) }
        }
        var way: [Segment] = []
        for l in routes { way.append(l); if l.bx == beach.x && l.bz == beach.z { break } }

        // ---- the beach
        let calls = [points.simao, points.barco_margem].map { p -> CallingStage in
            let at = WorldMeta.point(p)
            return CallingStage(t, at: at, tangent: t.meta.shoreline(at: at))
        }
        f.beach(calls, arrival: beach, way: routes)

        // ---- the market street and the houses
        f.thresholds(boxes([s.doors]), to: way)
        f.sails(homes, along: way, to: 170, every: 7.5)
        f.porches(homes, doors: boxes([s.doors]), along: way + districtStreets, share: 0.55)
        f.trees(along: way, to: 330, every: 17)
        f.stands(along: way, from: 4, to: 112, every: 3.3, close: true, district: "Feira do lago")
        f.market(homes, along: way, dense: 96, district: "Feira do lago")
        f.carts(along: way, every: 38)
        f.stands(along: way, from: 96, to: 300, every: 15, district: "Feira do lago")
        f.households(homes, near: way + districtStreets, share: 0.62, fishing: true)
        let beyond = Array(routes.dropFirst(way.count))
        f.walk(beyond, calls: calls)
        let towns = galilee.map { Self.region($0, &f) } ?? []
        // A rider turns wide: no stairs around the yards.
        for y in AnimalHerd.yards(start: start) { f.plot.take(Footprint(x: y.at.x, z: y.at.z, hx: y.radius + 7, hz: y.radius + 7, rot: 0)) }
        f.flights(dwellings, every: 3)
        for t in galilee?.towns ?? [] { f.flights(t.homes, every: 3) }
        // SynagogueTests asks whether its ground is free.
        let hall = Hall.capernaum(t)
        for o in hall.footprint { f.plot.take(o) }
        f.dressing.found(hall)
        f.placesOfGroupB(dwellings)
        // Fewer on the way of the fishermen than in the market.
        fairs = [Fairway(way: way, length: 320)] + towns + [Fairway(way: beyond, length: 440, gap: 5.5, clear: calls.map(\.at))]
        // Last, so that the numbers of all other loose things stay.
        if let home { HomeHouse.furnish(home, &f.dressing) }
        (stations, dressing, boats) = (f.stations, f.dressing, f.boats)
    }

    private static func region(_ g: Galilee, _ f: inout Furnisher) -> [Fairway] {
        var fairs: [Fairway] = []
        for o in g.footprints { f.plot.take(o, 0.12) }
        for s in g.stations {
            for c in s.colliders { f.plot.take(c) }
            for p in [s.merchant, s.approach].compactMap({ $0 }) { f.plot.take(Footprint(x: p.x, z: p.z, hx: 0.55, hz: 0.55, rot: 0)) }
        }
        func furnish(_ town: GalileeTown, fishing: Bool) {
            let homes = town.homes.map(\.plan), name = town.site.name
            let streets = town.streets.map { s in zip(s.points, s.points.dropFirst()).map { Segment(ax: $0.x, az: $0.z, bx: $1.x, bz: $1.z, r: min(1.5, s.width / 2)) } }
            f.landmarks(town.site.id, town.center, roads: g.lanes.map(\.points))
            // The baked towns have wells that serve; the others get theirs here.
            if town.site.isBeyond { f.fountain(town.center, district: "Praça de " + name) }
            fairs += f.square(town.center, district: name)
            f.heart(town.center, fishing: fishing)
            // The square is where the streets meet; each of them has its market near it.
            for s in streets {
                guard let a = s.first, let b = s.last else { continue }
                let isAway = squared(Vec2(a.ax, a.az), town.center) > squared(Vec2(b.bx, b.bz), town.center)
                let out = isAway ? s.reversed().map { Segment(ax: $0.bx, az: $0.bz, bx: $0.ax, bz: $0.az, r: $0.r) } : s
                f.sails(homes, along: out, to: 90, every: 9)
                f.canopies(along: out, from: 24, to: 70, every: 16)
                f.trees(along: out, to: 160, every: 21)
                f.market(homes, along: out, dense: 60, district: name)
                f.stands(along: out, from: 3, to: 70, every: 6, district: name)
                f.carts(along: out, every: 46)
                fairs.append(Fairway(way: out, length: 72))
            }
            f.households(homes, near: streets.flatMap { $0 }, share: 0.62, fishing: fishing)
        }
        for town in g.towns where !town.site.isBeyond { furnish(town, fishing: true) }
        // ---- the shores of the towns
        for p in PortSite.all {
            let line = waterline(f.terrain, p.at), harbour = [Segment(ax: p.at.x, az: p.at.z, bx: p.at.x, bz: p.at.z, r: 0)]
            if p.id == "port-magdala" { f.harbour(line, pier: p.at) }
            f.shore(line, near: harbour, within: 90)
            f.moles(line, near: harbour, within: 110, every: 60)
            f.reeds(line, thick: p.id == "port-bethsaida" ? 0.66 : 0.42, clear: [p.at], away: 9)
        }
        // ---- the roads
        let centers = g.towns.map(\.center), homes = g.homes.map { Vec2($0.plan.x, $0.plan.z) }
        var built = Set<Int>()
        for h in homes { for i in -1...1 { for j in -1...1 { built.insert(Int((h.x / 24).rounded(.down)) + i + (Int((h.z / 24).rounded(.down)) + j) * 65536) } } }
        let isTown: (Vec2) -> Bool = { p in
            hypot(p.x, p.z - 100) < 330 || centers.contains { distance($0, p) < 30 } || built.contains(Int((p.x / 24).rounded(.down)) + Int((p.z / 24).rounded(.down)) * 65536)
        }
        for r in g.roads.prefix(g.roadsOfTheLake) { f.roadside(r.points, width: r.width, isTown: isTown) }
        // ---- the wider land
        for town in g.towns where town.site.isBeyond {
            furnish(town, fishing: town.site.isAtTheLake)
            for h in town.homes { f.dressing.furnish(h) }
        }
        let beyond = g.roads.dropFirst(g.roadsOfTheLake)
        for r in beyond { f.halts(r.points, width: r.width, isTown: isTown) }
        for r in beyond {
            f.wayside(r.points, width: r.width, isTown: isTown)
            f.roadside(r.points, width: r.width, isTown: isTown)
        }
        return fairs
    }

    /// The edge of the lake around a place, every 6 m, with the water to the same side all along.
    private static func waterline(_ t: Terrain, _ p: Vec2) -> [Vec2] {
        // Towards the lake: down the slope of the wider ground.
        let e = 30.0, gx = t.heightAt(p.x + e, p.z) - t.heightAt(p.x - e, p.z), gz = t.heightAt(p.x, p.z + e) - t.heightAt(p.x, p.z - e), l = hypot(gx, gz)
        guard l > 0.01 else { return [] }
        let out = Vec2(-gx / l, -gz / l), along = Vec2(-out.z, out.x)
        var line: [Vec2] = []
        for k in -14...14 {
            let q = Vec2(p.x + along.x * Double(k) * 6 - out.x * 40, p.z + along.z * Double(k) * 6 - out.z * 40)
            var d = 0.0
            while d < 90, t.heightAt(q.x + out.x * d, q.z + out.z * d) > 0.02 { d += 0.5 }
            if d > 0.5 && d < 90 { line.append(Vec2(q.x + out.x * d, q.z + out.z * d)) }
        }
        return line
    }
}

// The roads between the towns and the way along them: ports of src/galilee-roads.ts, src/galilee-access.ts, src/galilee-sites.ts
// and the numbers of src/galilee-atlas.ts.
import Foundation

public struct GalileeRoad: Codable, Equatable, Sendable {
    public let id, from, to: String
    public let width: Double
    public let points: [Vec2]

    init(id: String, from: String, to: String, width: Double, points: [Vec2]) {
        (self.id, self.from, self.to, self.width, self.points) = (id, from, to, width, points)
    }

    private enum Key: String, CodingKey { case id, from, to, width, points }
    /// Points are written as `[x, z]`, as in src/data/galilee-roads-r17.json.
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        id = try box.decode(String.self, forKey: .id)
        from = try box.decode(String.self, forKey: .from)
        to = try box.decode(String.self, forKey: .to)
        width = try box.decode(Double.self, forKey: .width)
        points = try box.decode([[Double]].self, forKey: .points).map { p in
            guard p.count == 2 else { throw DecodingError.dataCorruptedError(forKey: .points, in: box, debugDescription: "point") }
            return Vec2(p[0], p[1])
        }
    }
    public func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: Key.self)
        try box.encode(id, forKey: .id)
        try box.encode(from, forKey: .from)
        try box.encode(to, forKey: .to)
        try box.encode(width, forKey: .width)
        try box.encode(points.map { [$0.x, $0.z] }, forKey: .points)
    }

    /// The surveyed roads, from the catalogue file of the web game.
    public static func catalogue(_ json: Data) throws -> [GalileeRoad] {
        struct File: Decodable { let trails: [GalileeRoad] }
        return try JSONDecoder().decode(File.self, from: json).trails
    }

    /// From the market of Cafarnaum to the northern junction and to its pier. Only walkers and the map use these two.
    public static let access: [GalileeRoad] = {
        func trail(_ to: String, _ width: Double, _ steps: [(Double, Double)]) -> GalileeRoad {
            GalileeRoad(id: "market-capernaum--" + to, from: "market-capernaum", to: to, width: width, points: [marketSquare] + steps.map { Vec2($0.0, $0.1) })
        }
        return [trail("capernaum", 1.8, northSteps), trail("port-capernaum", 1.9, quaySteps)]
    }()

    private static let northSteps: [(Double, Double)] = [
        (-15.49, 40.66), (-16.08, 40.61), (-16.62, 40.46), (-17.12, 40.21), (-17.56, 39.87), (-17.95, 39.43),
        (-18.77, 38.33), (-19.54, 37.12), (-20.09, 35.81), (-20.42, 34.41), (-23.15, 16.18), (-25.7, 4.29),
        (-25.96, 1.89), (-25.73, -0.51), (-23.84, -9.97), (-23.32, -13.42), (-23.15, -16.9), (-23.15, -54.2),
        (-22.33, -65.68), (-22.11, -67.02), (-21.63, -68.22), (-20.91, -69.3), (-19.94, -70.24), (-19.22, -70.81),
        (-18.43, -71.55), (-17.82, -72.38), (-17.38, -73.29), (-17.12, -74.29), (-17.03, -75.37), (-17.03, -81.74),
        (-18.66, -94.75), (-18.74, -96.93), (-18.44, -99.06), (-17.75, -101.13), (-16.65, -103.7), (-16.13, -105.23),
        (-15.84, -106.83), (-14.16, -122.79), (-14.13, -124.57), (-14.41, -126.34), (-14.55, -126.91), (-14.88, -128.68),
        (-14.99, -130.47), (-14.99, -134.78), (-24, -456),
    ]
    private static let quaySteps: [(Double, Double)] = [
        (1.19, 111.1), (1.34, 111.71), (1.6, 112.28), (1.96, 112.79), (6.81, 118.45), (7.4, 119.23),
        (7.89, 120.07), (8.03, 120.36), (8.55, 121.18), (9.21, 121.87), (18.95, 130.22), (20.32, 131.59),
        (21.38, 133.11), (22.14, 134.76), (22.6, 136.55), (22.75, 138.48), (22.75, 204.21), (22.59, 206.01),
        (22.09, 207.66), (21.27, 209.18), (20.12, 210.57), (18.8, 211.89), (17.85, 213.03), (17.17, 214.28),
        (16.77, 215.65), (16.63, 217.13), (16.63, 221.2), (25.81, 281.38), (25.81, 285.45), (25.62, 288.49),
        (25.07, 291.5), (24.38, 294.22), (23.94, 296.7), (23.83, 299.21), (24.52, 330), (24.36, 356.14175),
    ]
}

/// Free exploration begins here, 2.9 m behind the place where one buys at the first bakery.
public let marketSquare = Vec2(-8.869977523074866, 40.65647140979355)

/// The other towns of the region. The square is where one can stand; the site is the place on the map.
public struct GalileeSite: Equatable, Sendable {
    public let id, name: String
    public let place, square: Vec2

    public static let all = [
        GalileeSite(id: "bethsaida", name: "Betsaida", place: Vec2(5231.5, -3258.7), square: Vec2(5219.5, -3252.7)),
        GalileeSite(id: "tiberias", name: "Tibérias", place: Vec2(-2882.5, 11959.6), square: Vec2(-2692.5, 11959.6)),
        GalileeSite(id: "chorazin", name: "Corazim", place: Vec2(-1038.7, -3371.1), square: Vec2(-1020.7, -3353.1)),
        GalileeSite(id: "magdala", name: "Magdala", place: Vec2(-5744.5, 6014.1), square: Vec2(-5744.5, 6014.1)),
        GalileeSite(id: "gennesaret", name: "Genesaré", place: Vec2(-6336.3, 2287.9), square: Vec2(-6324.3, 2287.9)),
    ]
    /// The settlements of the wider land, as ios/Dados/mundo.json has them. LEIA-ME.md of ios/tools/mundo says how sure each place is.
    public static let beyond = [
        GalileeSite(id: "nazareth", name: "Nazaré", place: Vec2(-25970.4, 19929.6), square: Vec2(-25790, 20180)),
        GalileeSite(id: "cana", name: "Caná", place: Vec2(-25428.2, 6633.6), square: Vec2(-25370, 6770)),
        GalileeSite(id: "nain", name: "Naim", place: Vec2(-21165.2, 27780.9), square: Vec2(-21450, 27950)),
        GalileeSite(id: "daberath", name: "Daberate", place: Vec2(-19117.9, 21084.9), square: Vec2(-19130, 20750)),
        GalileeSite(id: "gadara", name: "Gadara", place: Vec2(9713.2, 25072), square: Vec2(9720, 25000)),
        GalileeSite(id: "gergesa", name: "Gergesa", place: Vec2(7067.5, 6110.8), square: Vec2(6820, 6290)),
    ]
    public static let everywhere = all + beyond
    /// Those that stand on this ground.
    static func known(on terrain: Terrain) -> [GalileeSite] { terrain.wider != nil ? everywhere : all }
    var isBeyond: Bool { Self.beyond.contains { $0.id == id } }
    /// Fish and nets belong to the towns at the lake.
    var isAtTheLake: Bool { !["chorazin", "nazareth", "cana", "nain", "daberath", "gadara"].contains(id) }
}

/// The junctions and arc lengths of a set of roads, measured once, and the shortest way along them.
public final class RoadNetwork {
    private struct Line {
        let road: GalileeRoad
        let at: [Double]
        let low, high: Vec2
        var length: Double { at[at.count - 1] }
        func opposite(_ id: String) -> String { id == road.from ? road.to : road.from }
        func place(_ id: String) -> Double { id == road.from ? 0 : length }
    }
    private struct Marker { let edge: Int; let pos: Vec2; let along: Double }

    /// How far from a road a walk may begin or end.
    static let reach = 720.0

    public let roads: [GalileeRoad]
    private let edges: [Line]
    private let links: [String: [Int]]

    public init(_ roads: [GalileeRoad]) {
        self.roads = roads
        var edges: [Line] = [], links: [String: [Int]] = [:]
        for road in roads where !road.points.isEmpty {
            var at = [0.0], low = road.points[0], high = road.points[0]
            for (a, b) in zip(road.points, road.points.dropFirst()) {
                at.append(at[at.count - 1] + distance(a, b))
                low = Vec2(min(low.x, b.x), min(low.z, b.z))
                high = Vec2(max(high.x, b.x), max(high.z, b.z))
            }
            guard let length = at.last, length.isFinite, length > 0 else { continue }
            links[road.from, default: []].append(edges.count)
            links[road.to, default: []].append(edges.count)
            edges.append(Line(road: road, at: at, low: low, high: high))
        }
        (self.edges, self.links) = (edges, links)
    }

    /// Metres of all the roads together.
    public var metres: Double { edges.reduce(0) { $0 + $1.length } }

    /// The nearest place of a road, also within its long straight stretches.
    private func nearest(_ p: Vec2) -> Marker? {
        var best: Marker?, r2 = Self.reach * Self.reach
        for (n, edge) in edges.enumerated() {
            let ox = max(0, edge.low.x - p.x, p.x - edge.high.x), oz = max(0, edge.low.z - p.z, p.z - edge.high.z)
            if ox * ox + oz * oz > r2 { continue }
            let points = edge.road.points
            for i in 1..<points.count {
                let a = points[i - 1], b = points[i], vx = b.x - a.x, vz = b.z - a.z, l2 = vx * vx + vz * vz
                if l2 == 0 { continue }
                let u = max(0, min(1, ((p.x - a.x) * vx + (p.z - a.z) * vz) / l2))
                let q = Vec2(a.x + vx * u, a.z + vz * u), d2 = squared(p, q)
                if d2 > r2 { continue }
                best = Marker(edge: n, pos: q, along: edge.at[i - 1] + u * (edge.at[i] - edge.at[i - 1]))
                r2 = d2
            }
        }
        return best
    }

    /// The stretch of road between the places nearest to both ends. Empty when no road joins them: a bearing across the lake
    /// must never be taken for a way on foot.
    public func section(_ from: Vec2, _ to: Vec2) -> [Vec2] {
        guard let a = nearest(from), let b = nearest(to) else { return [] }
        let first = edges[a.edge], last = edges[b.edge]
        var cost: [String: Double] = [:], parent: [String: Int] = [:], queue: [String] = []
        func reach(_ id: String, _ c: Double, _ by: Int? = nil) {
            if c >= cost[id] ?? .infinity { return }
            cost[id] = c
            if !queue.contains(id) { queue.append(id) }
            if let by { parent[id] = by }
        }
        reach(first.road.from, a.along)
        reach(first.road.to, first.length - a.along)
        var finish: String?, best = a.edge == b.edge ? abs(a.along - b.along) : .infinity
        while !queue.isEmpty {
            var next: Int?, price = best
            for (i, id) in queue.enumerated() where cost[id]! < price { (next, price) = (i, cost[id]!) }
            guard let next else { break }
            let id = queue.remove(at: next)
            let end = price + (id == last.road.from ? b.along : id == last.road.to ? last.length - b.along : .infinity)
            if end < best { (best, finish) = (end, id) }
            for e in links[id] ?? [] { reach(edges[e].opposite(id), price + edges[e].length, e) }
        }
        guard best.isFinite else { return [] }

        var path = [a.pos]
        func append(_ p: Vec2) { if distance(path[path.count - 1], p) > 1e-6 { path.append(p) } }
        func trim(_ edge: Line, _ x: Double, _ y: Double) {
            let points = edge.road.points
            if x < y {
                for i in points.indices where edge.at[i] > x && edge.at[i] <= y { append(points[i]) }
            } else {
                for i in points.indices.reversed() where edge.at[i] < x && edge.at[i] >= y { append(points[i]) }
            }
        }
        if var node = finish {
            var via: [Int] = []
            while let e = parent[node] {
                via.append(e)
                node = edges[e].opposite(node)
            }
            trim(first, a.along, first.place(node))
            for e in via.reversed() {
                let edge = edges[e], next = edge.opposite(node)
                trim(edge, edge.place(node), edge.place(next))
                node = next
            }
            trim(last, last.place(node), b.along)
        } else {
            trim(first, a.along, b.along)
        }
        append(b.pos)
        return path
    }

    /// The suggestion that a map draws, with both ends. The legs from the pins to the road are bearings, not a way through walls.
    public func shortest(_ from: Vec2, _ to: Vec2) -> [Vec2] {
        var path = section(from, to)
        guard let first = path.first, let last = path.last else { return [from, to] }
        let a = distance(from, first), b = distance(to, last)
        if a + b >= distance(from, to) { return [from, to] }
        if a > 1e-6 { path.insert(from, at: 0) } else { path[0] = from }
        if b > 1e-6 { path.append(to) } else { path[path.count - 1] = to }
        return path
    }
}

/// The beginning of a route that the small round map shows, with the segment that leaves its circle.
public func trailPrefix(_ route: [Vec2], at p: Vec2, radius: Double) -> [Vec2] {
    guard let i = route.dropFirst().firstIndex(where: { squared($0, p) > radius * radius }) else { return route }
    return Array(route[...i])
}

/// Relief of the regional map, north up: 1280 × 1280 pixels of 24 m, four bytes each.
public func galileeRelief(_ field: GalileeField) -> [UInt8] {
    let n = GalileeField.n, side = n - 1
    /// As a canvas stores it: rounded to even, held in range.
    func byte(_ v: Double) -> UInt8 { UInt8(max(0, min(255, v)).rounded(.toNearestOrEven)) }
    var rgba = [UInt8](repeating: 255, count: 4 * side * side)
    for j in 0..<side {
        for i in 0..<side {
            let k = j * n + i, at = (j * side + i) * 4
            let a = Double(field.h[k]), b = Double(field.h[k + 1]), c = Double(field.h[k + n]), d = Double(field.h[k + n + 1])
            let y = 0.25 * (a + b + c + d)
            let east = (b - a + d - c) / GalileeField.step * 0.5, south = (c - a + d - b) / GalileeField.step * 0.5
            let sun = 134 * (0.59 * east + 0.65 * south) / (1 + east * east + south * south).squareRoot()
            let shade = max(-67, min(42, sun)), low = min(a, b, c, d), high = max(a, b, c, d)
            let colour: (Double, Double, Double)
            if y >= 0 {
                let slope = min(1, y / 560), v = shade - ((low / 50).rounded(.down) != (high / 50).rounded(.down) ? 10 : 0)
                colour = (229 - 51 * slope + v, 207 - 53 * slope + v, 165 - 54 * slope + v)
            } else {
                let shallows = max(0, 1 + y / 11), u = shade * 0.35 + (high >= 0 ? 26 : 0)
                colour = (48 + 65 * shallows + u, 102 + 51 * shallows + u, 105 + 39 * shallows + u)
            }
            (rgba[at], rgba[at + 1], rgba[at + 2]) = (byte(colour.0), byte(colour.1), byte(colour.2))
        }
    }
    return rgba
}

extension StreetSpace {
    /// A pair of travellers may walk from `a` to `b`: free of walls, dry, and on a road that climbs gently.
    func roadClear(_ a: Vec2, _ b: Vec2) -> Bool {
        if blocked(a, b) { return false }
        let d = squared(a, b).squareRoot(), n = max(1, Int((d / 8).rounded(.up)))
        var y = height(a)
        if !(y > 0.22) { return false }
        for i in 1...n {
            let u = Double(i), k = Double(n)
            let v = height(i == n ? b : Vec2(a.x + (b.x - a.x) * u / k, a.z + (b.z - a.z) * u / k))
            if !(v > 0.22) || abs(v - y) > 0.32 * d / k + 0.025 { return false }
            y = v
        }
        return true
    }
}

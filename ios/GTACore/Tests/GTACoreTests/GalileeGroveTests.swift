import Foundation
import XCTest
@testable import GTACore

private struct GroveReference: Decodable {
    struct Square: Decodable { let cell: [Int]; let roots, low, rows, edge: [Double]; let samples: [[PeopleReference.Cell]] }
    struct Look: Decodable { let at: [Double]; let frames, pending: Int; let all: [String: [Double]] }
    struct Walk: Decodable { let mobile: Bool; let looks: [Look] }
    let plots: Int
    let squares: [Square]
    let probes: [[Double]]
    let walks: [Walk]
}

final class GalileeGroveTests: XCTestCase {
    private static let reference = try! JSONDecoder().decode(GroveReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/galilee-grove.json"))
    private static let solids = Lake.galilee.footprints + Lake.galilee.stations.flatMap(\.colliders)
    /// Stands for the trees of the village.
    private static func occupied(_ x: Double, _ z: Double, _ r: Double) -> Bool { (x - 702) * (x - 702) + (z + 655) * (z + 655) < (r + 0.4) * (r + 0.4) }
    private func field() -> GroveField { GroveField(Lake.galilee.terrain, lanes: Lake.galilee.lanes, obstacles: Self.solids, occupied: Self.occupied) }

    func testEverySquareGrowsTheSamePlants() {
        let field = field(), farms = FarmField(Lake.galilee.lanes)
        XCTAssertEqual(farms.count, Self.reference.plots)
        for e in Self.reference.squares {
            let c = field.cell(e.cell[0], e.cell[1]), low = field.carpet(c)
            farms.prepare(c, edge: true, field)
            var samples = e.samples[...]
            for (name, mine, sums) in [("roots", c.roots, e.roots), ("low", low, e.low), ("rows", c.rows!, e.rows), ("edge", c.edge!, e.edge)] {
                let what = "\(name) of \(e.cell)"
                XCTAssertEqual(mine.count, Int(sums[0]), what)
                let sum = mine.enumerated().reduce(0.0) { s, p in
                    let q = p.element, place = q.x + 2 * q.y + 3 * q.z, shape = q.wide * 40 + q.tall * 30 + q.yaw * 7 + q.light * 11
                    return s + (place + shape) * Double(p.offset % 5 + 1)
                }
                near(sum, sums[1], 0.02 + abs(sums[1]) * 1e-7, what)
                if mine.count != Int(sums[0]) || e.samples.isEmpty { continue }
                for i in stride(from: 2, to: mine.count, by: 41) {
                    let p = mine[i], s = samples.removeFirst()
                    XCTAssertEqual(s[0].text, p.kind.name, what)
                    XCTAssertEqual(s[11].int, Int(p.hue), what)
                    let own = [p.x, p.y, p.z, p.distantY, p.dx, p.dz, p.yaw, p.wide, p.tall, p.deep, 0, p.light, p.radius, p.reach]
                    for (k, v) in own.enumerated() where k != 10 { near(v, s[k + 1].number, 2e-4, "\(what) \(i) value \(k)") }
                }
            }
            XCTAssert(samples.isEmpty)
        }
    }

    func testTrunksStopAWalkerEverywhere() {
        let field = field()
        for p in Self.reference.probes { XCTAssertEqual(field.blocked(p[0], p[1], p[2]), p[3] == 1, "\(p)") }
        XCTAssertGreaterThan(Self.reference.probes.filter { $0[3] == 1 }.count, 20)
        // Never on a road, in a square or beyond the map.
        for road in Lake.galilee.roads { for (a, b) in zip(road.points, road.points.dropFirst()) { XCTAssertFalse(field.blocked((a.x + b.x) / 2, (a.z + b.z) / 2, road.width / 2)) } }
        for town in Lake.galilee.towns { XCTAssertFalse(field.blocked(town.center.x, town.center.z, 14)) }
        XCTAssertFalse(field.blocked(16750, -5, 0.5))
        XCTAssertFalse(field.blocked(.nan, 0, 0.5))
    }

    func testWhatHeSeesOnTheWay() {
        for walk in Self.reference.walks {
            let grove = GalileeGrove(Lake.galilee, obstacles: Self.solids, mobile: walk.mobile, fields: !walk.mobile, occupied: Self.occupied)
            var last: Vec2?
            for look in walk.looks {
                let to = Vec2(look.at[0], look.at[1])
                for i in 1...look.frames {
                    let u = last == nil ? 1 : Double(i) / Double(look.frames), from = last ?? to
                    grove.update(Vec2(from.x + (to.x - from.x) * u, from.z + (to.z - from.z) * u))
                }
                last = to
                let what = "mobile \(walk.mobile) at \(look.at)"
                XCTAssertEqual(grove.pending, look.pending, what)
                XCTAssertEqual(grove.batches.count, look.all.count)
                for b in grove.batches {
                    let e = look.all["\(b.kind.name) \(b.tier)"]!, label = what + " " + b.name, n = Double(b.pieces.count)
                    XCTAssertEqual(b.pieces.count, Int(e[0]), label)
                    XCTAssertEqual(b.castsShadow, e[6] == 1, label)
                    near(b.pieces.reduce(0) { $0 + Double($1.x) }, e[1], 0.02 + n * 1e-3, label)
                    near(b.pieces.reduce(0) { $0 + Double($1.z) }, e[3], 0.02 + n * 1e-3, label)
                    // The original leaves changes of a centimetre or of one percent for later.
                    near(b.pieces.reduce(0) { $0 + Double($1.y) }, e[2], 0.02 + n * 0.013, label)
                    near(b.pieces.reduce(0) { $0 + Double($1.width) + Double($1.height) }, e[4], 0.02 + n * 0.1, label)
                    if !b.kind.isTree && b.kind != .contact { near(b.pieces.reduce(0) { $0 + Double($1.r + $1.g + $1.b) }, e[5], 0.02 + n * 1e-3, label) }
                }
            }
        }
    }
}

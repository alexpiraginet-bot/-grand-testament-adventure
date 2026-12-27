// The original TypeScript ran in Node 24 and wrote Fixtures/reference.json (ios/tools/gerar-referencias.mjs).
// These tests feed the same inputs to the port and compare the answers.
import XCTest
@testable import GTACore

private struct Reference: Decodable {
    struct Seed: Decodable { let seed: UInt32; let values: [Double] }
    struct Ground: Decodable { let x, z, height, slope, drawn, coarse: Double }
    struct House: Decodable {
        let style: String
        let y, rot, foundation, h, partition, gate: Double
        let counts: [Int]
        let walls, roofs, posts, steps, openings: Double
        let fixtures: [FixtureRow]
    }
    struct FixtureRow: Decodable {
        let kind: String
        let values: [Double]
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            kind = try c.decode(String.self)
            var v: [Double] = []
            while !c.isAtEnd { v.append(try c.decode(Double.self)) }
            values = v
        }
    }
    struct Sample: Decodable {
        let values: [Double]
        let mode: String
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            values = try (0..<9).map { _ in try c.decode(Double.self) }
            mode = try c.decode(String.self)
        }
    }
    struct Walk: Decodable { let points: [[Double]]; let hz: Double; let frames: Int; let trace: [Sample]; let totals: [Int]; let swum: Double }
    struct Springs: Decodable { let dt: Double; let held, moving, boom: [Double] }
    struct Event: Decodable {
        let frame: Int, type: String, mission: Int, filled: Int
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            frame = try c.decode(Int.self)
            type = try c.decode(String.self)
            mission = try c.decode(Int.self)
            filled = try c.decode(Int.self)
        }
    }
    struct Episode: Decodable { let log: [Event]; let hints: [String]; let reading, completedAt: [Double] }
    struct Guide: Decodable { let from: [Double]; let route: [[Double]] }
    let capernaum: [Double]
    let seeds: [Seed]
    let ground: [Ground]
    let routes: [[Double]]
    let townCount: Int
    let lots: [[Double]]
    let dwellings: [House]
    let footprints, moves, rays, columns: [[Double]]
    let leaf: [Double]
    let walks: [Walk]
    let springs: [Springs]
    let sticks: [[Double]]
    let episode: Episode
    let guide: [Guide]
    let cadence: [[Double]]
    let ripples: [UInt8]
}

final class ReferenceTests: XCTestCase {
    private static let ref: Reference = {
        let url = Bundle.module.url(forResource: "Fixtures/reference", withExtension: "json")!
        return try! JSONDecoder().decode(Reference.self, from: Data(contentsOf: url))
    }()
    private var ref: Reference { Self.ref }
    private static let world = try! Shared.world()
    private let t = Shared.terrain

    private func same(_ got: [Double], _ want: [Double], _ eps: Double, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(got.count, want.count, what, file: file, line: line)
        for (i, pair) in zip(got, want).enumerated() { near(pair.0, pair.1, eps, "\(what)[\(i)]", file: file, line: line) }
    }

    func testRandomSequence() {
        for s in ref.seeds {
            var r = SeededRandom(s.seed)
            XCTAssertEqual(s.values.map { _ in r.next() }, s.values)
        }
    }

    func testRipplesMatchTheOriginal() {
        let own = LakeWaves.texels()
        for (i, v) in ref.ripples.enumerated() {
            // A cosine may round the other way in another library.
            XCTAssertLessThanOrEqual(abs(Int(own[i * 211]) - Int(v)), 1, "byte \(i * 211)")
        }
        XCTAssertGreaterThan(ref.ripples.count, 1200)
    }

    func testTerrain() {
        for g in ref.ground {
            near(t.heightAt(g.x, g.z), g.height, 1e-12)
            near(t.slopeAt(g.x, g.z), g.slope, 1e-12)
            near(renderedGroundHeight(t, g.x, g.z), g.drawn, 1e-12)
            near(renderedGroundHeight(t, g.x, g.z, segments: 192), g.coarse, 1e-12)
        }
    }

    func testRoutesAndLots() {
        XCTAssertEqual(Shared.routes.count, ref.routes.count)
        for (s, want) in zip(Shared.routes, ref.routes) { same([s.ax, s.az, s.bx, s.bz, s.r], want, 1e-9, "route") }
        let town = settlementLayout(t, Shared.routes, cx: ref.capernaum[0], cz: ref.capernaum[1])
        XCTAssertEqual(town.count, ref.townCount)
        let all = districts(t, original: town, routes: Shared.routes)
        XCTAssertEqual(all.count, ref.lots.count)
        for (i, (b, want)) in zip(all, ref.lots).enumerated() {
            same([b.x, b.z, b.y, b.w, b.d, b.h, b.foundation, b.rot, Double(b.variant)], want, 1e-9, "lot \(i)")
        }
        for (i, want) in ref.footprints.enumerated() {
            var b = all[i]
            b.rot += 0.37
            let r = footprintHeightRange(t, b, segments: 192)
            same([r.min, r.max], want, 1e-9, "footprint \(i)")
        }
    }

    func testDwellings() {
        func sum(_ list: [Block]) -> Double {
            var total = 0.0
            for b in list { for (i, v) in [b.x, b.z, b.w, b.d, b.bottom, b.top].enumerated() { total += v * Double(i + 1) } }
            return total
        }
        XCTAssertEqual(Self.world.homes.count, ref.dwellings.count)
        for (h, want) in zip(Self.world.homes, ref.dwellings) {
            let what = "house \(h.id)"
            XCTAssertEqual(h.style.rawValue, want.style, what)
            XCTAssertEqual([h.walls.count, h.roofs.count, h.posts.count, h.openings.count, h.fixtures.count, h.steps.count], want.counts, what)
            same([h.plan.y, h.plan.rot, h.plan.foundation, h.plan.h, h.partition, h.gate.x],
                 [want.y, want.rot, want.foundation, want.h, want.partition, want.gate], 1e-9, what)
            same([sum(h.walls), sum(h.roofs), sum(h.posts), sum(h.steps)], [want.walls, want.roofs, want.posts, want.steps], 1e-8, what)
            var openings = 0.0
            for (i, o) in h.openings.enumerated() {
                let weighted = o.x + 2 * o.z + 3 * o.width + 4 * o.bottom + 5 * o.top
                openings += Double(i + 1) * weighted
            }
            near(openings, want.openings, 1e-8, what)
            for (f, row) in zip(h.fixtures, want.fixtures) {
                XCTAssertEqual(f.kind.rawValue, row.kind, what)
                same([f.x, f.z, f.radius, f.h], row.values, 1e-9, what)
            }
        }
        let leaf = doorPose(Self.world.homes[5], 0.37)
        same([leaf.x, leaf.z, leaf.hx, leaf.hz, leaf.rot, leaf.bottom, leaf.top], ref.leaf, 1e-9, "leaf")
    }

    func testCollision() {
        let world = VillagePhysics(Self.world.terrain, homes: Self.world.homes, isHollow: true)
        for (i, m) in ref.moves.enumerated() {
            let to = world.moveBody(Vec2(m[0], m[1]), dx: m[2], dz: m[3], feetY: m[4], grounded: m[5] == 1)
            near(to, Vec2(m[6], m[7]), 1e-8, "move \(i)")
        }
        for (i, r) in ref.rays.enumerated() {
            let end = Point3(x: r[3], y: r[4], z: r[5])
            near(world.ray(Point3(x: r[0], y: r[1], z: r[2]), end, radius: 0.16), r[6], 1e-8, "ray \(i)")
            XCTAssertEqual(world.cameraSolid(end.x, end.y, end.z), r[7] == 1, "camera \(i)")
        }
        for (i, c) in ref.columns.enumerated() {
            near(world.heightAt(c[0], c[1]), c[2], 1e-9, "height \(i)")
            near(world.supportAt(c[0], c[1], feetY: c[2] + 1, grounded: false), c[3], 1e-9, "support \(i)")
            let ceiling = world.ceilingAt(c[0], c[1], feetY: c[2])
            near(ceiling.isFinite ? ceiling : -1, c[4], 1e-9, "ceiling \(i)")
            near(world.riserAt(c[0], c[1], feetY: c[2]), c[5], 1e-9, "riser \(i)")
            XCTAssertEqual(world.blocked(c[0], c[1]), c[6] == 1, "blocked \(i)")
        }
    }

    func testScriptedWalksThroughTheVillage() {
        for (w, want) in ref.walks.enumerated() {
            let physics = VillagePhysics(t, homes: Self.world.homes)
            let motion = Traversal(), points = want.points.map { Vec2($0[0], $0[1]) }
            let body = Walker(pos: points[0], heading: heading(from: points[0], to: points[1]))
            var space = TravelSpace { physics.supportAt($0, $1, feetY: $2, grounded: $3) }
            space.riser = { physics.riserAt($0, $1, feetY: $2) }
            space.ceiling = { physics.ceilingAt($0, $1, feetY: $2) }
            space.move = { physics.moveBody($0, dx: $1, dz: $2, feetY: $3, grounded: $4) }
            space.wave = { 0.028 * sin(0.54 * $0 + 0.21 * $1) }
            motion.runSpeed = webRunSpeed
            motion.reset(body.pos, floor: space.support(body.pos.x, body.pos.z, .infinity, false))
            var next = 1, row = 0
            for i in 0..<want.frames {
                let dx = points[next].x - body.pos.x, dz = points[next].z - body.pos.z
                let length = hypot(dx, dz), l = length == 0 ? 1 : length
                if l < 1.2 && next < points.count - 1 { next += 1 }
                motion.update(1 / want.hz, body, Drive(x: dx / l, z: dz / l, run: i % 400 > 150, jump: i % 97 == 60), space)
                if i % 20 == 19 {
                    let s = want.trace[row]
                    same([body.pos.x, body.pos.z, body.heading, motion.y, motion.vy, motion.vx, motion.vz, motion.stroke, motion.swim],
                         s.values, 1e-6, "walk \(w) frame \(i)")
                    XCTAssertEqual(motion.mode.rawValue, s.mode, "walk \(w) frame \(i)")
                    row += 1
                }
            }
            XCTAssertEqual(row, want.trace.count)
            let n = motion.totals
            XCTAssertEqual([n.jumps, n.falls, n.landings, n.entries, n.kicks, motion.stumbles], want.totals)
            near(n.swum, want.swum, 1e-6)
        }
    }

    func testSpringsStickAndCadence() {
        for s in ref.springs {
            var held = Spring1(x: 3, v: -1), moving = Spring1(x: 2, v: -3), boom = Spring1(x: 1.2)
            for i in 0..<8 {
                let k = Double(i) * 0.1
                held.step(to: 0.4, omega: 14, dt: s.dt)
                moving.step(from: k, to: k + 0.1, omega: 14, dt: s.dt)
                boom.boom(allowed: 4.4 - Double(i) * 0.2, omega: 14, dt: s.dt)
            }
            same([held.x, held.v], s.held, 1e-12, "held")
            same([moving.x, moving.v], s.moving, 1e-12, "moving")
            same([boom.x, boom.v], s.boom, 1e-12, "boom")
        }
        let rest = ScreenPoint(x: 72, y: 712)
        for s in ref.sticks {
            let touch = ScreenPoint(x: s[0], y: s[1]), origin = Joystick.origin(rest: rest, touch: touch)
            let v = Joystick.vector(origin: rest, touch: touch)
            same([origin.x, origin.y, v.x, v.y, v.run ? 1 : 0, v.knob.x, v.knob.y], Array(s[2...]), 1e-12, "stick")
        }
        for c in ref.cadence { same([cadence(c[0]), cadence(c[0], grade: 0.4)], [c[1], c[2]], 1e-12, "cadence \(c[0])") }
    }

    func testEpisode() {
        let ep = Shared.episode, goals = episodeGoals(Shared.meta), start = WorldMeta.point(Shared.meta.points.start)
        XCTAssertEqual(ep.missoes.compactMap { $0.fala.map { readingTime($0.texto) } }, ref.episode.reading)
        var s = MissionState(), hints: [String] = [], log: [String] = []
        _ = s.start()
        for i in 0..<400 where s.phase != .done {
            let pos = i < 5 ? start : goals[s.mission].at
            hints.append(Journey.hint(s, distance: s.distanceToGoal(goals, pos)))
            for e in s.step(ep, goals, pos: pos, groundHeight: t.heightAt(pos), action: i % 3 == 0, dt: 0.1) {
                let name: String, mission: Int
                switch e {
                case .missionStart(let m): (name, mission) = ("mission-start", m)
                case .missionDone(let m): (name, mission) = ("mission-done", m)
                case .line: (name, mission) = ("line", -1)
                case .follow: (name, mission) = ("follow", -1)
                case .episodeDone: (name, mission) = ("episode-done", -1)
                }
                log.append("\(i) \(name) \(mission) \(s.filled)")
            }
        }
        XCTAssertEqual(log, ref.episode.log.map { "\($0.frame) \($0.type) \($0.mission) \($0.filled)" })
        XCTAssertEqual(hints, ref.episode.hints)
        same(s.completedAt, ref.episode.completedAt, 1e-9, "completedAt")
        for g in ref.guide {
            let route = Journey.route(Shared.routes, player: Vec2(g.from[0], g.from[1]), goal: goals[1].at)
            XCTAssertEqual(route.count, g.route.count)
            for (p, want) in zip(route, g.route) { same([p.x, p.z], want, 1e-9, "guide") }
        }
    }
}

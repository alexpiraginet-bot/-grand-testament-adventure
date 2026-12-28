// The prints that feet leave in sand and dust: where, how many, for how long, and how the ground looks them up.
import Foundation
import XCTest
@testable import GTACore

final class FootprintTests: XCTestCase {
    private func fall(_ x: Double, _ z: Double, y: Double = 5, heading: Double = 0, _ sole: Footfall.Sole = .left, speed: Double = 1.4) -> Footfall {
        Footfall(at: Point3(x: x, y: y, z: z), heading: heading, sole: sole, speed: speed)
    }
    private let dry: (Vec2) -> Double = { _ in -9 }

    /// Every body of the game that walks as recorded: each contact is one print, under the sandal that stands there.
    func testEachStepLeavesOnePrintWhereTheSandalStands() throws {
        for man in HeroWalkTests.men {
            let body = try HeroWalkTests.body(man.0, man.1, man.2)
            var s = HeroPoseState(), treads = Treads(), falls: [(at: Vec2, isLeft: Bool, strike: Double)] = [], strikes = 0, down = [true, true], worst = 0.0, turn = 0.0
            for i in 0..<720 {
                // Two seconds on the spot, a walk with a bend, a run and a stop.
                let t = Double(i) / 60, speed = t < 2 ? 0 : t < 7 ? 1.45 : t < 10 ? 3.6 : 0
                if t > 4, t < 5 { s.heading += 0.8 / 60 }
                s.motion.speed = speed
                s.position.x += sin(s.heading) * speed / 60
                s.position.z -= cos(s.heading) * speed / 60
                body.update(1 / 60, s)
                treads.begin()
                let soles = body.soles, new = treads.falls(0, soles)
                for k in 0..<2 {
                    if soles[k].isDown, !down[k], t < 10 { strikes += 1 }
                    down[k] = soles[k].isDown
                }
                for k in new {
                    falls.append((Vec2(soles[k].at.x, soles[k].at.z), k == 0, t))
                    if t > 2.5, t < 10 { turn = max(turn, abs(turnBetween(soles[k].heading, s.heading))) }
                }
                // While a foot carries him flat, its joints are over its print.
                for k in 0..<2 where soles[k].isDown && t > 2.5 && t < 7 {
                    guard let own = falls.last(where: { $0.isLeft == (k == 0) }), t - own.strike > 0.12, t - own.strike < 0.3 else { continue }
                    let a = body.points.ankles[k], b = body.points.balls[k]
                    worst = max(worst, hypot(mix(a.x, b.x, 0.55) - own.at.x, mix(a.z, b.z, 0.55) - own.at.z))
                }
            }
            let walked = falls.filter { $0.strike < 10 }
            XCTAssertEqual(walked.count, strikes, man.0)
            XCTAssertGreaterThan(walked.count, 16, man.0)
            XCTAssertLessThan(worst, 0.05, "\(man.0): o rasto não está debaixo da sandália")
            XCTAssertLessThan(turn, 0.45, "\(man.0): o rasto não aponta para onde ele vai")
            for (a, b) in zip(walked, walked.dropFirst()) where a.strike > 2.8 {
                XCTAssertNotEqual(a.isLeft, b.isLeft, "\(man.0) pisa duas vezes com o mesmo pé")
                XCTAssertGreaterThan(hypot(a.at.x - b.at.x, a.at.z - b.at.z), 0.4, man.0)
            }
        }
    }

    func testWhoStandsLeavesNothingNew() {
        var t = Treads(), sole = Sole(at: Point3(x: 0, y: 0, z: 0), heading: 0, isDown: true)
        t.begin()
        XCTAssertEqual(t.falls(3, [sole]), [], "he was only seen for the first time")
        sole.isDown = false
        t.begin(); XCTAssertEqual(t.falls(3, [sole]), [])
        sole.isDown = true
        t.begin(); XCTAssertEqual(t.falls(3, [sole]), [0])
        t.begin(); XCTAssertEqual(t.falls(3, [sole]), [])
        // He shifts his weight and treads into the same print.
        sole.isDown = false
        t.begin(); _ = t.falls(3, [sole])
        (sole.isDown, sole.at.x) = (true, 0.05)
        t.begin(); XCTAssertEqual(t.falls(3, [sole]), [])
        // Out of sight for a while, and back.
        sole.isDown = false
        t.begin(); _ = t.falls(3, [sole])
        t.begin(); t.begin()
        (sole.isDown, sole.at.x) = (true, 4)
        XCTAssertEqual(t.falls(3, [sole]), [])
    }

    func testTheBottomOfTheLakeKeepsNoPrint() {
        var p = Footprints()
        p.press(fall(0, 0, y: 0.01), isOwn: true, time: 0)
        p.press(fall(0, 1, y: -0.1), isOwn: true, time: 0)
        XCTAssertEqual(p.own.count, 1)
    }

    func testTheSwashWipesThePrintsItReachesAndTheRainThoseOfTheStreet() {
        var p = Footprints()
        for (i, y) in [0.004, 0.05, 6.0].enumerated() { p.press(fall(Double(i), 0, y: y), isOwn: true, time: 0) }
        var lost: [Double: Double] = [:], t = 0.0
        while t < 30 {
            t += 1.0 / 60
            p.update(1.0 / 60, time: t, rain: 0) { _ in 0.014 * sin(t * 0.97) }
            for y in [0.004, 0.05, 6.0] where lost[y] == nil && !p.own.contains(where: { $0.y == y }) { lost[y] = t }
        }
        XCTAssertLessThan(lost[0.004] ?? 99, 9)
        XCTAssertNil(lost[0.05], "a wave of 14 mm does not reach 5 cm")
        XCTAssertNil(lost[6])
        for _ in 0..<(60 * 20) { t += 1.0 / 60; p.update(1.0 / 60, time: t, rain: 1, water: dry) }
        XCTAssertTrue(p.own.isEmpty)
    }

    /// A long walk through a crowd: what is seen of each print changes slowly, also when the room is full.
    func testNoPrintComesOrGoesAtAStroke() {
        for most in [96, 160, 240] {
            var p = Footprints(), before: [Float: Float] = [:], worst: Float = 0, shown = 0, t = 0.0, steps = 0
            for i in 0..<(60 * 100) {
                t += 1.0 / 60
                // He walks in a circle of seven metres, so that his prints stay near; twelve others go up and down.
                if i % 32 == 0 { let a = t * 0.2; p.press(fall(7 * cos(a), 7 * sin(a), Bool(steps % 2 == 0) ? .left : .right), isOwn: true, time: t); steps += 1 }
                if i % 3 == 0 { let k = Double(i / 3 % 12); p.press(fall(-5 + k, -6 + (t * 1.2 + k * 1.3).truncatingRemainder(dividingBy: 12), .right), isOwn: false, time: t) }
                p.update(1.0 / 60, time: t, rain: 0, water: dry)
                let f = p.field(eye: Vec2(0, 0), toward: Vec2(0, 0), time: t, most: most)
                XCTAssertLessThanOrEqual(f.prints.count, most)
                shown = max(shown, f.prints.count)
                // The place is the name of a print.
                var now: [Float: Float] = [:]
                for q in f.prints { now[q[0] * 1000 + q[1]] = q[5] }
                // One appears within a tenth of a second, under the foot.
                for (k, v) in before { worst = max(worst, v - (now[k] ?? 0)) }
                before = now
            }
            XCTAssertGreaterThan(shown, most / 3)
            XCTAssertLessThan(worst, 0.1, "\(most)")
        }
        XCTAssertTrue(Footprints().field(eye: Vec2(0, 0), toward: Vec2(0, -1), time: 0, most: 0).prints.isEmpty)
    }

    /// Whatever pixel lies on a print finds its number in its square.
    func testTheGroundFindsEveryPrint() {
        var random = SeededRandom(5), f = PrintField(around: Vec2(300, -40)), list: [Footprints.Print] = []
        for _ in 0..<60 {
            let p = Footprints.Print(at: Vec2(300 + (random.next() - 0.5) * 20, -40 + (random.next() - 0.5) * 20), y: 0, heading: random.next() * 7, sole: random.next() < 0.5 ? .left : .right,
                                     length: 0.29, time: 0, depth: 1)
            f.add(p, depth: 1, crumbled: 0)
            list.append(p)
        }
        XCTAssertEqual(f.prints.count, 60)
        for (i, p) in list.enumerated() {
            for u in stride(from: -0.15, through: 0.16, by: 0.02) {
                let x = p.at.x + sin(p.heading) * u, z = p.at.z - cos(p.heading) * u
                let c = Int(((x - f.origin.x) / PrintField.square).rounded(.down)), r = Int(((z - f.origin.z) / PrintField.square).rounded(.down)), here = f.numbers[r * PrintField.squares + c]
                XCTAssertTrue((0..<4).contains { here[$0] == UInt8(i + 1) }, "print \(i)")
            }
        }
        var memory = [UInt8](repeating: 0xff, count: PrintField.stride)
        memory.withUnsafeMutableBytes { f.write(to: $0.baseAddress!) }
        memory.withUnsafeBytes {
            XCTAssertEqual($0.load(as: SIMD4<Float>.self)[3], 60)
            XCTAssertEqual($0.load(fromByteOffset: 16 + 2304 * 4, as: SIMD4<Float>.self), SIMD4(f.prints[0][0], f.prints[0][1], f.prints[0][2], f.prints[0][3]))
        }
        XCTAssertEqual(PrintField.stride, 16 + 9216 + 255 * 32)
    }

    /// In the whole game: the street keeps his way, and a roof and a room keep nothing.
    func testTheStreetKeepsHisStepsAndARoofAndARoomDoNot() throws {
        let g = try GameVillageTests.game()
        guard let glb = try? Repo.data("ios/PrivateAssets/jesus-medio.glb") else { throw XCTSkip("Corpo privado ausente") }
        XCTAssertTrue(g.wear(try SkinnedModel(glb: glb, walk: "walk"), walks: try Walks.library.get()))
        /// Walks from a place on, and says how far he came and how many prints he left on the way.
        func way(from: Vec2, _ heading: Double, y: Double, seconds: Double) -> (length: Double, prints: Int, y: Double) {
            g.hero.pos = from
            (g.hero.heading, g.yaw) = (heading, heading)
            g.motion.reset(from, floor: y)
            let before = g.prints.own.count
            var length = 0.0, at = from
            for i in 0..<Int(seconds * 60) {
                var input = GameInput()
                input.moveY = i > 30 ? 0.6 : 0
                g.update(1.0 / 60, input, now: 1)
                length += hypot(g.hero.pos.x - at.x, g.hero.pos.z - at.z)
                at = g.hero.pos
            }
            return (length, g.prints.own.count - before, g.motion.y)
        }
        let start = Vec2(-4.4, 54), street = way(from: start, 3.1, y: g.world.floor(start.x, start.z), seconds: 8)
        XCTAssertGreaterThan(street.length, 6)
        XCTAssertEqual(Double(street.prints), street.length / 0.72, accuracy: 3)
        XCTAssertGreaterThan(g.dust.puffs.count, 0)
        for p in g.prints.own { XCTAssertEqual(p.y, g.world.terrain.heightAt(p.at), accuracy: 0.07) }
        // The widest roof and the widest room of the village.
        let home = try XCTUnwrap(g.world.physics.homes.max { min($0.plan.w, $0.plan.d) < min($1.plan.w, $1.plan.d) }), slab = try XCTUnwrap(home.roofs.first)
        let up = buildingPoint(home.plan, slab.x, slab.z), top = home.plan.y + slab.top
        let roof = way(from: up, home.plan.rot, y: top, seconds: 1.6)
        XCTAssertEqual(roof.y, top, accuracy: 0.3)
        XCTAssertGreaterThan(roof.length, 0.5)
        XCTAssertEqual(roof.prints, 0)
        XCTAssertEqual(g.dust.puffs.filter { $0.birth > g.time - 1.2 }.count, 0)
        let room = way(from: up, home.plan.rot, y: g.world.terrain.heightAt(up), seconds: 1.6)
        XCTAssertGreaterThan(room.length, 0.5)
        XCTAssertEqual(room.prints, 0)
        XCTAssertEqual(g.dust.puffs.filter { $0.birth > g.time - 1.2 }.count, 0)
    }

    /// Places indoors with a floor as high as the land under it, where only the walls tell the game that this is no earth: one in a house, with a metre and
    /// a half of the same around it, and one in the hall, where the land comes that near only in one corner.
    private func level(_ g: GameSimulation) throws -> (home: Vec2, hall: Vec2) {
        let solid = g.world.physics
        func isLevel(_ p: Vec2) -> Bool { abs(solid.heightAt(p.x, p.z) - g.world.terrain.heightAt(p)) < 0.068 && !solid.blocked(p.x, p.z) }
        func search(_ b: Building, around r: Double, _ inside: (Vec2) -> Bool) -> Vec2? {
            for i in -36...36 {
                for j in -36...36 {
                    let p = buildingPoint(b, Double(i) / 72 * b.w, Double(j) / 72 * b.d)
                    if inside(p), isLevel(p), (0..<24).allSatisfy({ k in
                        let a = Double(k) * .pi / 4, d = r * Double(1 + k / 8) / 3, q = Vec2(p.x + d * cos(a), p.z + d * sin(a))
                        return inside(q) && isLevel(q)
                    }) { return p }
                }
            }
            return nil
        }
        let home = solid.homes.lazy.compactMap { h in search(h.plan, around: 1.5) { solid.home(at: $0)?.id == h.id } }.first
        let hall = solid.halls.lazy.compactMap { h in search(h.plan, around: 0.05, h.contains) }.first
        return (try XCTUnwrap(home, "no house with a floor level with the land"), try XCTUnwrap(hall, "no hall with a floor level with the land"))
    }

    /// The height alone does not tell a floor from the street: 154 of the 434 houses and a corner of the hall lie within 7 cm of the land.
    func testAFloorLevelWithTheLandIsNoEarth() throws {
        let g = try GameVillageTests.game(), land = g.world.terrain, places = try level(g), street = Vec2(-4.4, 54)
        XCTAssertTrue(g.isOnEarth(street, land.heightAt(street)))
        XCTAssertFalse(g.isOnEarth(street, land.heightAt(street) + 0.3), "a roof or a pier")
        XCTAssertFalse(g.isOnEarth(places.home, g.world.floor(places.home.x, places.home.z)), "the floor of a house")
        XCTAssertFalse(g.isOnEarth(places.hall, g.world.floor(places.hall.x, places.hall.z)), "the floor of the hall")
        // He runs there and stops: no dust is thrown forward. In the street it is.
        func stops(at p: Vec2) -> Int {
            g.hero.pos = p
            g.motion.reset(p, floor: g.world.floor(p.x, p.z))
            let before = g.dust.puffs.count
            for i in 0..<40 {
                g.pace = i < 20 ? 4 : 0.2
                g.step(1.0 / 60)
            }
            return g.dust.puffs.count - before
        }
        XCTAssertGreaterThan(stops(at: street), 0)
        XCTAssertEqual(stops(at: places.home), 0)
        XCTAssertEqual(stops(at: places.hall), 0)
    }

    /// And with his own feet: he walks to and fro in such a house and leaves neither a print nor dust.
    func testHeWalksOverALevelFloorAndLeavesNothing() throws {
        let g = try GameVillageTests.game()
        guard let glb = try? Repo.data("ios/PrivateAssets/jesus-medio.glb") else { throw XCTSkip("Corpo privado ausente") }
        XCTAssertTrue(g.wear(try SkinnedModel(glb: glb, walk: "walk"), walks: try Walks.library.get()))
        g.hero.pos = try level(g).home
        g.motion.reset(g.hero.pos, floor: g.world.floor(g.hero.pos.x, g.hero.pos.z))
        var length = 0.0, at = g.hero.pos, strikes = 0, down = [true, true]
        for i in 0..<240 {
            (g.hero.heading, g.yaw) = i / 60 % 2 == 0 ? (0, 0) : (.pi, .pi)
            var input = GameInput()
            input.moveY = 0.6
            g.update(1.0 / 60, input, now: 1)
            length += hypot(g.hero.pos.x - at.x, g.hero.pos.z - at.z)
            at = g.hero.pos
            XCTAssertEqual(g.motion.y, g.world.terrain.heightAt(at), accuracy: 0.07, "the floor is not level with the land here")
            for (k, s) in (g.body?.soles ?? []).enumerated() { if s.isDown, !down[k] { strikes += 1 }; down[k] = s.isDown }
        }
        XCTAssertGreaterThan(length, 2)
        XCTAssertGreaterThan(strikes, 3)
        XCTAssertEqual(g.prints.own.count, 0)
        XCTAssertEqual(g.dust.puffs.count, 0)
    }

    /// The people of the street on their recorded walks: left after right, under the foot, a step apart.
    func testThePassersByLeaveTheirOwnWay() throws {
        var catalog = People.catalog
        catalog.walks = try Walks.library.get()
        let people = Townspeople(Street.complete, catalog: catalog, physics: Street.physics), here = Vec2(-3.6, 77)
        var treads = Treads(), falls: [Int: [(at: Point3, foot: Int, time: Double)]] = [:], worst = 0.0
        for i in 0..<900 {
            people.update(player: here, feetY: Street.physics.supportAt(here.x, here.z, feetY: .infinity, grounded: false), dt: 1 / 60, eye: Point3(here, y: 4))
            treads.begin()
            for r in people.crowd.near where hypot(r.pos.x - here.x, r.pos.z - here.z) < GameSimulation.stepRange {
                let soles = people.soles(of: r.id)
                for k in treads.falls(r.id, soles) {
                    falls[r.id, default: []].append((soles[k].at, k, Double(i) / 60))
                    worst = max(worst, abs(hypot(soles[k].at.x - r.pos.x, soles[k].at.z - r.pos.z)))
                }
            }
        }
        let walkers = falls.values.filter { $0.count > 8 }
        XCTAssertGreaterThan(walkers.count, 2)
        XCTAssertLessThan(worst, 0.75, "a print away from its foot")
        var same = 0, all = 0, lengths: [Double] = []
        for list in walkers {
            for (a, b) in zip(list, list.dropFirst()) where b.time - a.time < 0.9 {
                all += 1
                if a.foot == b.foot { same += 1 } else { lengths.append(hypot(a.at.x - b.at.x, a.at.z - b.at.z)) }
            }
        }
        XCTAssertLessThan(Double(same), Double(all) * 0.05, "\(same) of \(all) steps with the same foot twice")
        let middle = lengths.sorted()[lengths.count / 2]
        XCTAssertGreaterThan(middle, 0.35)
        XCTAssertLessThan(middle, 0.85)
    }
}

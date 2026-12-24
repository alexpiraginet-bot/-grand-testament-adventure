// The well, the roofs, the animals and his body inside the whole game, each reached with the same stick and buttons as on the phone.
import Foundation
import XCTest
@testable import GTACore

final class WholeGameTests: XCTestCase {
    /// With the private models when this machine has them. Everything else must work without.
    static func game() throws -> GameSimulation {
        let g = try GameVillageTests.game()
        if let glb = try? Repo.data("ios/oficina-privada/molde/heroi.glb") { XCTAssertTrue(g.wear(try SkinnedModel(glb: glb), walks: try Walks.library.get())) }
        g.bring([(AnimalKind.chicken, "galinha"), (.donkey, "jumento")].compactMap { kind, name in
            (try? Repo.data("ios/PrivateAssets/\(name)-512.glb")).flatMap { try? AnimalModel(kind, glb: $0) }
        })
        return g
    }

    private func put(_ g: GameSimulation, _ p: Vec2, facing q: Vec2) {
        g.hero.pos = p
        g.hero.heading = heading(from: p, to: q)
        g.yaw = g.hero.heading
        g.motion.reset(p, floor: g.world.floor(p.x, p.z))
        run(g, 0.05)
    }

    @discardableResult
    private func run(_ g: GameSimulation, _ seconds: Double, _ stick: Vec2 = Vec2(0, 0), runs: Bool = false, action: Bool = false, jump: Bool = false,
                     each: () -> Void = {}, until: () -> Bool = { false }) -> Bool {
        for i in 0..<max(1, Int(seconds * 60)) {
            if until() { return true }
            var input = GameInput()
            (input.moveX, input.moveY, input.run) = (stick.x, stick.z, runs)
            input.action = action && i == 0
            input.jump = jump && i == 0
            g.update(1.0 / 60, input, now: 1)
            _ = g.camera(portrait: true)
            each()
        }
        return until()
    }

    private func press(_ g: GameSimulation, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<12 where g.target?.label != label { g.switchTarget(); run(g, 1.0 / 60) }
        XCTAssertEqual(g.target?.label, label, file: file, line: line)
        run(g, 1.0 / 60, action: true)
    }

    /// Turns the view towards a place and walks there, with the stick held forward.
    @discardableResult
    private func walk(_ g: GameSimulation, to p: () -> Vec2, within d: Double, _ seconds: Double, runs: Bool = false, until: () -> Bool = { false }) -> Bool {
        for _ in 0..<Int(seconds * 60) {
            if until() || distance(g.hero.pos, p()) < d { return true }
            g.yaw = heading(from: g.hero.pos, to: p())
            run(g, 1.0 / 60, Vec2(0, 1), runs: runs)
        }
        return false
    }

    func testHeDrawsWaterWithHisOwnHands() throws {
        let g = try Self.game(), well = try XCTUnwrap(g.market?.stations.first { $0.kind == .well })
        g.life.bag.water = 0
        put(g, well.approach, facing: Vec2(well.x, well.z))
        press(g, "Tirar água")
        XCTAssertTrue(g.draw.isActive, g.notice)
        XCTAssertEqual(g.doing?.activity, "Poço")
        var labels: [String] = [], gap = 0.0
        let isDone = run(g, 14, each: {
            if let l = g.target?.label, l != labels.last { labels.append(l) }
            guard let b = g.body, let hold = g.draw.hands, let goal = WellHands(hold.rig, weight: hold.weight) else { return }
            for (knuckle, hand) in zip(b.points.knuckles, [goal.left, goal.right]) where hand.reach > 0.99 { gap = max(gap, knuckle.away(hand.knuckles)) }
        }) { !g.draw.isActive }
        XCTAssertTrue(isDone)
        XCTAssertEqual(labels, ["Cancelar", "Puxar com força", "Cancelar", "Soltar a corda", "Tirar água"])
        XCTAssertEqual(g.life.bag.water, Satchel.limit)
        XCTAssertLessThan(gap, 0.03, "his knuckles leave the rope")
        // He walks away, and the rope and the button are free again.
        run(g, 1.2, Vec2(0, -1))
        XCTAssertFalse(g.draw.isBusy)
    }

    func testANeighbourShowsTheWayToTheWell() throws {
        let g = try Self.game(), crowd = try XCTUnwrap(g.people?.crowd), guide = crowd.guide
        let r = try XCTUnwrap(crowd.people.filter(guide.canGuide).min { distance($0.pos, g.hero.pos) < distance($1.pos, g.hero.pos) })
        // Not every side is open: many stand at a counter.
        let sides = (0..<8).map { Vec2(r.pos.x + 1.1 * cos(Double($0) * .pi / 4), r.pos.z + 1.1 * sin(Double($0) * .pi / 4)) }
        put(g, try XCTUnwrap(sides.first { g.canStand($0) && !guide.space.blocked(r.pos, $0, vendor: true) }), facing: r.pos)
        press(g, "Pedir o caminho do poço")
        XCTAssertTrue(guide.actor === r)
        var phases: [WellGuide.Phase] = []
        let isThere = walk(g, to: { distance(g.hero.pos, r.pos) > 1.9 ? r.pos : Vec2(g.hero.pos.x + 0.01, g.hero.pos.z) }, within: 0, 150) {
            if phases.last != guide.phase { phases.append(guide.phase) }
            return guide.phase == .there
        }
        XCTAssertTrue(isThere, "\(phases.map(\.rawValue)) \(guide.reason?.rawValue ?? "-") \(g.notice)")
        XCTAssertEqual(g.doing?.activity, "Poço do bairro")
    }

    func testHeClimbsToATerraceAndComesBackDown() throws {
        let g = try Self.game(), ladder = try XCTUnwrap(g.roofs.ladders.first)
        let foot = Vec2(ladder.start.x, ladder.start.z)
        put(g, foot, facing: Vec2(ladder.end.x, ladder.end.z))
        XCTAssertEqual(g.checkpoint(now: 1).current?.pos, g.hero.pos)
        press(g, "Subir ao terraço")
        XCTAssertNil(g.jumpLabel)
        var gap = 0.0
        run(g, 12, each: {
            if let b = g.body, let pose = g.roofs.ascent.pose, pose.leftFoot.hold > 0.95 {
                let p = b.points.balls[0], c = pose.leftFoot.point
                gap = max(gap, hypot(hypot(p.x - c.x, p.z - c.z), p.y - c.y))
            }
        }) { !g.roofs.ascent.isActive }
        XCTAssertLessThan(gap, 0.12, "the ball of his foot leaves the rung")
        XCTAssertEqual(g.doing?.activity, "TERRAÇOS DE CAFARNAUM")
        near(g.motion.y, ladder.end.y, 0.02)
        XCTAssertTrue(g.isAboveStreet)
        let saved = g.checkpoint(now: 2).current?.pos
        XCTAssertGreaterThan(distance(try XCTUnwrap(saved), g.hero.pos), 1, "the saved place is in the street")
        press(g, "Descer a escada")
        run(g, 12) { !g.roofs.ascent.isActive }
        near(g.motion.y, ladder.start.y, 0.06)
        XCTAssertFalse(g.isAboveStreet)
    }

    func testHePassesALowWallOnOneHand() throws {
        let g = try Self.game()
        var tried = 0, hand = 9.0
        // Along the front of the house beside it, where the wall leaves the yard.
        search: for wall in g.world.walls.walls {
            for (side, across) in [(1.0, 0.0), (-1, 0), (1, 0.6), (-1, 0.6), (1, -0.6), (-1, -0.6)] {
                let s = sin(wall.rot) * side, c = cos(wall.rot) * side
                let at = Vec2(wall.x + cos(wall.rot) * across, wall.z - sin(wall.rot) * across), from = Vec2(at.x + s * 4.4, at.z + c * 4.4)
                guard g.canStand(from), g.isClearRun(from, Vec2(at.x + s * 0.6, at.z + c * 0.6)) else { continue }
                tried += 1
                put(g, from, facing: at)
                for _ in 0..<130 where g.motion.totals.vaults == 0 {
                    let gap = (g.hero.pos.x - wall.x) * s + (g.hero.pos.z - wall.z) * c - wall.hz
                    run(g, 1.0 / 60, Vec2(0, 1), runs: true, jump: gap < 1.15 && gap > 0.7)
                    if let v = g.motion.pose.vault, v.weight > 0.98, let b = g.body {
                        let p = b.points.wrists[v.side > 0 ? 1 : 0]
                        hand = min(hand, hypot(hypot(p.x - v.point.x, p.z - v.point.z), p.y - v.point.y))
                    }
                }
                if g.motion.totals.vaults > 0 { break search }
            }
        }
        if g.body != nil { XCTAssertLessThan(hand, 0.08, "his hand is not on the stone") }
        XCTAssertEqual(g.motion.totals.vaults, 1, "\(tried) places")
    }

    func testHeRidesTheDonkeyThroughTheStreet() throws {
        let g = try Self.game()
        guard let animals = g.animals else { throw XCTSkip("the private animals were not imported") }
        run(g, 0.1)
        let donkey = try XCTUnwrap(animals.visible.first { $0.kind == .donkey })
        let side = Vec2(cos(donkey.heading), sin(donkey.heading))
        let beside = [1.0, -1.0].map { Vec2(donkey.pos.x + side.x * 1.15 * $0, donkey.pos.z + side.z * 1.15 * $0) }.first { g.canStand($0) }
        put(g, try XCTUnwrap(beside), facing: donkey.pos)
        XCTAssertEqual(g.checkpoint(now: 1).current?.pos, g.hero.pos)
        press(g, "Montar jumento")
        XCTAssertTrue(run(g, 8) { animals.trip.isSeated })
        XCTAssertEqual(g.jumpLabel, "Frear")
        let from = g.hero.pos
        var high = 0.0, gap = 0.0, far = 0.0
        // Out of the yard and down the street, as a player would: towards the next bit of the way, to one side when somebody stands there.
        let way = g.world.routes.prefix { !($0.ax == $0.bx && $0.az == $0.bz) }.flatMap { l -> [Vec2] in
            let n = max(1, Int(hypot(l.bx - l.ax, l.bz - l.az) / 2))
            return (0..<n).map { Vec2(mix(l.ax, l.bx, Double($0) / Double(n)), mix(l.az, l.bz, Double($0) / Double(n))) }
        }
        var k = try XCTUnwrap(way.indices.min { squared(way[$0], from) < squared(way[$1], from) }), stops = 0, aside = 0.0
        let first = k
        for _ in 0..<160 where k < first + 20 {
            while k < first + 20, distance(way[k], g.hero.pos) < 3.2 { k += 1 }
            g.yaw = heading(from: g.hero.pos, to: way[k]) + aside
            run(g, 0.5, Vec2(0, 1), each: {
                high = max(high, g.camera(portrait: true).eye.y - g.motion.y)
                if let seat = animals.figures.seat, let b = g.body, animals.trip.mount >= 1 { gap = max(gap, b.points.hips.away(seat.place.point(seat.grip.seat).point)) }
            })
            far = max(far, distance(from, g.hero.pos))
            // As the words on the screen say: he pulls back before he tries another way.
            if animals.trip.isBlocked {
                stops += 1
                aside = [0.6, 0, -0.6, 1.1, 0, -1.1][stops % 6]
                run(g, 0.9, Vec2(0, -1))
            } else { aside *= 0.4 }
        }
        XCTAssertGreaterThan(far, 25, "the street is closed to a rider")
        XCTAssertLessThan(stops, 9, "people do not make way")
        XCTAssertGreaterThan(high, 2.4)
        XCTAssertLessThan(gap, 0.14, "he leaves the saddle")
        // The private body is not in every copy.
        if g.body != nil { XCTAssertFalse(g.folds.isEmpty) }
        XCTAssertGreaterThan(distance(try XCTUnwrap(g.checkpoint(now: 2).current).pos, g.hero.pos), 1, "he would come back inside the donkey")
        press(g, g.target?.label == "Descer do jumento" ? "Descer do jumento" : "Parar e descer")
        XCTAssertTrue(run(g, 14) { !animals.trip.isActive }, g.target?.label ?? "-")
        XCTAssertTrue(g.canStand(g.hero.pos))
        let left = g.hero.pos
        run(g, 1, Vec2(0, -1))
        XCTAssertGreaterThan(distance(left, g.hero.pos), 0.6)
    }

    func testAHenEatsFromHisHandAndTheDonkeyIsStroked() throws {
        let g = try Self.game()
        guard let animals = g.animals else { throw XCTSkip("the private animals were not imported") }
        run(g, 0.1)
        g.life.bag.grain = 4
        let donkey = try XCTUnwrap(animals.visible.first { $0.kind == .donkey }), way = Vec2(sin(donkey.heading), -cos(donkey.heading))
        let beside = [1.0, -1.0].map { Vec2(donkey.pos.x + way.x * 0.5 - way.z * 1.05 * $0, donkey.pos.z + way.z * 0.5 + way.x * 1.05 * $0) }.first { g.canStand($0) }
        put(g, try XCTUnwrap(beside), facing: donkey.pos)
        press(g, "Fazer carinho")
        var gap = 9.0
        let isDone = run(g, 14, each: {
            if let palm = animals.figures.palm, let b = g.body { gap = min(gap, b.points.knuckles.map { $0.away(palm.point.point) }.min()!) }
        }) { !animals.bond.isActive }
        XCTAssertTrue(isDone)
        if g.body != nil { XCTAssertLessThan(gap, 0.1, "his hand does not reach the neck") }

        let hen = try XCTUnwrap(animals.visible.filter { $0.kind == .chicken }.min { distance($0.pos, g.hero.pos) < distance($1.pos, g.hero.pos) })
        walk(g, to: { hen.pos }, within: 1.3, 6)
        let before = g.life.bag.grain
        press(g, "Oferecer grãos")
        XCTAssertEqual(g.life.bag.grain, before - 1, g.notice)
        run(g, 1)
        XCTAssertTrue(animals.figures.pictures.contains { $0.food != nil })
    }
}

private extension Point3 {
    func away(_ p: Point3) -> Double { hypot(hypot(x - p.x, z - p.z), y - p.y) }
}

private extension GameSimulation {
    func isClearRun(_ a: Vec2, _ b: Vec2) -> Bool {
        (0...20).allSatisfy { i in canStand(Vec2(mix(a.x, b.x, Double(i) / 20), mix(a.z, b.z, Double(i) / 20))) }
    }
}

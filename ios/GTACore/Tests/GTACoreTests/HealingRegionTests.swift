// The same healings away from the streets of Capernaum: in the other towns around the lake and on the roads between them. And what
// the painter gets to see of them.
import Foundation
import XCTest
@testable import GTACore

final class HealingRegionTests: XCTestCase {
    private static let street = Vec2(-9, 184.5)

    /// In each of the other towns, somebody who walks up and down its streets meets one of them within two minutes and a half.
    func testEveryTownHasThem() throws {
        let p = try WayPlayer(at: Self.street, region: true), galilee = try XCTUnwrap(p.g.world.galilee)
        XCTAssertGreaterThanOrEqual(galilee.towns.count, 5)
        var kinds = Set<Ailment>()
        for town in galilee.towns {
            p.g.put(at: p.g.stage!.ground.standing(near: town.center), heading: 0)
            let begin = p.clock
            var found: Encounter?
            p.each = { found = found ?? p.road.open.first { distance($0.spot.at, town.center) < 320 } }
            let ends = town.streets.compactMap(\.points.last).sorted { distance($0, town.center) < distance($1, town.center) }
            for q in ends.prefix(8) where found == nil { p.go(to: p.g.stage!.ground.standing(near: q), within: 3, seconds: 40) { found != nil || p.clock - begin > 150 } }
            let e = try XCTUnwrap(found, "nobody waits in \(town.site.id) \(p.where)")
            print("RASTRO", town.site.id, e.story.kind, "after", Int(p.clock - begin), "s at", Int(distance(e.spot.at, p.g.hero.pos)), "m")
            kinds.insert(e.story.kind)
            XCTAssertFalse(p.g.world.physics.blocked(e.spot.at.x, e.spot.at.z, radius: 0.26), "\(e.story.kind) in a wall of \(town.site.id)")
            XCTAssertTrue(p.g.canStand(e.spot.lane), town.site.id)
            XCTAssertGreaterThan(distance(e.spot.lane, e.spot.at), 1.1)
            if e.spot.house == nil { for h in p.g.world.physics.homesNear(e.spot.at) { XCTAssertGreaterThan(distance(h.doorstep, e.spot.at), 1.8, "before a door of \(town.site.id)") } }
        }
        p.each = nil
        XCTAssertGreaterThanOrEqual(kinds.count, 4, "always the same: \(kinds)")
        p.check()
    }

    /// Between two towns one waits at the edge of the road, and he can be healed there like in a street.
    func testOneWaitsAtTheRoad() throws {
        let p = try WayPlayer(at: Self.street, region: true), galilee = try XCTUnwrap(p.g.world.galilee)
        // The longest road, a third of the way along: no town is near.
        let long = try XCTUnwrap(galilee.network.roads.max { $0.points.count < $1.points.count }).points, from = long.count / 3
        p.g.put(at: p.g.stage!.ground.standing(near: long[from]), heading: heading(from: long[from], to: long[from + 1]))
        XCTAssertFalse(p.road.places.isTown(p.g.hero.pos))
        var most = 0
        p.each = { most = max(most, p.road.open.count) }
        for q in long[(from + 1)...] where p.road.open.isEmpty { p.go(to: q, within: 3, seconds: 30) { !p.road.open.isEmpty || p.clock > 200 } }
        let e = try XCTUnwrap(p.road.open.first, "the road is empty \(p.where)")
        print("RASTRO road", e.story.kind, "after", Int(p.clock), "s")
        XCTAssertLessThanOrEqual(most, 1)
        XCTAssertGreaterThan(distance(e.spot.at, e.spot.lane), 1.1)
        p.heal(e)
        p.isDown = false
        XCTAssertTrue(p.run(45) { e.phase == .over }, p.where)
        p.check()
    }

    /// The first one who is healed walks with him for a stretch, keeps up, and turns back by himself.
    func testOneWalksWithHimForAStretch() throws {
        let p = try WayPlayer(at: Self.street), e = try XCTUnwrap(p.road.bring(.withered))
        p.heal(e)
        p.isDown = false
        XCTAssertTrue(p.run(45) { e.phase == .over }, p.where)
        XCTAssertTrue(p.run(12) { p.heard.contains { $0.text == "Deixe-me ir um pouco com você." } }, p.where)
        let from = p.g.hero.pos
        var far = 0.0
        p.each = { if p.clock > 40 { far = max(far, distance(e.who.pos, p.g.hero.pos)) } }
        p.go(to: p.g.stage!.ground.standing(near: Vec2(-9, 236)), within: 2, seconds: 60)
        XCTAssertGreaterThan(distance(from, p.g.hero.pos), 25)
        XCTAssertLessThan(distance(e.who.pos, p.g.hero.pos), 7, "he stayed behind")
        XCTAssertLessThan(far, 14)
        p.each = nil
        XCTAssertTrue(p.run(90) { p.heard.contains { $0.text.hasPrefix("Daqui eu volto") } }, p.where)
        p.check()
    }

    /// What the painter reads: a body with the traces of its trouble, a shade on the ground only around him who is tormented, and
    /// nothing of all that once they are healed.
    func testThePictureShowsWhatTheySuffer() throws {
        let p = try WayPlayer(at: Self.street), skin = try XCTUnwrap(p.road.bring(.skin)), dark = try XCTUnwrap(p.road.bring(.tormented, within: 60))
        func drawn(_ e: Encounter) throws -> DrawnPerson { try XCTUnwrap(p.g.stage!.picture.people.first { distance(Vec2($0.position.x, $0.position.z), e.who.pos) < 0.05 && !$0.marks.isNone }) }
        for (e, kind) in [(skin, Ailment.skin), (dark, .tormented)] {
            // He stands before each of them, so that they are in the picture.
            let h = heading(from: e.spot.at, to: e.spot.lane)
            p.g.put(at: Vec2(e.spot.at.x + sin(h) * 3, e.spot.at.z - cos(h) * 3), heading: heading(from: e.spot.lane, to: e.spot.at))
            p.run(0.5)
            let marks = try drawn(e).marks
            XCTAssertEqual(marks.packed, SIMD4(Float(marks.gloom), Float(marks.dirt), Float(marks.sores), Float(marks.torn)))
            if kind == .skin { XCTAssertGreaterThan(marks.sores, 0.5); XCTAssertEqual(marks.gloom, 0) } else { XCTAssertGreaterThan(marks.gloom, 0.5); XCTAssertGreaterThan(marks.torn, 0.3) }
        }
        let glooms = p.g.stage!.picture.glooms
        XCTAssertEqual(glooms.count, 1)
        XCTAssertEqual(Double(glooms[0].at.x), dark.who.pos.x, accuracy: 0.05)
        XCTAssertEqual(Double(glooms[0].at.y), dark.who.y, accuracy: 0.05)
        XCTAssertGreaterThan(glooms[0].at.w, 0.4)
        p.heal(dark)
        p.isDown = false
        XCTAssertTrue(p.run(8) { p.g.stage!.picture.glooms.isEmpty }, "the shade stays \(p.where)")
    }

    /// Hens and donkeys do not stay near him, and once he is free they mind him no more than anybody.
    func testAnimalsKeepAwayFromHim() throws {
        let p = try WayPlayer(at: Self.street)
        guard let animals = p.g.animals else { throw XCTSkip("sem os corpos privados dos animais") }
        p.run(1)
        // Beside the nearest of them stands somebody, first tormented, then well.
        let a = try XCTUnwrap(animals.animals.min { distance($0.pos, p.g.hero.pos) < distance($1.pos, p.g.hero.pos) })
        let near = try XCTUnwrap((0..<12).map { i -> Vec2 in let h = Double(i) * .pi / 6; return Vec2(a.pos.x + sin(h) * 2.4, a.pos.z - cos(h) * 2.4) }.first { p.g.canStand($0) && p.g.stage!.ground.isFree($0) })
        p.g.put(at: p.g.stage!.ground.standing(near: Vec2(near.x + 9, near.z + 4)), heading: 0)
        let who = try XCTUnwrap(p.g.stage!.enter("ruas/teste", .man(3), at: near, heading: 0))
        who.marks = Ailment.tormented.marks
        var least = 99.0
        p.run(14) { if p.clock > 9 { least = min(least, distance(a.pos, near)) }; return false }
        XCTAssertFalse(animals.frights.isEmpty)
        XCTAssertGreaterThan(least, 3.6, "\(a.kind) stays beside him")
        who.marks = .init()
        p.run(0.5)
        XCTAssertTrue(animals.frights.isEmpty)
        print("RASTRO", a.kind, "keeps", least)
    }

    /// In the evening a lamp stands near him. Its flame has no rest until he has.
    func testTheLampBesideHimFindsRest() throws {
        let p = try WayPlayer(at: Self.street)
        p.run(0.1)
        p.g.life.show(.sunset)
        p.run(0.2)
        let e = try XCTUnwrap(p.road.bring(.tormented, within: 45)), name = "ruas/\(e.n)/lamparina"
        let lamp = try XCTUnwrap(p.g.stage?.lamps[name], "no room for a lamp")
        XCTAssertEqual(lamp.unrest, 1)
        XCTAssertGreaterThan(distance(Vec2(lamp.at.x, lamp.at.z), e.spot.at), 2)
        p.heal(e)
        p.isDown = false
        p.run(8)
        XCTAssertLessThan(p.g.stage?.lamps[name]?.unrest ?? 0, 0.02, p.where)
        p.check()
    }
}

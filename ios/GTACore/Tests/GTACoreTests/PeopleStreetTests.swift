import Foundation
import XCTest
@testable import GTACore

private let gestures: [Gesture] = [.idle, .greet, .serve, .carry, .work, .pardon]
private let purposes: [Purpose] = [.vendor, .shopper, .traveller, .neighbour, .conversation, .shore]

enum Street {
    static let complete = try! StreetPlan(json: Repo.data("ios/Dados/ruas.json"), terrain: village.terrain, homes: village.homes, routes: village.routes)
    static let simple = StreetPlan(terrain: village.terrain, homes: village.homes, routes: village.routes)
    static let village = try! Shared.world()
    static let physics = VillagePhysics(village.terrain, homes: village.homes, extras: complete.exterior)
    static func plan(_ name: String) -> StreetPlan { name == "simple" ? simple : complete }
}

final class PeopleStreetTests: XCTestCase {
    func testTheWardrobesAreTheOnesOfTheCatalogue() {
        XCTAssertEqual(PeopleReference.shared.wardrobes, Wardrobe.all.map { [$0.id, $0.senior ? 1 : 0, $0.female ? 1 : 0] })
    }

    func testStallsWellsAndBenchesStandWhereTheOriginalPutsThem() {
        for town in PeopleReference.shared.towns {
            let plan = Street.plan(town.name)
            XCTAssertEqual(plan.market.count, town.stations.count, town.name)
            XCTAssertEqual(plan.obstacles.count, town.obstacles, town.name)
            for (s, e) in zip(plan.market, town.stations) {
                let what = "\(town.name) station \(s.id)"
                XCTAssertEqual([s.id, s.merchant != nil ? 1 : 0, s.canopy ? 1 : 0, s.colliders.count], [e[0].int, e[10].int, e[11].int, e[12].int], what)
                XCTAssertEqual(s.kind.rawValue, e[1].text, what)
                for (a, b) in zip([s.x, s.y, s.z, s.rot, s.approach.x, s.approach.z], e[4..<10]) { near(a, b.number, 2e-6, what) }
            }
        }
    }

    func testTheSamePeopleLiveInTheVillage() {
        for town in PeopleReference.shared.towns {
            let people = StreetCrowd(Street.plan(town.name)).people
            XCTAssertEqual(people.count, town.count, town.name)
            for (i, e) in town.people.enumerated() where i * town.every < people.count {
                let r = people[i * town.every], what = "\(town.name) person \(r.id)"
                XCTAssertEqual([r.model, r.palette, r.occupation, purposes.firstIndex(of: r.purpose)!, r.station?.id ?? -1, r.partner ?? -1, r.deck ? 1 : 0, r.route.count],
                               e[0..<8].map { Int($0) }, what)
                let way = r.route.enumerated().reduce(0) { $0 + Double($1.offset + 1) * ($1.element.x + 2 * $1.element.z) }
                for (a, b) in zip([r.pos.x, r.y, r.pos.z, r.heading, r.height, r.build, r.phase, r.pace, r.stride], e[8..<17]) { near(a, b, 1.5e-5, what) }
                near(way, e[17], 2e-4, what + " route")
            }
        }
    }

    /// The hero follows the same stops as in the original and everybody around does the same things at the same time.
    func testPeopleMoveAroundTheHeroAsInTheOriginal() {
        for walk in PeopleReference.shared.walks {
            let crowd = StreetCrowd(Street.complete, activity: StreetActivity(rawValue: walk.level)!), dt = 1.0 / 60
            let stops = walk.stops.map { Vec2($0[0], $0[1]) }
            var p = stops[0], next = 1, bearing = 0.0, patience = 0
            var events = walk.events[...], samples = walk.samples[...]
            crowd.update(player: p, dt: 0)
            for i in 1...(walk.seconds * 60) {
                let goal = stops[next % stops.count], gx = goal.x - p.x, gz = goal.z - p.z, d = (gx * gx + gz * gz).squareRoot()
                if d < 0.6 || patience > 90 { next += 1; patience = 0 }
                if d > 0.001 { bearing = atan2(gx, -gz) }
                let vx = d > 0.001 ? gx / d * walk.speed : 0, vz = d > 0.001 ? gz / d * walk.speed : 0
                let y = Street.physics.heightAt(p.x, p.z)
                let friends = (0..<walk.friends).map { k -> Companion in
                    let side = Double(k + 1) * 0.9, radius = 0.3 + Double(k) * 0.1
                    return Companion(pos: Vec2(p.x + cos(bearing) * side, p.z + sin(bearing) * side), radius: radius)
                }
                crowd.update(player: p, dt: dt, companions: friends, eye: Vec2(p.x - sin(bearing) * 4, p.z + cos(bearing) * 4))
                var q = p
                if walk.speed > 0 {
                    q = crowd.moveHero(Street.physics, p, dx: vx * dt, dz: vz * dt, feetY: y, grounded: true)
                    if let hit = crowd.brush(q, vx: vx, vz: vz, feetY: y) {
                        guard let e = events.popFirst() else { XCTFail("\(walk.name): unexpected contact at \(i)"); break }
                        XCTAssertEqual([i, hit.id, Int(hit.side)], [e[0].int, e[2].int, e[3].int], walk.name)
                        XCTAssertEqual(["brush", hit.speaker, hit.line, hit.reply], [e[1].text, e[5].text, e[6].text, e[7].text], walk.name)
                        near(hit.strength, e[4].number, 1e-3, walk.name)
                    }
                }
                if walk.talk > 0 && i % walk.talk == 0, let offer = crowd.talkable(q).first {
                    crowd.greet(offer.resident)
                    guard let e = events.popFirst() else { XCTFail("\(walk.name): unexpected talk at \(i)"); break }
                    XCTAssertEqual([i, offer.resident], [e[0].int, e[2].int], walk.name)
                    XCTAssertEqual(["talk", offer.label], [e[1].text, e[5].text], walk.name)
                }
                patience = hypot(q.x - p.x, q.z - p.z) < 0.004 ? patience + 1 : 0
                p = q
                guard let s = samples.first, s.frame == i else { continue }
                samples.removeFirst()
                let what = "\(walk.name) frame \(i)"
                near(p, Vec2(s.hero[0], s.hero[1]), 2e-3, what + " hero")
                XCTAssertEqual(crowd.near.map(\.id), s.near.map { Int($0[0]) }, what)
                for (r, e) in zip(crowd.near, s.near) {
                    let who = "\(what) person \(r.id)"
                    near(r.pos, Vec2(e[1], e[2]), 2e-3, who)
                    near(r.y, e[3], 2e-3, who)
                    near(sin(r.heading), sin(e[4]), 4e-3, who + " heading")
                    near(cos(r.heading), cos(e[4]), 4e-3, who + " heading")
                    near(r.stride, e[5], 6e-3, who + " stride")
                    near(r.speed, e[6], 6e-3, who + " speed")
                    near(r.look, e[7], 6e-3, who + " look")
                    XCTAssertEqual([gestures.firstIndex(of: r.gesture)!, r.lod], [Int(e[8]), Int(e[9])], who)
                }
            }
            XCTAssert(events.isEmpty && samples.isEmpty, walk.name)
        }
    }

    func testTheHeroStopsAtTheSamePlaceAgainstPeople() {
        let crowd = StreetCrowd(Street.complete)
        var place = -1
        for (n, c) in PeopleReference.shared.contacts.enumerated() {
            if Int(c[0]) != place {
                place = Int(c[0])
                let a = Street.complete.market[place].approach
                crowd.update(player: Vec2((a.x * 1e5).rounded() / 1e5, (a.z * 1e5).rounded() / 1e5), dt: 0)
            }
            let p = Vec2(c[1], c[2]), y = Street.physics.heightAt(p.x, p.z), what = "contact \(n)"
            near(crowd.pass(p, dx: c[3], dz: c[4]), Vec2(c[5], c[6]), 2e-6, what)
            near(crowd.moveHero(Street.physics, p, dx: c[3], dz: c[4], feetY: y, grounded: true), Vec2(c[7], c[8]), 2e-6, what)
            XCTAssertEqual(crowd.blocks(p.x + c[3], p.z + c[4], from: p), c[9] == 1, what)
            XCTAssertEqual(crowd.occupied(p.x, p.z, radius: 0.3), c[10] == 1, what)
        }
    }

    func testPeopleMakeRoomWhenAsked() {
        for request in PeopleReference.shared.requests {
            let crowd = StreetCrowd(Street.complete)
            crowd.update(player: Vec2(request.place[0], request.place[1]), dt: 0)
            for (n, t) in request.tries.enumerated() {
                let p = Vec2(t[0], t[1]), offer = crowd.passageOffer(p, heading: t[2], height: t[3])
                XCTAssertEqual(offer?.resident ?? -1, Int(t[4]), "try \(n)")
                guard t.count > 6, let offer else { continue }
                XCTAssert(offer.label.hasPrefix("Pedir passagem · "))
                XCTAssertEqual(crowd.askPassage(offer.resident, p, heading: t[2], height: t[3])?.side, t[5])
                for _ in 0..<150 { crowd.update(player: p, dt: 1 / 60) }
                let r = crowd.people[offer.resident]
                near(r.pos, Vec2(t[6], t[7]), 2e-3, "asked \(r.id)")
                near(r.heading, t[8], 4e-3, "asked \(r.id)")
            }
        }
    }

    /// Between a bench and a neighbour of the lower street he used to stand still for as long as the stick was held.
    func testWhoeverStandsInHisWayBetweenTwoWallsLetsHimPass() throws {
        let game = try GameVillageTests.game(begins: true), end = Vec2(-19.6, 188)
        game.hero.pos = Vec2(-8.8, 138)
        game.hero.heading = .pi
        game.motion.reset(game.hero.pos, floor: game.world.floor(game.hero.pos.x, game.hero.pos.z))
        var held = 0, longest = 0, frames = 0
        while distance(end, game.hero.pos) > 3, frames < 60 * 60 {
            let p = game.hero.pos, goal = p.z < 143 ? Vec2(-10.2, 145) : Vec2(end.x - 1.2, end.z)
            game.yaw = atan2(goal.x - p.x, -(goal.z - p.z))
            var input = GameInput()
            input.moveY = 1
            game.update(1.0 / 60, input, now: 1)
            held = distance(p, game.hero.pos) < 0.01 ? held + 1 : 0
            longest = max(longest, held)
            frames += 1
        }
        XCTAssertLessThan(distance(end, game.hero.pos), 3.01, "stands at \(game.hero.pos)")
        XCTAssertLessThan(longest, 60 * 4, "nobody waits longer than a few steps of the other")
    }
}

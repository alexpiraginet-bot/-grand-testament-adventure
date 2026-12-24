import Foundation
import XCTest
@testable import GTACore

/// The open region, put together as the game does it.
enum Lake {
    static let files = try! RegionFiles(field: Repo.data("public/world/galilee-r17.bin"), roads: Repo.data("src/data/galilee-roads-r17.json"), places: Repo.data("ios/Dados/galileia.json"))
    /// The same with the land around the region, as the app loads it. The tests against the web version keep to the region.
    static let wideFiles = try! RegionFiles(field: files.field, roads: files.roads, places: files.places, relief: Repo.data("ios/Dados/mundo.bin"), beyond: Repo.data("ios/Dados/mundo.json"))
    static let wide = try! Galilee(try! Shared.world().terrain, field: files.field, roads: files.roads, places: files.places, relief: wideFiles.relief, beyond: wideFiles.beyond)
    static let village = try! Shared.world()
    static let galilee = try! Galilee(village.terrain, field: Repo.data("public/world/galilee-r17.bin"), roads: Repo.data("src/data/galilee-roads-r17.json"),
                                      places: Repo.data("ios/Dados/galileia.json"))
    static let plan: StreetPlan = {
        let galilee = Self.galilee
        return StreetPlan(try! StreetPlan(json: Repo.data("ios/Dados/ruas.json"), terrain: village.terrain, homes: village.homes, routes: village.routes), in: galilee)
    }()
    static let physics = VillagePhysics(village.terrain, homes: plan.homes, extras: plan.exterior)
    static func outside(_ x: Double, _ z: Double) -> Bool { !village.terrain.inside(x, z, margin: 60) || village.terrain.heightAt(x, z) < -0.55 }
    static let mesh = WalkMesh(blocked: { outside($0, $1) || physics.blocked($0, $1) }, height: { physics.heightAt($0, $1) }, homes: plan.homes,
                               clearLine: { physics.clearLine($0, $1) }, gateOpen: { physics.doors[$0]?.open == true })
}

struct GalileeReference: Decodable {
    typealias Cell = PeopleReference.Cell
    struct Town: Decodable { let id: String; let homes, streets: Int; let metres: Double; let sample: [[Double]] }
    struct Section: Decodable { let from, to: [Double]; let count: Int; let metres: Double; let sample: [[Double]] }
    struct Pier: Decodable { let id: String; let start, heading, length, rot: Double; let places: [[Double]] }
    struct Sample: Decodable { let frame, passes: Int; let at, path: [Double]; let left, pace, eta, turn: Double; let text: [String]; let button: [Int] }
    struct Leg: Decodable { let from, to: [Double]; let standing, way: [[Double]]; let count, frames: Int; let metres: Double; let samples: [Sample]; let status: String }
    struct Walk: Decodable { let name: String; let dt: Double; let fast, slow, every: Int; let people: Bool; let legs: [Leg] }
    struct Door: Decodable { let from, to, end: [Double]; let far, near, beside: [Cell] }
    struct Visit: Decodable { let does: String; let given: [Cell]; let ok: Int; let now: [Cell]? }
    struct Trade: Decodable { let does, given, said: String; let ok: Int; let view: [Cell]; let bag: [Int] }
    let ground: [[Double]]
    let houses: [Town]
    let shops: [[Cell]]
    let sections: [Section]
    let piers: [Pier]
    let boards: [[Double]]
    let walks: [Walk]
    let doors: [Door]
    let names, hours: [[Cell]]
    let visits: [Visit]
    let trade: [Trade]
    static let shared = try! JSONDecoder().decode(GalileeReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/galilee.json"))
}

private func length(_ line: [Vec2]) -> Double { zip(line, line.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) } }
private func point(_ v: [Double]) -> Vec2 { Vec2(v[0], v[1]) }
private func same(_ a: [Double], _ b: ArraySlice<Double>, _ eps: Double, _ what: String) {
    XCTAssertEqual(a.count, b.count, what)
    for (x, y) in zip(a, b) { near(x, y, eps, what) }
}

final class GalileeTests: XCTestCase {
    let reference = GalileeReference.shared

    func testTheGroundOfTheRegionAndItsSeamWithTheVillage() {
        for g in reference.ground {
            let what = "ground \(g[0]) \(g[1])"
            near(Lake.village.terrain.heightAt(g[0], g[1]), g[2], 1e-4, what)
            near(Lake.physics.heightAt(g[0], g[1]), g[3], 1e-4, what + " floor")
            XCTAssertEqual(Lake.physics.blocked(g[0], g[1]), g[4] == 1, what)
            XCTAssertEqual(Lake.village.terrain.inside(g[0], g[1], margin: 60), g[5] == 1, what)
        }
    }

    func testAFileOfAnotherSizeIsRefused() throws {
        let terrain = try Terrain(meta: Shared.meta, cm: decodeHeights(Shared.nearFile))
        XCTAssertThrowsError(try GalileeField(Data(count: 1000), core: terrain))
        XCTAssertNil(terrain.region)
    }

    func testTheFiveTownsHaveTheSameHousesLanesAndStalls() {
        XCTAssertEqual(Lake.galilee.towns.map(\.site.id), reference.houses.map(\.id))
        for (town, e) in zip(Lake.galilee.towns, reference.houses) {
            XCTAssertEqual([town.homes.count, town.streets.count], [e.homes, e.streets], e.id)
            near(town.streets.reduce(0) { $0 + length($1.points) }, e.metres, 1e-2, e.id)
            for (i, v) in e.sample.enumerated() {
                let h = town.homes[i * 7], b = h.plan
                same([Double(h.id), b.x, b.z, b.y, b.h, b.foundation, b.rot, h.gate.x, Double(h.steps.count), Double(h.walls.count), Double(h.fixtures.count)], v[...], 2e-5, "\(e.id) house \(h.id)")
            }
        }
        let market = Lake.plan.market
        XCTAssertEqual(market.map(\.id), Array(market.indices))
        XCTAssertEqual(market.last?.id, reference.shops.last?[0].int)
        for e in reference.shops {
            let s = market[e[0].int], what = "station \(s.id)", m = s.merchant ?? Vec2(0, 0)
            XCTAssertEqual([s.kind.rawValue, s.name, s.district], [e[1].text, e[2].text, e[3].text], what)
            XCTAssertEqual([s.canopy ? 1 : 0, s.colliders.count], [e[4].int, e[5].int], what)
            let shape = s.colliders.enumerated().reduce(0.0) { n, c in
                let o = c.element, place = o.x + 2 * o.z, size = 3 * o.hx + 4 * o.hz + 5 * o.bottom + 6 * o.top
                return n + Double(c.offset + 1) * (place + size)
            }
            for (a, b) in zip([s.x, s.y, s.z, s.rot, s.approach.x, s.approach.z, m.x, m.z], e[6..<14]) { near(a, b.number, 1e-4, what) }
            near(shape, e[14].number, 2e-3, what + " shape")
        }
    }

    func testTheShortestWayAlongTheRoads() {
        for e in reference.sections {
            let line = Lake.galilee.network.section(point(e.from), point(e.to)), what = "from \(e.from) to \(e.to)"
            XCTAssertEqual(line.count, e.count, what)
            near(length(line), e.metres, 1e-2, what)
            let stride = max(1, (e.count + 4) / 5)
            for (n, i) in line.indices.filter({ $0 % stride == 0 || $0 == line.count - 1 }).enumerated() where n < e.sample.count { near(line[i], point(e.sample[n]), 1e-4, what) }
        }
        XCTAssert(reference.sections.contains { $0.count == 0 } && reference.sections.contains { $0.count > 200 })
    }

    func testThePiersOfTheLake() {
        let ports = RegionalPort.plans(height: { Lake.village.terrain.heightAt($0, $1) }, blocked: { Lake.physics.blocked($0, $1) }, seatOffset: 1.42)
        XCTAssertEqual(ports.map(\.site.id), reference.piers.map(\.id))
        for (p, e) in zip(ports, reference.piers) {
            same([p.start, p.heading, p.length, p.mooring.rot], [e.start, e.heading, e.length, e.rot][...], 1e-4, e.id)
            for (a, b) in zip([p.gate, p.berth, p.approach, p.mooring.at], e.places) { near(a, point(b), 1e-4, e.id) }
        }
        for b in reference.boards {
            near(ports.lazy.compactMap { $0.deck(b[0], b[1]) }.first ?? -9, b[2], 1e-4, "board \(b)")
            XCTAssertEqual(ports.contains { $0.blocked(b[0], b[1]) }, b[3] == 1, "board \(b)")
        }
    }

    /// From the market of Cafarnaum to another town and back, on foot, with the same steps as the original.
    func testWholeJourneysOnFoot() { for walk in reference.walks where !walk.people { play(walk) } }
    func testTheWalkGivesWayToPeople() { for walk in reference.walks where walk.people { play(walk) } }

    private func play(_ walk: GalileeReference.Walk) {
        let guide = RegionalGuide(Lake.mesh, roads: Lake.galilee.network), cruise = RoadCruise(run: webRunSpeed), line = Waypoint(), dt = walk.dt
        let crowd = walk.people ? StreetCrowd(region: Lake.plan) : nil
        var p = point(walk.legs[0].from), now = 0.0
        crowd?.update(player: p, dt: 0)
        for leg in walk.legs {
            let goal = point(leg.to), standing = leg.standing.map(point), start = "\(walk.name) to \(leg.to)"
            near(p, point(leg.from), 2e-3, start)
            line.mark(MapPin(at: goal, label: "Encomenda · Praça"))
            guide.sync(p, goal, now: now)
            guide.advance(seconds: .infinity)
            XCTAssertEqual(guide.points.count, leg.count, start)
            near(length(guide.points), leg.metres, 1e-2, start)
            XCTAssert(cruise.start(guide.points), start)
            var i = 0, samples = leg.samples[...]
            while cruise.isActive && i <= leg.frames {
                i += 1
                now += dt
                if i == walk.fast || i == walk.slow { cruise.togglePace() }
                crowd?.update(player: p, dt: dt, companions: [], eye: p)
                let people = crowd?.near.map(\.pos) ?? standing
                p = cruise.step(p, dt: dt, speed: webRunSpeed, move: { from, dx, dz in
                    Lake.physics.move(from, dx: dx, dz: dz) { x, z in
                        Lake.outside(x, z) || crowd?.blocks(x, z, from: from) == true || standing.contains { hypot($0.x - x, $0.z - z) < 0.6 }
                    }
                }, people: people)
                guide.sync(p, goal, now: now)
                guide.advance(seconds: .infinity)
                let shown = line.update(dt, at: p, yaw: 0.4, path: guide.points, hint: guide.hint, cruise: cruise, home: { Lake.physics.home(at: $0)?.id }, hold: true)
                guard let e = samples.first, e.frame == i else { continue }
                samples.removeFirst()
                let what = "\(start) frame \(i)"
                near(p, point(e.at), 3e-3, what)
                near(cruise.remaining, e.left, 5e-3, what + " left")
                near(cruise.pace, e.pace, 1e-3, what + " pace")
                near(cruise.etaSeconds, e.eta, 5e-3, what + " eta")
                XCTAssertEqual(cruise.passes, e.passes, what)
                XCTAssertEqual(guide.points.count, Int(e.path[0]), what)
                near(length(guide.points), e.path[1], 2e-2, what + " path")
                XCTAssertEqual([shown?.name, shown?.distance, shown?.eta ?? ""], e.text, what)
                XCTAssertEqual([shown?.canAccelerate == true ? 1 : 0, shown?.isAccelerated == true ? 1 : 0], e.button, what)
                let turn = (shown?.turn ?? 9) - e.turn
                near(turn.remainder(dividingBy: 2 * .pi), 0, 2e-2, what + " arrow")
            }
            XCTAssertEqual(i, leg.frames, start)
            XCTAssertEqual("\(cruise.status)", leg.status, start)
            XCTAssert(samples.isEmpty, start)
        }
    }

    func testAClosedDoorOfAnotherTownEndsTheWayAtItsHandle() {
        for e in reference.doors {
            let guide = RegionalGuide(Lake.mesh, roads: Lake.galilee.network), goal = point(e.to), end = point(e.end)
            func check(_ cells: [GalileeReference.Cell], _ what: String) {
                XCTAssertEqual([guide.gate ?? -1, guide.points.count, guide.isUsable ? 1 : 0], [cells[0].int, cells[1].int, cells[4].int], what)
                XCTAssertEqual(guide.hint ?? "", cells[3].text, what)
                near(length(guide.points), cells[2].number, 2e-2, what)
            }
            for (p, now, cells, what) in [(point(e.from), 0.0, e.far, "far"), (end, 1.0, e.near, "near"), (Vec2(end.x + 0.2, end.z), 1.4, e.beside, "beside")] {
                guide.sync(p, goal, now: now)
                guide.advance(seconds: .infinity)
                check(cells, "\(what) \(e.to)")
            }
        }
    }

    func testNamesOfPlacesAndTimes() {
        for e in reference.names { XCTAssertEqual(districtName(Vec2(e[0].number, e[1].number)), e[2].text, "\(e[0].number) \(e[1].number)") }
        for e in reference.hours { XCTAssertEqual(travelTime(e[0].number), e[1].text) }
        XCTAssertNil(walkingRestriction(visiting: true, aboard: false, carrying: false, delivery: false, talking: false, leading: false))
        XCTAssertEqual(walkingRestriction(visiting: true, aboard: false, carrying: true, delivery: true, talking: false, leading: true), "Entregue o jarro para seguir")
    }

    func testTheLastPlaceIsKept() {
        let store = MemoryStore(), visit = VisitCheckpoint(extent: 30720, margin: 60)
        visit.bind("visita", store)
        for (n, e) in reference.visits.enumerated() {
            let what = "visit \(n) \(e.does)", v = e.given
            switch e.does {
            case "save":
                let mark = v[5].text.isEmpty ? nil : MapPin(at: Vec2(v[6].number, v[7].number), label: v[5].text)
                let place = VisitPoint(pos: Vec2(v[0].number, v[1].number), heading: v[2].number, yaw: v[3].number, pitch: v[4].number, mark: mark, port: v[8].text.isEmpty ? nil : v[8].text)
                XCTAssertEqual(visit.save(place, aboard: v[9].int == 1), e.ok == 1, what)
            case "resolve":
                let c = visit.current!.pos, found = visit.resolve(valid: { distance($0, c) >= v[0].number }, clear: { $1.x <= $0.x + 0.1 })
                XCTAssertEqual(found != nil, e.ok == 1, what)
                if let found, let now = e.now { near(found.pos, Vec2(now[0].number, now[1].number), 1e-4, what) }
                continue
            default:
                store.items["gta.visit.30720.visita"] = v[0].text
                visit.bind("visita", store)
            }
            XCTAssertEqual(visit.current == nil, e.now == nil, what)
            guard let c = visit.current, let now = e.now else { continue }
            for (a, b) in zip([c.pos.x, c.pos.z, c.heading, c.yaw, c.pitch], now) { near(a, b.number, 1e-4, what) }
            XCTAssertEqual([c.mark?.label ?? "", c.port ?? ""], [now[5].text, now[7].text], what)
            near(c.mark?.at.x ?? 0, now[6].number, 1e-4, what)
        }
    }

    /// Rounds of trade with full and empty bags. Every text, price and place is that of the original.
    func testTheTradeRoundThroughTheTowns() {
        let store = MemoryStore(), life = Household(Lake.physics)
        let market = MarketPlay(Lake.plan.market, life), trip = GalileeJourney(market)
        life.bind("rota", store)
        trip.bind("rota", store)
        for (n, e) in reference.trade.enumerated() {
            let what = "step \(n) \(e.does) \(e.given)"
            var ok = true
            switch e.does {
            case "start": ok = trip.start() != nil
            case "pause": ok = trip.pause()
            case "bind": trip.bind("rota", store)
            case "bag":
                let v = e.given.split(separator: ",").map { Int($0)! }
                (life.bag.grain, life.bag.water, life.bag.bread, life.trade.coins, life.trade.figs) = (v[0], v[1], v[2], v[3], v[4])
            case "use":
                let p = trip.view!.pin.at
                if e.ok == 1 { XCTAssertEqual(trip.offer(p)?.id, e.given, what) }
                ok = trip.use(e.given, at: p)
            default: break
            }
            XCTAssertEqual(ok, e.ok == 1, what)
            guard let v = trip.view else { XCTFail(what); return }
            XCTAssertEqual([v.isActive ? 1 : 0, v.isStarted ? 1 : 0, v.completed, v.leg, v.total, v.cycle, v.reward, v.station], e.view[0..<8].map(\.int), what)
            XCTAssertEqual([v.title, v.story, v.objective, v.detail, v.from, v.to, v.goods, v.pin.label, v.stage.rawValue], e.view[8...].map(\.text), what)
            XCTAssertEqual([life.bag.grain, life.bag.water, life.bag.flour, life.bag.bread, life.trade.coins, life.trade.figs], e.bag, what)
            XCTAssertEqual(life.notice, e.said, what)
        }
        XCTAssertGreaterThan(trip.view?.cycle ?? 0, 6)
    }
}

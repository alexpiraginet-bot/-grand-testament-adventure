import XCTest
@testable import GTACore

/// The later figures are private, so here the ten lend them their bodies.
final class StreetCastingTests: XCTestCase {
    private static let lent = ["matriarca": "feirante", "moca": "tecela", "forneira": "padeira", "mestre": "anciao", "estivador": "pescador",
                               "mercador": "cordoeiro", "pastor": "viajante", "tintureira": "hortela"]
    static let catalog: PersonCatalog = {
        let json = try! Repo.data("src/data/portraits.json"), list = try! JSONSerialization.jsonObject(with: json) as! [[String: Any]]
        let more = lent.keys.sorted().map { id -> [String: Any] in
            var one = list.first { $0["id"] as? String == lent[id] }!
            one["id"] = id
            return one
        }
        return try! PersonCatalog(json: json, later: JSONDecoder().decode([PersonSpec].self, from: JSONSerialization.data(withJSONObject: more)))
    }()
    private static let crowd = StreetCrowd(Street.complete, activity: .light)
    private static let costumes = StreetCasting.costumes(crowd.people, catalog)!

    func testWithoutThemEachWearsTheFigureOfTheWardrobe() {
        XCTAssertNil(StreetCasting.costumes(Self.crowd.people, People.catalog))
        XCTAssertEqual(People.catalog.later, [])
        XCTAssertEqual(Set(Self.catalog.later), Set(Self.lent.keys))
        XCTAssertEqual(StreetRole.all.prefix(10).map(\.id), PersonCatalog.cast)
        for (role, w) in zip(StreetRole.all, Wardrobe.all) { XCTAssertEqual([role.female, role.senior], [w.female, w.senior], role.id) }
    }

    func testEveryFigureWalksTheStreetsAndKeepsSexAndAge() {
        var count: [String: Int] = [:]
        for r in Self.crowd.people {
            let role = StreetRole.all.first { $0.id == Self.costumes[r.id]!.figure }!, w = Wardrobe.all[r.model]
            XCTAssertEqual([role.female, role.senior], [w.female, w.senior])
            count[role.id, default: 0] += 1
        }
        XCTAssertEqual(count.count, 18)
        XCTAssertGreaterThan(count.values.min()!, Self.crowd.people.count / 60)
        // The same people in every session.
        XCTAssertEqual(StreetCasting.costumes(Self.crowd.people, Self.catalog), Self.costumes)
    }

    /// How many of the people have somebody with the same figure within `reach` metres.
    private func doubles(_ figure: (Resident) -> String, _ reach: Double) -> Double {
        let people = Self.crowd.people.filter { !$0.loop }
        let twins = people.filter { a in people.contains { $0 !== a && squared($0.pos, a.pos) < reach * reach && figure($0) == figure(a) } }
        return Double(twins.count) / Double(people.count)
    }

    func testFewerDoublesAreSeenTogether() {
        let before = doubles({ PersonCatalog.cast[$0.model] }, 8), after = doubles({ Self.costumes[$0.id]!.figure }, 8)
        print("RASTRO iguais a menos de 8 m:", before, "->", after, "| 14 m:", doubles({ PersonCatalog.cast[$0.model] }, 14), "->", doubles({ Self.costumes[$0.id]!.figure }, 14))
        XCTAssertLessThan(after, before * 0.5)
    }

    func testOnlyTheLaterOnesKeepTheColoursTheyWereMadeWith() {
        let people = Self.crowd.people.filter { !$0.loop }, natural = people.filter { Self.costumes[$0.id]!.isNatural }
        XCTAssertGreaterThan(natural.count, 60)
        for r in natural {
            let own = Self.costumes[r.id]!
            XCTAssertTrue(Self.catalog.later.contains(own.figure))
            XCTAssertFalse(natural.contains { $0 !== r && squared($0.pos, r.pos) < 15 * 15 && Self.costumes[$0.id] == own }, "two alike side by side")
        }
        XCTAssertEqual(clothLook(figure: "moca", palette: -1, male: false, id: 3).mean, 0)
    }

    func testBasketsStayInHandsThatCanHoldThem() {
        let porters = Self.crowd.people.filter { cargo(for: $0) != nil }
        XCTAssertGreaterThan(porters.count, 20)
        for r in porters { XCTAssertTrue(PersonCatalog.cast.contains(Self.costumes[r.id]!.figure), "\(r.id)") }
    }

    func testALaterFigureIsDyedOnlyByItsOwnMeasures() throws {
        XCTAssertEqual(clothLook(figure: "moca", palette: 2, male: false, id: 3).mean, 0, "nobody measured her: she keeps her clothes")
        let json = Data(#"{"tunic": [0.2, 0.15, 0.1], "skin": {"face": [0.1, 0.24, 0.3, 0.2], "arms": [0.05, 0.12, 0.2, 0.13]}}"#.utf8)
        let c = clothLook(figure: "moca", palette: 2, male: false, id: 3, tones: try JSONDecoder().decode(PersonTones.self, from: json))
        XCTAssertEqual(c.mean, 0.2 * 0.2126 + 0.15 * 0.7152 + 0.1 * 0.0722, accuracy: 1e-5)
        XCTAssertEqual(c.limb, 0.12)
        XCTAssertEqual(c.lift, 1.72, accuracy: 1e-4)
    }

    func testTheStreetDrawsThem() {
        let people = Townspeople(Street.complete, catalog: Self.catalog, physics: Street.physics), here = Vec2(-3.6, 77)
        var seen = Set<String>()
        for _ in 0..<4 { for p in people.update(player: here, feetY: 0, dt: 1 / 60, eye: Point3(here, y: 1.7)) { seen.insert(p.figure) } }
        XCTAssertGreaterThan(seen.intersection(Self.catalog.later).count, 3)
        for p in people.drawn { XCTAssertEqual(people.joints(of: p.id).count, 31) }
    }

    func testTheCourtWearsThemOnlyOnItsFeet() throws {
        let g = TempleSimulation(TempleTests.data, save: Save(now: 0, id: "teste")), crowd = TempleCrowd(g, catalog: Self.catalog), plain = TempleCrowd(g, catalog: People.catalog)
        g.begin()
        g.update(1.0 / 60, GameInput(), now: 0)
        let drawn = crowd.update(g, 1.0 / 60, eye: g.camera(aspect: 0.5).eye), before = plain.update(g, 1.0 / 60, eye: g.camera(aspect: 0.5).eye)
        XCTAssertGreaterThan(Set(drawn.map(\.figure)).count, Set(before.map(\.figure)).count)
        for (p, person) in zip(drawn, g.people.people) where person.spot.seated {
            XCTAssertEqual(p.figure, PersonCatalog.cast[person.spot.model])
            XCTAssertEqual(p.palette, person.spot.palette % 8)
        }
        XCTAssert(before.allSatisfy { $0.palette >= 0 })
    }
}

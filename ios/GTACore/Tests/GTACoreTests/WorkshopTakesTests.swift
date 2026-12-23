import XCTest
@testable import GTACore

final class WorkshopTakesTests: XCTestCase {
    private func takes() throws -> (WorkshopTakes, SoundSamples) {
        let wave = try XCTUnwrap(SoundSamples(wav: Repo.data("ios/Dados/oficina/sons.wav")))
        return (try XCTUnwrap(WorkshopTakes(Repo.data("ios/Dados/oficina/sons.json"), wave)), wave)
    }

    func testNoTakeIsHeardTwiceInARow() throws {
        let (all, _) = try takes()
        for kind in [Foley.clay, .linen, .wood, .plunge, .dirt] {
            var last = -1.0, heard: Set<Double> = []
            for _ in 0..<200 {
                let at = all.next(for: kind, onGrass: true)?.from ?? -2
                XCTAssertNotEqual(at, last, kind.rawValue)
                last = at
                heard.insert(at)
            }
            // The recording of the village keeps its turn where it exists.
            XCTAssertEqual(heard.contains(-2), [.linen, .wood].contains(kind), kind.rawValue)
            XCTAssertGreaterThan(heard.count, 4, kind.rawValue)
        }
        XCTAssertNil(all.next(for: .dirt))
        XCTAssertNil(all.next(for: .coin))
    }

    /// The gains of the game were tuned for the sounds of the original: a new take is as loud as the one it stands for.
    func testTheyAreAsLoudAsTheOriginal() throws {
        let (all, wave) = try takes(), bank = try XCTUnwrap(SoundSamples(wav: Repo.data("ios/Dados/efeitos.wav")))
        func loudest(_ s: SoundSamples, _ from: Int, _ count: Int) -> Double {
            let n = 1440, x = s.data[from..<from + count].map { Double($0) * Double($0) } + [Double](repeating: 0, count: max(0, n - count))
            var sum = x[0..<n].reduce(0, +), best = sum
            for i in n..<max(n, x.count) { sum += x[i] - x[i - n]; best = max(best, sum) }
            return (best / Double(n)).squareRoot()
        }
        for kind in [Foley.clay, .brush, .plunge, .skip, .gangway] {
            let old = SoundTables.effects[kind]!, want = loudest(bank, old[0], old[1])
            for _ in 0..<12 {
                let t = try XCTUnwrap(all.next(for: kind))
                XCTAssertEqual(loudest(wave, Int((t.from * 24000).rounded()), Int((t.lasting * 24000).rounded())) / want, 1, accuracy: 0.35, kind.rawValue)
            }
        }
    }

    func testGrassGrowsInTheFieldAndNotOnTheStreetOrTheBeach() throws {
        let world = try Shared.world(), file = try XCTUnwrap(SceneryTests.file).get()
        let roads = world.galilee.flatMap { RoadField($0.lanes, yards: $0.yards, mobile: true) }, ground = world.trodden(file)
        let meadow = Meadow(world.terrain) { p in max(ground.worn(p), roads?.mask(p.x, p.z) ?? 0, 1.25 * (roads?.yard(p.x, p.z) ?? 0)) }
        func share(_ c: Vec2, _ r: Double) -> Double {
            var n = 0.0
            for i in -5...5 { for j in -5...5 where meadow.grown(Vec2(c.x + Double(i) * r / 5, c.z + Double(j) * r / 5)) > 0.3 { n += 1 } }
            return n / 121
        }
        let points = world.terrain.meta.points
        XCTAssertGreaterThan(share(Vec2(-300, 395), 12), 0.6)
        XCTAssertLessThan(share(WorldMeta.point(points.simao), 5), 0.05)
        XCTAssertLessThan(share(WorldMeta.point(points.start), 3), 0.05)
    }
}

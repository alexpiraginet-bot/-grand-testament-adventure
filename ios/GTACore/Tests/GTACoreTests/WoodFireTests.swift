// The fire of wood that a scene lights with a lamp whose name begins with “fogo”: it is heard near by, it is seen from far away and
// gives more light than a lamp, and nobody walks through it.
import XCTest
@testable import GTACore

final class WoodFireTests: XCTestCase {
    func testItCracklesNearHimAndIsSilentFarAway() {
        func heard(_ away: Double) -> [SoundCue] {
            let town = TownSound()
            var s = TownMix(), all: [SoundCue] = []
            s.fire = Vec2(away, 0)
            for _ in 0..<600 { town.begin(1 / 30); town.world(1 / 30, s); all += town.cues }
            return all
        }
        let near = heard(3), far = heard(9)
        XCTAssertGreaterThan(near.filter { $0.kind == .ember }.count, 8)
        XCTAssertTrue(near.contains { $0.kind == .wood })
        XCTAssertTrue(near.allSatisfy { ($0.pan ?? 0) > 0.3 }, "it burns to the right of him")
        XCTAssertLessThan(far.map(\.gain).max() ?? 0, near.map(\.gain).max() ?? 0)
        XCTAssertTrue(heard(20).isEmpty)
    }

    func testItIsSeenFromFarAwayAndStandsInTheWay() throws {
        guard let file = SceneryTests.file else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let p = try MissionPlayer("mc-monte"), g = p.g, stage = p.play.stage
        let fire = try XCTUnwrap(stage.lamps.values.first { $0.isFire }), at = Vec2(fire.at.x, fire.at.z)
        let hearths = try Hearths(file.get(), homes: g.world.homes), lamps = Array(stage.lamps.values)
        XCTAssertEqual(hearths.fires(lamps, hero: Vec2(at.x + 120, at.z), time: 3).count, lamps.filter(\.isFire).count)
        XCTAssertTrue(hearths.fires(lamps, hero: Vec2(at.x + 400, at.z), time: 3).isEmpty)
        // Its light is there beside that of a lamp, flickers without going out, and fades when he goes away.
        func strength(_ away: Double, _ time: Double) -> Float { hearths.blaze(g.life, lamps, hero: Vec2(at.x + away, at.z), time: time)?.strength ?? 0 }
        for t in stride(from: 0.0, to: 20, by: 0.07) { XCTAssertGreaterThan(strength(6, t), 5) }
        XCTAssertLessThan(strength(26, 3), 0.5 * strength(6, 3))
        XCTAssertEqual(strength(31, 3), 0)
        XCTAssertNil(hearths.light(g.life, hero: Vec2(at.x + 6, at.z), time: 3, stands: lamps), "a fire is not a lamp")
        // He walks at it and comes to stand before the stones.
        _ = p.go(to: at, within: 0.1, seconds: 14)
        XCTAssertGreaterThan(distance(g.hero.pos, at), 0.55)
    }
}

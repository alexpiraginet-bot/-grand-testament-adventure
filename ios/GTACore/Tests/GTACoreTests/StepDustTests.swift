@testable import GTACore
import XCTest

final class StepDustTests: XCTestCase {
    private func fall(_ x: Double, speed: Double, _ sole: Footfall.Sole = .left) -> Footfall {
        Footfall(at: Point3(x: x, y: 5, z: 0), heading: .pi / 2, sole: sole, speed: speed)
    }

    /// How much of a cloud can be seen at its best: thickness times the width of it.
    private func cloud(_ d: StepDust, from t: Double) -> Double {
        stride(from: t, to: t + 3, by: 1.0 / 30).map { t in d.picture(time: t, wind: 0).reduce(0) { $0 + Double($1[4] * $1[3]) } }.max() ?? 0
    }

    func testEachStepLiftsALittleAndRunningLiftsMore() {
        var walk = StepDust(), run = StepDust(), creep = StepDust()
        walk.step(fall(0, speed: 1.3), time: 0)
        run.step(fall(0, speed: 3.6), time: 0)
        creep.step(fall(0, speed: 0.1), time: 0)
        XCTAssertEqual(walk.puffs.count, 1)
        XCTAssertGreaterThan(cloud(run, from: 0), 3 * cloud(walk, from: 0))
        XCTAssertEqual(creep.puffs.count, 0)
    }

    /// Whoever stops out of a run slides; whoever slows down, or stops out of a walk, does not.
    func testOnlyAHardStopThrowsDustForward() {
        func puffs(_ speeds: [Double?]) -> [StepDust.Puff] {
            var d = StepDust()
            for (i, v) in speeds.enumerated() { d.brake(at: Point3(x: 0, y: 5, z: 0), heading: .pi / 2, speed: v, dt: 1.0 / 60, time: Double(i) / 60) }
            return d.puffs
        }
        let hard = puffs([Double](repeating: 3.6, count: 30) + (0..<30).map { max(0, 3.6 - Double($0) * 0.2) })
        XCTAssertEqual(hard.count, 5)
        XCTAssertTrue(hard.allSatisfy { $0.way.x > 0 })
        XCTAssertEqual(puffs([Double](repeating: 3.6, count: 30) + (0..<120).map { max(0, 3.6 - Double($0) * 0.03) }).count, 0)
        // He runs up on a roof or a pier: that is no stop.
        XCTAssertEqual(puffs([Double?](repeating: 3.6, count: 30) + [Double?](repeating: nil, count: 30) + [Double?](repeating: 0, count: 30)).count, 0)
        XCTAssertEqual(puffs([Double](repeating: 1.4, count: 30) + [Double](repeating: 0, count: 60)).count, 0)
    }

    func testAnAnimalLiftsSomethingForEachHalfMetreAndNothingWhenItIsPutElsewhere() {
        var d = StepDust()
        for i in 0..<300 { d.trample("a", at: Point3(x: Double(i) * 0.01, y: 5, z: 0), heading: .pi / 2, size: 1, time: 0) }
        XCTAssertEqual(Double(d.puffs.count), 5, accuracy: 1)
        let before = d.puffs.count
        d.trample("a", at: Point3(x: 40, y: 5, z: 0), heading: .pi / 2, size: 1, time: 0)
        XCTAssertEqual(d.puffs.count, before)
    }

    /// Nothing pops: a cloud comes, spreads and goes little by little, always over its ground, and leaves the list.
    func testACloudComesAndGoesLittleByLittle() {
        var d = StepDust()
        d.step(fall(0, speed: 3.6), time: 0)
        var last = 0.0, wide = 0.0
        let own = Float(d.puffs[0].seed)
        for i in 0..<240 {
            let t = Double(i) / 60
            d.update(time: t)
            let p = d.picture(time: t, wind: 3.5).first { $0[5] == own }
            let much = Double(p?[4] ?? 0), half = Double(p?[3] ?? 0)
            XCTAssertLessThan(abs(much - last), 0.2)
            if let p {
                XCTAssertGreaterThan(p[1], p[6])
                XCTAssertGreaterThanOrEqual(half, wide)
                XCTAssertTrue((0...1).contains(p[7]))
            }
            (last, wide) = (much, half)
        }
        XCTAssertEqual(d.puffs.count, 0)
    }

    /// Where a level shows fewer clouds than there are, the oldest go, and each step on the way out is a small one.
    func testTheOldestCloudsFadeBeforeTheyAreLeftOut() {
        var d = StepDust()
        for i in 0..<40 { d.step(fall(Double(i), speed: 1.3), time: Double(i) * 0.01) }
        let all = d.picture(time: 0.5, wind: 0), few = StepDust.newest(all, most: 24)
        XCTAssertEqual(few.count, 24)
        XCTAssertEqual(few.last, all.last)
        for (i, p) in few.enumerated() {
            let whole = all[all.count - 24 + i][4], next = i + 1 < 24 ? few[i + 1][4] / all[all.count - 23 + i][4] : 1
            XCTAssertLessThanOrEqual(abs(next - p[4] / whole), 0.126)
        }
        XCTAssertLessThan(few[0][4] / all[16][4], 0.13)
        XCTAssertEqual(StepDust.newest(Array(all.prefix(10)), most: 24), Array(all.prefix(10)))
        XCTAssertEqual(StepDust.newest(all, most: 0), [])
    }

    func testThereIsRoomForSoManyAndNoMore() {
        var d = StepDust()
        for i in 0..<500 { d.step(fall(Double(i), speed: 3.6), time: 0) }
        XCTAssertEqual(d.puffs.count, StepDust.room)
        XCTAssertLessThanOrEqual(StepDust.room * MemoryLayout<SIMD8<Float>>.stride, 4096)
        for t in QualityTier.allCases { XCTAssertLessThanOrEqual(QualitySettings(t).stepDust, StepDust.room) }
    }

    /// In the whole game: he runs down the street of the market and lets go of the stick.
    func testHeStopsOutOfARunInTheStreet() throws {
        let g = try GameVillageTests.game()
        guard let glb = try? Repo.data("ios/PrivateAssets/jesus-medio.glb") else { throw XCTSkip("Corpo privado ausente") }
        XCTAssertTrue(g.wear(try SkinnedModel(glb: glb, walk: "walk"), walks: try Walks.library.get()))
        g.hero.pos = Vec2(-4.4, 54)
        (g.hero.heading, g.yaw) = (3.1, 3.1)
        g.motion.reset(g.hero.pos, floor: g.world.floor(-4.4, 54))
        func go(_ seconds: Double, _ y: Double) -> Double {
            var top = 0.0
            for _ in 0..<Int(seconds * 60) {
                var input = GameInput()
                (input.moveY, input.run) = (y, y > 0)
                g.update(1.0 / 60, input, now: 1)
                top = max(top, g.pace)
            }
            return top
        }
        XCTAssertGreaterThan(go(3, 1), 2.6)
        func ahead() -> Int { g.dust.puffs.filter { $0.way.x * sin(g.hero.heading) - $0.way.z * cos(g.hero.heading) > 0.5 && $0.birth > g.time - 1 }.count }
        XCTAssertEqual(ahead(), 0)
        XCTAssertGreaterThan(g.dust.puffs.count, 6)
        _ = go(0.8, 0)
        XCTAssertGreaterThanOrEqual(ahead(), 5)
    }
}

// The day that passes, his house and his bed, each played with the same stick and button as on the phone.
import Foundation
import XCTest
@testable import GTACore

final class HomeTests: XCTestCase {
    // MARK: The clock

    func testADayPassesAndIsCounted() {
        var clock = DayClock(), seen: [String] = [], seconds = 0.0
        XCTAssertEqual(clock.day, 1)
        while clock.day < 3 {
            clock.tick(1.0 / 30)
            seconds += 1.0 / 30
            if clock.label != seen.last { seen.append(clock.label) }
        }
        let day = ["Amanhecer", "Manhã", "Meio-dia", "Tarde", "Entardecer", "Noite", "Madrugada"]
        XCTAssertEqual(Array(seen.dropFirst().prefix(13)), Array(day[2...]) + day + ["Amanhecer"].prefix(1))
        // From half past seven until the second dawn after it.
        near(seconds, (14 * DayClock.slow + 10 * DayClock.quick) * 2 - 2.5 * DayClock.slow, 1)
        XCTAssertEqual(DayClock(day: 4, hour: 2).day, 4, "after midnight it is still the same day for who did not sleep")
        near(DayClock(day: 4, hour: 2).hour, 2)
    }

    func testAMissionHoldsTheHourAndARestLetsItRun() {
        var clock = DayClock(hour: 15.9)
        for _ in 0..<3000 { clock.tick(0.1, hold: DayClock.dawn...DayClock.filmed) }
        near(clock.hour, DayClock.filmed, 1e-9)
        for _ in 0..<30 { clock.tick(0.1) }
        XCTAssertGreaterThan(clock.hour, DayClock.filmed)
        // Outside of the hours of the mission time goes on.
        clock = DayClock(hour: 22)
        for _ in 0..<600 { clock.tick(0.1, hold: DayClock.dawn...DayClock.filmed) }
        XCTAssertGreaterThan(clock.hour, 23)
        clock.run(to: DayClock.rising, in: 7)
        var last = clock, longest = 0.0, frames = 0
        while clock.isRunning { clock.tick(1.0 / 60); longest = max(longest, clock.hours(since: last)); last = clock; frames += 1 }
        XCTAssertEqual(frames, 420, accuracy: 2)
        XCTAssertLessThan(longest, 0.05, "the night has no jerk")
        near(clock.hour, DayClock.rising, 1e-9)
        XCTAssertEqual(clock.day, 2)
    }

    // MARK: The light

    func testTheAfternoonIsThatOfTheFilmAndNothingJumps() {
        func parts(_ d: DayLight) -> [Float] {
            [d.sun, d.zenith, d.bounce, d.haze, d.water, d.sky].flatMap { [$0.x, $0.y, $0.z] } + [d.power, d.ambient, d.environment]
        }
        let film = DayLight(.morning), late = DayCourse.light(at: DayClock.filmed)
        for (a, b) in zip(parts(film), parts(late)) { XCTAssertEqual(a, b, accuracy: 0.06) }
        XCTAssertGreaterThan(dot(film.direction, late.direction), 0.997, "the sun of the film stands where it stood")
        var before = DayCourse.light(at: 0)
        for i in 1...(24 * 180) {
            let now = DayCourse.light(at: Double(i) / 180 >= 24 ? 0 : Double(i) / 180)
            for (a, b) in zip(parts(before), parts(now)) { XCTAssertLessThan(abs(a - b), 0.09, "at \(Double(i) / 180)") }
            XCTAssertGreaterThan(now.direction.y, 0.11)
            // Sun and moon change places only while neither throws a shadow.
            if dot(before.direction, now.direction) < 0.999 { XCTAssertLessThan(min(before.power, now.power), 0.1, "at \(Double(i) / 180)") }
            before = now
        }
        XCTAssertGreaterThan(DayCourse.sun(12).y, 0.8)
        XCTAssertGreaterThan(DayCourse.sun(6).x, 0.6, "it rises in the east")
        XCTAssertLessThan(DayCourse.sun(18).x, -0.6)
    }

    // MARK: The record

    func testTheRecordOfTheDaysAndSavesWithoutOne() throws {
        let store = MemoryStore()
        var home = HomeLife(nil)
        home.bind("a", store, period: .sunset)
        near(home.clock.hour, DayClock.hour(of: .sunset), 1e-9, "a village from before keeps its time of day")
        XCTAssertEqual(home.clock.day, 1)
        home.clock = DayClock(day: 9, hour: 21.25)
        (home.oil, home.wasTold) = (0.4, true)
        home.persist()
        home = HomeLife(nil)
        home.bind("a", store, period: .morning)
        XCTAssertEqual(home.clock.day, 9)
        near(home.clock.hour, 21.25, 0.002)
        XCTAssertTrue(home.wasTold)
        near(home.oil, 0.4, 0.001)
        for broken in ["", "{}", "{\"v\":2,\"day\":3,\"hour\":4}", "{\"v\":1,\"day\":-3,\"hour\":4}", "{\"v\":1,\"day\":3,\"hour\":40}", String(repeating: "x", count: 4000)] {
            store.items["gta.casa.i1.a"] = broken
            home.bind("a", store, period: .morning)
            XCTAssertEqual(home.clock.day, 1, broken)
        }
        // What a later version adds does not matter.
        store.items["gta.casa.i1.a"] = "{\"v\":1,\"day\":3,\"hour\":4.5,\"novo\":true}"
        home.bind("a", store, period: .morning)
        XCTAssertEqual(home.clock.day, 3)
    }

    // MARK: Played, with the stick and the button

    /// With his body when this machine has the private model.
    private func game() throws -> GameSimulation {
        let g = try WholeGameTests.game()
        if g.body == nil, let glb = try? Repo.data("ios/PrivateAssets/jesus.glb") { XCTAssertTrue(g.wear(try SkinnedModel(glb: glb))) }
        return g
    }

    private func run(_ g: GameSimulation, _ seconds: Double, _ stick: Vec2 = Vec2(0, 0), action: Bool = false, until: () -> Bool = { false }) {
        for i in 0..<max(1, Int(seconds * 60)) where !until() {
            var input = GameInput()
            (input.moveX, input.moveY, input.action) = (stick.x, stick.z, action && i == 0)
            g.update(1.0 / 60, input, now: 1)
            _ = g.camera(portrait: false)
        }
    }

    private func press(_ g: GameSimulation, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<12 where g.target?.label != label { g.switchTarget(); run(g, 1.0 / 60) }
        XCTAssertEqual(g.target?.label, label, file: file, line: line)
        run(g, 1.0 / 60, action: true)
    }

    /// Through places in the metres of his house, x along the front and z towards the street.
    private func walk(_ g: GameSimulation, _ way: [Vec2], file: StaticString = #filePath, line: UInt = #line) throws {
        let plan = try XCTUnwrap(g.world.home).plan
        for q in way {
            let p = buildingPoint(plan, q.x, q.z)
            for _ in 0..<(20 * 60) where distance(g.hero.pos, p) > 0.14 {
                g.yaw = heading(from: g.hero.pos, to: p)
                run(g, 1.0 / 60, Vec2(0, 1))
            }
            XCTAssertLessThan(distance(g.hero.pos, p), 0.15, "he does not reach \(q)", file: file, line: line)
        }
    }

    func testFromTheStreetToHisBedAndTheNextMorning() throws {
        let g = try game(), h = try XCTUnwrap(g.world.home), bed = try XCTUnwrap(g.bed)
        XCTAssertEqual(h.id, 44)
        XCTAssertLessThan(distance(g.hero.pos, Vec2(h.plan.x, h.plan.z)), 8, "it is near the start")
        g.home.set(20)
        if g.world.physics.doors[h.id]?.open == false {
            try walk(g, [Vec2(0.1, h.plan.d / 2 + 0.75)])
            press(g, "Abrir porta")
            run(g, 2)
        }
        try walk(g, [Vec2(0, 1.4), Vec2(0, -0.7), Vec2(1.7, -1.1)])
        press(g, "Deitar-se")
        var stages: [String] = [], under = false
        run(g, 40, until: {
            if let s = bed.stage?.rawValue, s != stages.last { stages.append(s) }
            if bed.isAsleep, let b = g.body {
                // On his back on the straw, head on the rolled mantle, and nothing of him in the wood or in the air.
                let p = b.points
                for q in [p.hips, p.head] + p.ankles + p.wrists {
                    let l = localPoint(h.plan, q.x, q.z), up = q.y - h.plan.y
                    XCTAssertTrue(l.x > HomeHouse.Bed.foot && l.x < HomeHouse.Bed.head && abs(l.z - HomeHouse.Bed.z) < HomeHouse.Bed.half, "\(l)")
                    XCTAssertTrue(up > HomeHouse.Bed.top && up < HomeHouse.Bed.top + 0.36, "\(up)")
                }
                XCTAssertGreaterThan(p.head.y, p.ankles[0].y)
            }
            under = under || bed.isUnderTheSky
            return !bed.isActive && stages.count > 3
        })
        XCTAssertEqual(stages, ["walk", "turn", "lower", "recline", "cover", "sleep", "uncover", "rouse", "rise"])
        XCTAssertTrue(under)
        XCTAssertEqual(g.home.clock.day, 2)
        XCTAssertGreaterThan(g.home.clock.hour, 5.6)
        XCTAssertLessThan(g.home.clock.hour, 6)
        XCTAssertEqual(g.life.period, .morning)
        XCTAssertTrue(g.canStand(g.hero.pos))
        // Out into the street of the new day.
        try walk(g, [Vec2(1.7, -1.1), Vec2(0, -0.7), Vec2(0, 1.4), Vec2(0, h.plan.d / 2 + 1.2)])
    }
}

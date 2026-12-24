// Port of test/traversal.test.ts, without the vault and the dive.
import XCTest
@testable import GTACore

private let idle = Drive()
private let sprint = Drive(x: 1, run: true)
private let leap = Drive(jump: true)

/// How fast the web version runs. What is compared with it runs like it.
let webRunSpeed = 5.2

private func free(_ support: @escaping (Double) -> Double = { _ in 2 }) -> TravelSpace { TravelSpace { x, _, _, _ in support(x) } }

private final class Pilot {
    let body = Walker(), m = Traversal()
    var space: TravelSpace
    init(_ space: TravelSpace = free(), at floor: Double? = nil) {
        self.space = space
        m.runSpeed = webRunSpeed
        m.reset(body.pos, floor: floor ?? space.support(0, 0, 0, true))
    }
    func step(_ dt: Double, _ drive: Drive = idle) { m.update(dt, body, drive, space) }
}

final class TraversalTests: XCTestCase {
    func testJumpIsStableFrom12To144Hz() {
        var distances: [Double] = []
        for hz in [12, 14, 20, 30, 45, 60, 90, 120, 144] {
            let p = Pilot(), dt = 1 / Double(hz)
            var peak = 0.0, landed = 0
            for i in 0..<(hz * 2) {
                var d = sprint
                d.jump = i == Int((0.5 * Double(hz)).rounded())
                p.step(dt, d)
                peak = max(peak, p.m.y - 2)
                if p.m.landed > 0 { landed += 1 }
            }
            near(peak, Motion.launch * Motion.launch / (2 * Motion.gravity), 0.013)
            XCTAssertEqual(landed, 1)
            XCTAssertEqual(p.m.totals.jumps, 1)
            XCTAssert(p.m.standing && p.m.y == 2)
            let start = p.body.pos.x
            for _ in 0..<hz { p.step(dt) }
            distances.append(p.body.pos.x)
            XCTAssert(p.body.pos.x > start + 0.38 && p.body.pos.x < start + 0.45)
            XCTAssertEqual(p.m.vx, 0)
        }
        XCTAssertLessThan(distances.max()! - distances.min()!, 0.02)
    }

    func testEarlyAndLateInputWorkOnceAndDoubleJumpsDoNot() {
        let cliff = free { $0 > 0.44 ? 1 : 2 }
        let p = Pilot(cliff)
        for _ in 0..<40 where !p.m.airborne { p.step(1.0 / 60, sprint) }
        XCTAssertEqual(p.m.totals.falls, 1)
        p.step(0.052, sprint)
        var jumping = sprint
        jumping.jump = true
        p.step(1.0 / 60, jumping)
        XCTAssert(p.m.vy > 4 && p.m.totals.jumps == 1)
        p.step(0.19, leap)
        p.step(0.22)
        XCTAssertEqual(p.m.totals.jumps, 1)
        for _ in 0..<80 where p.m.y > 1.35 { p.step(1.0 / 60) }
        XCTAssert(p.m.airborne && p.m.vy < 0)
        p.step(1.0 / 60, leap)
        p.step(0.08)
        XCTAssert(p.m.totals.jumps == 2 && p.m.vy > 0)
        let late = Pilot(cliff)
        while !late.m.airborne { late.step(0.05, sprint) }
        late.step(0.17)
        late.step(0.05, leap)
        XCTAssertLessThan(late.m.vy, 0)
    }

    func testHardFall() {
        let p = Pilot(at: 13)
        p.step(0.18)
        near(p.m.y, 13 - 0.5 * Motion.gravity * 0.18 * 0.18, 0.005)
        XCTAssert(p.m.airborne && p.m.vy < 0)
        var land = 0.0
        for _ in 0..<60 { p.step(0.05); land += p.m.landed }
        XCTAssertEqual(p.m.ground, 2)
        near(p.m.y, 2, 0.005)
        XCTAssertEqual(p.m.impactHeight, 11)
        XCTAssertEqual(p.m.totals.landings, 1)
        XCTAssertEqual(land, 1)
        XCTAssertEqual(p.m.land, 0)
    }

    func testLintelLoadAndWall() {
        var low = free()
        low.ceiling = { _, _, _ in 2 + bodyHeight + 0.32 }
        let p = Pilot(low)
        var high = 0.0
        for i in 0..<64 { p.step(1.0 / 60, i == 0 ? leap : idle); high = max(high, p.m.y) }
        near(high, 2.32, 0.005)
        XCTAssertTrue(p.m.standing)
        low.ceiling = { _, _, _ in 2 + bodyHeight + 0.025 }
        let tight = Pilot(low)
        tight.step(0.05, leap)
        XCTAssertEqual(tight.m.totals.jumps, 0)
        let jar = Pilot()
        jar.step(0.01, Drive(jump: true, loaded: true))
        XCTAssert(jar.m.vy > 3.5 && jar.m.vy < 4)
        var walled = free()
        walled.move = { p, dx, dz, _, _ in Vec2(min(0.8, p.x + dx), p.z + dz) }
        let w = Pilot(walled)
        for _ in 0..<24 { w.step(0.08, sprint) }
        XCTAssertEqual(w.body.pos.x, 0.8)
        near(w.m.vx, 0, 0.005)
        w.step(0.05, Drive(x: -1, run: true))
        XCTAssertLessThan(w.m.vx, 0)
    }

    func testSwimmingFollowsCrestsBoostsOnceAndWadesAshore() {
        var floor = -0.89, wave = 0.0
        var lake = free { _ in floor }
        lake.wave = { _, _ in wave }
        let p = Pilot(lake)
        XCTAssertEqual(p.m.mode, .wade)
        floor = -0.98; p.step(0.05); XCTAssertTrue(p.m.swimming)
        floor = -0.865; p.step(0.05); XCTAssertTrue(p.m.swimming)
        floor = -0.81; p.step(0.05); XCTAssertTrue(p.m.standing)
        for n in 0..<200 {
            floor = max(-7, floor - 0.015)
            wave = 0.082 * sin(Double(n) * 0.05)
            p.step(0.025)
            if floor < -1.35 { near(p.m.y, -Motion.waterline + wave, 0.03) }
        }
        XCTAssertTrue(p.m.swimming)
        XCTAssertEqual(p.m.totals.falls, 0)
        p.step(0.02, leap); XCTAssertTrue(p.m.kick)
        p.step(0.08, leap); XCTAssertFalse(p.m.kick)
        let stroke = p.m.stroke, boost = p.m.boost
        p.step(0, leap)
        p.step(.nan)
        XCTAssert(p.m.stroke == stroke && p.m.boost == boost)
        for _ in 0..<60 { p.step(0.02) }
        XCTAssertLessThan(p.body.pos.z, -0.44)
        p.step(0.05, leap)
        XCTAssertEqual(p.m.totals.kicks, 2)
        for _ in 0..<170 { floor = min(0.2, floor + 0.05); p.step(0.025) }
        XCTAssert(p.m.standing && !p.m.wet && !p.m.swimming)
        XCTAssertEqual(p.m.swim, 0)
        near(p.m.y, 0.2, 0.005)
    }

    func testFlightOnAMovingDeck() {
        for hz in [12, 30, 60, 144] {
            let p = Pilot()
            var peak = 0.0, floor = 0.0
            for i in 0..<(hz * 3) {
                let t = Double(i) / Double(hz)
                floor = 0.46 + 0.06 * sin(3.3 * t)
                p.body.pos = Vec2(4.2 * t, sin(t))
                p.m.ride(1 / Double(hz), p.body, floor: floor, jump: i == hz)
                peak = max(peak, p.m.y - floor)
                XCTAssertGreaterThanOrEqual(p.m.y, floor - 0.0002)
            }
            XCTAssert(peak > 0.75 && peak < 1.15)
            XCTAssert(p.m.totals.landings == 1 && p.m.totals.jumps == 1)
            XCTAssert(p.m.y == floor && p.m.standing)
        }
    }

    func testRecoveryWalksBackThroughUniquePoints() {
        var trail = SafeFooting()
        for i in 0..<75 { trail.remember(Vec2(Double(i), 0), heading: 1, port: "magdala") { _ in true } }
        XCTAssertEqual(trail.size, 36)
        XCTAssertEqual(trail.latest?.pos.x, 74)
        let here = Vec2(79, 0)
        let end = trail.retreat(from: here) { $0.x < 70 }
        XCTAssertEqual(end?.pos.x, 68)
        XCTAssertEqual(end?.port, "magdala")
        XCTAssertEqual(trail.retreat(from: Vec2(68, 0)) { _ in true }?.pos.x, 66)
        XCTAssertEqual(trail.latest?.pos.x, 66)
        XCTAssertNil(trail.retreat(from: here) { _ in false })
        trail.reset()
        XCTAssertNil(trail.latest)
        XCTAssertNil(trail.retreat(from: here) { _ in true })
    }

    func testLongDropAbsorbsSpeedWithoutLockingInput() {
        for hz in [14, 30, 60, 120] {
            let p = Pilot(at: 7.5), dt = 1 / Double(hz)
            for _ in 0..<(hz * 2) where p.m.landed == 0 { p.step(dt, sprint) }
            XCTAssert(p.m.standing && p.m.landed == 1 && p.m.vx < 3.1 && p.m.vx > 0)
            let compressed = p.m.recovery
            XCTAssertGreaterThan(compressed, 0.85)
            p.step(0, leap)
            XCTAssertEqual(p.m.recovery, compressed)
            p.step(0.084, Drive(x: -1, run: true))
            XCTAssertLessThan(p.m.vx, 1)
            for _ in 0..<hz { p.step(dt, sprint) }
            XCTAssertEqual(p.m.recovery, 0)
            near(p.m.vx, 5.2, 0.005)
            p.step(dt, leap)
            XCTAssertTrue(p.m.airborne)
        }
    }

    func testNormalJumpKeepsSpeedAndWaterAbsorbsADrop() {
        let level = Pilot()
        for i in 0..<110 { var d = sprint; d.jump = i == 18; level.step(1.0 / 60, d) }
        XCTAssertEqual(level.m.totals.landings, 1)
        XCTAssertEqual(level.m.recovery, 0)
        near(level.m.vx, 5.2, 0.005)
        let lake = Pilot(free { _ in -6 }, at: 7.5)
        for _ in 0..<130 where !lake.m.swimming { lake.step(1.0 / 60, sprint) }
        XCTAssert(lake.m.swimming && lake.m.recovery == 0 && lake.m.land == 0)
    }

    func testBoardingEndsTheShoreUpdateOnTheSeat() {
        for hz in [4, 10, 14, 15, 24, 30, 60, 120, 144] {
            for floor in [0.59, 0.28] {
                var transfers = 0, probes = 0
                let seat = Vec2(0.17, -1.75)
                var shore = TravelSpace { _, _, _, _ in if transfers > 0 { probes += 1 }; return -4 }
                shore.ledge = { _, _, _, _, _ in
                    Grip(point: seat, edge: Vec2(0, -0.42), top: floor + 0.18, floor: floor, heading: 0, boat: true)
                }
                shore.climbEnd = { _ in transfers += 1 }
                let p = Pilot(shore), dt = 1 / Double(hz)
                p.step(dt, leap)
                for _ in 0..<(2 * hz) where transfers == 0 { p.step(dt, sprint) }
                XCTAssertEqual(transfers, 1)
                XCTAssertEqual(probes, 0)
                XCTAssertEqual(p.m.mode, .ground)
                XCTAssertEqual(p.body.pos, seat)
                XCTAssert(p.m.totals.falls == 0 && p.m.totals.climbs == 1)
                near(p.m.y, floor, 0.005)
                near(p.m.vy, 0, 0.005)
                p.m.ride(dt, p.body, floor: floor + 0.015, jump: false)
                XCTAssertTrue(p.m.standing)
                near(p.m.y, floor + 0.015, 0.005)
                XCTAssert(p.m.totals.falls == 0 && p.m.totals.landings == 0)
            }
        }
    }

    func testOneShortenedStrideAtARiser() {
        let stairs = free { 2 + ($0 > 1.75 ? 0.16 : 0) + ($0 > 2.04 ? 0.16 : 0) }
        for hz in [15, 30, 60, 120, 144] {
            let p = Pilot(stairs), dt = 1 / Double(hz)
            var lowest = webRunSpeed, peak = 0.0, start = -1
            for i in 0..<(hz * 2) {
                p.step(dt, sprint)
                if p.m.tripped { start = i }
                if p.m.stumble > 0 { peak = max(peak, p.m.stumble); lowest = min(lowest, p.m.vx) }
                if start >= 0 && Double(i - start) > 0.31 * Double(hz) { XCTAssertEqual(p.m.stumble, 0) }
                XCTAssertFalse(p.m.airborne)
            }
            XCTAssertEqual(p.m.stumbles, 1)
            XCTAssertEqual(p.m.caughtOn, .step)
            XCTAssertEqual(p.m.totals.falls + p.m.totals.jumps + p.m.totals.landings, 0)
            XCTAssert(peak > 0.65 && lowest > 1.7 && lowest < 4.3)
            near(p.m.vx, webRunSpeed, 1e-10)
            let walk = Pilot(stairs)
            for _ in 0..<hz { walk.step(dt, Drive(x: 1)) }
            XCTAssertEqual(walk.m.stumbles, 0)
            let turning = Pilot(stairs)
            for _ in 0..<hz where !turning.m.tripped { turning.step(dt, sprint) }
            XCTAssertTrue(turning.m.tripped)
            turning.step(dt, Drive(z: 1, run: true, jump: true))
            XCTAssert(turning.m.leap && turning.m.vy > 0 && turning.m.vz > 0)
            XCTAssertEqual(turning.m.stumble, 0)
        }
    }

    func testHeavyContactAllowsReversing() {
        let p = Pilot()
        p.step(0.23, sprint)
        XCTAssertTrue(p.m.catchStep(.load, speed: p.m.vx))
        XCTAssertFalse(p.m.catchStep(.load, speed: p.m.vx))
        let before = p.m.vx
        p.step(0.075, Drive(x: -1, run: true))
        XCTAssert(p.m.vx < before - 1 && p.m.stumble > 0.8)
        p.step(0.23, Drive(x: -1, run: true))
        XCTAssert(p.m.vx < 0 && p.m.stumble == 0 && p.m.stumbles == 1)
        let swimming = Pilot(free { _ in -3 })
        swimming.step(0.2, sprint)
        XCTAssertFalse(swimming.m.catchStep(.load, speed: 5))
        XCTAssertEqual(swimming.m.stumbles, 0)
    }

    func testDismountClearsTheGunwale() {
        let p = Pilot()
        p.m.jumpOverboard(p.body, seat: 2, heading: .pi / 2)
        for _ in 0..<12 { p.step(1.0 / 60) }
        XCTAssert(p.m.airborne && p.m.totals.jumps == 1)
        near(p.body.pos.x, Motion.overboardSpeed * 0.2, 0.005)
    }
}

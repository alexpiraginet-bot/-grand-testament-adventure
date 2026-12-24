// The ladders and the terraces against the original (gerar-referencias-telhados.mjs).
import Foundation
import XCTest
@testable import GTACore

private struct RoofReference: Decodable {
    struct Visit: Decodable { let at: [Double], fps, every: Int, script: [[Cell]], frames: Int, rows: [[Double]], events: [[Cell]] }
    struct Closed: Decodable { let ladder, fps: Int, wall: [Double], after: Double, started: Int, states: [[Cell]], rows: [[Double]] }
    let ladders, full, body, poses, bodies, near, trips: [[Double]], visits: [Visit], closed: [Closed]
    static let shared = try! JSONDecoder().decode(RoofReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/roofs.json"))
}

private func list(_ p: Point3) -> [Double] { [p.x, p.y, p.z] }
private func list(_ q: Rotation3) -> [Double] { [q.x, q.y, q.z, q.w] }
private func compare(_ a: [Double], _ b: some Collection<Double>, _ eps: Double, _ what: @autoclosure () -> String, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(a.count, b.count, what(), file: file, line: line)
    if let bad = zip(a, b).enumerated().first(where: { !(abs($0.element.0 - $0.element.1) <= eps) }) {
        XCTFail("\(what()) value \(bad.offset): \(bad.element.0) != \(bad.element.1)", file: file, line: line)
    }
}
private func numbers(_ l: RoofLadder) -> [Double] {
    [Double(l.id), Double(l.home)] + list(l.foot) + [l.dx, l.dz, l.run, l.step, Double(l.count)] + list(l.start) + list(l.end)
}

final class RoofTests: XCTestCase {
    /// The recorded streets with the boxes of the ladders, which the game gets from the bake.
    private static let physics: VillagePhysics = {
        let p = VillagePhysics(Street.village.terrain, homes: Street.village.homes, extras: Street.complete.exterior)
        func box(_ b: [Double]) -> Obstacle { Obstacle(x: b[0], z: b[1], hx: b[2], hz: b[3], rot: b[4], bottom: b[5], top: b[6]) }
        for b in RoofReference.shared.full { p.addObstacle(box(b)) }
        for b in RoofReference.shared.body { p.addBody(box(b)) }
        return p
    }()
    private static let ladders = RoofLadder.all(in: physics)
    private var physics: VillagePhysics { Self.physics }
    private var ladders: [RoofLadder] { Self.ladders }

    func testTheSameFifteenLaddersStandInTheStreets() {
        XCTAssertEqual(ladders.count, RoofReference.shared.ladders.count)
        for (l, e) in zip(ladders, RoofReference.shared.ladders) { compare(numbers(l), e, 1e-5, "ladder \(l.id)") }
        XCTAssertEqual(RoofLadder.all(in: Street.physics), ladders, "their own wood does not change them")
        XCTAssertEqual(RoofLane.all(ladders).map { [$0.from.home, $0.to.home] }, [[337, 338], [338, 337], [396, 397], [397, 396]])
    }

    func testHandsAndFeetFollowTheSameHolds() {
        for e in RoofReference.shared.poses {
            let p = ladders[Int(e[0])].pose(e[1])
            func contact(_ c: RoofPose.Contact) -> [Double] { list(c.point) + [c.weight, c.hold, c.rung] }
            let limbs = [p.leftHand, p.rightHand, p.leftFoot, p.rightFoot].flatMap(contact)
            compare(list(p.at) + [p.heading] + limbs + [p.blend, p.rung, p.lean, p.sway], e.dropFirst(2), 2e-5, "ladder \(e[0]) at \(e[1])")
        }
    }

    func testTheTrunkAndTheLegsTakeTheSameTurns() {
        for e in RoofReference.shared.bodies {
            let b = RoofBody(ladders[Int(e[0])].pose(e[1])), what = "ladder \(e[0]) at \(e[1])"
            compare(list(b.pelvis), e[2..<5], 2e-4, what + " pelvis")
            for (i, q) in [b.hips, b.waist, b.ribs, b.chest, b.neck, b.head, b.leftSole, b.rightSole].enumerated() {
                let r = Array(e[(5 + 4 * i)..<(9 + 4 * i)]), same = zip(list(q), r).reduce(0) { $0 + $1.0 * $1.1 }
                compare(list(q).map { same < 0 ? -$0 : $0 }, r, 5e-5, what + " joint \(i)")
            }
            for (i, pole) in [b.leftKnee, b.rightKnee].enumerated() {
                // Only the part across the leg bends the knee.
                let r = Array(e[(37 + 6 * i)..<(43 + 6 * i)]), along = pole.x * r[0] + pole.y * r[1] + pole.z * r[2]
                let across = [pole.x - along * r[0], pole.y - along * r[1], pole.z - along * r[2]], size = sqrt(across.reduce(0) { $0 + $1 * $1 })
                compare(across.map { $0 / size }, r[3...], 2e-3, what + " knee \(i)")
            }
        }
    }

    func testTheSamePlacesOfferTheSameLadder() {
        let ascent = RoofAscent(ladders, physics) { _ in true }
        for e in RoofReference.shared.near {
            let l = ladders[Int(e[0])], end = e[1] == 0 ? l.start : l.end
            let c = ascent.near(Point3(x: end.x + e[3] * l.dx - e[4] * l.dz, y: end.y + e[2], z: end.z + e[3] * l.dz + e[4] * l.dx))
            compare([Double(c?.ladder.id ?? -1), c?.up == true ? 1 : 0, c?.distance ?? 0], e[5...], 2e-5, "\(e)")
        }
    }

    func testEveryLadderGoesUpAndDown() {
        for e in RoofReference.shared.trips {
            let l = ladders[Int(e[0])], ascent = RoofAscent(ladders, physics) { _ in true }
            for (up, r) in [(true, e[1..<6]), (false, e[6..<11])] {
                XCTAssertTrue(ascent.start(up ? l.start : l.end, heading: up ? 1 : -1, id: l.id))
                XCTAssertFalse(ascent.start(l.start, heading: 0, id: l.id), "one at a time")
                var n = 0, p = ascent.pose!
                while ascent.isActive, n < 400 { p = ascent.update(0.1)!; n += 1 }
                compare([Double(n)] + list(p.at) + [p.heading], r, 2e-5, "ladder \(l.id) up \(up)")
            }
        }
    }

    func testWholeVisitsToTheTerraces() {
        for (i, v) in RoofReference.shared.visits.enumerated() {
            let play = Play(v.at, fps: v.fps, physics)
            play.run(v.script)
            XCTAssertEqual(play.frames, v.frames, "visit \(i)")
            XCTAssertEqual(play.events.count, v.events.count, "visit \(i)")
            for (a, e) in zip(play.events, v.events) where a.frame != Int(e[0].number) || a.text != e[1].text {
                XCTFail("visit \(i): \(a) instead of \(e)")
                break
            }
            for (n, r) in v.rows.enumerated() where n * v.every < play.path.count { compare(play.path[n * v.every], r, 1e-4, "visit \(i) frame \(n * v.every)") }
        }
    }

    func testHeStopsOrStepsBackWhenTheWayCloses() {
        for c in RoofReference.shared.closed {
            let l = ladders[c.ladder], hero = Walker(pos: Vec2(l.end.x, l.end.z), heading: 1), motion = Traversal(), space = Play.space(physics) { _, _ in false }
            motion.runSpeed = webRunSpeed
            motion.reset(hero.pos, floor: l.end.y, free: false)
            var time = 0.0, states: [(Int, String)] = [], path: [[Double]] = [], i = 0
            let run = RoofRun(ladders) { q in
                let d = (q.x - l.end.x) * l.dx + (q.z - l.end.z) * l.dz
                return time < c.after || d < c.wall[0] || d > c.wall[1]
            }
            XCTAssertEqual(run.begin(hero.pos, motion, id: l.id), c.started == 1)
            while run.isActive, i < 400 {
                run.update(1 / Double(c.fps), hero, motion) { motion.update($0, hero, $1, space) }
                time += 1 / Double(c.fps)
                let now = run.phase?.rawValue ?? run.outcome.rawValue
                if now != states.last?.1 { states.append((i, now)) }
                if i % Int((Double(c.fps) / 7).rounded(.up)) == 0 { path.append([hero.pos.x, motion.y, hero.pos.z]) }
                i += 1
            }
            let what = "from \(l.home + 1) at \(c.fps) Hz, closed after \(c.after) s"
            XCTAssertEqual(states.map { "\($0.0) \($0.1)" }, c.states.map { "\(Int($0[0].number)) \($0[1].text)" }, what)
            XCTAssertEqual(path.count, c.rows.count, what)
            for (a, b) in zip(path, c.rows) { compare(a, b, 1e-4, what) }
        }
    }

    /// The lanes were jumped at the speed of the web version. At his own, a little slower, he still lands on the far terrace.
    func testAtHisOwnSpeedHeStillCrossesEveryAlley() {
        var lanes = 0
        for l in ladders {
            for fps in [30, 60, 120] {
                let hero = Walker(pos: Vec2(l.end.x, l.end.z), heading: 1), motion = Traversal(), space = Play.space(physics) { _, _ in false }
                motion.reset(hero.pos, floor: l.end.y, free: false)
                let run = RoofRun(ladders) { _ in true }
                guard run.begin(hero.pos, motion, id: l.id) else { continue }
                let other = run.destination!
                var i = 0, fastest = 0.0
                while run.isActive, i < fps * 8 {
                    run.update(1 / Double(fps), hero, motion) { motion.update($0, hero, $1, space) }
                    fastest = max(fastest, hypot(motion.vx, motion.vz))
                    i += 1
                }
                XCTAssertEqual(run.outcome, .arrived, "from \(l.home + 1) at \(fps) Hz, at \(hero.pos), \(motion.y)")
                XCTAssertLessThan(fastest, Motion.runSpeed + 0.01)
                XCTAssertEqual(motion.y, other.end.y, accuracy: 0.02)
                lanes += 1
            }
        }
        XCTAssertEqual(lanes, 12)
    }

    func testTheCameraIsFreeOnceHeStandsOnTheTerrace() {
        let l = ladders[0], hero = Walker(pos: Vec2(l.start.x, l.start.z), heading: l.heading), motion = Traversal()
        let roofs = RoofVisit(physics, hero, motion) { _ in false }
        motion.reset(hero.pos, floor: l.start.y, free: false)
        XCTAssertTrue(roofs.use(.up(l.id)))
        var yaw = l.heading + 1, pitch = 0.19, n = 0
        // A game that asks `drive` only while he is on the way.
        while roofs.isActive, n < 2000 {
            XCTAssertTrue(roofs.drive(1 / 60) { _, _ in XCTFail("he does not walk by himself on a ladder") })
            roofs.follow(yaw: &yaw, pitch: &pitch, idle: 9, 1 / 60)
            roofs.settle()
            n += 1
        }
        XCTAssertEqual(yaw, l.heading, accuracy: 0.05)
        (yaw, pitch) = (l.heading + 1, 0.19)
        roofs.follow(yaw: &yaw, pitch: &pitch, idle: 9, 1 / 60)
        XCTAssertEqual([yaw, pitch], [l.heading + 1, 0.19])
    }

    func testTheBakedVillageHoldsTheLadders() throws {
        let baked = try GameVillageTests.game().world.physics, found = RoofLadder.all(in: baked)
        XCTAssertEqual(found.count, ladders.count)
        for (a, b) in zip(found, ladders) { compare(numbers(a), numbers(b), 1e-3, "ladder \(b.id)") }
        // Their wood stops who walks into it, and the curbs carry who runs over them.
        for l in found {
            XCTAssertTrue(baked.blocked(l.foot.x, l.foot.z), "ladder \(l.id)")
            let curb = l.point(l.run + 0.255, y: 0, right: 0.8)
            XCTAssertEqual(baked.supportAt(curb.x, curb.z, feetY: l.end.y, grounded: true), l.end.y + RoofLadder.parapet, accuracy: 2e-3, "ladder \(l.id)")
        }
    }

    func testTheClothsOnTheTerracesHangInTheWind() throws {
        guard let file = SceneryTests.file else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let chunks = try file.get().chunks
        for name in ["Pano de sombra", "Panos no varal"] {
            let cloth = chunks.filter { $0.name == name }
            XCTAssertFalse(cloth.isEmpty, name)
            XCTAssertTrue(cloth.allSatisfy { $0.sways && $0.wind > 0.03 && $0.wind < 0.1 }, "\(name) \(cloth.first?.wind ?? 0)")
        }
        for name in ["Estacas do varal", "Montantes", "Apoio no parapeito", "Degraus e amarras", "Escadas distantes"] {
            let wood = chunks.filter { $0.name == name }
            XCTAssertTrue(!wood.isEmpty && !wood.contains(where: \.sways), name)
        }
    }
}

/// The frame of the game around `RoofVisit`, with a hand that follows the recorded script.
private final class Play {
    let hero: Walker, motion = Traversal(), physics: VillagePhysics, roofs: RoofVisit, dt: Double, space: TravelSpace
    private(set) var path: [[Double]] = [], events: [(frame: Int, text: String)] = [], frames = 0
    private var crowd: (at: Vec2, radius: Double)?, yaw: Double, pitch = 0.19, idle = 0.0, offered: [(label: String, action: RoofVisit.Action)] = [], shown = ""

    static func space(_ physics: VillagePhysics, other: @escaping (Double, Double) -> Bool) -> TravelSpace {
        var s = TravelSpace { physics.supportAt($0, $1, feetY: $2, grounded: $3) }
        s.ceiling = { physics.ceilingAt($0, $1, feetY: $2) }
        s.riser = { physics.riserAt($0, $1, feetY: $2) }
        s.move = { physics.moveBody($0, dx: $1, dz: $2, feetY: $3, grounded: $4, other: other) }
        return s
    }

    init(_ at: [Double], fps: Int, _ physics: VillagePhysics) {
        let hero = Walker(pos: Vec2(at[0], at[1]), heading: at[2]), motion = motion
        self.hero = hero; self.physics = physics; dt = 1 / Double(fps); yaw = at[2] + 0.8
        var busy: (Vec2) -> Bool = { _ in false }
        roofs = RoofVisit(physics, hero, motion) { busy($0) }
        space = Self.space(physics) { x, z in !physics.isAboveStreet(Vec2(x, z), motion.y) && busy(Vec2(x, z)) }
        busy = { [unowned self] p in self.crowd.map { distance(p, $0.at) < $0.radius } ?? false }
        let floor = physics.supportAt(at[0], at[1], feetY: at.count > 3 ? at[3] : physics.heightAt(at[0], at[1]) + 0.1, grounded: true)
        motion.runSpeed = webRunSpeed
        motion.reset(hero.pos, floor: floor, free: false)
        step()
    }

    private func step(_ stick: Drive = Drive()) {
        idle += dt
        roofs.prepare(manual: stick.jump || hypot(stick.x, stick.z) > 0.08, free: true)
        if roofs.drive(dt, { motion.update($0, hero, $1, space) }) { roofs.follow(yaw: &yaw, pitch: &pitch, idle: idle, dt) } else { motion.update(dt, hero, stick, space) }
        roofs.settle()
        var actions: [RoofVisit.Action] = []
        let wrap: (RoofVisit.Action) -> GameSimulation.Action = { actions.append($0); return .call }
        let targets = roofs.targets(free: true, wrap: wrap) ?? [roofs.ladder(wrap: wrap)].compactMap { $0 }
        offered = zip(targets, actions).map { ($0.label, $1) }
        let now = ([offered.map(\.label).joined(separator: " / ")] + (roofs.info.map { [$0.title, $0.objective, $0.detail] } ?? [])).joined(separator: " | ")
        if now != shown { events.append((frames, now)) }
        shown = now
        if roofs.rung != 0 { events.append((frames, "rung \(Int(roofs.rung))")) }
        if motion.leap || motion.landed > 0 { events.append((frames, motion.leap ? "leap" : "landed")) }
        path.append([hero.pos.x, motion.y, hero.pos.z, hero.heading, yaw, pitch])
        frames += 1
    }

    func run(_ script: [[Cell]]) {
        func towards(_ x: Double, _ z: Double, run: Bool) -> Drive {
            let a = distance(Vec2(x, z), hero.pos)
            return Drive(x: (x - hero.pos.x) / a, z: (z - hero.pos.z) / a, run: run)
        }
        let limit = Int(40 / dt)
        for line in script {
            let a = line.dropFirst().map(\.number)
            switch line[0].text {
            case "use":
                guard let o = offered.first(where: { $0.label == line[1].text }), roofs.use(o.action) else { return XCTFail("no button \(line[1].text) at frame \(frames)") }
            case "person": crowd = (Vec2(a[0], a[1]), a[2])
            case "nobody": crowd = nil
            case "wait": for _ in 0..<Int((a[0] / dt - 0.5).rounded(.up)) { step() }
            case "done":
                let last = frames + limit
                repeat { step() } while roofs.isActive && frames < last
            case "go":
                let last = frames + limit, run = a.count > 2 && a[2] == 1
                while distance(Vec2(a[0], a[1]), hero.pos) > 0.07, frames < last { step(towards(a[0], a[1], run: run)) }
            case "leap":
                let from = hero.pos
                var d = towards(a[0], a[1], run: true)
                while distance(hero.pos, from) < a[2] { step(d) }
                d.jump = true
                step(d)
                d.jump = false
                while motion.airborne { step(d) }
            default: XCTFail("unknown line \(line[0].text)")
            }
        }
    }
}

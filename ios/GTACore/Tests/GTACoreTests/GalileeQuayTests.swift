import Foundation
import XCTest
@testable import GTACore

private struct QuayReference: Decodable {
    typealias Cell = PeopleReference.Cell
    struct Quay: Decodable { let id: String; let index: Int; let rot: Double; let anchor: [Double]; let pieces: [[Cell]]; let boxes: [[Double]]; let crew: [[Cell]] }
    struct Step: Decodable { let time, lift, tilt: Double; let target: [Cell]; let hands: [Double]; let people: [[Cell]] }
    struct Scene: Decodable { let port: String; let player, away: [Double]; let said: [String]; let steps: [Step] }
    struct Boat: Decodable { let id: Int; let plan, pose, gate, brace, spot, opening: [Double]; let steps, ropes, way, near: [[Double]] }
    let quays: [Quay]
    let scenes: [Scene]
    let probes, walls: [[Double]]
    let cargo: [Boat]
}

final class GalileeQuayTests: XCTestCase {
    private static let reference = try! JSONDecoder().decode(QuayReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/galilee-quays.json"))
    private static let ports = RegionalPort.plans(height: { Lake.galilee.terrain.heightAt($0, $1) }, blocked: { Lake.physics.blocked($0, $1) }, seatOffset: Floatation.station * SkiffPilot.berth.scale)
    private func yards() -> LakeQuays { LakeQuays(Lake.galilee, Self.ports, catalog: People.catalog) { Lake.physics.blocked($0, $1) } }
    private static func wave(_ t: Double) -> BoatPose.Wave { { x, z in 0.041 * sin(x * 0.31 + t) + 0.029 * cos(z * 0.23 - 1.3 * t) } }
    private func same(_ a: [Double], _ b: [Double], _ eps: Double, _ what: String) {
        XCTAssertEqual(a.count, b.count, what)
        for (x, y) in zip(a, b) { near(x, y, eps, what) }
    }

    func testTheSameThingsStandAtEachPier() {
        let yards = yards()
        XCTAssertEqual(yards.quays.map(\.port.site.id), Self.reference.quays.map(\.id))
        for (q, e) in zip(yards.quays, Self.reference.quays) {
            XCTAssertEqual(q.index, e.index)
            same([q.rot, q.anchor.x, q.anchor.z], [e.rot] + e.anchor, 1e-4, e.id)
            XCTAssertEqual(q.pieces.map(\.kind.rawValue), e.pieces.map { $0[0].text }, e.id)
            XCTAssertEqual(q.pieces.map(\.seed), e.pieces.map { $0[8].int }, e.id)
            for (p, r) in zip(q.pieces, e.pieces) { same([p.x, p.y, p.z, p.rot, p.w, p.d, p.h], r[1...7].map(\.number), 1e-4, "\(e.id) \(p.kind)") }
            XCTAssertEqual(q.boxes.count, e.boxes.count, e.id)
            for (b, r) in zip(q.boxes, e.boxes) {
                let o = b.body
                same([o.x, o.z, o.hx, o.hz, o.rot, o.bottom, o.top, b.stopsWalkers ? 1 : 0], r, 2e-4, e.id)
            }
            XCTAssertEqual(q.crew.map(\.role), e.crew.map { $0[0].text }, e.id)
            for (k, r) in zip(q.crew, e.crew) { same([k.at.x, k.at.y, k.at.z, k.height, Double(k.palette), k.serves ? 1 : 0], r[1...6].map(\.number), 1e-4, e.id) }
        }
    }

    func testWallsStopHimAndTheCamera() {
        let yards = yards()
        for p in Self.reference.probes {
            XCTAssertEqual(yards.solid(p[0], p[1], p[2]), p[6] == 1, "\(p)")
            XCTAssertEqual(yards.solid(p[0], p[1], p[2], radius: 0.4), p[7] == 1, "\(p)")
            near(yards.ray(Point3(x: p[0], y: p[1], z: p[2]), Point3(x: p[3], y: p[4], z: p[5])), p[8], 1e-3, "\(p)")
        }
        // The original was asked after the visits, when the people of every yard had come out.
        for (i, scene) in Self.reference.scenes.enumerated() { yards.update(Vec2(scene.away[0], scene.away[1]), time: 3 + Double(i), mobile: true) }
        for p in Self.reference.walls { XCTAssertEqual(yards.blocked(p[0], p[1]), p[2] == 1, "\(p)") }
        XCTAssertFalse(yards.blocked(.nan, 0))
    }

    func testTheWindlassAndThePeopleOfTheYard() {
        let yards = yards()
        var time = 3.0
        for (n, scene) in Self.reference.scenes.enumerated() {
            let q = yards.quays[n], id = "ride:hoist-" + scene.port, heading = scene.player[2], forward = q.port.forward
            var hero = Vec2(scene.player[0], scene.player[1]), said: [String] = [], steps = scene.steps[...]
            func look() {
                let e = steps.removeFirst(), what = "\(scene.port) at \(e.time)"
                near(time, e.time, 1e-4, what)
                near(q.windlass.lift, e.lift, 1e-5, what + " lift")
                near(q.windlass.tilt, e.tilt, 1e-5, what + " tilt")
                let t = yards.targets(hero)
                XCTAssertEqual(t.map { [$0.id, $0.label] }, e.target.isEmpty ? [] : [e.target.prefix(2).map(\.text)], what)
                if let t = t.first, e.target.count == 5 { same([t.at.x, t.at.y, t.at.z], e.target.suffix(3).map(\.number), 1e-4, what) }
                same((yards.wrists(hero, heading) ?? []).flatMap { [$0.x, $0.y, $0.z] }, e.hands, 1e-4, what + " hands")
                XCTAssertEqual(yards.people.map(\.figure).sorted(), e.people.map { $0[0].text }.sorted(), what)
                for r in e.people {
                    guard let p = yards.people.first(where: { $0.figure == r[0].text }) else { continue }
                    let joints = yards.joints(of: p.id), rig = People.catalog.people[p.figure]!.rig
                    let spots = [5, 14].flatMap { j -> [Double] in
                        let pivot = rig.joints[j].pivot, at = (p.root * joints[j]) * Float4(Float(pivot[0]), Float(pivot[1]), Float(pivot[2]), 1)
                        return [Double(at.x), Double(at.y), Double(at.z)]
                    }
                    same([p.position.x, p.position.y, p.position.z], r[1...3].map(\.number), 1e-3, what)
                    // Single precision is worth 1 mm at 12 km from the origin.
                    same(spots, r[4...9].map(\.number), 4e-3, "\(what) \(p.figure)")
                }
            }
            func run(_ seconds: Double, _ dt: Double, _ every: Int) {
                for i in 1...Int((seconds / dt).rounded()) {
                    time += dt
                    yards.update(hero, time: time, mobile: true)
                    if i % every == 0 { look() }
                }
            }
            func use(busy: Bool = false) { said.append(yards.use(id, hero, busy: busy)) }
            run(0.3, 1.0 / 30, 3)
            use(busy: true); use(); run(0.5, 1.0 / 30, 5); use(); run(3.5, 1.0 / 30, 21); use(); run(4, 0.05, 16)
            use()
            let gate = hero
            for i in 1...40 {
                time += 0.05
                hero = Vec2(gate.x - forward.x * Double(i) * 0.35, gate.z - forward.z * Double(i) * 0.35)
                yards.update(hero, time: time, mobile: true)
                if i % 8 == 0 { look() }
            }
            use()
            XCTAssertEqual(said, scene.said)
            XCTAssert(steps.isEmpty)
        }
    }

    func testTheMovingPartsMeet() throws {
        let yards = yards(), q = yards.quays[1]
        _ = yards.use("ride:hoist-port-magdala", q.anchor, busy: false)
        for i in 1...30 { yards.update(q.anchor, time: Double(i) * 0.05, mobile: true) }
        let parts = try XCTUnwrap(q.movingParts), rope = q.windlass.rope
        XCTAssertLessThan(rope, 2.2)
        // The load hangs at the end of the rope, over the boards beside the windlass.
        near(hypot(hypot(Double(parts.rope.x - parts.load.x), Double(parts.rope.z - parts.load.z)), Double(parts.rope.y - parts.load.y)), rope, 2e-3)
        near(Double(parts.wheel.y) - q.pieces[0].y, 1.27, 1e-3)
        near(distance(Vec2(Double(parts.wheel.x), Double(parts.wheel.z)), q.world(4.86, -2.64 + 0.332)), 0, 2e-3)
    }

    func testCargoBoatsLieAtThePiersAndCanLeaveThem() {
        for (port, e) in zip(Self.ports, Self.reference.cargo) {
            let boat = CargoBoat(port), what = port.site.label, pose = boat.pose(time: 7.3, Self.wave(7.3)), plan = boat.plan
            XCTAssertEqual(boat.id, e.id)
            same([plan.x, plan.z, plan.rot, plan.scale], e.plan, 1e-4, what)
            same([pose.x, pose.y, pose.z, pose.yaw, pose.pitch, pose.roll], e.pose, 1e-5, what)
            same([boat.gate.at.x, boat.gate.at.z, boat.gate.heading], e.gate, 1e-4, what)
            same([boat.brace.at.x, boat.brace.at.y, boat.brace.at.z, boat.brace.away.x, boat.brace.away.z], e.brace, 1e-4, what)
            same([boat.spot.x, boat.spot.y, boat.spot.z], e.spot, 1e-4, what)
            let o = boat.opening
            same([o.a.x, o.a.y, o.a.z, o.b.x, o.b.y, o.b.z], e.opening, 1e-4, what)
            for (s, r) in zip(boat.steps(pose), e.steps) { same([s.x, s.y, s.z], r, 1e-4, what) }
            XCTAssertEqual(boat.steps(pose).count, e.steps.count)
            for w in e.way {
                let p = boat.passage(w[0], bob: 0.013)
                same([p.at.x, p.at.z, p.heading, CargoBoat.push(w[0])], Array(w.dropFirst()), 1e-4, "\(what) after \(w[0]) s")
            }
            for p in e.near { XCTAssertEqual(boat.isNear(Vec2(p[0], p[1])), p[2] == 1, "\(what) \(p)") }
            let ropes = boat.ropes(pose)
            XCTAssertEqual(ropes.count, e.ropes.count)
            for (r, s) in zip(ropes, e.ropes) { same([r.ax, r.ay, r.az, r.bx, r.by, r.bz].map(Double.init), s, 3e-3, what + " rope") }
        }
    }
}

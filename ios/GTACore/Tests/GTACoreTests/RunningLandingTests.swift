// He jumps while he runs and goes on running: a foot that is down stands still, and the first one that comes down carries him.
import Foundation
import XCTest
@testable import GTACore

final class RunningLandingTests: XCTestCase {
    /// One picture: the balls and the ankles of both feet in the world, and how high the lowest point of each sole is above the ground.
    private struct Shot { var feet: [Triple], ankles: [Triple], hips: Triple, knees: [Double], ground: Double, isAirborne: Bool, seconds: Double }

    /// Runs along the street, jumps after `after` seconds, and goes on for a second.
    private func leap(_ model: SkinnedModel, after: Double, hz: Double = 60) throws -> [Shot] {
        let g = GameSimulation(try Shared.world(), save: Save(now: 0, id: "teste"))
        XCTAssertTrue(g.wear(model, walks: try Walks.library.get()))
        g.begin()
        g.put(at: Vec2(-3.6, 62), heading: .pi)
        for _ in 0..<Int(hz) { g.update(1 / hz, GameInput(), now: 1); _ = g.camera(portrait: false) }
        var shots: [Shot] = []
        for f in 0..<Int((after + 2) * hz) {
            var i = GameInput()
            (i.moveY, i.run, i.jump) = (1, true, f == Int(after * hz))
            let start = DispatchTime.now().uptimeNanoseconds
            g.update(1 / hz, i, now: 1)
            let took = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
            _ = g.camera(portrait: false)
            let rig = g.body!.rig, m = g.motion, p = g.hero.pos
            rig.root.refresh()
            func at(_ n: String) -> Triple { rig[n]!.world.position }
            func bend(_ s: String) -> Double { let a = at(s + "UpLeg"), b = at(s + "Leg"), c = at(s + "Foot"); return acos(clamp((b - a).unit.dot((c - b).unit), -1, 1)) }
            shots.append(Shot(feet: ["LeftToeBase", "RightToeBase"].map(at), ankles: ["LeftFoot", "RightFoot"].map(at), hips: at("Hips"), knees: ["Left", "Right"].map(bend),
                              ground: m.y, isAirborne: m.airborne, seconds: took))
        }
        return shots
    }

    func testARunnerComesDownOnOneFootAndGoesOnOverIt() throws {
        guard let glb = try? Repo.data("ios/PrivateAssets/jesus-medio.glb") else { throw XCTSkip("no private model here") }
        let model = try SkinnedModel(glb: glb, walk: "walk")
        var worst = 0.0, most = 0, latest = -9, jerks: [Double] = []
        /// The most that a knee turns in one picture, in radians, and that an ankle moves against the hips, in metres.
        func fastest(_ s: ArraySlice<Shot>) -> (knee: Double, ankle: Double, at: Int) {
            var m = (knee: 0.0, ankle: 0.0, at: 0)
            for (a, b) in zip(s, s.dropFirst()).enumerated().map({ (($0.offset, $0.element.0), $0.element.1) }) {
                for k in 0..<2 {
                    let turn = abs(b.knees[k] - a.1.knees[k])
                    if turn > m.knee { m.knee = turn; m.at = a.0 }
                    m.ankle = max(m.ankle, ((b.ankles[k] - b.hips) - (a.1.ankles[k] - a.1.hips)).length)
                }
            }
            return m
        }
        for after in stride(from: 1.5, to: 2.2, by: 0.09) {
            let s = try leap(model, after: after)
            guard let up = s.firstIndex(where: \.isAirborne), let down = s[up...].firstIndex(where: { !$0.isAirborne }) else { XCTFail("no jump after \(after) s"); continue }
            // How high the ball of the foot is while he stands on it.
            let low = s[..<up].suffix(60).flatMap { q in q.feet.map { $0.y - q.ground } }.min()!
            var skates = 0, line = "", way = 0.0
            for f in down..<min(down + 24, s.count - 1) {
                for k in 0..<2 where max(s[f].feet[k].y, s[f + 1].feet[k].y) - s[f].ground < low + 0.02 {
                    let v = (s[f + 1].feet[k] - s[f].feet[k]).across(.up).length * 60
                    if v > 0.8 { skates += 1; way += v / 60; worst = max(worst, v); line += " \(f - down)\(k == 0 ? "e" : "d")\(Int(v * 100))" }
                }
            }
            // The first foot that stands: down, and still where it is for three pictures while he goes on over it.
            let carries = (down - 1..<min(down + 24, s.count - 3)).first { f in (0..<2).contains { k in
                (f..<f + 3).allSatisfy { s[$0].feet[k].y - s[$0].ground < low + 0.02 && (s[$0 + 1].feet[k] - s[$0].feet[k]).across(.up).length * 60 < 0.8 } } }.map { $0 - down } ?? 99
            latest = max(latest, carries)
            print("MEDIDA sustenta a partir do quadro \(carries)")
            most = max(most, skates)
            let runs = fastest(s[(up - 60)..<up]), falls = fastest(s[(down - 3)..<min(down + 24, s.count)])
            let sinks = s[(up - 60)..<up].map { $0.hips.y - $0.ground }.min()! - s[down..<min(down + 24, s.count)].map { $0.hips.y - $0.ground }.min()!
            jerks.append(falls.knee)
            print(String(format: "MEDIDA tranco: joelho corre %.2f cai %.2f rad (quadro %+d), tornozelo %.3f e %.3f m, quadril desce %.3f m", runs.knee, falls.knee, falls.at - 3, runs.ankle, falls.ankle, sinks))
            print(String(format: "MEDIDA custo: quadro comum %.2f ms, o mais caro da queda %.2f ms", s.map(\.seconds).sorted()[s.count / 2] * 1000, s[(down - 12)..<(down + 2)].map(\.seconds).max()! * 1000))
            print("MEDIDA queda correndo, salto aos \(String(format: "%.2f", after)) s: ar \(down - up) quadros, pés que patinam \(skates), \(Int(way * 100)) cm:\(line)")
        }
        print("MEDIDA queda correndo: pior \(Int(worst * 100)) cm/s, até \(most) pés por queda")
        XCTAssertLessThanOrEqual(latest, 3, "nothing carries him after he has come down at a run")
        XCTAssertLessThan(most, 3, "his soles slide over the ground when he comes down at a run")
        // A knee of the recorded run turns by up to 0.31 in one picture. It was 0.40 when both feet came down together under him.
        XCTAssertLessThan(jerks.max()!, 0.38, "a leg jumps to another pose as he comes down")
    }

    /// Over the low walls of the streets, from two distances, so that he comes there on any part of his stride: the foot that comes down first stands still at once.
    func testWhoPassesAWallComesDownOnOneFootAndRunsOn() throws {
        struct Runs: Decodable { struct Run: Decodable { let start, stick: [Double] }; let walls: [[Double]], runs: [Run] }
        let e = try JSONDecoder().decode(Runs.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/vault.json"))
        let physics = VillagePhysics(Street.village.terrain, homes: Street.village.homes, extras: Street.complete.exterior), stones = StoneWalls(e.walls.map(Obstacle.init(baked:)), in: physics)
        guard let glb = try? Repo.data("ios/PrivateAssets/jesus-medio.glb") else { throw XCTSkip("no private model here") }
        let model = try SkinnedModel(glb: glb, walk: "walk")
        var starts = Set<String>(), total = 0.0, most = 0.0, count = 0, knees: [Double] = []
        for back in [1.4, 1.8] { starts = []; for (n, r) in e.runs.enumerated() where starts.insert("\(r.start)").inserted {
            let hero = Walker(pos: Vec2(r.start[0] - sin(r.start[2]) * back, r.start[1] + cos(r.start[2]) * back), heading: r.start[2]), motion = Traversal(), dt = 1.0 / 60
            var space = TravelSpace { physics.supportAt($0, $1, feetY: $2, grounded: $3) }
            space.ceiling = { physics.ceilingAt($0, $1, feetY: $2) }
            space.riser = { physics.riserAt($0, $1, feetY: $2) }
            space.move = { physics.moveBody($0, dx: $1, dz: $2, feetY: $3, grounded: $4, other: { _, _ in false }) }
            space.vault = { stones.vault(physics, $0, $1, $2, $3, vx: $4, vz: $5, busy: { _, _ in false }) }
            motion.reset(hero.pos, floor: physics.heightAt(hero.pos.x, hero.pos.z))
            let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), manner: .upright, ground: { physics.heightAt($0, $1) }))
            var s = HeroPoseState(), began = false, ended: Int?, last: [Triple] = [], bends = [0.0, 0.0], low = 9.0, way = 0.0, worst = 0.0, knee = 0.0
            for f in 0..<260 {
                var drive = Drive(x: r.stick[0], z: r.stick[1], run: true); drive.hasWeight = true
                var jump = drive; jump.jump = true
                drive.jump = !began && space.vault!(hero.pos, motion.y, hero.heading, jump, motion.vx, motion.vz) != nil
                motion.update(dt, hero, drive, space)
                if motion.vaulting { began = true } else if began, ended == nil { ended = f }
                (s.position, s.heading) = (Point3(hero.pos, y: motion.y), hero.heading); s.motion = motion.pose; s.motion.speed = hypot(motion.vx, motion.vz)
                body.update(dt, s); body.rig.root.refresh()
                let feet = ["LeftToeBase", "RightToeBase"].map { body.rig[$0]!.world.position }, ground = physics.heightAt(hero.pos.x, hero.pos.z)
                let b = ["Left", "Right"].map { q -> Double in let a = body.rig[q + "UpLeg"]!.world.position, b = body.rig[q + "Leg"]!.world.position, c = body.rig[q + "Foot"]!.world.position; return acos(clamp((b - a).unit.dot((c - b).unit), -1, 1)) }
                if !began, f > 20 { low = min(low, feet.map { $0.y - ground }.min()!) }
                if let ended, f - ended < 34, !last.isEmpty {
                    for k in 0..<2 {
                        knee = max(knee, abs(b[k] - bends[k]))
                        if max(feet[k].y, last[k].y) - ground < low + 0.02 { let v = (feet[k] - last[k]).across(.up).length * 60; if v > 0.8 { way += v / 60; worst = max(worst, v) } }
                    }
                }
                last = feet; bends = b
            }
            guard ended != nil else { continue }
            count += 1; total += way; most = max(most, worst); knees.append(knee)
        } }
        print("MEDIDA pouso ao todo:", count, String(format: "patina %.0f cm em média, até %.1f m/s; joelho até %.2f, em média %.2f rad por quadro", total / Double(count) * 100, most, knees.max() ?? 0, knees.reduce(0, +) / Double(count)))
        XCTAssertGreaterThan(count, 40)
        // Before the run took over in the air both feet slid along together, 38 cm on average.
        XCTAssertLessThan(total / Double(count), 0.08, "his feet slide when he has passed a wall")
        XCTAssertLessThan(knees.reduce(0, +) / Double(count), 0.46, "his knee snaps shut after a wall")
    }
}

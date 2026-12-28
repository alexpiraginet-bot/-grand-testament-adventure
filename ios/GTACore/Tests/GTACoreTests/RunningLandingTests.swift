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
}

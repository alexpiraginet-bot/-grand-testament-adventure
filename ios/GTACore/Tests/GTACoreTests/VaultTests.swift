// The pass over a low wall on one hand, frame by frame against the original over the walls of the recorded streets.
import Foundation
import XCTest
@testable import GTACore

private struct VaultReference: Decodable {
    struct Run: Decodable {
        let start, stick: [Double], fps, run, jump: Int, stop: [Double], frames: Int, end: [Double], rows, poses: [[Double]]
    }
    let walls: [[Double]], runs: [Run]
}

final class VaultTests: XCTestCase {
    func testEveryRunPassesStopsOrJumpsLikeTheOriginal() throws {
        let e = try JSONDecoder().decode(VaultReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/vault.json"))
        let physics = VillagePhysics(Street.village.terrain, homes: Street.village.homes, extras: Street.complete.exterior)
        let stones = StoneWalls(e.walls.map(Obstacle.init(baked:)), in: physics)
        var passed = 0, stopped = 0, refused = 0
        for (n, r) in e.runs.enumerated() {
            let hero = Walker(pos: Vec2(r.start[0], r.start[1]), heading: r.start[2]), motion = Traversal(), dt = 1 / Double(r.fps)
            var somebody = false, row = 0, pose = 0
            let busy: (Double, Double) -> Bool = { x, z in somebody && hypot(x - r.stop[0], z - r.stop[1]) < r.stop[2] }
            var space = TravelSpace { physics.supportAt($0, $1, feetY: $2, grounded: $3) }
            space.ceiling = { physics.ceilingAt($0, $1, feetY: $2) }
            space.riser = { physics.riserAt($0, $1, feetY: $2) }
            space.move = { physics.moveBody($0, dx: $1, dz: $2, feetY: $3, grounded: $4, other: { _, _ in false }) }
            space.ledge = { stones.ledge(physics, $0, $1, $2, $3, $4, busy: busy) }
            space.vault = { stones.vault(physics, $0, $1, $2, $3, vx: $4, vz: $5, runSpeed: webRunSpeed, busy: busy) }
            motion.runSpeed = webRunSpeed
            motion.reset(hero.pos, floor: physics.heightAt(hero.pos.x, hero.pos.z))
            for frame in 0..<r.frames {
                somebody = r.stop.count == 4 && Double(frame) >= r.stop[3]
                motion.update(dt, hero, Drive(x: r.stick[0], z: r.stick[1], run: r.run == 1, jump: frame == r.jump), space)
                if frame >= r.jump, row < r.rows.count {
                    compare([hero.pos.x, motion.y, hero.pos.z, motion.vaulting ? 1 : 0, motion.followY], r.rows[row], "run \(n), frame \(frame)")
                    row += 1
                }
                if let v = motion.pose.vault, pose < r.poses.count, Double(frame) == r.poses[pose][0] {
                    compare([v.phase, v.weight, v.side, v.point.x, v.point.y, v.point.z, v.hip, v.offset], Array(r.poses[pose][1...]), "pose of run \(n), frame \(frame)")
                    pose += 1
                }
            }
            XCTAssertEqual(pose, r.poses.count, "run \(n)")
            compare([hero.pos.x, motion.y, hero.pos.z], r.end, "end of run \(n)")
            if motion.totals.vaults > 0 { passed += 1 } else if pose > 0 { stopped += 1 } else { refused += 1 }
        }
        XCTAssertEqual([passed, stopped, refused], [14, 8, 10])
    }

    private func compare(_ got: [Double], _ want: [Double], _ what: String) {
        for (i, pair) in zip(got, want).enumerated() where abs(pair.0 - pair.1) > 1e-3 { return XCTFail("\(what), value \(i): \(pair.0) instead of \(pair.1)") }
    }
}

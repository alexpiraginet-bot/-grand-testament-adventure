import Foundation
import XCTest
@testable import GTACore

/// Heavy linen in a run lies on the front of the thigh and falls from the knee. It once stood in a bow ahead of the shin, and the whole robe swelled like a bell.
final class ClothRunTests: XCTestCase {
    /// Centimetres that the skirt stands ahead of the front of the leg that leads, between its knee and its ankle: the most of any height, as a mean over the frames in which that shin trails.
    private func ahead(_ model: SkinnedModel) throws -> (mean: Double, frames: Int, speed: Double) {
        let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), ground: { _, _ in 0 }))
        let walker = Walker(), motion = Traversal(), space = TravelSpace { _, _, _, _ in 0 }, dt = 1.0 / 60
        motion.reset(walker.pos, floor: 0)
        var s = HeroPoseState(), sum = 0.0, many = 0
        for f in 0..<540 {
            var drive = Drive(x: 0, z: f < 30 ? 0 : -1, run: true)
            drive.hasWeight = true
            motion.update(dt, walker, drive, space)
            (s.position, s.heading) = (Point3(walker.pos, y: 0), walker.heading)
            s.motion = motion.pose
            s.motion.speed = hypot(motion.vx, motion.vz)
            body.update(dt, s)
            guard f >= 180 else { continue }
            body.rig.root.refresh()
            // He runs towards -z.
            let legs = ["Left", "Right"].map { side in ["Leg", "Foot"].map { body.rig[side + $0]!.world.position } }
            let lead = legs[0][0].z < legs[1][0].z ? legs[0] : legs[1], (knee, ankle) = (lead[0], lead[1])
            guard ankle.z - knee.z > 0.12 else { continue }
            var most = 0.0
            let low = max(0.12, min(ankle.y, knee.y - 0.1))
            for k in 0...8 {
                let y = low + (knee.y - low) * Double(k) / 8, t = clamp((knee.y - y) / max(0.05, knee.y - ankle.y))
                let leg = -(knee.z + (ankle.z - knee.z) * t) + 0.064 - 0.012 * t
                for column in ClothGirthTests.pleats(body.rig) {
                    let c = column.map(\.world.position)
                    for (u, d) in zip(c, c.dropFirst()) where u.y != d.y && (u.y - y) * (d.y - y) <= 0 { most = max(most, -(u.z + (d.z - u.z) * (u.y - y) / (u.y - d.y)) - leg) }
                }
            }
            sum += most; many += 1
        }
        return (sum / Double(max(1, many)), many, s.motion.speed)
    }

    func testTheRobeFallsFromTheKneeInTheRun() throws {
        for file in ["jesus", "jesus-medio"] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
            let model = try SkinnedModel(glb: data, walk: "walk")
            guard model.jointNames.contains("cloth_tunic_39_8") else { throw XCTSkip("his robe is not the fine linen in this file") }
            let run = try ahead(model)
            print("MEDIDA corrida \(file):", String(format: "saia %.1f cm à frente da linha do joelho ao tornozelo, em %d quadros a %.2f m/s", run.mean * 100, run.frames, run.speed))
            XCTAssertGreaterThan(run.speed, 4)
            XCTAssertGreaterThan(run.frames, 100)
            // 28.0 cm when a pleat was a stiff beam from belt to hem.
            XCTAssertLessThan(run.mean, 0.255, "\(file): the robe stands in a bow ahead of the shin")
        }
    }
}

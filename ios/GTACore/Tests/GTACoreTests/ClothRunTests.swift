import Foundation
import XCTest
@testable import GTACore

/// Heavy linen in a run lies on the front of the thigh and falls from the knee. It once stood in a bow ahead of the shin, and the whole robe swelled like a bell; then it fell from the knee, and swelled to both sides instead.
final class ClothRunTests: XCTestCase {
    private struct Run {
        /// Metres that the skirt stands ahead of the front of the leg that leads, between its knee and its ankle: the most of any height, as a mean over the frames in which that shin trails.
        var bow = 0.0, trailing = 0, speed = 0.0
        /// Seen from behind, frame by frame: the skirt at the lower knee as a share of its width at the hips, and metres that it is wider between hip and knee than at its hem.
        var knee: [Double] = [], swell: [Double] = []
        /// The worst frame of each stride, as a mean over the strides: the single worst one of a whole run is chance.
        static func worst(_ all: [Double], stride: Int = 44) -> Double {
            let each = Swift.stride(from: 0, through: all.count - stride, by: stride).map { all[$0..<($0 + stride)].max()! }
            return each.reduce(0, +) / Double(max(1, each.count))
        }
    }

    private func run(_ model: SkinnedModel, clock: Double) throws -> Run {
        let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), ground: { _, _ in 0 }))
        let walker = Walker(), motion = Traversal(), space = TravelSpace { _, _, _, _ in 0 }, dt = 1.0 / 60
        motion.reset(walker.pos, floor: 0)
        var s = HeroPoseState(), seen = Run()
        for f in 0..<660 {
            var drive = Drive(x: 0, z: f < 30 ? 0 : -1, run: true)
            drive.hasWeight = true
            motion.update(dt, walker, drive, space)
            (s.position, s.heading) = (Point3(walker.pos, y: 0), walker.heading)
            s.motion = motion.pose
            s.motion.speed = hypot(motion.vx, motion.vz)
            body.update(dt * (1 + clock / 1000), s)
            guard f >= 180 else { continue }
            body.rig.root.refresh()
            // He runs towards -z.
            let legs = ["Left", "Right"].map { side in ["Leg", "Foot"].map { body.rig[side + $0]!.world.position } }
            let cloth = ClothGirthTests.pleats(body.rig).map { $0.map(\.world.position) }
            func width(_ heights: [Double]) -> Double {
                heights.map { y in
                    var (a, b) = (Double.infinity, -Double.infinity)
                    for c in cloth { for (u, d) in zip(c, c.dropFirst()) where u.y != d.y && (u.y - y) * (d.y - y) <= 0 { let x = u.x + (d.x - u.x) * (u.y - y) / (u.y - d.y); a = min(a, x); b = max(b, x) } }
                    return max(0, b - a)
                }.max()!
            }
            let hip = ["Left", "Right"].map { body.rig[$0 + "UpLeg"]!.world.position.y }.reduce(0, +) / 2, knee0 = min(legs[0][0].y, legs[1][0].y), hems = cloth.map { $0.last!.x }
            seen.knee.append(width([-0.05, 0, 0.05].map { knee0 + $0 }) / width([0, 0.04, 0.08, 0.12].map { hip - $0 }))
            seen.swell.append(width((0..<8).map { 0.42 + 0.04 * Double($0) }) - max(hems.max()! - hems.min()!, width([0.18, 0.22, 0.26])))
            let lead = legs[0][0].z < legs[1][0].z ? legs[0] : legs[1], (knee, ankle) = (lead[0], lead[1])
            guard ankle.z - knee.z > 0.12 else { continue }
            var most = 0.0
            let low = max(0.12, min(ankle.y, knee.y - 0.1))
            for k in 0...8 {
                let y = low + (knee.y - low) * Double(k) / 8, t = clamp((knee.y - y) / max(0.05, knee.y - ankle.y))
                let leg = -(knee.z + (ankle.z - knee.z) * t) + 0.064 - 0.012 * t
                for c in cloth {
                    for (u, d) in zip(c, c.dropFirst()) where u.y != d.y && (u.y - y) * (d.y - y) <= 0 { most = max(most, -(u.z + (d.z - u.z) * (u.y - y) / (u.y - d.y)) - leg) }
                }
            }
            seen.bow += most; seen.trailing += 1
        }
        seen.bow /= Double(max(1, seen.trailing)); seen.speed = s.motion.speed
        return seen
    }

    func testTheRobeFallsFromTheKneeInTheRun() throws {
        for file in ["jesus", "jesus-medio"] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
            let model = try SkinnedModel(glb: data, walk: "walk")
            guard model.jointNames.contains("cloth_tunic_39_8") else { throw XCTSkip("his robe is not the fine linen in this file") }
            // One frame more or less is another run: what holds on one clock only is luck.
            for clock in [0.0, -4, 4] {
                let run = try run(model, clock: clock), knee = Run.worst(run.knee), swell = Run.worst(run.swell)
                print("MEDIDA corrida \(file), relógio \(clock):", String(format: "saia %.1f cm à frente da linha do joelho ao tornozelo, em %d quadros a %.2f m/s; de costas, no pior quadro de cada passada, %.3f do quadril no joelho e %.1f cm mais larga que a barra", run.bow * 100, run.trailing, run.speed, knee, swell * 100))
                XCTAssertGreaterThan(run.speed, 4)
                XCTAssertGreaterThan(run.trailing, 100)
                // 28.0 cm when a pleat was a stiff beam from belt to hem.
                XCTAssertLessThan(run.bow, 0.255, "\(file): the robe stands in a bow ahead of the shin")
                // With pleats as soft as in the walk, 1.15 to 1.17 and 28 to 29 cm: wide trousers tied at the hem.
                XCTAssertLessThan(knee, 1.145, "\(file): from behind the skirt swells at the knees")
                XCTAssertLessThan(swell, 0.245, "\(file): from behind the skirt is a balloon above its hem")
            }
        }
    }
}

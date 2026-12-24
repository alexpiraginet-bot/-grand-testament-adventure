import Foundation
import XCTest
@testable import GTACore

/// The mantle over his back and the hair on his shoulders, on his own body while he walks, runs, turns and stops.
final class HeroDressTests: XCTestCase {
    /// The body as it was cut, and the same that moves.
    private func him() throws -> (HeroBody, Rig) {
        let body = try HeroWalkTests.body(), cut = try SkinnedModel(glb: Repo.data("ios/PrivateAssets/jesus-medio.glb"), walk: "walk").makeRig()
        cut.root.refresh()
        return (body, cut)
    }
    private func moment(_ t: Double) -> (Double, Double) { t < 2.5 ? (1.4, 0) : t < 4.5 ? (4.6, 0) : t < 5.5 ? (1.4, (t - 4.5) * .pi) : (0, .pi) }
    /// Seven seconds: a walk, a run, a half turn, and he stands.
    private func play(_ body: HeroBody, seconds: Double = 8, _ look: (Double) -> Void) {
        var s = HeroPoseState(), t = 0.0
        while t < seconds {
            t += 1.0 / 60
            (s.motion.speed, s.heading) = moment(t)
            s.position.x += sin(s.heading) * s.motion.speed / 60
            s.position.z -= cos(s.heading) * s.motion.speed / 60
            body.update(1 / 60, s)
            body.rig.root.refresh()
            look(t)
        }
    }

    /// The mantle leaves his body on a slant, from the ribs to the hip. Held by one joint only it would come loose from the waist when the hips turn under the chest.
    func testEveryColumnOfHisMantleGoesWithThePartOfHimUnderIt() throws {
        let (body, cut) = try him(), rig = body.rig
        let tops = rig.joints.filter { $0.name.hasPrefix("cloth_mantle_back") && $0.name.hasSuffix("_1") }
        guard tops.count > 7 else { throw XCTSkip("his mantle is not woven in this file") }
        XCTAssertGreaterThan(Set(tops.compactMap { $0.parent?.name }).count, 1, "one part of him holds all of it")
        var worst = (0.0, "")
        play(body) { t in
            for j in tops {
                let was = cut[j.name]!, held = j.parent!.world.point(was.parent!.world.inverse.point(was.world.position))
                let far = j.world.position.distance(to: held)
                if t > 0.5, far > worst.0 { worst = (far, "\(j.name) at \(t)") }
            }
        }
        print("MEDIDA manto: a primeira fila afasta-se da parte que a segura", String(format: "%.1f cm", worst.0 * 100), worst.1)
        XCTAssertLessThan(worst.0, 0.075, worst.1)
    }

    /// His left arm hangs under the mantle or behind its edge: what lies behind the arm stays behind it, a sleeve away.
    func testHisSleeveDoesNotComeThroughTheMantle() throws {
        let body = try HeroWalkTests.body(), rig = body.rig
        let cloth = rig.joints.filter { $0.name.hasPrefix("cloth_mantle") }
        guard cloth.count > 60 else { throw XCTSkip("his mantle is not woven in this file") }
        var least = (1.0, "")
        play(body) { t in
            guard t > 0.5 else { return }
            for (a, b) in [("LeftArm", "LeftForeArm"), ("LeftForeArm", "LeftHand")] {
                let from = rig[a]!.world.position, way = rig[b]!.world.position - from
                for j in cloth {
                    let p = j.world.position - from, far = (p - way * clamp(p.dot(way) / way.dot(way))).length
                    if far < least.0 { least = (far, "\(j.name) to \(a) at \(t)") }
                }
            }
        }
        print("MEDIDA manto: o mais perto do osso do braço esquerdo", String(format: "%.1f cm", least.0 * 100), least.1)
        XCTAssertGreaterThan(least.0, 0.055, least.1)
    }

    /// Soft hair moves a little and late, lies on neck and shoulders instead of inside them, and is still again soon after he is.
    func testHisHairSwingsALittleAndComesToRest() throws {
        let (body, cut) = try him(), rig = body.rig
        let locks = rig.joints.filter { $0.name.hasPrefix("hair_lock") && $0.name.hasSuffix("_1") }
        guard locks.count > 3 else { throw XCTSkip("his hair has no joints of its own in this file") }
        // The end of a lock is as far below its last joint as that is below the first.
        func end(_ r: Rig, _ j: Joint) -> Triple {
            let one = r[j.name]!, still = cut[j.name]!
            let long = still.world.turn.inverse.turning(still.world.position - cut[String(j.name.dropLast(1)) + "0"]!.world.position)
            return one.world.position + one.world.turn.turning(long)
        }
        let home = locks.map { cut["Head"]!.world.inverse.point(end(cut, $0)) }
        var low = locks.map { _ in Triple(9, 9, 9) }, high = locks.map { _ in Triple(-9, -9, -9) }, most = 0.0, inside = 0.0, last = home, calm = 0.0
        play(body) { t in
            for (i, j) in locks.enumerated() {
                let p = end(rig, j), here = rig["Head"]!.world.inverse.point(p)
                if t > 1, t < 2.5 {
                    low[i] = Triple(min(low[i].x, here.x), min(low[i].y, here.y), min(low[i].z, here.z))
                    high[i] = Triple(max(high[i].x, here.x), max(high[i].y, here.y), max(high[i].z, here.z))
                }
                most = max(most, here.distance(to: home[i]))
                let a = rig["Neck"]!.world.position, way = rig["Head"]!.world.position - a, q = p - a
                inside = max(inside, 0.052 - (q - way * clamp(q.dot(way) / way.dot(way))).length)
                if t > 7.2 { calm = max(calm, here.distance(to: last[i]) * 60) }
                last[i] = here
            }
        }
        let swing = locks.indices.map { (high[$0] - low[$0]).length }.max()!
        print("MEDIDA cabelo: andando balança", String(format: "%.1f cm, no máximo a %.1f cm do corte, dentro do pescoço %.1f mm, parado %.1f mm/s", swing * 100, most * 100, inside * 1000, calm * 1000))
        XCTAssertGreaterThan(swing, 0.006, "stiff as wood")
        XCTAssertLessThan(swing, 0.05, "wilder than hair is at a walk")
        XCTAssertLessThan(most, 0.11, "it flies")
        XCTAssertLessThan(inside, 0.004, "in his neck")
        XCTAssertLessThan(calm, 0.02, "it does not come to rest")
    }
}

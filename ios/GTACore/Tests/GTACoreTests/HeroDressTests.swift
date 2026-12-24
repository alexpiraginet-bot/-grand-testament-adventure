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
    /// It swings by as much as that in any case, so what counts is whose turns it follows: those of its own part, or those of the other one.
    func testEveryColumnOfHisMantleGoesWithThePartOfHimUnderIt() throws {
        let (body, cut) = try him(), rig = body.rig
        let tops = rig.joints.filter { $0.name.hasPrefix("cloth_mantle_back") && $0.name.hasSuffix("_1") }
        guard tops.count > 7 else { throw XCTSkip("his mantle is not woven in this file") }
        // Each part of him that holds some of it, as it moves and as it was cut.
        var holders: [(now: Joint, was: Joint)] = []
        for j in tops where !holders.contains(where: { $0.now === j.parent! }) { holders.append((j.parent!, cut[j.name]!.parent!)) }
        XCTAssertEqual(holders.count, 2, "one part of him holds all of it")
        guard holders.count == 2 else { return }
        var own = [Double](repeating: 0, count: tops.count), other = own, moments = 0
        play(body) { t in
            for (i, j) in tops.enumerated() {
                let place = cut[j.name]!.world.position, ways = holders.map { $0.now.world.point($0.was.world.inverse.point(place)) }
                let first = holders[0].now === j.parent!, mine = ways[first ? 0 : 1], its = ways[first ? 1 : 0]
                // Where both parts turn alike there is nothing to tell.
                guard t > 0.5, mine.distance(to: its) > 0.02 else { continue }
                own[i] += pow(j.world.position.distance(to: mine), 2)
                other[i] += pow(j.world.position.distance(to: its), 2)
                moments += 1
            }
        }
        print("MEDIDA manto: a prim. fila segue a sua parte / a outra", tops.indices.map { String(tops[$0].name.dropFirst(18).prefix(2)) + String(format: " %.2f", (own[$0] / max(other[$0], 1e-12)).squareRoot()) }.joined(separator: " · "), moments)
        XCTAssertGreaterThan(moments, 200)
        // The column at the seam between the two follows both. All held by one joint, six of the nine come to 1.3 and more.
        for i in tops.indices { XCTAssertLessThan((own[i] / other[i]).squareRoot(), 1.2, "\(tops[i].name) goes with the other part") }
    }

    /// The mantle swings away from the skirt when he turns, and what the workshop once cut out under it was a window on his leg.
    func testHisSkirtIsWholeUnderTheMantle() throws {
        for file in ["jesus-4096", "jesus", "jesus-medio"] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
            let model = try SkinnedModel(glb: data)
            // The row of the skirt that a corner hangs from, where it hangs from nothing else.
            let rows = model.jointNames.map { $0.hasPrefix("cloth_tunic") ? Double($0.split(separator: "_").last!)! : -1 }
            guard let last = rows.max(), rows.filter({ $0 == last }).count > 24 else { throw XCTSkip("his skirt is not woven in this file") }
            let hangs = model.vertices.map { v -> Double? in
                let all = [(v.joints[0], v.weights.x), (v.joints[1], v.weights.y), (v.joints[2], v.weights.z), (v.joints[3], v.weights.w)].filter { $0.1 > 0.001 }
                return all.allSatisfy { rows[Int($0.0)] > 0 } ? all.reduce(0) { $0 + rows[Int($1.0)] * Double($1.1) } : nil
            }
            // Corners at one place are one, on both sides of a seam.
            struct Place: Hashable { let x, y, z: Int }
            struct Edge: Hashable { let a, b: Int }
            var place: [Place: Int] = [:], uses: [Edge: Int] = [:], row: [Int: Double] = [:]
            let one = model.vertices.map { v -> Int in
                let k = Place(x: Int((v.px * 1e5).rounded()), y: Int((v.py * 1e5).rounded()), z: Int((v.pz * 1e5).rounded()))
                if let i = place[k] { return i }
                place[k] = place.count
                return place.count - 1
            }
            for t in stride(from: 0, to: model.indices.count, by: 3) {
                let c = (0..<3).map { Int(model.indices[t + $0]) }
                guard c.allSatisfy({ hangs[$0] != nil }) else { continue }
                for i in c { row[one[i]] = hangs[i]! }
                for (i, j) in [(0, 1), (1, 2), (2, 0)] { uses[Edge(a: min(one[c[i]], one[c[j]]), b: max(one[c[i]], one[c[j]])), default: 0] += 1 }
            }
            let open = uses.filter { $0.value == 1 && row[$0.key.a]! > 1.5 && row[$0.key.b]! > 1.5 && min(row[$0.key.a]!, row[$0.key.b]!) < last - 0.5 }.count
            print("MEDIDA saia \(file): beiras abertas no meio do pano", open, "de", uses.count)
            XCTAssertGreaterThan(uses.count, 1000)
            XCTAssertEqual(open, 0, "\(file): a hole in the skirt")
        }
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

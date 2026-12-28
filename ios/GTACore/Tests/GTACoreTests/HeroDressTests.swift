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

    /// The player sees him from behind. The end of the mantle that hangs before him once stood out beside his left hand there, a dark flap that belonged to nothing.
    func testNobodySeesTheFrontEndOfHisMantleFromBehind() throws {
        let (body, _) = try him(), rig = body.rig
        let front = rig.joints.filter { $0.name.hasPrefix("cloth_mantle_front") }, others = rig.joints.filter { $0.name.hasPrefix("cloth_tunic") || $0.name.hasPrefix("cloth_mantle_back") }
        guard rig.joints.contains(where: { $0.name == "cloth_mantle_back_08_1" }) else { throw XCTSkip("his mantle is not woven in this file") }
        var most = -Double.infinity, turning = -Double.infinity, seen = 0, moments = 0
        play(body) { t in
            guard t > 0.5 else { return }
            let heading = moment(t).1, x = cos(heading), z = sin(heading), hips = rig["Hips"]!.world.position
            // How far each place is to his left, as the camera behind him has it.
            func left(_ j: Joint) -> Double { let p = j.world.position - hips; return -(p.x * x + p.z * z) }
            var out = -Double.infinity
            for j in front {
                let high = j.world.position.y
                var edge = -Double.infinity
                for o in others where abs(o.world.position.y - high) < 0.08 { edge = max(edge, left(o)) }
                out = max(out, left(j) - edge)
            }
            // In the half turn it swings out for a moment, as any loose end does: measured, not forbidden.
            guard t < 4.5 else { turning = max(turning, out); return }
            most = max(most, out)
            moments += 1
            if out > 0.01 { seen += 1 }
        }
        print(String(format: "MEDIDA heroi ponta da frente vista de costas, andando e correndo: %.1f cm fora da roupa no pior momento, em %d de %d quadros; na meia volta %.1f cm", most * 100, seen, moments, turning * 100))
        XCTAssertLessThan(Double(seen) / Double(moments), 0.02, "the front end of the mantle shows from behind")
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

    /// Edges with cloth on one side only, away from the first and the last row of a woven piece, and how many edges it has.
    private func openEdges(_ model: SkinnedModel, _ piece: String) -> (open: Int, of: Int, columns: Int) {
        // The row of the piece that a corner hangs from, where it hangs from nothing else.
        let rows = model.jointNames.map { $0.hasPrefix(piece) ? Double($0.split(separator: "_").last!)! : -1 }
        guard let last = rows.max(), last > 0 else { return (0, 0, 0) }
        let hangs = model.vertices.map { v -> Double? in
            let weights: [Float] = [v.weights.x, v.weights.y, v.weights.z, v.weights.w]
            var at = 0.0
            for k in 0..<4 where weights[k] > 0.001 {
                let row: Double = rows[Int(v.joints[k])]
                guard row > 0 else { return nil }
                at += row * Double(weights[k])
            }
            return at
        }
        // Corners at one place are one, on both sides of a seam.
        struct Place: Hashable { let x, y, z: Int }
        struct Edge: Hashable { let a, b: Int }
        var place: [Place: Int] = [:], uses: [Edge: Int] = [:], every: [Edge: Int] = [:], row: [Int: Double] = [:]
        let one = model.vertices.map { v -> Int in
            let x: Float = v.px * 1e5, y: Float = v.py * 1e5, z: Float = v.pz * 1e5
            let k = Place(x: Int(x.rounded()), y: Int(y.rounded()), z: Int(z.rounded()))
            if let i = place[k] { return i }
            place[k] = place.count
            return place.count - 1
        }
        for t in stride(from: 0, to: model.indices.count, by: 3) {
            let c = (0..<3).map { Int(model.indices[t + $0]) }
            // Where the sleeve is sewn to the linen of the chest, the face on the other side hangs from his body.
            for i in 0..<3 { let p = one[c[i]], q = one[c[(i + 1) % 3]]; every[Edge(a: min(p, q), b: max(p, q)), default: 0] += 1 }
            guard c.allSatisfy({ hangs[$0] != nil }) else { continue }
            for i in c { row[one[i]] = hangs[i]! }
            for i in 0..<3 {
                let p = one[c[i]], q = one[c[(i + 1) % 3]]
                uses[Edge(a: min(p, q), b: max(p, q)), default: 0] += 1
            }
        }
        var open = 0
        for (edge, faces) in uses where faces == 1 && every[edge] == 1 {
            let p = row[edge.a]!, q = row[edge.b]!
            if min(p, q) > 1.5 && min(p, q) < last - 0.5 { open += 1 }
        }
        return (open, uses.count, rows.filter { $0 == last }.count)
    }

    /// The mantle swings away from the skirt when he turns, and what the workshop once cut out under it was a window on his leg.
    func testHisSkirtIsWholeUnderTheMantle() throws {
        for file in ["jesus-4096", "jesus", "jesus-medio"] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
            let e = openEdges(try SkinnedModel(glb: data), "cloth_tunic")
            guard e.columns > 24 else { throw XCTSkip("his skirt is not woven in this file") }
            print("MEDIDA saia \(file): beiras abertas no meio do pano", e.open, "de", e.of)
            XCTAssertGreaterThan(e.of, 1000)
            XCTAssertEqual(e.open, 0, "\(file): a hole in the skirt")
        }
    }

    /// A sleeve is a tube that is closed under the arm. Its folds once came out there at two heights, and it stood open from armpit to cuff.
    func testHisSleevesAreSewnUpUnderTheArm() throws {
        for file in ["jesus-4096", "jesus", "jesus-medio"] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
            let model = try SkinnedModel(glb: data)
            for side in ["L", "R"] {
                let e = openEdges(model, "cloth_sleeve_\(side)_")
                guard e.columns > 4 else { throw XCTSkip("his sleeves are not woven in this file") }
                print("MEDIDA manga \(side) \(file): beiras abertas no meio do pano", e.open, "de", e.of)
                XCTAssertGreaterThan(e.of, 300)
                XCTAssertEqual(e.open, 0, "\(file), \(side): the sleeve is slit open")
            }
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

    /// His hair is cards that one sees through, and `hairFragment` draws them: they are the last triangles of him, hang on his head alone, and lie where
    /// that shader looks for them in the maps. A triangle of the body there would be full of holes.
    func testTheLastTrianglesOfHimAreHairAndLieWhereTheShaderLooks() throws {
        let shaders = try XCTUnwrap(String(data: Repo.data("ios/App/Shaders.metal"), encoding: .utf8))
        let line = try XCTUnwrap(shaders.components(separatedBy: "hairStrip = float2(").last?.components(separatedBy: ")").first)
        let bounds = line.components(separatedBy: ",").compactMap { Float($0.trimmingCharacters(in: CharacterSet(charactersIn: " f"))) }
        XCTAssertEqual(bounds.count, 2, line)
        for name in ["jesus-4096", "jesus", "jesus-medio"] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(name).glb") else { throw XCTSkip("no private model here") }
            let m = try SkinnedModel(glb: data, walk: "walk"), rig = m.makeRig()
            XCTAssertLessThan(m.hair, m.indices.count, name)
            let strip = (bounds[0] - 0.0008)...(bounds[1] + 0.0008), names = m.joints.map { rig.joints[$0].name }
            func corners(_ from: Int) -> [SkinnedVertex] { (from..<from + 3).map { m.vertices[Int(m.indices[$0])] } }
            for i in stride(from: m.hair, to: m.indices.count, by: 3) {
                for c in corners(i) {
                    guard strip.contains(c.v) else { return XCTFail("\(name): hair at \(c.v) of the maps") }
                    let on = zip([c.joints.x, c.joints.y, c.joints.z, c.joints.w], [c.weights.x, c.weights.y, c.weights.z, c.weights.w]).filter { $0.1 > 0 }.map { names[Int($0.0)] }
                    guard on.allSatisfy({ $0.hasPrefix("hair_") || $0.hasSuffix("Head") }) else { return XCTFail("\(name): hair on \(on)") }
                }
            }
            let holes = stride(from: 0, to: m.hair, by: 3).filter { corners($0).allSatisfy { strip.contains($0.v) } }.count
            XCTAssertEqual(holes, 0, "\(name): the body lies in the strip of the hair")
        }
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

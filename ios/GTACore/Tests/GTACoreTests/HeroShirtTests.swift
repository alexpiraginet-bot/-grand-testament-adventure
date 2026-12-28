import Foundation
import XCTest
@testable import GTACore

/// His tunic from shoulder to cuff, looked at from all around while he runs, rows, swims, wades, climbs and lays a hand on somebody.
/// The game shows the inner side of cloth dark: where one sees it from outside, there is a hole. A small camera of its own finds that.
final class HeroShirtTests: XCTestCase {
    private enum Kind { case tunic, skirt, mantle, leg, other }
    /// What one camera saw, in square centimetres: the inner side of the tunic, tunic that has come out through the mantle, skirt that lies over the mantle instead of under it, and leg that has come out through the skirt.
    private struct Look { var inside = 0.0, through = 0.0, over = 0.0, leg = 0.0, insideAt = Triple(), throughAt = Triple(), overAt = Triple() }

    /// Share of the maps in which the workshop paints the great cloth of the mantle (`STRIP` of linho.py and manta.py, `GREAT`).
    private static let skirt = 672 / 4096.0, mantle = 704 / 4096.0, great = 3128 / 4096.0
    private static let movements = ["oars", "swim", "wading", "jumps", "drop", "bench", "vault", "ladder", "boarding"], touchy = ["swim", "wading", "vault"]

    /// Eight moments of each movement, sixteen of the walk, forty-five of the run from its first steps on, four of each gesture: joint matrices, and the rig as it stood then.
    /// On a clock that goes a few thousandths wrong only what `Self.touchy` names: there one frame decides the next second.
    private func play(_ model: SkinnedModel, clock: Double = 0, _ look: (String, Int, [Mat4], Rig, Placement) -> Void) throws {
        let only = ProcessInfo.processInfo.environment["GESTO"], beat = 1 + clock / 1000
        func isPlayed(_ name: String) -> Bool { (only == nil || only == name) && (clock == 0 || Self.touchy.contains(name)) }
        for (name, speed, every) in [("walk", 1.4, 13), ("run", 4.6, 6)] where isPlayed(name) {
            let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), manner: .upright, ground: { _, _ in 0 }))
            var s = HeroPoseState()
            for f in 1...300 {
                s.motion.speed = min(speed, Double(f) / 60 * 4)
                s.position.z -= s.motion.speed / 60
                body.update(1 / 60, s)
                // Not in step with him: the moments fall on every part of the stride. Cloth comes through cloth for a tenth of a second.
                guard f > (every < 13 ? 30 : 90), f % every == 0 else { continue }
                body.rig.root.refresh()
                let home = Placement(position: Triple(s.position), turn: Rotation3(yaw: -s.heading))
                look(name, f / every, model.jointMatrices(of: body.rig, seenFrom: home), body.rig, home)
            }
        }
        let scripts = try ["body", "body-deeds", "body-company"].flatMap { try BodyFile.load($0).scripts }
        for name in Self.movements where isPlayed(name) {
            let script = try XCTUnwrap(scripts.first { $0.name == name }, name), body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), manner: .upright, ground: BodyFile.Figure.grounds[script.ground]!))
            for f in 0...script.frames {
                let s = script.state(f)
                body.update(script.value("dt", f)! * beat, s)
                guard let k = (1...8).first(where: { script.frames * $0 / 8 == f }) else { continue }
                body.rig.root.refresh()
                let home = Placement(position: Triple(s.position), turn: Rotation3(yaw: -s.heading))
                look(name, k, model.jointMatrices(of: body.rig, seenFrom: home), body.rig, home)
            }
        }
        func ahead(_ y: Double, _ far: Double) -> Point3 { Point3(x: 0, y: y, z: -far) }
        let gestures: [(String, CareHold)] = [
            ("hand on the shoulder", CareHold(.lay, weight: 1, point: ahead(1.46, 0.52), normal: Point3(x: 0, y: 1, z: 0.3), fingers: Point3(x: 0, y: 0.1, z: -1))),
            ("both hands", CareHold(.lay, weight: 1, point: ahead(1.62, 0.5), normal: Point3(x: 0, y: 1, z: 0.12), fingers: Point3(x: 0, y: 0.05, z: -1), isBoth: true)),
            ("blessing", CareHold(.bless, weight: 1, gaze: ahead(1.5, 3))), ("command", CareHold(.command, weight: 1, gaze: ahead(1.5, 3))), ("prayer", CareHold(.pray, weight: 1))]
        for (name, hold) in gestures where isPlayed(name) {
            let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), manner: .upright, ground: { _, _ in 0 }))
            for f in 0...140 {
                var s = HeroPoseState()
                if f > 40 { var h = hold; h.weight = smoothstep(Double(f - 40), 0, 45); s.care = h }
                body.update(1 / 60, s)
                guard f > 60, f % 20 == 0 else { continue }
                body.rig.root.refresh()
                look(name, f / 20 - 3, model.jointMatrices(of: body.rig, seenFrom: Placement()), body.rig, Placement())
            }
        }
    }

    /// Which triangles of the tunic lie wholly under the mantle while he stands: a line from his spine outwards through every corner meets it.
    private func covered(_ model: SkinnedModel, _ of: [Kind]) throws -> [Bool] {
        let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), manner: .upright, ground: { _, _ in 0 }))
        for _ in 0..<60 { body.update(1 / 60, HeroPoseState()) }
        body.rig.root.refresh()
        let bones = model.jointMatrices(of: body.rig, seenFrom: Placement()), low = body.rig["Hips"]!.world.position, high = body.rig["Neck"]!.world.position
        let at = model.vertices.map { v -> Triple in let p = SkinnedModel.skin(v, bones); return Triple(Double(p.x), Double(p.y), Double(p.z)) }
        func corner(_ t: Int, _ k: Int) -> Int { Int(model.indices[3 * t + k]) }
        let over = of.indices.filter { of[$0] == .mantle }.map { (at[corner($0, 0)], at[corner($0, 1)] - at[corner($0, 0)], at[corner($0, 2)] - at[corner($0, 0)]) }
        var known: [Int: Bool] = [:]
        func isUnder(_ v: Int) -> Bool {
            if let k = known[v] { return k }
            let p = at[v], d = high - low, c = p.y < low.y ? Triple(low.x, p.y, low.z) : low + d * min(0.8, max(0, (p - low).dot(d) / d.dot(d))), way = (p - c).unit
            let hit = over.contains { o, a, b in
                let n = way.cross(b), det = a.dot(n)
                guard abs(det) > 1e-12 else { return false }
                let q = p - o, u = q.dot(n) / det
                guard u >= 0, u <= 1 else { return false }
                let m = q.cross(a), w = way.dot(m) / det, far = b.dot(m) / det
                return w >= 0 && u + w <= 1 && far > 0 && far < 0.15
            }
            known[v] = hit
            return hit
        }
        return of.indices.map { t in (of[t] == .tunic || of[t] == .skirt) && (0..<3).allSatisfy { isUnder(corner(t, $0)) } }
    }

    private func kinds(_ model: SkinnedModel) -> [Kind] {
        // In a wide sleeve the forearm is skin.
        let isWide = model.jointNames.contains { $0.hasPrefix("cloth_sleeve_L_") }, cloth = ["Spine", "Shoulder", "LeftArm", "RightArm", "cloth_sleeve"] + (isWide ? [] : ["ForeArm"])
        let upper = model.jointNames.map { n in cloth.contains { n.contains($0) } }, lower = model.jointNames.map { $0.hasPrefix("cloth_tunic") }, legs = model.jointNames.map { n in ["UpLeg", "LeftLeg", "RightLeg"].contains { n.hasSuffix($0) } }
        var kinds: [Kind] = []
        for t in stride(from: 0, to: model.indices.count, by: 3) {
            let v = (0..<3).map { model.vertices[Int(model.indices[t + $0])] }
            func share(_ of: [Bool]) -> Double {
                var sum: Float = 0
                for e in v {
                    let w: [Float] = [e.weights.x, e.weights.y, e.weights.z, e.weights.w]
                    for k in 0..<4 where of[Int(e.joints[k])] { sum += w[k] }
                }
                return Double(sum) / 3
            }
            let low = v.map { Double($0.v) }.min()!, high = v.map { Double($0.v) }.max()!, across = v.map { Double($0.u) }.max()!
            let isGreat = low > 1 - Self.skirt - Self.mantle - 1e-4 && high < 1 - Self.skirt + 1e-4 && across < Self.great
            kinds.append(isGreat ? .mantle : share(upper) > 0.75 ? .tunic : share(lower) > 0.75 ? .skirt : share(legs) > 0.75 ? .leg : .other)
        }
        return kinds
    }

    /// The figure from eight sides, a little from above as the player has him, in pixels of 4 mm: 60 cm above his chest and 120 below it.
    private func looks(_ model: SkinnedModel, _ kinds: [Kind], _ under: [Bool], _ places: [Triple], ways: [[Triple]], middle: Triple) -> [Look] {
        let cell = 0.004, wide = 300, tall = 450, high = 0.20
        var out: [Look] = []
        for d in 0..<8 {
            let a = Double(d) * .pi / 4, away = Triple(sin(a) * cos(high), sin(high), cos(a) * cos(high)), right = Triple.up.cross(away).unit, up = away.cross(right)
            var front = [Double](repeating: -.infinity, count: wide * tall), who = [Int](repeating: -1, count: wide * tall), cover = front
            func seen(_ p: Triple) -> Triple { let q = p - middle; return Triple(q.dot(right) / cell + Double(wide) / 2, q.dot(up) / cell + 300, q.dot(away)) }
            let flat = places.map(seen)
            func draw(_ p: Triple, _ q: Triple, _ r: Triple, _ put: (Int, Double) -> Void) {
                let area = (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x)
                guard abs(area) > 1e-9 else { return }
                let x0 = max(0, Int(max(0, min(p.x, q.x, r.x)).rounded(.up))), x1 = min(wide - 1, Int(max(-1, max(p.x, q.x, r.x)))), y0 = max(0, Int(max(0, min(p.y, q.y, r.y)).rounded(.up))), y1 = min(tall - 1, Int(max(-1, max(p.y, q.y, r.y))))
                guard x0 <= x1, y0 <= y1 else { return }
                for y in y0...y1 {
                    for x in x0...x1 {
                        let X = Double(x), Y = Double(y), b = ((X - p.x) * (r.y - p.y) - (Y - p.y) * (r.x - p.x)) / area, c = ((q.x - p.x) * (Y - p.y) - (q.y - p.y) * (X - p.x)) / area
                        if b >= 0, c >= 0, b + c <= 1 { put(y * wide + x, p.z + (q.z - p.z) * b + (r.z - p.z) * c) }
                    }
                }
            }
            func isBack(_ t: Int) -> Bool {
                let p = flat[Int(model.indices[3 * t])], q = flat[Int(model.indices[3 * t + 1])], r = flat[Int(model.indices[3 * t + 2])]
                return (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x) < 0
            }
            for t in 0..<(model.indices.count / 3) {
                let p = flat[Int(model.indices[3 * t])], q = flat[Int(model.indices[3 * t + 1])], r = flat[Int(model.indices[3 * t + 2])]
                draw(p, q, r) { i, z in if z > front[i] { front[i] = z; who[i] = t } }
                if kinds[t] == .mantle, !isBack(t) { draw(p, q, r) { i, z in cover[i] = max(cover[i], z) } }
            }
            // Neck, cuffs and hem are open by right: what one sees through them counts nothing.
            for w in ways {
                let f = w.map(seen), c = f.reduce(Triple()) { $0 + $1 } * (1 / Double(f.count))
                for k in f.indices { draw(c, f[k], f[(k + 1) % f.count]) { i, z in if z > front[i] { who[i] = -1 } } }
            }
            // Out of the opening of the mantle his arm may come. Through it has come what it surrounds on all sides.
            func isEnclosed(_ i: Int) -> Bool {
                var sides = 0
                for (dx, dy) in [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)] {
                    var x = i % wide, y = i / wide
                    for _ in 0..<40 {
                        (x, y) = (x + dx, y + dy)
                        guard x >= 0, x < wide, y >= 0, y < tall, who[y * wide + x] >= 0 else { break }
                        if kinds[who[y * wide + x]] == .mantle { sides += 1; break }
                    }
                }
                return sides == 8
            }
            // A leg may come out at the hem. What has the outside of the skirt all around it has come through the cloth.
            func isPiercing(_ i: Int) -> Bool {
                [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)].allSatisfy { dx, dy in
                    var x = i % wide, y = i / wide
                    while true {
                        (x, y) = (x + dx, y + dy)
                        guard x >= 0, x < wide, y >= 0, y < tall, who[y * wide + x] >= 0 else { return false }
                        let t = who[y * wide + x]
                        if kinds[t] != .leg { return kinds[t] == .skirt && !isBack(t) }
                    }
                }
            }
            // A line of pixels is the edge of a fold. What is as wide as a finger is a hole.
            func isInner(_ i: Int) -> Bool { who[i] >= 0 && kinds[who[i]] == .tunic && isBack(who[i]) }
            func isWide(_ i: Int) -> Bool {
                let x = i % wide, y = i / wide
                return x > 0 && x < wide - 1 && y > 0 && y < tall - 1 && (-1...1).allSatisfy { dy in (-1...1).allSatisfy { isInner(i + dy * wide + $0) } }
            }
            var look = Look(), one = 0.0, two = 0.0
            let area = cell * cell * 1e4
            for i in who.indices where who[i] >= 0 && kinds[who[i]] == .tunic {
                let v = model.vertices[Int(model.indices[3 * who[i]])], at = Triple(Double(v.px), Double(v.py), Double(v.pz))
                if isBack(who[i]) { if isWide(i) { look.insideAt += at; one += 1 } } else if under[who[i]], front[i] - cover[i] < 0.03, isEnclosed(i) { look.throughAt += at; two += 1 }
            }
            // A fold of the linen that has come out over the red cloth: the mantle is close behind it.
            var three = 0.0
            for i in who.indices where who[i] >= 0 && kinds[who[i]] == .skirt && under[who[i]] && front[i] - cover[i] < 0.12 {
                let v = model.vertices[Int(model.indices[3 * who[i]])]
                look.overAt += Triple(Double(v.px), Double(v.py), Double(v.pz)); three += 1
            }
            look.leg = Double(who.indices.filter { who[$0] >= 0 && kinds[who[$0]] == .leg && isPiercing($0) }.count) * area
            look.over = three * area; look.overAt = look.overAt * (1 / max(1, three))
            look.inside = one * area; look.through = two * area
            look.insideAt = look.insideAt * (1 / max(1, one)); look.throughAt = look.throughAt * (1 / max(1, two))
            out.append(look)
        }
        return out
    }

    /// Neck, cuffs and hem, as rings of places. A sleeve that is not woven ends at the wrist. Who looks from straight behind along a man who swims looks up his robe to the belt.
    private func openings(_ rig: Rig, _ home: Placement) -> [[Triple]] {
        func ring(_ c: Triple, _ n: Triple, _ r: Double) -> [Triple] {
            let a = n.cross(abs(n.x) < 0.8 ? Triple(1, 0, 0) : Triple(0, 0, 1)).unit, b = n.cross(a)
            return (0..<12).map { c + a * (r * cos(Double($0) * .pi / 6)) + b * (r * sin(Double($0) * .pi / 6)) }
        }
        let back = home.inverse
        func at(_ n: String) -> Triple { back.point(rig[n]!.world.position) }
        var out = [ring(at("Neck") + (at("Head") - at("Neck")) * 0.15, (at("Head") - at("Neck")).unit, 0.095)]
        for (side, hand) in [("L", "Left"), ("R", "Right")] {
            let own = rig.joints.filter { $0.name.hasPrefix("cloth_sleeve_\(side)_") }
            if let last = own.compactMap({ $0.name.split(separator: "_").last.flatMap { Int($0) } }).max() {
                func ring(_ r: Int) -> [Triple] { own.filter { $0.name.hasSuffix("_\(r)") }.map { back.point($0.world.position) } }
                func middle(_ r: [Triple]) -> Triple { r.reduce(Triple()) { $0 + $1 } * (1 / Double(r.count)) }
                // The cloth ends a finger beyond its last joints.
                let edge = ring(last), c = middle(edge), on = (c - middle(ring(last - 1))).unit * 0.012
                out.append(edge.map { c + on + ($0 - c) * 1.15 })
            } else {
                let way = (at(hand + "Hand") - at(hand + "ForeArm")).unit
                out.append(ring(at(hand + "Hand") - way * 0.03, way, 0.075))
            }
        }
        out.append(ClothGirthTests.pleats(rig).map { back.point($0.last!.world.position) })
        return out
    }

    func testHisTunicIsWholeInEveryMovement() throws {
        for file in ProcessInfo.processInfo.environment["CAMISA"].map({ $0.split(separator: ",").map(String.init) }) ?? ["jesus-medio", "jesus"] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
            let model = try SkinnedModel(glb: data, walk: "walk"), kinds = kinds(model), under = try covered(model, kinds)
            guard model.jointNames.contains("cloth_mantle_back_08_1") else { throw XCTSkip("his mantle is not woven in this file") }
            for clock in [0.0, -4, 4] {
                struct Worst { var inside = 0.0, through = 0.0, over = 0.0, sum = 0.0, many = 0.0, leg = 0.0, legAt = "", insideAt = "", throughAt = "", overAt = "" }
                var worst: [String: Worst] = [:], order: [String] = []
                try play(model, clock: clock) { name, k, bones, rig, home in
                    let places = model.vertices.map { v -> Triple in let p = SkinnedModel.skin(v, bones); return Triple(Double(p.x), Double(p.y), Double(p.z)) }
                    let chest = home.inverse.point(rig["Spine2"]!.world.position)
                    if worst[name] == nil { worst[name] = Worst(); order.append(name) }
                    for (d, l) in looks(model, kinds, under, places, ways: openings(rig, home), middle: chest).enumerated() {
                        func at(_ p: Triple) -> String { String(format: "momento %d, lado %d, corte %.2f %.2f %.2f", k, d, p.x, p.y, p.z) }
                        if l.inside > worst[name]!.inside { worst[name]!.inside = l.inside; worst[name]!.insideAt = at(l.insideAt) }
                        if [0, 1, 7].contains(d) { worst[name]!.sum += l.over; worst[name]!.many += 1 }
                        if l.leg > worst[name]!.leg { worst[name]!.leg = l.leg; worst[name]!.legAt = "momento \(k), lado \(d)" }
                        if l.over > worst[name]!.over { worst[name]!.over = l.over; worst[name]!.overAt = at(l.overAt) }
                        if l.through > worst[name]!.through { worst[name]!.through = l.through; worst[name]!.throughAt = at(l.throughAt) }
                    }
                }
                for n in order {
                    let w = worst[n]!
                    print("MEDIDA túnica \(file) \(n)\(clock == 0 ? "" : ", relógio \(clock)"): avesso à vista", String(format: "%.1f", w.inside), "cm² (\(w.insideAt)); pelo manto", String(format: "%.1f", w.through), "cm² (\(w.throughAt)); saia por cima", String(format: "%.1f, de costas em média %.1f", w.over, w.sum / max(1, w.many)), "cm² (\(w.overAt)); perna pela saia", String(format: "%.1f", w.leg), "cm² (\(w.legAt))")
                    XCTAssertLessThan(w.inside, 5, "\(file), \(n): one looks into the tunic")
                    XCTAssertLessThan(w.through, 5, "\(file), \(n): the tunic comes through the mantle")
                    XCTAssertLessThan(w.sum / max(1, w.many), 8, "\(file), \(n): the skirt lies over the mantle, as one sees him from behind")
                    XCTAssertLessThan(w.over, 45, "\(file), \(n): a fold of the skirt has come over the mantle")
                    // In the run a calf that kicks up comes out over the hem.
                    XCTAssertLessThan(w.leg, n == "run" ? 20 : 5, "\(file), \(n): a leg comes out through the skirt")
                }
            }
        }
    }

    /// The vaults of the game itself: he runs at the low walls of the streets from another distance for each size of him, so that he comes there on any part of his stride, and is looked at every third frame until he stands on the other side.
    /// The recorded vault above is one of them, and whether a leg came through there was chance.
    func testNoLegComesOutInTheVaultsOfTheStreets() throws {
        struct Runs: Decodable { struct Run: Decodable { let start, stick: [Double] }; let walls: [[Double]], runs: [Run] }
        let e = try JSONDecoder().decode(Runs.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/vault.json"))
        let physics = VillagePhysics(Street.village.terrain, homes: Street.village.homes, extras: Street.complete.exterior), stones = StoneWalls(e.walls.map(Obstacle.init(baked:)), in: physics)
        // PROVA=x tries another cut of the workshop, ios/PrivateAssets/x-jesus.glb and x-jesus-medio.glb.
        let cut = ProcessInfo.processInfo.environment["PROVA"].map { $0 + "-" } ?? ""
        for (file, back) in [(cut + "jesus-medio", 1.8), (cut + "jesus", 1.4)] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
            let model = try SkinnedModel(glb: data, walk: "walk"), kinds = kinds(model), under = try covered(model, kinds)
            guard model.jointNames.contains("cloth_mantle_back_08_1") else { throw XCTSkip("his mantle is not woven in this file") }
            var vaults = 0, bare = 0, sum = 0.0, worst = (leg: 0.0, at: ""), fastest = 0.0, heaves = 0.0
            var starts = Set<String>()
            for (n, r) in e.runs.enumerated() where starts.insert("\(r.start)").inserted {
                let hero = Walker(pos: Vec2(r.start[0] - sin(r.start[2]) * back, r.start[1] + cos(r.start[2]) * back), heading: r.start[2]), motion = Traversal(), dt = 1.0 / 60
                var space = TravelSpace { physics.supportAt($0, $1, feetY: $2, grounded: $3) }
                space.ceiling = { physics.ceilingAt($0, $1, feetY: $2) }
                space.riser = { physics.riserAt($0, $1, feetY: $2) }
                space.move = { physics.moveBody($0, dx: $1, dz: $2, feetY: $3, grounded: $4, other: { _, _ in false }) }
                space.vault = { stones.vault(physics, $0, $1, $2, $3, vx: $4, vz: $5, busy: { _, _ in false }) }
                motion.reset(hero.pos, floor: physics.heightAt(hero.pos.x, hero.pos.z))
                let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), manner: .upright, ground: { physics.heightAt($0, $1) }))
                var s = HeroPoseState(), began: Int?, leg = 0.0, at = ""
                var last = (hips: Triple(), rise: 0.0, feet: [Triple(), Triple()]), heave = 0.0
                for f in 0..<240 {
                    var drive = Drive(x: r.stick[0], z: r.stick[1], run: true)
                    drive.hasWeight = true
                    // He jumps as soon as a jump there is a vault.
                    var jump = drive
                    jump.jump = true
                    drive.jump = began == nil && space.vault!(hero.pos, motion.y, hero.heading, jump, motion.vx, motion.vz) != nil
                    motion.update(dt, hero, drive, space)
                    if motion.vaulting && began == nil { began = f }
                    (s.position, s.heading) = (Point3(hero.pos, y: motion.y), hero.heading)
                    s.motion = motion.pose
                    s.motion.speed = hypot(motion.vx, motion.vz)
                    body.update(dt, s)
                    body.rig.root.refresh()
                    // How hard his hips start upwards, in g, and how fast his ankles fold under them.
                    let hips = body.rig["Hips"]!.world.position, rise = (hips.y - last.hips.y) / dt, feet = ["LeftFoot", "RightFoot"].map { body.rig[$0]!.world.position - hips }
                    if let began, motion.vaulting {
                        if f - began < 12 { heave = max(heave, (rise - last.rise) / dt / 9.81) }
                        for (a, b) in zip(feet, last.feet) { fastest = max(fastest, (a - b).length / dt) }
                    }
                    last = (hips, rise, feet)
                    guard let began, (f - began) % 3 == 1 else { continue }
                    // After that he runs on, and there a calf comes out over the hem.
                    if f - began > 40 { break }
                    let home = Placement(position: Triple(s.position), turn: Rotation3(yaw: -s.heading)), bones = model.jointMatrices(of: body.rig, seenFrom: home)
                    let places = model.vertices.map { v -> Triple in let p = SkinnedModel.skin(v, bones); return Triple(Double(p.x), Double(p.y), Double(p.z)) }
                    for (d, l) in looks(model, kinds, under, places, ways: openings(body.rig, home), middle: home.inverse.point(body.rig["Spine2"]!.world.position)).enumerated() where l.leg > leg {
                        (leg, at) = (l.leg, "muro \(n), quadro \(f - began), lado \(d)")
                    }
                }
                guard began != nil else { continue }
                vaults += 1; sum += leg; heaves += heave
                if leg > 5 { bare += 1 }
                if leg > worst.leg { worst = (leg, at) }
            }
            print("MEDIDA muros \(file):", String(format: "%d saltos, perna à vista em %d, em média %.1f cm², a maior %.1f cm²", vaults, bare, sum / Double(max(1, vaults)), worst.leg), "(\(worst.at))")
            XCTAssertGreaterThan(vaults, 15)
            // With a robe that hips which stop short throw up, and that is felt around him in the last row only: 2 of 24 for either size of him, up to 27 cm².
            XCTAssertLessThan(worst.leg, 5, "\(file): a leg comes out through the skirt in a vault, \(worst.at)")
            // The cause of it: hips that left at full speed in one picture, 10 g on average, and threw the leg behind them up, with ankles at up to 11.4 m/s.
            print("MEDIDA muros \(file)", String(format: "quadril arranca com %.1f g em média, tornozelo até %.1f m/s", heaves / Double(max(1, vaults)), fastest))
            XCTAssertLessThan(heaves / Double(max(1, vaults)), 7, "\(file): he does not push off, he is lifted")
            XCTAssertLessThan(fastest, 10.2, "\(file): his legs snap up")
        }
    }
}

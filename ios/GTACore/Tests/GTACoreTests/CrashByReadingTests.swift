import CJolt
import XCTest
@testable import GTACore

/// The whole of a search takes an hour and more. In the suite each test looks at a few of its cases; `CACADA=1` in the environment of the test
/// program goes through all of them.
enum Hunt {
    static let isWhole = ProcessInfo.processInfo.environment["CACADA"] != nil
    /// Whether the case with this number is looked at when there is time for one of `every`.
    static func takes(_ n: Int, of every: Int) -> Bool { isWhole || n % every == every / 2 }
}

/// Places that could close the game, found by reading the code, and what would have to be true for it. Each of them is made true here if a player can.
final class CrashByReadingTests: XCTestCase {
    /// Written at once: a trap leaves no other trace of where it was.
    private func tell(_ s: String) { FileHandle.standardOutput.write(Data(("LENDO " + s + "\n").utf8)) }

    /// What a picture asks for, and the limits of the buffers that the renderer gives it.
    private func look(_ g: GameSimulation, _ what: String, _ most: inout [String: Int]) {
        let eye = g.camera(portrait: true, aspect: 0.46)
        XCTAssertTrue((eye.eye.x + eye.eye.y + eye.eye.z + eye.target.x + eye.target.y + eye.target.z).isFinite, what)
        XCTAssertTrue((g.hero.pos.x + g.hero.pos.z + g.motion.y).isFinite, what)
        let stage = g.stage?.picture, lamps = stage?.lamps ?? []
        func note(_ k: String, _ n: Int) { most[k] = max(most[k] ?? 0, n) }
        // Seven lamps on the piers, each stage lamp far away, each fire once more, and the two that light the faces.
        note("halos", 7 + lamps.count + lamps.filter(\.isFire).count + 2)
        note("people", stage?.people.count ?? 0)
        note("bodies", g.objects?.current.count ?? 0)
        note("boats", g.boats.poses.count)
        note("rings", g.contacts.rings.count)
        _ = (g.joints, g.folds, g.view, g.target, g.doing, g.lakeHint, g.distanceToGoal, g.goalBearing, g.calling?.present, g.cargoBoats.count)
    }

    /// Everybody has errands with closures that know their scene. The scene goes when he leaves, and they walk on.
    func testAScenesPeopleOutliveIt() throws {
        let book = try MissionPlayer.book()
        var most: [String: Int] = [:], steps = 0, n = 0
        let g = try MissionPlayer(book: book, book[0].id).g
        for e in book {
            for k in 1...e.script.passos.count {
                n += 1
                guard Hunt.takes(n, of: 40) else { continue }
                tell("\(e.id) \(k)")
                XCTAssertTrue(g.rehearse(e.id, step: k), "\(e.id) \(k)")
                look(g, "\(e.id) \(k), before its first step", &most)
                // Long enough for those who go on board, short for the others.
                let slow = Hunt.isWhole && ["mc-sobre-o-mar", "mc-tempestade", "mc-semeador"].contains(e.id)
                for f in 0..<(slow ? 420 : 75) {
                    var input = GameInput()
                    input.action = f % 12 == 5
                    input.moveY = f % 60 > 40 ? 1 : 0
                    g.update(1.0 / 30, input, now: 1)
                    if f % 25 == 0 { look(g, "\(e.id) \(k)", &most) }
                }
                g.leaveEpisode()
                g.episodes?.closeEnd()
                look(g, "\(e.id) \(k), just left", &most)
                for f in 0..<150 {
                    g.update(1.0 / 30, GameInput(), now: 1)
                    if f % 50 == 0 { look(g, "\(e.id) \(k), afterwards", &most) }
                }
                steps += 1
            }
        }
        tell("passos \(steps), o máximo: " + most.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        // `setVertexBytes` takes 4096 bytes and a halo has 48: 85 of them, and there the renderer cuts.
        XCTAssertLessThan(most["halos"] ?? 0, 86)
        XCTAssertLessThan(most["bodies"] ?? 0, 3000, "the engine has room for 4096 bodies")
    }

    /// A child throws the basket of a mission away, from anywhere near its way and in any direction. It must be possible to take it up again:
    /// the mission waits for this one, and brings another only for a broken or a drowned one.
    func testAThingThrownAwayCanBeTakenUpAgain() throws {
        let book = try MissionPlayer.book()
        var n = 0, thrown = 0, lost: [String] = [], seed: UInt64 = 7
        func one() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
        for e in book { for (k, s) in e.script.passos.enumerated() where s.tipo == .levar {
            n += 1
            guard Hunt.takes(n, of: 10) else { continue }
            let p = try MissionPlayer(book: book, e.id, step: k + 1), g = p.g, mesh = g.stage!.ground.mesh, objects = g.objects!
            p.run(1)
            guard let at = p.play.goal, let to = s.ate.flatMap({ p.play.place($0) }) ?? s.quem.flatMap({ p.play[$0]?.pos }) else { tell("\(e.id) \(s.id): sem lugar"); continue }
            let way = FootpathSearch(mesh, from: mesh.standing(near: at), to: mesh.standing(near: to)).finish().points
            func put(_ q: Vec2, _ h: Double) {
                (g.hero.pos, g.hero.heading, g.yaw) = (q, h, h)
                g.motion.reset(q, floor: g.world.floor(q.x, q.z))
            }
            /// Where he can stand, get to on foot and take this up. nil when there is no such place.
            func reach(_ i: Int, from: Vec2) -> Vec2? {
                let o = objects[i], c = Vec2(o.position.x, o.position.z)
                for r in [0.7, 1.0, 1.3, 0.4] { for a in 0..<16 {
                    let t = Double(a) * .pi / 8, q = Vec2(c.x + sin(t) * r, c.z - cos(t) * r)
                    if mesh.blocked(q.x, q.z) { continue }
                    let floor = g.world.floor(q.x, q.z)
                    guard objects.hands.prompts(Walker(pos: q, heading: heading(from: q, to: c)), feet: floor).contains(where: { $0.action == .take(i) }) else { continue }
                    if distance(q, from) < 0.5 || (FootpathSearch(mesh, from: from, to: q).finish().points.last.map { distance($0, q) < 0.3 } ?? false) { return q }
                } }
                return nil
            }
            var item = (0..<objects.count).filter { !objects[$0].isBroken }.min { distance(Vec2(objects[$0].position.x, objects[$0].position.z), at) < distance(Vec2(objects[$1].position.x, objects[$1].position.z), at) }!
            tell("\(e.id) \(s.id): \(objects[item].kind) a \(distance(Vec2(objects[item].position.x, objects[item].position.z), at)) m")
            for t in 0..<(Hunt.isWhole ? 60 : 4) {
                if p.g.episodes?.play?.step.id != s.id { XCTAssertTrue(g.rehearse(e.id, step: k + 1)); p.run(1) }
                guard let now = p.play.goal else { break }
                // Only what is near him is in the engine.
                if distance(g.hero.pos, now) > 2 { put(mesh.standing(near: now), 0); p.run(0.5) }
                item = (0..<objects.count).filter { !objects[$0].isBroken }.min { distance(Vec2(objects[$0].position.x, objects[$0].position.z), now) < distance(Vec2(objects[$1].position.x, objects[$1].position.z), now) }!
                guard let near = reach(item, from: mesh.standing(near: now)) ?? reach(item, from: g.hero.pos) else { tell("\(e.id) \(s.id): nem no lugar dele se pega, \(objects[item].position)"); XCTAssertTrue(g.rehearse(e.id, step: k + 1)); p.run(1); continue }
                put(near, heading(from: near, to: now))
                guard objects.hands.use(.take(item), g.hero, feet: g.motion.y) else { continue }
                p.run(0.6)
                let on = way.isEmpty ? near : way[Int(one() * 0.999 * Double(way.count))], side = one() * 2 * .pi, off = one() * 7
                let q = mesh.standing(near: Vec2(on.x + sin(side) * off, on.z - cos(side) * off)), h = one() * 2 * .pi
                put(q, h)
                p.run(0.2)
                g.hero.heading = h
                guard objects.hands.use(.toss, g.hero, feet: g.motion.y) else { continue }
                thrown += 1
                if ProcessInfo.processInfo.environment["LANCE"] == "\(e.id) \(t)" {
                    for f in 0..<120 {
                        let o = objects.items[item]
                        tell("quadro \(f): \(o.position.x), \(o.position.y), \(o.position.z); chão \(g.world.floor(o.position.x, o.position.z)); solto \(!o.settled), perto \(objects.current.contains { $0 === o }), corpos \(objects.world.bodies), jogo \(g.hero.pos.x), \(g.motion.y), \(g.hero.pos.z)")
                        p.run(1.0 / 30)
                    }
                } else { p.run(4) }
                // Done, or another one was brought.
                guard p.g.episodes?.play?.step.id == s.id, let lies = p.play.goal, distance(lies, Vec2(objects[item].position.x, objects[item].position.z)) < 0.1 else { continue }
                if reach(item, from: q) == nil {
                    let o = objects[item].position
                    let what = "\(e.id) \(s.id): de \(q.x), \(q.z) virado \(h) para \(o.x), \(o.y), \(o.z); chão \(g.world.floor(o.x, o.z)), lance \(t)"
                    lost.append(what)
                    tell("PERDIDO " + what)
                    // Does the game help him within half a minute?
                    p.run(60)
                    let q = objects[item].position, goal = p.play.goal ?? Vec2(.nan, .nan)
                    tell("depois de mais 60 s: passo \(p.play.step.id), a coisa em \(q.x), \(q.y), \(q.z), quebrada \(objects[item].isBroken); a marca do mapa em \(goal.x), \(goal.z), chão ali \(g.world.floor(goal.x, goal.z))")
                    // Out of the mission and in again.
                    g.leaveEpisode()
                    p.run(1)
                    XCTAssertTrue(g.playEpisode(e.id, resumes: true))
                    p.run(1)
                    if let now = p.play.goal { let it = (0..<objects.count).filter { !objects[$0].isBroken }.min { distance(Vec2(objects[$0].position.x, objects[$0].position.z), now) < distance(Vec2(objects[$1].position.x, objects[$1].position.z), now) }!; tell("de novo na missão, passo \(p.play.step.id): a coisa em \(objects[it].position), chão \(g.world.floor(now.x, now.z))") }
                    XCTAssertTrue(g.rehearse(e.id, step: k + 1))
                    p.run(1)
                }
            }
        } }
        tell("lances \(thrown), sem volta \(lost.count)")
        XCTAssertEqual(lost, [])
    }

    /// Whatever has become of the thing, the mission does not wait for it for ever: in the lake, or somewhere below the ground.
    func testAnotherOneIsBroughtForWhatIsLost() throws {
        let book = try MissionPlayer.book()
        for (id, step) in [("mc-sogra", "agua"), ("mc-leproso", "cesto")].prefix(Hunt.isWhole ? 2 : 1) {
            let e = try XCTUnwrap(book.first { $0.id == id }), k = try XCTUnwrap(e.script.passos.firstIndex { $0.id == step })
            let p = try MissionPlayer(book: book, id, step: k + 1), objects = p.g.objects!
            func nearest(_ at: Vec2) -> LooseObject {
                objects.items.filter { !$0.isBroken && $0.position.y > -5 }.min { distance(Vec2($0.position.x, $0.position.z), at) < distance(Vec2($1.position.x, $1.position.z), at) }!
            }
            p.run(1)
            let boards = p.g.world.ports[0].point(12)
            for what in ["below the ground", "in the lake", "under the boards of a pier"] {
                let o = nearest(try XCTUnwrap(p.play.goal))
                let to = what == "in the lake" ? Point3(x: -60, y: 0, z: 420) : what == "below the ground" ? Point3(x: o.position.x, y: -50, z: o.position.z) : Point3(x: boards.x, y: 0, z: boards.z)
                XCTAssertFalse(o.carried)
                o.position = to
                if let b = o.body { objects.world.teleport(b, to: to) }
                p.run(2)
                let goal = try XCTUnwrap(p.play.goal), new = nearest(goal)
                XCTAssertLessThan(distance(Vec2(new.position.x, new.position.z), goal), 0.2, "\(id), \(what)")
                XCTAssertEqual(new.position.y, p.g.world.floor(goal.x, goal.z), accuracy: 1.3, "\(id), \(what)")
            }
        }
    }

    /// The tree of the engine gives the room of its old nodes back only in a step. Where nobody touches anything there was none, and after some
    /// twenty kilometres of streets the engine had no node left and ended the game.
    func testBodiesComeAndGoWithoutAStep() throws {
        let world = SolidWorld(), box = Obstacle(x: 0, z: 0, hx: 0.2, hz: 0.2, rot: 0, bottom: 0, top: 0.4)
        var here: [cj_body] = []
        for n in 0..<60_000 {
            box.x = Double(n % 977)
            here.append(world.addBox(box, bottom: 0, top: 0.4, friction: 0.5, bounce: 0))
            if here.count > 60 { world.remove(here.removeFirst()) }
        }
        XCTAssertEqual(world.bodies, 60)
    }

    /// Things are thrown on dry land, each kind many times. What goes through the ground falls for ever, and nobody brings it back.
    /// `LANCES` says how many of each kind.
    func testThrownThingsStayAboveTheGround() throws {
        let g = try GameVillageTests.game(region: true, wide: true), objects = g.objects!
        g.update(1.0 / 30, GameInput(), now: 1)
        let many = ProcessInfo.processInfo.environment["LANCES"].flatMap(Int.init) ?? (Hunt.isWhole ? 400 : 12), start = g.hero.pos
        let isGentle = ProcessInfo.processInfo.environment["COMO"] == "pousar"
        var seed: UInt64 = 11, lost: [String] = []
        func one() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
        // These went through the ground: the engine pushed them out of it downwards.
        let known: [ObjectKind: [(Double, Double, Double)]] = [
            .pitcher: [(-58.07151978686452, 38.09420451745391, 2.657845983279261), (37.501793486624955, 67.96341397091746, 2.0341197624871583),
                       (25.277888478338717, 78.59926443770527, 5.722623380336719), (-54.57022320330143, 49.1373033285141, 4.03236851912294),
                       (-56.2812311001122, -22.915134762972592, 0.648426284711766), (-15.028470212966203, 87.02371694371104, 2.6244097675780957)],
            .bread: [(-49.772698821872474, 54.805011136829854, 2.3979943460669797)],
            .grain: [(-34.420111606270076, 37.51799622774124, 3.0176155894702976), (-67.98165697455406, 59.56965169161558, 1.1021161532301438)]]
        for kind in ObjectKind.allCases where kind.carriable && kind != .stone {
            var thrown = 0, through = 0, broke = 0, first = known[kind] ?? []
            for _ in 0..<many * 3 where thrown < many {
                let old = first.popLast(), p = old.map { Vec2($0.0, $0.1) } ?? Vec2(start.x + (one() - 0.5) * 120, start.z + (one() - 0.5) * 120), h = old?.2 ?? one() * 2 * .pi
                let y = g.world.floor(p.x, p.z), ahead = Vec2(p.x + sin(h) * 0.7, p.z - cos(h) * 0.7)
                if y < 0.6 || g.world.physics.blocked(p.x, p.z, radius: 0.9) { continue }
                guard let i = objects.bring(kind, to: ahead, y: g.world.floor(ahead.x, ahead.z), but: p) else { break }
                let hero = Walker(pos: p, heading: h)
                objects.advance(1.0 / 60, hero: p, feet: y)
                guard objects.hands.use(.take(i), hero, feet: y) else { continue }
                for _ in 0..<30 { objects.hands.follow(1.0 / 60, hero, feet: y); objects.advance(1.0 / 60, hero: p, feet: y) }
                guard objects.hands.use(isGentle ? .place : .toss, hero, feet: y) else { objects.putAway(i); continue }
                thrown += 1
                var before = objects[i].position, at = ""
                for f in 0..<240 {
                    objects.hands.follow(1.0 / 60, hero, feet: y)
                    objects.advance(1.0 / 60, hero: p, feet: y)
                    let now = objects[i].position, floor = g.world.terrain.heightAt(now.x, now.z)
                    if at.isEmpty, now.y < floor {
                        let d = objects.land.groundLattice, u = now.x / d - (now.x / d).rounded(.down), w = now.z / d - (now.z / d).rounded(.down)
                        at = "quadro \(f): de \(before.y) a \(now.y), chão \(floor), meia altura \(objects[i].half.y), na malha de \(d) m em \(u), \(w)"
                    }
                    before = now
                }
                let o = objects[i]
                if o.isBroken { broke += 1; continue }
                if o.position.y < g.world.terrain.heightAt(o.position.x, o.position.z) - 1.5 {
                    through += 1
                    lost.append("\(kind) de \(p.x), \(p.z) virado \(h): em \(o.position.x), \(o.position.y), \(o.position.z); " + at)
                }
            }
            tell("\(kind): \(thrown) lances, \(broke) quebraram, \(through) atravessaram o chão")
        }
        for l in lost.prefix(12) { tell("ATRAVESSOU " + l) }
        XCTAssertEqual(lost.count, 0)
    }

    /// A phone that is being turned has for a moment no width, and two fingers on one point no distance.
    func testAMapWithoutSize() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        let sizes = [0, -1, 1e-300, 60, 390, 2796], fingers = [0, -1, 1e-300, 1e300, .infinity, -.infinity, .nan, 390], half = g.world.terrain.meta.size
        for w in sizes { for h in sizes { for z in fingers {
            var m = MapFrame(width: w, height: h, size: half)
            m.zoom(to: z, x: w, y: h)
            m.pan(z, w)
            m.fit(g.hero.pos, Vec2(4000, -9000), [Vec2(w, h)])
            m.street(g.hero.pos)
            m.zoom(to: 3, x: z, y: z)
            for x in [0, w, 400, -400] { for y in [0, h, 900, -900] {
                _ = VillageMap.pick(m.world(x, y), g, pointsPerMetre: m.pointsPerMetre)
                _ = Geography(m.world(x, y)).text
            } }
        } } }
    }

    /// Without room in the common buffer the joints of an awning go as bytes of their own: 4096 at most, 64 a joint.
    func testTheJointsOfOneSoftThingFitIntoOneCall() throws {
        let file = try SoftBodyTests.file.get()
        for piece in file.pieces { tell("mole \(piece.name) \(piece.joints.count) juntas"); XCTAssertLessThanOrEqual(piece.joints.count, 64, piece.name) }
    }

    /// Only a damaged file has such numbers. Each of them closed the game.
    func testNumbersThatOnlyADamagedFileHas() throws {
        let book = try MissionPlayer.book(), p = try MissionPlayer(book: book, "mc-paes")
        for (id, step, fact, values) in [("mc-paes", 9, "cestos", ["-3", "9000000000000000000"]), ("mc-sepulcros", 6, "ordem", ["-3"]), ("mc-sepulcros", 6, "chao", ["1e300 9e18"]), ("mc-semeador", 6, "partes", ["-3", "900"])] {
            for v in values {
                XCTAssertTrue(p.g.rehearse(id, step: step))
                p.play.set(fact, v)
                p.play.keep()
                p.g.leaveEpisode()
                XCTAssertTrue(p.g.playEpisode(id, resumes: true))
                p.run(1)
                XCTAssertEqual(p.faults, [], "\(id) \(fact) \(v)")
            }
        }
        // Whom he healed.
        XCTAssertNil(MercyMemory("{\"v\":1,\"next\":0,\"pending\":[],\"waiting\":[],\"healed\":[],\"count\":\(Int.max),\"evening\":0}"))
        var m = try XCTUnwrap(MercyMemory("{\"v\":1,\"next\":0,\"pending\":[],\"waiting\":[],\"healed\":[],\"count\":41,\"evening\":0}"))
        m.heal(3, at: Vec2(0, 0))
        XCTAssertEqual(m.count, 42)
        // A tap on the map far beyond the land.
        for d in [1e7, 1e20, 1e300] { XCTAssertNil(VillageMap.pick(Vec2(d, -d), p.g, pointsPerMetre: 0.1), "\(d)") }
    }
}

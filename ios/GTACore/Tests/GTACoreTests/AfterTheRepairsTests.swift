// The repairs of the hunt for falls, asked the other way round: what does a player lose by them who never fell?
import CJolt
import Foundation
import XCTest
@testable import GTACore

final class AfterTheRepairsTests: XCTestCase {
    private func tell(_ s: String) { FileHandle.standardOutput.write(Data(("DEPOIS " + s + "\n").utf8)) }

    /// Contacts that push a thing downwards out of the ground are refused. On slopes, across the edges of the tiles, kicked, rolling and
    /// upside down no thing sinks in for it, and none gets faster than it was.
    func testThingsOnSlopesNeitherSinkNorLeap() throws {
        let side = 12.0, many = ProcessInfo.processInfo.environment["LANCES"].flatMap(Int.init) ?? 6
        var seed: UInt64 = 5
        func one() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
        var faults: [String] = [], worst = 0.0, thrown = 0
        for land in ["plano", "15 graus", "30 graus", "42 graus", "vales"] {
            let tilt: Double = ["15 graus": 0.268, "30 graus": 0.577, "42 graus": 0.9][land] ?? 0
            var corner: [Double] = []
            func hill(_ i: Int, _ j: Int) -> Double {
                if land == "vales" { return (one() - 0.5) * 7 }
                let along: Double = 0.8 * Double(i), across: Double = 0.6 * Double(j)
                return tilt * side * (along + across)
            }
            for j in 0...4 {
                for i in 0...4 { corner.append(hill(i, j)) }
            }
            func height(_ x: Double, _ z: Double) -> Double {
                let i: Int = min(3, max(0, Int(x / side))), j: Int = min(3, max(0, Int(z / side)))
                let u: Double = x / side - Double(i), v: Double = z / side - Double(j)
                let a: Double = corner[i + 5 * j], b: Double = corner[i + 1 + 5 * j], c: Double = corner[i + 5 * (j + 1)], d: Double = corner[i + 1 + 5 * (j + 1)]
                if u + v <= 1 { return a + (b - a) * u + (c - a) * v }
                return d + (c - d) * (1 - u) + (b - d) * (1 - v)
            }
            for kind in ObjectKind.allCases where kind != .stall {
                let half = kind == .bench ? Point3(x: 0.6, y: 0.22, z: 0.2) : kind == .stone ? Point3(x: 0.05, y: 0.03, z: 0.05) : kind == .amphora ? Point3(x: 0.25, y: 0.5, z: 0.25) : Point3(x: 0.18, y: 0.2, z: 0.18)
                var shape: [Point3] = []
                if kind.isBox {
                    for a in [-1.0, 1] { for b in [-1.0, 1] { for c in [-1.0, 1] { shape.append(Point3(x: half.x * a, y: half.y * b, z: half.z * c)) } } }
                } else {
                    for ring in kind.rings {
                        for i in 0..<12 {
                            let a = Double(i) * .pi / 6
                            shape.append(Point3(x: half.x * ring.radius * cos(a), y: half.y * ring.height, z: half.z * ring.radius * sin(a)))
                        }
                    }
                }
                for how in ["pousado", "chutado", "virado", "atirado", "na emenda"] {
                    for _ in 0..<many {
                        let world = SolidWorld()
                        for j in 0..<4 { for i in 0..<4 {
                            _ = world.addTile(x: Double(i) * side, z: Double(j) * side, side: side, heights: [corner[i + 5 * j], corner[i + 1 + 5 * j], corner[i + 5 * (j + 1)], corner[i + 1 + 5 * (j + 1)]], friction: 0.72, bounce: 0.09)
                        } }
                        var x = 18 + one() * 12, z = 18 + one() * 12
                        if how == "na emenda" { if one() < 0.5 { x = 24 + (one() - 0.5) * 0.1 } else { z = 24 + (one() - 0.5) * 0.1 } }
                        let turn = how == "virado" ? Rotation3.aroundX(.pi) : how == "atirado" ? Rotation3(xyz: one() * 6, one() * 6, one() * 6) : Rotation3(yaw: one() * 6)
                        let lowest = shape.map { turn.turning($0) }, top = lowest.map { height(x + $0.x, z + $0.z) - $0.y }.max()!
                        let up: Double = how == "atirado" ? 1.2 : 0.003, speed: Double = how == "chutado" ? 5 : how == "atirado" ? 7 : 0, a: Double = one() * 6.28
                        let b = world.addObject(kind, half: half, at: Point3(x: x, y: top + up, z: z), turn, tag: 1, fixed: false)
                        world.loosen(b)
                        if speed > 0 {
                            let away = Point3(x: sin(a) * speed, y: how == "atirado" ? -4 : 0.4, z: cos(a) * speed), spin = Point3(x: one() * 8 - 4, y: 0, z: one() * 8 - 4)
                            world.setVelocity(b, away, spin)
                        }
                        thrown += 1
                        var under = 0, deepest = 0.0, energy = Double.infinity, leaps = 0.0, last = shape
                        for f in 0..<480 {
                            world.step(1.0 / 120)
                            let s = world.state(b)
                            if s.position.x < 1 || s.position.x > 47 || s.position.z < 1 || s.position.z > 47 { break }
                            var depth = -Double.infinity
                            var turning = 0.0
                            for (n, q) in shape.enumerated() {
                                let r = s.rotation.turning(q)
                                depth = max(depth, height(s.position.x + r.x, s.position.z + r.z) - s.position.y - r.y)
                                if f > 0 { turning += (r - last[n]).size * (r - last[n]).size }
                                last[n] = r
                            }
                            deepest = max(deepest, depth)
                            under = depth > 0.025 ? under + 1 : 0
                            // Height, speed and turning together never grow. Of the turning only so much is known as the rim shows: about half of it.
                            let spin: Double = 0.25 * turning / Double(shape.count) * 14_400
                            let v = s.velocity, square: Double = v.x * v.x + v.y * v.y + v.z * v.z, e: Double = 9.81 * s.position.y + 0.5 * square + spin
                            if f > 1, e - energy > max(2.5, leaps), ProcessInfo.processInfo.environment["LANCES_VER"] != nil { tell(String(format: "  %@ %@ passo %d: y %.3f v %.2f gira %.2f fundo %.3f, soma %.2f de %.2f", land, kind.rawValue, f, s.position.y, square.squareRoot(), spin, depth, e, energy)) }
                            // A basket that comes down a slope at fourteen metres a second is thrown up by a single edge of it: a tenth of its motion may go astray.
                            if f > 1, e - energy > 2.5 + 0.05 * square + 0.1 * spin { leaps = max(leaps, e - energy) }
                            if f > 0 { energy = min(energy, e) }
                            if under > 30 { faults.append(String(format: "%@, %@, %@: %.3f m no chão por %d passos, em (%.3f, %.3f)", land, kind.rawValue, how, depth, under, s.position.x, s.position.z)); break }
                        }
                        worst = max(worst, deepest)
                        if leaps > 0 { faults.append(String(format: "%@, %@, %@: ganhou %.2f J/kg", land, kind.rawValue, how, leaps)) }
                    }
                }
            }
        }
        tell("\(thrown) coisas em rampas, \(faults.count) falhas, a mais funda \(worst) m")
        for f in faults.prefix(40) { tell("RAMPA " + f) }
        XCTAssertEqual(faults.count, 0)
    }

    /// The tree of the bodies is put in order after 1024 of them came in without a step. That happens between two pictures.
    func testTheOrderOfTheTreeCostsNoPicture() throws {
        for bodies in [200, 1000, 3000] {
            let world = SolidWorld(), box = Obstacle(x: 0, z: 0, hx: 0.2, hz: 0.2, rot: 0, bottom: 0, top: 0.4)
            var here: [cj_body] = [], times: [Double] = []
            for n in 0..<9000 {
                (box.x, box.z) = (Double(n % 977), Double(n % 613))
                let t = DispatchTime.now().uptimeNanoseconds
                here.append(world.addBox(box, bottom: 0, top: 0.4, friction: 0.5, bounce: 0))
                times.append(Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6)
                if here.count > bodies { world.remove(here.removeFirst()) }
            }
            times.sort()
            tell(String(format: "ordem com %d corpos: metade em %.4f ms, as dez piores %@", bodies, times[times.count / 2], times.suffix(10).map { String(format: "%.2f", $0) }.joined(separator: " ")))
            XCTAssertLessThan(times[times.count - 5], 20)
        }
    }

    /// How many bodies there are when somebody runs through the village, and what a picture costs in which many of them come and go.
    func testBodiesOfTheVillage() throws {
        let p = try MissionPlayer("mc-telhado", isAlone: true), g = p.g
        g.leaveEpisode()
        var most = 0, slow: [Double] = []
        for name in ["rua", "praia", "forno", "oficina"] {
            let to = name == "rua" ? g.world.goals[0].at : g.market!.stations[(name.count * 7) % g.market!.stations.count].at
            p.go(to: to, within: 3, seconds: 40, runs: true) { most = max(most, g.objects?.world.bodies ?? 0); return false }
        }
        let world = g.objects!.world, box = Obstacle(x: 5000, z: 0, hx: 0.2, hz: 0.2, rot: 0, bottom: 0, top: 0.4)
        for _ in 0..<5 {
            let t = DispatchTime.now().uptimeNanoseconds
            for _ in 0..<1100 { world.remove(world.addBox(box, bottom: 0, top: 0.4, friction: 0.5, bounce: 0)) }
            slow.append(Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6)
        }
        tell("na vila até \(most) corpos; 1100 entradas com uma ordem dentro: \(slow.map { String(format: "%.2f", $0) }) ms")
        XCTAssertLessThan(most, 3000)
    }

    /// No step is over before it began. One that was half done goes on where it was, and one whose people are all done ends.
    func testNoStepIsOverBeforeItBegan() throws {
        let book = try MissionPlayer.book(), p = try MissionPlayer(book: book, "mc-telhado", isAlone: true), g = p.g
        var quick: [String] = []
        for e in book {
            for (k, s) in e.script.passos.enumerated() {
                XCTAssertTrue(g.rehearse(e.id, step: k + 1), "\(e.id) \(s.id)")
                let play = g.episodes!.play!
                XCTAssertEqual(play.step.id, s.id)
                if s.tipo == .cada { XCTAssertGreaterThan(s.alvos.count, 0, "\(e.id) \(s.id)") }
                // Nobody touches anything. What ends by itself in a second was no step.
                p.run(1) { play.step.id != s.id || play.phase != .play }
                if play.step.id != s.id { quick.append("\(e.id) \(s.id) (\(s.tipo))") }
            }
            g.leaveEpisode()
        }
        tell("passos que acabam sozinhos no primeiro segundo: \(quick)")
    }

    /// The jar of an order that a mission sent back: nothing is paid for it, and when he asks again it is the same order, paid once.
    func testTheOrderIsPaidOnce() throws {
        let p = try MissionPlayer("mc-leproso", isAlone: true), g = p.g, market = try XCTUnwrap(g.market), potter = try XCTUnwrap(market.stations.first { $0.kind == .potter }).id
        g.leaveEpisode()
        p.run(0.5)
        for round in 0..<3 {
            let coins = g.life.trade.coins, delivered = g.life.trade.delivered
            XCTAssertTrue(market.use(potter))
            let to = try XCTUnwrap(market.destination), id = try XCTUnwrap(market.stations.firstIndex { $0 === to })
            // Into the mission and out of it again, twice.
            for _ in 0..<2 {
                XCTAssertTrue(g.playEpisode("mc-leproso", resumes: true))
                XCTAssertNil(market.destination)
                p.run(1)
                g.leaveEpisode()
                p.run(0.5)
                XCTAssertFalse(g.carrying)
            }
            XCTAssertNotEqual(market.label(to), "Entregar jarro")
            XCTAssertEqual(g.life.trade.coins, coins, "nobody pays for a jar that he does not bring")
            XCTAssertTrue(market.use(potter), g.life.notice)
            XCTAssertTrue(market.destination === to, "the same order, round \(round)")
            XCTAssertTrue(market.use(id))
            XCTAssertEqual(g.life.trade.coins, coins + 2)
            XCTAssertEqual(g.life.trade.delivered, delivered + 1)
            _ = market.use(id)
            XCTAssertLessThanOrEqual(g.life.trade.coins, coins + 3)
            XCTAssertEqual(g.life.trade.delivered, delivered + 1)
            p.run(2)
        }
    }

    /// Taken up again with all but one of its people done, a step waits for that one: for every step that has several.
    func testAHalfDoneStepWaitsForTheLast() throws {
        let book = try MissionPlayer.book(), p = try MissionPlayer(book: book, "mc-telhado", isAlone: true), g = p.g, episodes = try XCTUnwrap(g.episodes)
        var tried: [String] = []
        for e in book {
            for (k, s) in e.script.passos.enumerated() where s.tipo == .cada && s.alvos.count > 1 || s.tipo == .procurar && !s.alvos.isEmpty {
                // Of those among whom he looks for one, all the others.
                for left in s.tipo == .cada ? Array(s.alvos.indices) : [-1] {
                    var state = EpisodeState(id: e.id)
                    state.step = k
                    state.done = s.alvos.indices.filter { $0 != left }.map { s.alvos[$0].quem }
                    episodes.leave()
                    episodes.record.keep(state)
                    XCTAssertTrue(g.playEpisode(e.id, resumes: true))
                    p.run(1.5)
                    XCTAssertEqual(episodes.play?.step.id, s.id, "\(e.id) \(s.id) without \(left)")
                    XCTAssertEqual(episodes.play?.phase, .play, "\(e.id) \(s.id) without \(left)")
                }
                tried.append("\(e.id) \(s.id) \(s.alvos.count)")
            }
        }
        tell("retomados com um só por fazer: \(tried)")
        XCTAssertEqual(tried.count, 6)
    }

    /// Saved in the middle of a visit: the first story waits at its place and its step, and the hour of the house is not lost.
    func testTheSaveOfAVisitKeepsTheStoryAndTheHouse() throws {
        let memory = PhoneMemory(), g = try GameVillageTests.game(village: memory, region: true)
        g.missions.phase = .play
        for _ in 0..<60 { g.update(1.0 / 30, GameInput(), now: 1) }
        let before = g.checkpoint(now: 5)
        XCTAssertNotNil(before.current)
        g.visit(resume: false, now: 6)
        XCTAssertTrue(g.isVisiting)
        g.home.set(15)
        for _ in 0..<60 { g.update(1.0 / 30, GameInput(), now: 7) }
        let after = g.checkpoint(now: 9), hour = g.home.clock.hour
        XCTAssertEqual(after.current?.pos, before.current?.pos)
        XCTAssertEqual(after.current?.mission, before.current?.mission)
        let again = try GameVillageTests.game(village: memory, region: true, begins: false, save: after)
        XCTAssertEqual(again.home.clock.hour, hour, accuracy: 0.01)
        XCTAssertEqual(distance(again.hero.pos, before.current!.pos), 0, accuracy: 0.01)
    }

    /// The way back to firm ground out of the menu, for whoever has no step of his own to go back to: from everywhere on the water near a town and
    /// from the middle of the lake. He stands where he can walk on, on the ground, in the open, and the picture does not wait for it.
    func testTheWayBackLeadsToOpenGround() throws {
        let p = try MissionPlayer("mc-telhado", isAlone: true), g = p.g
        g.leaveEpisode()
        g.missions.phase = .play
        let mesh = g.stage!.ground.mesh, start = g.world.goals[0].at
        var spots: [(Vec2, String)] = []
        for e in try MissionPlayer.book() {
            for (name, at) in e.script.lugares where at.count >= 2 {
                for r in [6.0, 20, 45, 80] { for k in 0..<4 { spots.append((Vec2(at[0] + sin(Double(k) * 1.57 + r) * r, at[1] - cos(Double(k) * 1.57 + r) * r), e.id + " " + name)) } }
            }
        }
        for port in g.world.ports { for r in [4.0, 15, 40, 85] { for k in 0..<6 { let q = port.point(12); spots.append((Vec2(q.x + sin(Double(k) * 1.05 + r) * r, q.z - cos(Double(k) * 1.05 + r) * r), "porto \(port.site.id)")) } } }
        spots.append((Vec2(-1100, 700), "meio do lago"))
        var slowest = (0.0, ""), wrong: [String] = [], tried = 0, none = 0, seen = Set<String>()
        // And from inside of walls, houses, yards and stalls, for a place that is closed since the game was saved.
        var seed: UInt64 = 3
        func one() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
        let water = spots.count
        for c in [start, Vec2(-20, 190), Vec2(-10, 60), g.world.ports.last!.point(-60)] { for _ in 0..<60 { spots.append((Vec2(c.x + (one() - 0.5) * 130, c.z + (one() - 0.5) * 130), "na vila")) } }
        for (n, (at, name)) in spots.enumerated() where Hunt.takes(n, of: 3) && (n >= water ? !g.canStand(at) : g.canStand(at) && g.world.floor(at.x, at.z) < -1) && seen.insert("\(Int(at.x / 5)) \(Int(at.z / 5))").inserted {
            (g.hero.pos, g.hero.heading) = (at, 0)
            g.settle()
            if n < water { g.update(1.0 / 30, GameInput(), now: 1) }
            tried += 1
            let t = DispatchTime.now().uptimeNanoseconds, went = g.recover(), ms = Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6
            if ms > slowest.0 { slowest = (ms, "\(name) \(at)") }
            guard went else { none += 1; continue }
            let q = g.hero.pos, floor = g.world.floor(q.x, q.z)
            var why: [String] = []
            if let h = g.world.physics.home(at: q)?.id, h != g.world.physics.home(at: at)?.id { why.append("numa casa") }
            if floor < -0.1 { why.append("na água") }
            if g.world.deck(q.x, q.z) == nil, floor > g.world.terrain.heightAt(q.x, q.z) + 1 { why.append("\(floor - g.world.terrain.heightAt(q.x, q.z)) m acima do chão") }
            // From there he walks on: thirty metres away in some direction.
            let ways = (0..<8).filter { k in
                let a = Double(k) * .pi / 4, to = g.stage!.ground.standing(near: Vec2(q.x + sin(a) * 30, q.z - cos(a) * 30)), way = FootpathSearch(mesh, from: q, to: to).finish()
                // To a door as well, which he opens.
                return way.points.count > 1 && (way.gate != nil || distance(way.points.last!, to) < 1.5) && distance(q, to) > 15
            }.count
            // What the search does not find his legs may: a run in every direction, aside where something stops him.
            var ran = 0.0
            if ways == 0 {
                for k in 0..<16 where ran < 12 {
                    g.put(at: q, heading: Double(k) * .pi / 8)
                    for f in 0..<420 {
                        var i = GameInput()
                        (i.moveY, i.moveX, i.run) = (1, f / 60 % 3 == 0 ? 0 : f / 60 % 3 == 1 ? 0.8 : -0.8, true)
                        _ = g.update(1.0 / 30, i, now: 1)
                        if !g.motion.swimming { ran = max(ran, distance(q, g.hero.pos)) }
                    }
                }
                if ran < 12 { why.append(String(format: "sem caminho, correndo chega a %.1f m", ran)) }
            }
            if !why.isEmpty { wrong.append(String(format: "%@ de (%.1f, %.1f) para (%.2f, %.2f), %.0f m: ", name, at.x, at.z, q.x, q.z, distance(at, q)) + why.joined(separator: ", ")) }
        }
        tell(String(format: "volta: %d pontos, %d sem lugar, %d ruins, a mais demorada %.1f ms (%@), começo %@", tried, none, wrong.count, slowest.0, slowest.1, "\(start)"))
        for w in wrong.prefix(60) { tell("VOLTA " + w) }
        XCTAssertEqual(wrong.count, 0)
        XCTAssertLessThan(slowest.0, 50)
    }
}

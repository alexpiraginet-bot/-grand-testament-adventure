// Places where players of the machine stood in something solid. Nobody is put into a wall, and whoever runs into a corner comes out of it by himself.
import Foundation
import XCTest
@testable import GTACore

final class InsideTheStoneTests: XCTestCase {
    private func tell(_ s: String) { FileHandle.standardOutput.write(Data(("PEDRA " + s + "\n").utf8)) }

    /// How deep his body stands in what stops it, as the roaming players measure it. `isFirm`: only in what nobody moves, stone and wood.
    private func deep(_ g: GameSimulation, isFirm: Bool = false) -> Double {
        let p = g.hero.pos, y = g.motion.y
        return g.world.physics.solids(at: p.x, p.z).filter { (!isFirm || !$0.isLoose) && $0.top > y + bodyStep + 0.02 && $0.bottom < y + bodyHeight - 0.05 }
            .compactMap { o in contact(p.x, p.z, o, bodyRadius).map { hypot($0.x, $0.z) - (o.isLoose ? 0.45 : 0) } }.max() ?? 0
    }

    /// What he touches, for whoever looks into a finding.
    private func describe(_ g: GameSimulation, _ why: String) {
        guard ProcessInfo.processInfo.environment["PEDRA_VER"] != nil else { return }
        let p = g.hero.pos, y = g.motion.y
        tell(String(format: "  %@ em (%.3f, %.3f) y %.2f chão %.2f, rumo %.2f, empurra %@", why, p.x, p.z, y, g.world.floor(p.x, p.z), g.yaw, g.world.physics.shoves ? "sim" : "não"))
        for o in g.world.physics.solids(at: p.x, p.z) {
            guard let c = contact(p.x, p.z, o, bodyRadius + 0.05), o.top > y - 0.1, o.bottom < y + bodyHeight else { continue }
            tell(String(format: "    de %.2f a %.2f, centro (%.2f %.2f) meio (%.2f %.2f) giro %.2f, toca (%.3f %.3f)", o.bottom - y, o.top - y, o.x, o.z, o.hx, o.hz, o.rot, c.x, c.z) + (o.isLoose ? " solto" : "") + (o.isLight ? " leve" : ""))
        }
        for o in g.objects?.current ?? [] where hypot(o.position.x - p.x, o.position.z - p.z) < 1.2 { tell("    coisa \(o.kind) a \(hypot(o.position.x - p.x, o.position.z - p.z)) m, presa \(o.anchored)") }
        for w in g.people?.crowd.people ?? [] where distance(w.pos, p) < 1 { tell("    gente a \(distance(w.pos, p)) m") }
    }

    /// The middle of the great house of Gadara, and four hundred places in every town: beside the stone, never in it.
    func testNobodyIsPutIntoABuilding() throws {
        let g = try GameVillageTests.game(region: true, wide: true), ground = try XCTUnwrap(g.stage).ground
        var seed: UInt64 = 5, inside = 0, far = 0.0, wrong: [String] = []
        func one() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
        var places = [("Gadara", Vec2(9646.04, 24992.64))]
        for t in try XCTUnwrap(g.world.galilee).towns { for _ in 0..<400 { places.append((t.site.name, Vec2(t.center.x + (one() - 0.5) * 180, t.center.z + (one() - 0.5) * 180))) } }
        for (name, p) in places {
            let q = ground.standing(near: p)
            if !ground.isFree(p) { inside += 1; far = max(far, distance(p, q)) }
            if !ground.isFree(q) { wrong.append("\(name) \(p)") }
        }
        tell("\(places.count) lugares, \(inside) dentro de algo, \(wrong.count) ficaram dentro, o mais longe \(far) m \(wrong.prefix(4))")
        XCTAssertEqual(wrong, [])
    }

    /// A visit kept where a house of Gadara stands now, and the way back out of the menu from there: he is not put into the stone by the game either.
    func testNoWayOfTheGameLeadsIntoTheStone() throws {
        let inside = Vec2(9646.04, 24992.64), memory = PhoneMemory()
        let g = try GameVillageTests.game(village: memory, region: true, wide: true, begins: false)
        XCTAssertFalse(g.canStand(inside))
        g.visit(resume: false, now: 1)
        g.hero.pos = inside
        g.settle()
        XCTAssertTrue(g.keepPlace())
        let again = try GameVillageTests.game(village: memory, region: true, wide: true, begins: false)
        again.visit(resume: true, now: 2)
        XCTAssertTrue(again.canStand(again.hero.pos), "\(again.hero.pos)")
        tell("visita guardada na pedra reabre em \(again.hero.pos)")
        g.settle()
        XCTAssertTrue(g.recover())
        XCTAssertTrue(g.canStand(g.hero.pos), "\(g.hero.pos)")
        tell("o retorno do menu leva da pedra a \(g.hero.pos), \(distance(g.hero.pos, inside)) m")
        XCTAssertLessThan(distance(g.hero.pos, inside), 30)
    }

    /// Every mission, fresh and at each of its steps: he does not begin inside of something.
    func testNoMissionBeginsInAWall() throws {
        let p = try MissionPlayer("mc-telhado", region: true, isAlone: true), g = p.g
        var wrong: [String] = [], count = 0
        for e in try MissionPlayer.book() {
            for k in 0..<e.script.passos.count {
                guard g.rehearse(e.id, step: k + 1) else { continue }
                count += 1
                p.run(0.1)
                if g.ride?.isActive != true, !g.isAboveStreet, !g.motion.swimming, deep(g) > 0.05 { wrong.append("\(e.id) \(e.script.passos[k].id) \(g.hero.pos) \(deep(g))") }
            }
        }
        tell("\(count) começos de passo, \(wrong.count) numa parede \(wrong)")
        XCTAssertEqual(wrong, [])
    }

    /// The plank of a pier rises when his boat is away. Whoever stands there comes out from under it, and nobody walks in through it.
    func testNobodyIsHeldByThePlankOfAPier() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        XCTAssertGreaterThan(g.world.ports.count, 3)
        for port in g.world.ports {
            let u = port.coords(port.gate.x, port.gate.z).u
            for (du, v) in [(0.0, 0.52), (0.0, 0.62), (0.3, 0.3), (-0.35, 0.6)] {
                let from = port.point(u + du, v)
                g.put(at: from, heading: port.heading + .pi)
                var i = GameInput(), t = 0.0
                (i.moveY, i.run) = (1, true)
                while t < 4, distance(from, g.hero.pos) < 3 { _ = g.update(1.0 / 30, i, now: 1); t += 1.0 / 30 }
                if t >= 4 { describe(g, "\(port.site.id) de \(du) \(v) até \(port.coords(g.hero.pos.x, g.hero.pos.z)), comprimento \(port.length)") }
                XCTAssertLessThan(t, 4, "\(port.site.id) at \(du), \(v)")
            }
            // From the middle of the boards straight at the upright plank.
            g.put(at: port.point(u, -0.3), heading: atan2(port.right.x, -port.right.z))
            var i = GameInput()
            i.moveY = 1
            for _ in 0..<60 { _ = g.update(1.0 / 30, i, now: 1) }
            let c = port.coords(g.hero.pos.x, g.hero.pos.z)
            XCTAssertFalse(abs(c.u - u) < 0.413 && c.v > 0.83 - 0.057 - bodyRadius + 0.02, "\(port.site.id) through the plank, \(c)")
        }
    }

    /// Running into the corners where the players of the machine were found, from every side: how deep, how long, and whether he comes out.
    func testTheCornersOfTheFirstStreet() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        var wrong: [String] = []
        for c in [Vec2(-9.27, 55.63), Vec2(-19.86, 63.89), Vec2(-6.75, 101.96), Vec2(-17.50, 151.49)] {
            var runs = 0, most = 0.0, stone = 0.0, longest = 0.0, slow = 0.0, about = ""
            for k in 0..<24 {
                for r in [1.2, 2.5] {
                    let a = Double(k) * .pi / 12, from = Vec2(c.x + sin(a) * r, c.z - cos(a) * r)
                    if k % 6 == 0 { g.restart(now: 1) }
                    guard g.canStand(from) else { continue }
                    g.put(at: from, heading: heading(from: from, to: c))
                    runs += 1
                    var i = GameInput(), held = 0.0
                    (i.moveY, i.run) = (1, true)
                    for f in 0..<120 {
                        // Two seconds straight on, then he leans to one side and to the other, as a thumb does.
                        i.moveX = f < 60 ? 0 : f < 90 ? 0.4 : -0.4
                        _ = g.update(1.0 / 30, i, now: 1)
                        let d = deep(g)
                        stone = max(stone, deep(g, isFirm: true))
                        if d > most { (most, about) = (d, String(format: "de %.0f graus em (%.2f, %.2f)", a * 180 / .pi, g.hero.pos.x, g.hero.pos.z)) }
                        held = d > 0.05 ? held + 1.0 / 30 : 0
                        if held > 1, held < 1.04 { describe(g, "dentro \(d) vindo de \(Int(a * 180 / .pi)) quadro \(f)") }
                        longest = max(longest, held)
                    }
                    // Out again, back to where he came from.
                    let at = g.hero.pos
                    var t = 0.0, far: [Double] = []
                    i.moveX = 0
                    describe(g, "vindo de \(Int(a * 180 / .pi)) quer sair")
                    while t < 24, distance(at, g.hero.pos) < 1 {
                        // Another way every second and a half, after the first round with a jump.
                        i.jump = t > 12 && Int(t * 30) % 45 == 3
                        g.yaw = heading(from: at, to: from) + Double(Int(t / 1.5)) * 1.3
                        _ = g.update(1.0 / 30, i, now: 1)
                        t += 1.0 / 30
                        if Int((t + 1e-6) / 1.5) != Int((t + 1e-6 - 1.0 / 30) / 1.5) { far.append((distance(at, g.hero.pos) * 100).rounded() / 100) }
                    }
                    slow = max(slow, t)
                    if t >= 3 { describe(g, "demora \(t), por direção \(far)") }
                    if t >= 24 { wrong.append(String(format: "preso em (%.2f, %.2f) vindo de %.0f graus", at.x, at.z, a * 180 / .pi)) }
                }
            }
            XCTAssertLessThan(stone, 0.02, "in the stone at \(c)")
            tell(String(format: "canto (%.2f, %.2f): %d corridas, %.3f m dentro de algo fixo, %.3f m em coisas soltas (%@), mais tempo %.1f s, a saída mais demorada %.1f s", c.x, c.z, runs, stone, most, about, longest, slow))
        }
        for w in wrong { tell(w) }
        XCTAssertEqual(wrong, [])
    }
}

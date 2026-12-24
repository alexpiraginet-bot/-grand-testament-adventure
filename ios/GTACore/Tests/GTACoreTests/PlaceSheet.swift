// A plan of a place in letters, to choose where the people of a mission stand without building the preview.
//   LUGAR=-15,243,14 .../GTACoreTests-test-runner --testing-library xctest GTACoreTests.PlaceSheet
// LUGAR is x, z, half the side in metres and, when wanted, the size of a cell. CAMINHO=x1,z1,x2,z2 also prints the way between two
// places as the people of a scene walk it. LUGAR=lista prints every town and harbour, and LUGAR=vago,halfWidth,halfDepth,x,z[,reach] the free
// ground for something large. LUGAR=relevo,x,z,half,cell prints heights and roads. Without LUGAR nothing is printed.
import Foundation
import XCTest
@testable import GTACore

final class PlaceSheet: XCTestCase {
    func testPrint() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let what = environment["LUGAR"] else { return }
        func numbers(_ s: String?) -> [Double] { (s ?? "").split(separator: ",").compactMap { Double($0) } }
        func r(_ v: Double) -> String { String(format: "%.2f", v) }
        func say(_ s: String) { print("RASTRO " + s) }
        let g = try GameVillageTests.game(region: true), stage = try XCTUnwrap(g.stage), world = g.world
        if what == "lista" {
            for t in world.galilee?.towns ?? [] { say("\(t.site.id) \(r(t.center.x)), \(r(t.center.z)), \(t.homes.count) casas") }
            for p in world.ports { say("porto \(p.site.id) \(r(p.site.at.x)), \(r(p.site.at.z)), embarque \(r(p.gate.x)), \(r(p.gate.z))") }
            for (name, at) in [("início", world.terrain.meta.points.start), ("praia", world.terrain.meta.points.beach), ("barco", world.terrain.meta.points.barco)] { say("\(name) \(r(WorldMeta.point(at).x)), \(r(WorldMeta.point(at).z))") }
            return
        }
        if what.hasPrefix("vago,") {
            // Room for something large: half its width, half its depth, and where it should be near to.
            let a = numbers(String(what.dropFirst(5))), wish = Vec2(a[2], a[3]), reach = a.count > 4 ? a[4] : 110
            let lanes = world.routes + districtStreets + (world.galilee?.lanes ?? []).flatMap { l in zip(l.points, l.points.dropFirst()).map { Segment(ax: $0.x, az: $0.z, bx: $1.x, bz: $1.z, r: 1.5) } }
            let lots = world.physics.homes.filter { distance(Vec2($0.plan.x, $0.plan.z), wish) < reach + 30 }.map { Footprint(x: $0.plan.x, z: $0.plan.z, hx: $0.plan.w / 2 + 0.4, hz: $0.plan.d / 2 + 0.4, rot: $0.plan.rot) }
            var found: [(cost: Double, text: String)] = []
            for x in stride(from: wish.x - reach, through: wish.x + reach, by: 2) {
                for z in stride(from: wish.z - reach, through: wish.z + reach, by: 2) {
                    let near = world.physics.cells(from: Vec2(x - 14, z - 14), to: Vec2(x + 14, z + 14)).flatMap(\.solids)
                    for turn in stride(from: 0.0, to: 180, by: 10) {
                        let f = Footprint(x: x, z: z, hx: a[0], hz: a[1], rot: turn * .pi / 180)
                        if lots.contains(where: { collide(f, $0, 0.05) }) || lanes.contains(where: { pathIntersects($0, f) }) { continue }
                        if near.contains(where: { collide(f, Footprint(x: $0.x, z: $0.z, hx: $0.hx, hz: $0.hz, rot: $0.rot), 0.05) }) { continue }
                        let g = Plot(world.terrain).ground(f)
                        guard g.min > 0.3 else { continue }
                        let away = distance(Vec2(x, z), wish)
                        found.append((away + 12 * (g.max - g.min), "[\(r(x)), \(r(z))] giro \(Int(turn))° queda \(r(g.max - g.min)) a \(r(away)) m"))
                    }
                }
            }
            for f in found.sorted(by: { $0.cost < $1.cost }).prefix(30) { say(f.text) }
            return
        }
        if what.hasPrefix("relevo,") {
            // The heights around a place, and the roads that pass there.
            let a = numbers(String(what.dropFirst(7))), n = Int(a[2] / a[3]), xs = (-n...n).map { a[0] + Double($0) * a[3] }
            say("z \\ x " + xs.map { String(format: "%6.0f", $0) }.joined())
            for j in -n...n {
                let z = a[1] + Double(j) * a[3]
                say(String(format: "%6.0f", z) + xs.map { x in String(format: "%5.0f", world.floor(x, z)) + (stage.ground.isFree(Vec2(x, z)) ? " " : "#") }.joined())
            }
            for l in world.galilee?.lanes ?? [] {
                let near = l.points.filter { abs($0.x - a[0]) < a[2] && abs($0.z - a[1]) < a[2] }
                if !near.isEmpty { say("estrada " + near.enumerated().filter { $0.offset % max(1, near.count / 24) == 0 }.map { "(\(Int($0.element.x)), \(Int($0.element.z)))" }.joined(separator: " ")) }
            }
            return
        }
        let a = numbers(what)
        guard a.count >= 3 else { XCTFail("LUGAR=x,z,half"); return }
        let half = a[2], cell = a.count > 3 ? a[3] : max(0.4, half / 40), c = Vec2(a[0], a[1])
        for h in world.physics.homes where distance(Vec2(h.plan.x, h.plan.z), c) < half + 6 {
            let b = h.plan, turn = b.rot
            // The front of a house looks along its own z.
            func at(_ x: Double, _ z: Double) -> String { let p = buildingPoint(b, x, z); return "[\(r(p.x)), \(r(p.z))]" }
            func way(_ x: Double, _ z: Double) -> Int { let p = buildingPoint(b, 0, 0), q = buildingPoint(b, x, z); return Int((heading(from: p, to: q) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)) }
            say("casa \(h.id) \(h.style.rawValue) meio \(at(0, 0)) \(r(b.w))×\(r(b.d)) giro \(r(turn)) piso \(r(b.y)) porta por fora \(at(h.gate.x, h.gate.z + 0.75)) rumo para fora \(way(0, 1))°, para o lado direito de quem sai \(way(-1, 0))°")
            say("   paredes de dentro em z \(r(h.partition)); " + h.fixtures.map { "\($0.kind.rawValue) \(at($0.x, $0.z)) raio \(r($0.radius)) alto \(r($0.h))" }.joined(separator: "; "))
        }
        say("cada letra \(r(cell)) m; . livre  # parede ou coisa  ~ água; o meio é [\(r(c.x)), \(r(c.z))], o norte em cima")
        let n = Int(half / cell)
        for j in -n...n {
            var line = ""
            for i in -n...n {
                let p = Vec2(c.x + Double(i) * cell, c.z + Double(j) * cell)
                line += i == 0 && j == 0 ? "+" : world.floor(p.x, p.z) < -0.05 ? "~" : stage.ground.isFree(p) ? "." : "#"
            }
            say(line + (j % 5 == 0 ? "  z \(r(c.z + Double(j) * cell)), alto \(r(world.floor(c.x, c.z + Double(j) * cell)))" : ""))
        }
        say("x de \(r(c.x - Double(n) * cell)) a \(r(c.x + Double(n) * cell))")
        let w = numbers(environment["CAMINHO"])
        if w.count == 4 {
            let found = FootpathSearch(stage.ground.mesh, from: Vec2(w[0], w[1]), to: Vec2(w[2], w[3])).finish()
            say("caminho de \(r(zip(found.points, found.points.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) })) m: " + found.points.map { "(\(r($0.x)), \(r($0.z)))" }.joined(separator: " "))
        }
    }
}

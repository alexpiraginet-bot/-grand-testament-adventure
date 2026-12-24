// A plan of a place in letters, to choose where the people of a mission stand without building the preview.
//   LUGAR=-15,243,14 .../GTACoreTests-test-runner --testing-library xctest GTACoreTests.PlaceSheet
// LUGAR is x, z, half the side in metres and, when wanted, the size of a cell. CAMINHO=x1,z1,x2,z2 also prints the way between two
// places as the people of a scene walk it. LUGAR=lista prints every town and harbour. Without LUGAR nothing is printed.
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

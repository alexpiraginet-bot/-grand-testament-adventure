// Marcos 6:30-44 on the slope of Tabgha, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class LoavesOnTheGrassTests: XCTestCase {
    private func player(step: Int = 1, memory: PhoneMemory = PhoneMemory(), resumes: Bool = false, isAlone: Bool = true) throws -> MissionPlayer {
        try MissionPlayer("mc-paes", step: step, memory: memory, resumes: resumes, region: true, isAlone: isAlone)
    }

    func testTheWholeAfternoon() throws {
        let p = try player(isAlone: false), g = p.g
        XCTAssertTrue(p.go(to: p.place("mesa"), within: 3, seconds: 90), p.where)
        XCTAssertTrue(p.arrives("ensinar"), p.where)
        p.press("Ensinar")
        XCTAssertTrue(p.arrives("conselho"), p.where)
        XCTAssertTrue(p.arrives("ver"), p.where)
        p.run(12)
        p.press("Ouvir o que ele achou", on: p.who("discipulo-1"))
        p.press("Ouvir o que ele achou", on: p.who("discipulo-3"))
        XCTAssertTrue(p.arrives("grama"), p.where)
        try seat(p)
        XCTAssertTrue(p.arrives("ceu", seconds: 70), p.where)
        XCTAssertEqual(g.life.period, .morning, "they sit down by daylight, and the grass is green")
        for n in 1...6 { XCTAssertTrue(try XCTUnwrap(p.play.group("grupo-\(n)")).members.allSatisfy(\.posture.isLow)) }
        XCTAssertTrue(p.go(to: p.place("mesa"), within: 1.4), p.where)
        p.press("Levantar os olhos e abençoar")
        XCTAssertTrue(p.arrives("partir"), p.where)
        p.press("Partir os pães")
        XCTAssertTrue(p.arrives("repartir"), p.where)
        XCTAssertEqual(g.life.period, .sunset, "the sun goes down while they eat")
        try share(p)
        try collect(p)
        try end(p)
    }

    /// One loaf in both hands, then half of it on each palm, and nothing in them before and afterwards.
    func testHeBreaksTheLoafInHisHands() throws {
        let p = try player(step: 7), g = p.g
        guard g.body != nil else { throw XCTSkip("the private hero was not imported") }
        XCTAssertEqual(p.play.step.id, "partir")
        XCTAssertTrue(g.breadInHands.isEmpty)
        p.press("Partir os pães")
        XCTAssertTrue(p.run(3) { g.care.phase == .hold }, p.where)
        func gap() -> Double { let b = g.breadInHands; return b.count == 2 ? size(b[0].point(Float3(0, 0, 0)) - b[1].point(Float3(0, 0, 0))) : .infinity }
        XCTAssertLessThan(gap(), 0.004, "the loaf is whole")
        XCTAssertTrue(p.run(7) { g.care.progress > 0.8 }, p.where)
        XCTAssertGreaterThan(gap(), 0.09, "it is broken")
        let points = try XCTUnwrap(g.body?.points)
        for (i, half) in g.breadInHands.enumerated() {
            // The middle of the half over the knuckles, on the skin and not in the hand.
            let c = half.point(Float3(LoafMesh.radius * 0.45, 0, 0)), k = points.knuckles[i]
            XCTAssertLessThan(hypot(Double(c.x) - k.x, Double(c.z) - k.z), 0.05, "side \(i)")
            XCTAssertTrue((0.0...0.05).contains(Double(c.y) - k.y), "side \(i): \(Double(c.y) - k.y)")
        }
        XCTAssertTrue(p.run(6) { !g.care.isActive }, p.where)
        XCTAssertTrue(g.breadInHands.isEmpty)
    }
    func testTheTwoHalvesFit() {
        let m = LoafMesh()
        XCTAssertTrue(m.positions.count == m.normals.count && m.positions.count == m.colors.count)
        XCTAssertLessThan(m.indices.count / 3, 900)
        XCTAssertTrue(m.normals.allSatisfy { abs(size($0) - 1) < 0.01 })
        XCTAssertTrue(m.positions.allSatisfy { $0.x > -0.012 && $0.x < 0.1 && abs($0.z) < 0.1 && $0.y > -0.001 && $0.y < 0.031 })
        // The torn edge of one half, turned around, lies on the edge of the other.
        let edge = m.positions.filter { abs($0.x) < 0.0075 && $0.y > 0.01 }
        XCTAssertGreaterThan(edge.count, 12)
        XCTAssertLessThan(m.positions.map(\.x).min()!, -0.003)
    }

    /// Whoever runs with the bread loses it on the way, and picks it up again.
    func testBreadDoesNotLikeARun() throws {
        let p = try player(step: 8), g = p.g
        XCTAssertEqual(p.play.step.id, "repartir")
        take(p)
        p.go(to: p.place("roda-5"), within: 4, seconds: 12, runs: true)
        p.run(1)
        XCTAssertNil(g.objects?.hands.carried, p.where)
        XCTAssertTrue(try XCTUnwrap(p.play.scene.hint(p.play.step)).contains("escapou"))
        take(p)
        XCTAssertTrue(p.go(to: p.place("roda-5"), within: 2.4, seconds: 60), p.where)
        p.press("Pôr o cesto no meio deles")
        XCTAssertEqual(p.play.fact("servidos"), "5")
    }

    /// He leaves the game while two rounds still wait.
    func testItGoesOnWithTheRoundsThatWait() throws {
        let memory = PhoneMemory(), first = try player(step: 8, memory: memory)
        for n in 1...3 { first.press("Dar um cesto a ele", on: first.who("discipulo-\(n)")); first.run(2) }
        XCTAssertTrue(first.run(60) { first.play.fact("servidos")?.split(separator: ",").count == 3 }, first.play.fact("servidos") ?? "-")
        let p = try player(memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "repartir")
        XCTAssertEqual(p.play.fact("servidos"), "1,2,3")
        XCTAssertTrue(try XCTUnwrap(p.play.group("grupo-1")).members.allSatisfy(\.posture.isLow))
        try share(p)
        try collect(p)
        try end(p)
    }

    // MARK: The parts

    private func size(_ v: Float3) -> Double { Double(dot(v, v).squareRoot()) }

    private func seat(_ p: MissionPlayer) throws {
        for _ in 0..<6 where p.isAt("grama") {
            guard let goal = p.play.goal else { break }
            p.go(to: goal, within: 2.6, seconds: 25)
            if p.offers("Mostrar a grama a eles") { p.press("Mostrar a grama a eles") }
            p.run(5)
        }
    }
    /// The nearest basket in reach of his hands.
    private func take(_ p: MissionPlayer) {
        let g = p.g, o = g.objects!
        let near = (0..<o.count).filter { o[$0].kind == .bread && !o[$0].isBroken }.min { distance(ground(o[$0]), g.hero.pos) < distance(ground(o[$1]), g.hero.pos) }!
        p.go(to: ground(o[near]), within: 1, seconds: 40)
        g.hero.heading = heading(from: g.hero.pos, to: ground(o[near]))
        p.run(0.4)
        p.press("Pegar cesto de pães")
        XCTAssertTrue(p.run(3) { o.hands.ready }, p.where)
    }
    private func ground(_ o: ObjectView) -> Vec2 { Vec2(o.position.x, o.position.z) }

    private func share(_ p: MissionPlayer) throws {
        let g = p.g
        for n in 1...4 where !(p.play.fact("servidos") ?? "").contains(String(n)) { p.press("Dar um cesto a ele", on: p.who("discipulo-\(n)")); p.run(2) }
        for _ in 0..<2 {
            p.go(to: p.place("mesa"), within: 1.5, seconds: 60)
            take(p)
            let to = try XCTUnwrap(p.play.goal)
            XCTAssertTrue(p.go(to: to, within: 2.4, seconds: 70), p.where)
            p.press("Pôr o cesto no meio deles")
        }
        XCTAssertTrue(p.arrives("sobras", seconds: 60), "\(p.where) \(p.play.fact("servidos") ?? "-")")
        XCTAssertNil(g.objects?.hands.carried)
        XCTAssertTrue(p.heard.contains { $0.voice == "grupo-6#1" })
    }
    private func collect(_ p: MissionPlayer) throws {
        XCTAssertTrue(p.run(8) { p.has("Marcos 6:42") }, p.where)
        for _ in 0..<2 {
            let from = try XCTUnwrap(p.play.goal)
            XCTAssertTrue(p.go(to: from, within: 1.2, seconds: 70), p.where)
            take(p)
            let to = try XCTUnwrap(p.play.goal)
            XCTAssertTrue(p.go(to: to, within: 2.4, seconds: 70), p.where)
            p.press("Pôr na fileira")
        }
        XCTAssertTrue(p.run(120) { p.play.fact("cestos") == "12" }, "\(p.where) \(p.play.fact("cestos") ?? "-")")
    }
    private func end(_ p: MissionPlayer) throws {
        let g = p.g
        XCTAssertTrue(p.run(60) { p.isOver }, p.where)
        p.check()
        for r in ["Marcos 6:43", "Marcos 6:44"] { XCTAssertTrue(p.has(r), r) }
        p.note("mc-paes")
        // Twelve baskets stand in the grass.
        let row = p.place("fileira"), o = g.objects!
        XCTAssertEqual((0..<o.count).filter { o[$0].kind == .bread && o[$0].position.z < row.z + 0.6 && o[$0].position.z > row.z - 0.6 && abs(o[$0].position.x - row.x - 3.4) < 4.2 }.count, 12)
        g.episodes?.closeEnd()
        p.run(50)
        XCTAssertEqual((g.stage?.people ?? []).map(\.name).filter { $0.hasPrefix("mc-") }.sorted(), ["mc-paes/homem", "mc-paes/mulher"])
        XCTAssertTrue(g.episodes!.isLived("mc-paes"))
    }
}

// Free exploration of the whole region inside the whole game, with the same stick and buttons as on the phone.
import Foundation
import XCTest
@testable import GTACore

final class OpenRegionTests: XCTestCase {
    private func run(_ g: GameSimulation, _ seconds: Double, _ stick: Vec2 = Vec2(0, 0), action: Bool = false, until: () -> Bool = { false }) {
        for i in 0..<max(1, Int(seconds * 60)) {
            if until() { return }
            var input = GameInput()
            (input.moveX, input.moveY) = (stick.x, stick.z)
            input.action = action && i == 0
            g.update(1.0 / 60, input, now: 1)
            _ = g.camera(portrait: true)
        }
    }
    private func put(_ g: GameSimulation, _ p: Vec2, facing q: Vec2? = nil) {
        g.hero.pos = p
        if let q { g.hero.heading = heading(from: p, to: q) }
        g.yaw = g.hero.heading
        g.settle()
        run(g, 0.05)
    }
    private func press(_ g: GameSimulation, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<12 where g.target?.label != label { g.switchTarget(); run(g, 1.0 / 60) }
        XCTAssertEqual(g.target?.label, label, file: file, line: line)
        run(g, 1.0 / 60, action: true)
    }
    /// Walks to the mark by itself, four times as fast where it may.
    private func travel(_ g: GameSimulation, file: StaticString = #filePath, line: UInt = #line) {
        run(g, 20) { g.canFollow }
        guard let pin = g.pin, g.followPath() else { XCTFail("no way to \(g.pin?.label ?? "nothing") from \(g.hero.pos), \(g.walkBlock ?? "free")", file: file, line: line); return }
        g.togglePace()
        let length = g.pathLength ?? 0
        var fastest = 0.0, last = g.hero.pos, seconds = 0.0
        run(g, 1500) {
            fastest = max(fastest, distance(g.hero.pos, last) * 60)
            (last, seconds) = (g.hero.pos, seconds + 1.0 / 60)
            return !g.cruise.isActive
        }
        XCTAssertEqual(g.cruise.status, .arrived, "\(pin.label) at \(g.hero.pos): \(g.life.notice)", file: file, line: line)
        XCTAssertLessThan(distance(g.hero.pos, pin.at), 1, pin.label, file: file, line: line)
        print("RASTRO caminho: \(pin.label), \(Int(length)) m em \(Int(seconds)) s, até \(String(format: "%.1f", fastest)) m/s")
    }

    func testAVisitLeavesTheMissionAsItWas() throws {
        let store = MemoryStore(), g = try GameVillageTests.game(village: store, region: true, begins: false)
        XCTAssertFalse(g.canResumeVisit)
        let before = g.checkpoint(now: 5), step = g.readingStep
        g.visit(resume: false, now: 6)
        run(g, 0.2)
        let first = try XCTUnwrap(g.market?.stations.first)
        XCTAssertTrue(g.isVisiting && g.isFree && g.isKept)
        XCTAssertLessThan(distance(g.hero.pos, Vec2(first.approach.x, first.approach.z)), 3.2)
        XCTAssertNil(g.errand)
        XCTAssertEqual(g.view?.objective, "Explore a Galileia")
        let after = g.checkpoint(now: 9)
        XCTAssertEqual(after.current?.pos, before.current?.pos)
        XCTAssertEqual(after.playSeconds, before.playSeconds)
        XCTAssertEqual(g.readingStep, step)
        // The next start goes on where he stood, with his mark.
        let stop = Vec2(-13.39, 43.23), mark = g.regionMarks.first { $0.pin.label == "Praça de Magdala" }
        g.pin = try XCTUnwrap(mark).pin
        g.hero.pos = stop
        g.settle()
        XCTAssertTrue(g.keepPlace())
        let h = try GameVillageTests.game(village: store, region: true, begins: false)
        XCTAssertTrue(h.canResumeVisit)
        h.visit(resume: true, now: 10)
        near(h.hero.pos, stop, 0.01)
        XCTAssertEqual(h.pin, g.pin)
    }

    func testTheStickTakesOverTheWalk() throws {
        let g = try GameVillageTests.game(region: true, begins: false)
        g.visit(resume: false, now: 1)
        g.pin = g.regionMarks.first { $0.pin.label == "Praça de Magdala" }?.pin
        run(g, 20) { g.canFollow }
        XCTAssertGreaterThan(g.pathLength ?? 0, 1000)
        XCTAssertTrue(g.followPath())
        XCTAssertEqual(g.life.notice, "Toque em 4× para acelerar. Mova o analógico para parar.")
        let from = g.hero.pos
        run(g, 4)
        XCTAssertGreaterThan(distance(from, g.hero.pos), 8)
        XCTAssertNotNil(g.compass)
        run(g, 0.1, Vec2(0, 1))
        XCTAssertFalse(g.cruise.isActive)
        XCTAssertEqual(g.life.notice, "Caminhada manual. O destino continua no mapa.")
        XCTAssertNotNil(g.pin)
    }

    /// The first errand of a round, from counter to counter, only with the buttons.
    func testAnErrandBetweenTowns() throws {
        let store = MemoryStore(), g = try GameVillageTests.game(village: store, region: true, begins: false)
        g.visit(resume: false, now: 1)
        XCTAssertTrue(g.startErrands())
        for _ in 0..<4 {
            let task = try XCTUnwrap(g.errand)
            XCTAssertEqual(g.view?.activity, "Rota · etapa \(task.leg) de \(task.total)")
            if distance(task.pin.at, g.hero.pos) > 2 { travel(g) }
            run(g, 0.2)
            let label = try XCTUnwrap(g.region?.journey?.offer(g.hero.pos)?.target.label, "\(task.objective) at \(g.hero.pos)")
            press(g, label)
            print("RASTRO encomenda: \(task.objective) → \(label): \(g.life.notice)")
            XCTAssertNotEqual(g.errand, task)
            XCTAssertEqual(g.pin, g.errand?.pin)
            run(g, 1)
        }
        // Another start of the game knows the errand and the place.
        let h = try GameVillageTests.game(village: store, region: true, begins: false)
        h.visit(resume: true, now: 2)
        XCTAssertEqual(h.errand, g.errand)
        XCTAssertLessThan(distance(h.hero.pos, g.hero.pos), 1)
        XCTAssertTrue(h.pauseErrands())
        XCTAssertNil(h.errand)
    }

    func testAPierOfTheRegion() throws {
        let g = try GameVillageTests.game(region: true, begins: false)
        g.visit(resume: false, now: 1)
        let quay = try XCTUnwrap(g.region?.yards?.quays.first)
        put(g, quay.anchor)
        for _ in 0..<40 where g.hoists.isEmpty { put(g, Vec2(quay.anchor.x + Double.random(in: -1.5...1.5), quay.anchor.z + Double.random(in: -1.5...1.5))) }
        let hoist = try XCTUnwrap(g.hoists.first)
        g.hero.heading = heading(from: g.hero.pos, to: Vec2(hoist.at.x, hoist.at.z))
        g.yaw = g.hero.heading
        run(g, 0.05)
        press(g, hoist.label)
        run(g, 3)
        XCTAssertTrue(quay.windlass.isRaised)
        // The boards carry him over the water.
        let port = quay.port
        put(g, port.site.at)
        XCTAssertNotNil(g.world.deck(g.hero.pos.x, g.hero.pos.z))
        XCTAssertGreaterThan(g.motion.y, g.world.terrain.heightAt(g.hero.pos))
        XCTAssertTrue(g.motion.standing && !g.motion.wet)
        XCTAssertEqual(g.cargoBoats.first?.boat.port.site.id, port.site.id)
    }

    func testBackToFirmGround() throws {
        let g = try GameVillageTests.game(region: true, begins: false)
        g.visit(resume: false, now: 1)
        let start = g.hero.pos
        run(g, 2, Vec2(0, 1))
        let firm = g.hero.pos
        let deep = try XCTUnwrap(stride(from: 60.0, to: 400, by: 2).map { Vec2(-60, $0) }.first { g.world.floor($0.x, $0.z) < -2 })
        g.hero.pos = deep
        g.motion.reset(deep, floor: g.world.floor(deep.x, deep.z))
        run(g, 1)
        XCTAssertGreaterThan(g.motion.depth, 0.5)
        XCTAssertTrue(g.recover())
        XCTAssertEqual(g.life.notice, "Você voltou a um ponto seguro. A jornada continua.")
        XCTAssertLessThan(min(distance(g.hero.pos, firm), distance(g.hero.pos, start)), 12)
        XCTAssertTrue(g.motion.standing && !g.motion.wet)
    }

    /// How long a frame of the whole region takes the processor, for comparison between versions only.
    func testTheRegionKeepsUp() throws {
        let g = try GameVillageTests.game(region: true, begins: false)
        g.visit(resume: false, now: 1)
        g.pin = g.regionMarks.first { $0.pin.label == "Praça de Magdala" }?.pin
        run(g, 20) { g.canFollow }
        XCTAssertTrue(g.followPath())
        var worst = 0.0
        let start = Date()
        for _ in 0..<1200 {
            let t = Date()
            run(g, 1.0 / 60)
            worst = max(worst, Date().timeIntervalSince(t))
        }
        print("RASTRO quadro da região: média \(String(format: "%.2f", Date().timeIntervalSince(start) / 1.2)) ms, pior \(String(format: "%.1f", worst * 1000)) ms (sem otimização, neste PC)")
    }
}

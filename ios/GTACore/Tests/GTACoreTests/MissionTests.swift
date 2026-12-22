// Port of test/missions.test.ts and test/journey.test.ts.
import XCTest
@testable import GTACore

private let goals: [Goal] = [
    .reach(at: Vec2(0, 100), radius: 18, below: 0.6),
    .call(at: Vec2(-100, 120), radius: 7, npcs: ["simao", "andre"]),
    .call(at: Vec2(-200, 150), radius: 13, npcs: ["tiago", "joao"]),
]

final class MissionTests: XCTestCase {
    let ep = Shared.episode
    func run(_ s: inout MissionState, _ x: Double, _ z: Double, _ h: Double, action: Bool = false, dt: Double = 0.1) -> [MissionEvent] {
        s.step(ep, goals, pos: Vec2(x, z), groundHeight: h, action: action, dt: dt)
    }

    func testWholeEpisodeInOrder() throws {
        var s = MissionState()
        XCTAssertEqual(run(&s, 0, 0, 10), [])
        XCTAssertEqual(s.start(), [.missionStart(0)])
        XCTAssertEqual(run(&s, 0, 0, 10), [])
        XCTAssertEqual(run(&s, 30, 60, 0.4), [.missionDone(0), .missionStart(1)])
        XCTAssertEqual(s.filled, 0)

        XCTAssertEqual(run(&s, -80, 120, 0.3, action: true), [])
        XCTAssertFalse(s.promptVisible)
        _ = run(&s, -98, 121, 0.3)
        XCTAssertTrue(s.promptVisible)
        let fala = try XCTUnwrap(ep.missoes[1].fala)
        XCTAssertEqual(run(&s, -98, 121, 0.3, action: true), [.line(fala), .follow(["simao", "andre"])])
        XCTAssertEqual(s.line?.texto, "Vinde após mim, e farei serdes pescadores de gente.")
        var tick: [MissionEvent] = [], t = 0.0
        while t < readingTime(fala.texto) + 0.2 && tick.isEmpty { tick = run(&s, -98, 121, 0.3); t += 0.1 }
        XCTAssertEqual(tick, [.missionDone(1), .missionStart(2)])
        XCTAssertEqual(s.filled, 2)
        XCTAssertNil(s.line)

        _ = run(&s, -195, 152, 0.2)
        let last = try XCTUnwrap(ep.missoes[2].fala)
        XCTAssertEqual(run(&s, -195, 152, 0.2, action: true), [.line(last), .follow(["tiago", "joao"])])
        XCTAssertTrue(last.texto.contains("Zebedeu"))
        var end: [MissionEvent] = []
        for _ in 0..<300 where end.isEmpty { end = run(&s, -195, 152, 0.2) }
        XCTAssertEqual(end, [.missionDone(2), .episodeDone])
        XCTAssertEqual(s.phase, .done)
        XCTAssertEqual(s.filled, 4)
        XCTAssertEqual(s.followers, ["simao", "andre", "tiago", "joao"])
        XCTAssertEqual(s.completedAt.count, 3)
        XCTAssertEqual(run(&s, 0, 0, 10, action: true), [])
    }

    func testActionDuringALineNeitherSkipsNorRepeats() {
        var s = MissionState()
        _ = s.start()
        _ = run(&s, 0, 100, 0.2)
        _ = run(&s, -100, 120, 0.3)
        _ = run(&s, -100, 120, 0.3, action: true)
        XCTAssertEqual(s.phase, .line)
        XCTAssertEqual(run(&s, -100, 120, 0.3, action: true), [])
        XCTAssertEqual(s.followers, ["simao", "andre"])
    }

    func testResumedEpisode() {
        let first = MissionState(restoring: ep, goals: goals, missionsDone: 0)
        XCTAssert(first.mission == 0 && first.filled == 0 && first.followers.isEmpty)
        var s = MissionState(restoring: ep, goals: goals, missionsDone: 2)
        XCTAssert(s.phase == .play && s.mission == 2 && s.filled == 2 && s.completedAt.count == 2)
        XCTAssertEqual(s.followers, ["simao", "andre"])
        _ = run(&s, -200, 150, 0.2)
        _ = run(&s, -200, 150, 0.2, action: true)
        for _ in 0..<300 where s.phase != .done { _ = run(&s, -200, 150, 0.2) }
        XCTAssertEqual(s.phase, .done)
        XCTAssertEqual(s.filled, 4)
        XCTAssertEqual(s.followers, ["simao", "andre", "tiago", "joao"])
    }
}

final class JourneyTests: XCTestCase {
    private func state(_ phase: Phase = .play, mission: Int = 1, prompt: Bool = false) -> MissionState {
        var s = MissionState()
        s.phase = phase
        s.mission = mission
        s.promptVisible = prompt
        return s
    }

    func testGuidanceFollowsTheEpisode() throws {
        let ep = Shared.episode, goals = episodeGoals(Shared.meta)
        var s = MissionState()
        XCTAssertEqual(Journey.hint(s, distance: nil), "")
        _ = s.start()
        XCTAssertTrue(Journey.hint(s, distance: 300).contains("trilha"))
        func reach(_ i: Int, action: Bool = false, dt: Double = 0.1) {
            _ = s.step(ep, goals, pos: goals[i].at, groundHeight: 0.2, action: action, dt: dt)
        }
        reach(0)
        XCTAssertEqual(s.mission, 1)
        XCTAssertTrue(Journey.hint(s, distance: s.distanceToGoal(goals, goals[0].at)).contains("Simão e André"))
        reach(1)
        XCTAssertTrue(s.promptVisible)
        XCTAssertTrue(Journey.hint(s, distance: 0).contains("Toque em Chamar"))
        reach(1, action: true)
        XCTAssertEqual(s.phase, .line)
        XCTAssertEqual(Journey.hint(s, distance: 0), "")
        XCTAssertEqual(s.line, ep.missoes[1].fala)
        reach(1, dt: readingTime(try XCTUnwrap(s.line).texto) + 0.1)
        XCTAssertEqual(s.mission, 2)
        XCTAssertTrue(Journey.hint(s, distance: 200).contains("barco de Tiago e João"))
        reach(2)
        XCTAssertTrue(Journey.hint(s, distance: 0).contains("margem"))
        reach(2, action: true)
        reach(2, dt: readingTime(try XCTUnwrap(s.line).texto) + 0.1)
        XCTAssertEqual(s.phase, .done)
        XCTAssertEqual(Journey.hint(s, distance: nil), "")
    }

    func testDistanceAloneNeverAdvertisesAnAction() {
        XCTAssertFalse(Journey.hint(state(), distance: 0).contains("Toque"))
        XCTAssertFalse(Journey.hint(state(), distance: .nan).contains("Toque"))
        XCTAssertEqual(Journey.hint(state(mission: 99), distance: 10), "")
        XCTAssertEqual(Journey.narrative(99), "")
        for i in Shared.episode.missoes.indices {
            XCTAssertFalse(Journey.narrative(i).isEmpty)
            XCTAssertFalse(Shared.episode.versiculos.values.contains(Journey.narrative(i)))
        }
    }

    func testUnrenderedEncountersAreLabelled() {
        let notice = Journey.developmentNotice
        XCTAssertEqual(Journey.sceneNotice(state(), distance: 200), "")
        XCTAssertEqual(Journey.sceneNotice(state(), distance: 20), notice)
        XCTAssertEqual(Journey.sceneNotice(state(), distance: 20, castComplete: true), "")
        XCTAssertEqual(Journey.sceneNotice(state(.line), distance: 0, castComplete: true), "")
        XCTAssertEqual(Journey.sceneNotice(state(mission: 2), distance: 2), notice)
        XCTAssertEqual(Journey.sceneNotice(state(.line), distance: 200), notice)
        XCTAssertEqual(Journey.sceneNotice(state(prompt: true), distance: nil), notice)
        XCTAssertEqual(Journey.sceneNotice(state(mission: 0), distance: 0), "")
        XCTAssertEqual(Journey.sceneNotice(state(.done), distance: 0), "")
        XCTAssertEqual(Journey.sceneNotice(state(.intro), distance: 0), "")
        XCTAssertTrue(Journey.hint(state(), distance: 20).contains("ponto marcado"))
        XCTAssertEqual(Journey.sceneNotice(state(), distance: .nan), "")
    }

    func testRouteStartsOnTheActivePathAndStopsAtTheGoal() {
        let routes = [Segment(ax: 0, az: 0, bx: 0, bz: 20, r: 1), Segment(ax: 0, az: 20, bx: 20, bz: 20, r: 1),
                      Segment(ax: 20, az: 20, bx: 20, bz: 0, r: 1), Segment(ax: 20, az: 0, bx: 40, bz: 0, r: 1)]
        XCTAssertEqual(Journey.route(routes, player: Vec2(1, 7), goal: Vec2(20, 0)), [Vec2(0, 7), Vec2(0, 20), Vec2(20, 20), Vec2(20, 0)])
        XCTAssertEqual(Journey.route(routes, player: Vec2(30, 0), goal: Vec2(20, 0)), [Vec2(20, 0)])
        XCTAssertEqual(Journey.route(routes, player: Vec2(0, 0), goal: Vec2(200, 200)), [])
    }

    func testRealRouteWalksAroundTheInlet() {
        let t = Shared.terrain, p = Shared.meta.points
        let start = WorldMeta.point(p.start), beach = WorldMeta.point(p.beach), simao = WorldMeta.point(p.simao)
        let village = Journey.route(Shared.routes, player: start, goal: beach)
        XCTAssertGreaterThan(village.count, 2)
        XCTAssertEqual(village.last, beach)
        let coast = Journey.route(Shared.routes, player: beach, goal: simao)
        XCTAssertGreaterThan(coast.count, 2)
        XCTAssertEqual(coast.last, simao)
        for i in 1..<coast.count {
            for k in 0...100 {
                let u = Double(k) / 100, a = coast[i - 1], b = coast[i]
                XCTAssertGreaterThan(t.heightAt(mix(a.x, b.x, u), mix(a.z, b.z, u)), -0.55)
            }
        }
        XCTAssertLessThan(t.heightAt((beach.x + simao.x) / 2, (beach.z + simao.z) / 2), -0.55)
    }
}

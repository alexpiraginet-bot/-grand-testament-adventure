import XCTest
@testable import GTACore

/// A saved game is drawn before it takes its first step. On 27/12/2026 whoever closed the app at the first pier could never open it again.
final class FirstFrameTests: XCTestCase {
    /// Everything that `GameModel.frame` and the renderer ask of the engine for one picture.
    private func look(_ g: GameSimulation, _ what: String) {
        let boats = g.boats
        XCTAssertEqual(boats.poses.count, Fleet.plans.count, what)
        XCTAssertTrue(boats.poses.allSatisfy { [$0.x, $0.y, $0.z, $0.yaw, $0.pitch, $0.roll].allSatisfy(\.isFinite) }, what)
        XCTAssertTrue(boats.ropes.allSatisfy { [$0.ax, $0.ay, $0.az, $0.bx, $0.by, $0.bz].allSatisfy(\.isFinite) }, what)
        let eye = g.camera(portrait: true, aspect: 0.46)
        XCTAssertTrue([eye.eye.x, eye.eye.y, eye.eye.z, eye.target.x, eye.target.y, eye.target.z].allSatisfy(\.isFinite), what)
        _ = (g.contacts.rings, g.light.under(g.climate.air), g.world.physics.shelter(at: g.hero.pos), g.world.physics.isRoofed(g.hero.pos, feet: g.motion.y), g.joints, g.folds)
        _ = (g.animals?.figures.pictures, g.calling?.present, g.stage?.picture, g.cargoBoats.count, g.care.glowAt, g.senses.haze, g.cloud, g.draw.rig, g.body?.millLever, g.people?.drawn.count)
        _ = (g.ride?.sail(g.hero, time: g.time, mobile: true), g.calling?.picture(eye: Vec2(eye.eye.x, eye.eye.z), fine: true, net: nil), g.shownEye, g.view, g.target, g.doing, g.lakeHint)
        _ = (g.distanceToGoal, g.goalBearing)
    }

    private func saved(_ mission: Int, at p: Vec2, _ heading: Double = 2.4) -> Save {
        var s = Save(now: 0, id: "teste")
        s.current = SavedPlace(episode: "mc-pescadores", mission: mission, pos: p, heading: heading)
        if mission > 0 { s.episodes["mc-pescadores"] = EpisodeProgress(missionsDone: mission) }
        return s
    }

    /// Where the first objective is reached, on both piers, at every goal of the first story, in each town and at each harbour.
    func testASavedGameIsSeenBeforeItsFirstStep() throws {
        let known = try GameVillageTests.game(region: true, wide: true, begins: false), start = known.hero.pos
        var places = [("o primeiro objetivo", Vec2(32.90252898645342, 320.0117204021389)), ("a 69 m do cais", Vec2(7, 285)), ("a 84 m do cais", Vec2(7, 270))]
        places += known.world.goals.enumerated().map { ("objetivo \($0.offset + 1)", $0.element.at) }
        places += known.world.ports.prefix(4).enumerated().map { ("porto \($0.offset + 1)", $0.element.point(0)) }
        places += GalileeSite.everywhere.prefix(4).map { ($0.name, $0.square) }
        var stood = 0
        for (i, place) in places.enumerated() {
            // Near enough to what is meant, where he can stand.
            let at = known.stage?.ground.standing(near: place.1) ?? place.1, mission = i % 2 + 1
            let g = try GameVillageTests.game(region: true, wide: true, begins: false, save: saved(mission, at: at))
            look(g, place.0)
            if distance(g.hero.pos, start) > 1 || distance(at, start) < 1 { stood += 1 }
            // Behind the first page the village lives and the mission waits.
            let before = (g.missions.phase, g.missions.mission, g.hero.pos)
            g.isWaiting = true
            for k in 0..<30 {
                XCTAssertTrue(g.update(1.0 / 60, GameInput(), now: Double(k)).isEmpty, place.0)
                if k == 0 { look(g, place.0 + ", um passo depois") }
            }
            XCTAssertEqual(g.missions.phase, before.0, place.0)
            XCTAssertEqual(g.missions.mission, before.1, place.0)
            XCTAssertLessThan(distance(g.hero.pos, before.2), 0.3, place.0)
            XCTAssertGreaterThan(g.people?.drawn.count ?? 0, i < 3 ? 0 : -1, place.0)
            g.isWaiting = false
            g.update(1.0 / 60, GameInput(), now: 1)
            look(g, place.0 + ", já no jogo")
        }
        print("PRIMEIRO QUADRO \(places.count) lugares, em \(stood) ele ficou onde foi salvo")
        XCTAssertGreaterThan(stood, places.count * 2 / 3)
    }

    /// Without the wide land and without its people, as the smaller tests open it.
    func testANewGameIsSeenBeforeItsFirstStep() throws {
        look(try GameVillageTests.game(begins: false), "jogo novo")
        look(try GameVillageTests.game(region: true), "jogo novo, já começado")
    }
}

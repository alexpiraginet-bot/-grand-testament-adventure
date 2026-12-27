import XCTest
@testable import GTACore

/// The first picture of the game: out of the clouds, over the roofs and to his shoulder.
final class SkyArrivalTests: XCTestCase {
    private var ahead: GameInput { var i = GameInput(); i.moveY = 1; i.run = true; return i }

    private func descent(_ aspect: Double, hurry: Double? = nil) throws -> (game: GameSimulation, eyes: [CameraPose]) {
        let game = try GameVillageTests.game(begins: false)
        game.begin()
        game.comeDown()
        var eyes: [CameraPose] = [], t = 0.0
        while game.isArriving, t < 20 {
            if let hurry, t >= hurry { game.hurryArrival() }
            _ = game.update(1 / 60, ahead, now: t)
            eyes.append(game.camera(portrait: aspect < 1, aspect: aspect))
            t += 1 / 60
        }
        return (game, eyes)
    }

    func testItComesDownInOneSmoothWay() throws {
        for aspect in [0.46, 2.16] {
            let (game, eyes) = try descent(aspect)
            XCTAssertEqual(Double(eyes.count) / 60, SkyArrival.seconds, accuracy: 0.1)
            let hero = Point3(x: game.hero.pos.x, y: game.motion.y + 1.4, z: game.hero.pos.z)
            let far = eyes.map { ($0.eye - hero).size }
            XCTAssertGreaterThan(far[0], 320)
            XCTAssertLessThan(far.last!, 8)
            var steepest = 0.0, turning = 0.0
            for i in 1..<eyes.count {
                XCTAssertLessThan(far[i], far[i - 1] + 0.05, "\(i)")
                // Seen from the eye, no frame jumps: the way of one frame against the distance that is left.
                steepest = max(steepest, (eyes[i].eye - eyes[i - 1].eye).size / far[i - 1])
                let a = eyes[i - 1].target - eyes[i - 1].eye, b = eyes[i].target - eyes[i].eye
                turning = max(turning, acos(min(1, (a.x * b.x + a.y * b.y + a.z * b.z) / (a.size * b.size))) * 180 / .pi)
            }
            print("DESCIDA \(aspect): passo \(steepest), giro \(turning) graus por quadro, perto \(far.last!)")
            XCTAssertLessThan(steepest, 0.03)
            XCTAssertLessThan(turning, 1.1)
            // The next picture is his own, with no jump.
            _ = game.update(1 / 60, GameInput(), now: 30)
            let own = game.camera(portrait: aspect < 1, aspect: aspect)
            XCTAssertLessThan((own.eye - eyes.last!.eye).size, 0.03)
            XCTAssertEqual(own.fov, eyes.last!.fov, accuracy: 0.05)
        }
    }

    func testTheEyeGoesThroughNothing() throws {
        for aspect in [0.46, 2.16] {
            let (game, eyes) = try descent(aspect)
            let world = game.world.physics
            for (i, p) in eyes.enumerated() {
                XCTAssertGreaterThan(p.eye.y, game.world.terrain.heightAt(Vec2(p.eye.x, p.eye.z)) + 0.8, "\(i)")
                guard i > 0 else { continue }
                XCTAssertGreaterThanOrEqual(world.cameraRay(eyes[i - 1].eye, p.eye, radius: 0.15), 0.999, "quadro \(i) em \(p.eye)")
            }
        }
    }

    func testHeWaitsAndThePlayerMayHurry() throws {
        let (game, eyes) = try descent(0.46, hurry: 1)
        XCTAssertLessThan(Double(eyes.count) / 60, 2.5)
        let start = try GameVillageTests.game(begins: false)
        XCTAssertLessThan(distance(start.hero.pos, game.hero.pos), 0.01)
        for i in 0..<30 { _ = game.update(1 / 60, ahead, now: 40 + Double(i) / 60) }
        XCTAssertGreaterThan(distance(start.hero.pos, game.hero.pos), 0.2)
    }

    /// The film ends in white, and so the game begins. The town is clear before the eye is among the roofs.
    func testItComesOutOfACloud() throws {
        let game = try GameVillageTests.game(begins: false)
        XCTAssertEqual(game.cloud, 0)
        game.comeDown()
        XCTAssertEqual(game.cloud, 1)
        var last = 1.0, t = 0.0, cleared: Double?
        while game.isArriving, t < 20 {
            _ = game.update(1 / 60, GameInput(), now: t)
            XCTAssertLessThanOrEqual(game.cloud, last)
            XCTAssertLessThan(last - game.cloud, 0.02, "it goes softly")
            if t < 0.6 { XCTAssertEqual(game.cloud, 1) }
            if cleared == nil, game.cloud == 0 { cleared = game.arrived }
            last = game.cloud
            t += 1 / 60
        }
        XCTAssertLessThan(try XCTUnwrap(cleared), 0.3)
        XCTAssertEqual(game.cloud, 0)
    }

    func testANewStartForgetsIt() throws {
        let game = try GameVillageTests.game(begins: false)
        game.comeDown()
        XCTAssertTrue(game.isArriving)
        game.restart(now: 0)
        XCTAssertFalse(game.isArriving)
        XCTAssertEqual(game.arrived, 1)
    }

    /// The film ends in bright clouds, so the town under them is not a dark one.
    func testANewStartIsByDay() throws {
        let game = try GameVillageTests.game(begins: false)
        game.home.isFixed = false
        game.home.set(22)
        for i in 0..<5 { _ = game.update(1 / 60, GameInput(), now: Double(i) / 60) }
        XCTAssertEqual(game.life.period, .night)
        game.restart(now: 1)
        XCTAssertEqual(game.life.period, .morning)
        XCTAssertEqual(game.home.clock.period, .morning)
        XCTAssertFalse(game.home.clock.isRunning)
        for i in 0..<5 { _ = game.update(1 / 60, GameInput(), now: 2 + Double(i) / 60) }
        XCTAssertEqual(game.life.period, .morning)
    }

    /// Another mission begins at its own place, and not under the rest of the flight.
    func testAnotherMissionEndsTheFlight() throws {
        let game = try GameVillageTests.game(begins: false, missions: MissionPlayer.book())
        game.comeDown()
        XCTAssertTrue(game.isArriving)
        XCTAssertTrue(game.playEpisode("mc-telhado"))
        XCTAssertFalse(game.isArriving)
    }

    /// The film tells it by the passages, word for word from the Bíblia Livre, one after the other.
    func testThePassagesOfTheFilm() throws {
        let story = try Prologue(data: Data(contentsOf: Repo.root.appendingPathComponent("ios/Dados/abertura.json")))
        XCTAssertLessThanOrEqual(story.seconds, 60)
        XCTAssertEqual(story.lines.count, 9)
        XCTAssertEqual(story.lines.map(\.reference), ["Isaías 9:2", "Lucas 2:7", "Lucas 2:52", "Marcos 1:9", "Marcos 1:10", "Marcos 1:13", "Marcos 1:14", "Marcos 1:15", "Marcos 1:16"])
        for (a, b) in zip(story.lines, story.lines.dropFirst()) { XCTAssertLessThan(a.to, b.from) }
        for line in story.lines {
            // Fifteen letters a second is what somebody reads without haste.
            XCTAssertGreaterThan((line.to - line.from) * 17, Double(line.text.count), line.text)
            XCTAssertEqual(story.line(at: (line.from + line.to) / 2), line)
        }
        XCTAssertNil(story.line(at: 0.5))
        XCTAssertLessThan(story.lines.last!.to, story.seconds)
        XCTAssertEqual(story.film.sha256.count, 64)
    }
}

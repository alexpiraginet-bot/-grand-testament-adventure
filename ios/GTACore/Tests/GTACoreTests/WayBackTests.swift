// He goes far away in the middle of a mission, on foot or over the side of a boat, and finds back into it.
import Foundation
import XCTest
@testable import GTACore

final class WayBackTests: XCTestCase {
    /// Steps that stood still for ever after he had walked to the other end of the town: the bearers found no way out of a narrow lane,
    /// and the sack that he set down between a wall and a baker held him there.
    func testHeComesBackFromTheOtherEndOfTheTown() throws {
        for (id, step) in [("mc-sogra", "maca"), ("mc-levi", "lugares")] {
            let p = try MissionPlayer(id)
            let i = try XCTUnwrap(p.play.episode.script.passos.firstIndex { $0.id == step })
            XCTAssertTrue(p.g.rehearse(id, step: i + 1))
            let q = try XCTUnwrap(try p.meet(.faraway))
            XCTAssertTrue(q.fumble(seconds: 400), "\(id)/\(step) \(q.where)")
            XCTAssertEqual(q.faults, [])
        }
    }

    /// He jumps into the lake and swims away from the boat of the mission. The panel leads him back to it, not to the empty pier, no
    /// other boat holds him, and the mission goes on.
    func testHeLeavesTheBoatOnTheLake() throws {
        for (id, step) in [("mc-semeador", "remar"), ("mc-semeador", "parabola"), ("mc-tempestade", "largo")] {
            let p = try MissionPlayer(id), g = p.g, ride = try XCTUnwrap(g.ride)
            let i = try XCTUnwrap(p.play.episode.script.passos.firstIndex { $0.id == step })
            XCTAssertTrue(g.rehearse(id, step: i + 1))
            _ = try XCTUnwrap(try p.meet(.overboard), "\(id)/\(step)")
            let far = try XCTUnwrap(ride.strayed?.at, p.where)
            XCTAssertLessThan(distance(try XCTUnwrap(p.play.goal), far), 3, step)
            XCTAssertTrue(p.play.hint.hasPrefix("O barco ficou no lago."), p.play.hint)
            if ride.others.active != nil { XCTAssertFalse(ride.targets(g.hero.pos).isEmpty, "\(step): shut up in somebody else's boat") }
            XCTAssertTrue(p.fumble(seconds: 260), "\(id)/\(step) \(p.where)")
        }
    }

    /// He left the skiff on the lake, and much later he begins a mission that sails with it.
    func testTheBoatLiesAtThePierWhenTheMissionBegins() throws {
        let p = try MissionPlayer("mc-tempestade"), g = p.g, ride = try XCTUnwrap(g.ride)
        let i = try XCTUnwrap(p.play.episode.script.passos.firstIndex { $0.id == "largo" })
        XCTAssertTrue(g.rehearse("mc-tempestade", step: i + 1))
        _ = try XCTUnwrap(try p.meet(.overboard))
        g.leaveEpisode()
        XCTAssertNotNil(ride.strayed)
        g.put(at: g.stage!.ground.standing(near: Vec2(-16, 245)), heading: 0)
        p.run(1)
        XCTAssertNotNil(ride.strayed, "in the open world it stays where he left it")
        XCTAssertTrue(g.playEpisode("mc-semeador", resumes: false))
        p.run(1)
        XCTAssertNil(ride.strayed)
        XCTAssertEqual(ride.pilot.phase, .tied)
    }
}

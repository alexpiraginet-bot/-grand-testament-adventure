// Marcos 1:29-34 from the street to the last lamp, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class HouseOfSimonTests: XCTestCase {
    func testItIsPlayedFromTheStreetToTheLastLamp() throws {
        let p = try MissionPlayer("mc-sogra"), g = p.g
        // With Simão, at his pace, to the door.
        XCTAssertEqual(p.play.step.id, "caminho")
        XCTAssertNotNil(g.calling?[.simao])
        let simao = try XCTUnwrap(p.play.performer("simao"))
        XCTAssertTrue(p.go(to: simao.pos, within: 1.9, seconds: 90) { p.play.phase == .after }, p.where)
        while p.play.step.id == "caminho", p.play.phase == .play, p.g.time < 200 { p.go(to: simao.pos, within: 1.9, seconds: 3); p.run(0.4) }
        XCTAssertTrue(p.reach("ouvir"), p.where)
        XCTAssertTrue(p.go(to: p.place("porta"), within: 1), p.where)
        XCTAssertTrue(p.reach("agua"), p.where)
        // Water from the yard to the room.
        let home = try XCTUnwrap(g.world.physics.home(at: p.place("esteira"))?.id)
        XCTAssertEqual(g.world.physics.doors[home]?.open, true)
        XCTAssertTrue(p.go(to: p.place("jarros"), within: 1.1), p.where)
        for _ in 0..<4 where g.objects?.hands.carried == nil { p.press("Pegar " + ObjectKind.pitcher.goods.name); p.run(1.5) }
        XCTAssertNotNil(g.objects?.hands.carried)
        XCTAssertTrue(p.go(to: p.place("cabeceira"), within: 0.5), p.where)
        print("RASTRO", p.where)
    }
}

import Foundation
import XCTest
@testable import GTACore

final class HearsayTests: XCTestCase {
    /// Greeting somebody who knows of a sick person stopped the program: the answer was asked for twice, and the second time there was none.
    func testANeighbourWhoKnowsSomethingCanBeGreeted() throws {
        let p = try WayPlayer(at: Vec2(-9, 184.5)), episodes = try XCTUnwrap(p.g.episodes), people = try XCTUnwrap(p.g.people)
        for kind in [Ailment.lame, .blind, .withered] { XCTAssertNotNil(p.road.bring(kind, within: 60)) }
        p.run(1)
        var news = 0
        for r in people.crowd.people.prefix(40) {
            let known = p.road.memory.waiting.filter(\.isKnown).count
            guard let text = episodes.hearsay(r) else { continue }
            news += 1
            XCTAssertFalse(text.isEmpty)
            XCTAssertLessThanOrEqual(p.road.memory.waiting.filter(\.isKnown).count, known + 1, "one greeting, one piece of news")
        }
        XCTAssertGreaterThan(news, 0, "nobody knows anything: the test shows nothing")
    }

    func testTheFirstResultIsAskedForOnce() {
        var asked: [Int] = []
        let found: Int? = [1, 2, 3, 4].firstResult { asked.append($0); return $0 == 3 && asked.count == 3 ? 30 : nil }
        XCTAssertEqual(found, 30)
        XCTAssertEqual(asked, [1, 2, 3])
        XCTAssertNil([Int]().firstResult { $0 })
    }
}

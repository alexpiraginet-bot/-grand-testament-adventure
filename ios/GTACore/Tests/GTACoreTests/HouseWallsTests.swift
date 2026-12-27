import XCTest
@testable import GTACore

/// Walls are built beside the frames: what is seen meanwhile, and what stays in memory.
final class HouseWallsTests: XCTestCase {
    private typealias Need = HouseSectors.Need
    private static let homes = try! GameVillageTests.game().world.homes

    /// He walks up and down the market street, a block takes a tenth of a second to build, and nothing that he sees falls back to its outline.
    private func walk(limit: Int, warnedAt: Double? = nil) -> (fallen: [String], most: Int, last: Int) {
        let s = HouseSectors(Self.homes, mobile: true), full = s.limit
        s.limit = limit
        var walls = HouseWalls<Need>(), making: [(ready: Double, need: Need)] = [], stood = Set<Int>(), fallen: [String] = [], most = 0, time = 0.0
        while time < 60 {
            time += 1.0 / 30
            if let at = warnedAt, time >= at, s.limit == full { s.limit = 0 }
            for m in making.filter({ $0.ready <= time }) { _ = walls.add(m.need, for: m.need) }
            making.removeAll { $0.ready <= time }
            let z = 90 + 80 * abs(time.truncatingRemainder(dividingBy: 40) - 20) / 20
            if let needs = s.update(Vec2(-3.6, z)) {
                _ = walls.want(needs, limit: s.limit)
                for n in needs where walls[n] == nil && !making.contains(where: { $0.need == n }) { making.append((time < 0.1 ? time : time + 0.1, n)) }
            }
            if time > 0.2 {
                for (i, b) in s.blocks.enumerated() {
                    guard let level = b.detail, level != .far else { stood.remove(i); continue }
                    if walls.shown(i, level) != nil { stood.insert(i) } else if stood.remove(i) != nil { fallen.append("block \(i) at \(Int(b.distance)) m after \(time) s") }
                }
            }
            most = max(most, walls.needs.count)
        }
        return (fallen, most, walls.needs.count)
    }

    func testAWallThatHeSeesNeverFallsBackToItsOutline() {
        for limit in [0, 12, 56] { XCTAssertEqual(walk(limit: limit).fallen, [], "\(limit)") }
        XCTAssertEqual(walk(limit: 56, warnedAt: 11).fallen, [])
    }

    func testShortOfMemoryItStillHoldsLess() {
        let full = walk(limit: 56), short = walk(limit: 56, warnedAt: 11)
        XCTAssertLessThanOrEqual(full.most, 56)
        XCTAssertLessThan(short.last, full.last)
    }

    func testTheOldWallStaysUntilTheNewOneIsThere() {
        var walls = HouseWalls<String>()
        let fine = Need(block: 3, detail: .fine), plain = Need(block: 3, detail: .plain), far = Need(block: 9, detail: .plain)
        _ = walls.want([plain, far], limit: 0)
        XCTAssertNil(walls.shown(3, .plain))
        XCTAssertEqual(walls.add("plain", for: plain) + walls.add("far", for: far), [])
        XCTAssertEqual(walls.want([fine], limit: 0), ["far"])
        XCTAssertEqual(walls.shown(3, .fine), "plain")
        XCTAssertEqual(walls.add("fine", for: fine), ["plain"])
        XCTAssertEqual(walls.shown(3, .fine), "fine")
        // Back again, and there is no memory for the new one.
        XCTAssertEqual(walls.want([plain], limit: 0), [])
        XCTAssertEqual(walls.add(nil, for: plain), [])
        XCTAssertEqual(walls.shown(3, .plain), "fine")
        // The same wall once more, after a roof was opened.
        XCTAssertEqual(walls.add("open", for: fine), ["fine"])
        // What came too late for him goes at once.
        XCTAssertEqual(walls.add("late", for: far), ["late"])
        XCTAssertEqual(walls.needs, [fine])
    }

    func testThoseThatHeLeftLongAgoGoFirst() {
        var walls = HouseWalls<Int>()
        for i in 0..<4 { _ = walls.want([.init(block: i, detail: .plain)], limit: 3); _ = walls.add(i, for: .init(block: i, detail: .plain)) }
        XCTAssertEqual(walls.needs.map(\.block), [1, 2, 3])
    }

    func testTheRoomComesBackAfterACalmTime() {
        var room = WallRoom(56), free: Int? = 900, asked = 0
        /// Seconds until the room is there again, or nil within ten minutes.
        func wait() -> Int? { (1...600 * 30).first { _ in room.passed(1.0 / 30) { asked += 1; return free } }.map { $0 / 30 } }
        XCTAssertNil(wait())
        XCTAssertEqual(asked, 0)
        room.warned()
        XCTAssertEqual(room.limit, 0)
        XCTAssertEqual(wait(), 30)
        XCTAssertEqual(room.limit, 56)
        // It brought the warning back: the next try waits longer, and longer still.
        room.warned()
        XCTAssertEqual(wait(), 60)
        room.warned()
        XCTAssertEqual(wait(), 120)
        // Not while there is little left, and it asks no more than once a second.
        XCTAssertNil(wait())
        room.warned()
        (free, asked) = (WallRoom.least - 1, 0)
        XCTAssertNil(wait())
        XCTAssertLessThan(asked, 601)
        // Where the system does not tell, time alone decides.
        free = nil
        XCTAssertNotNil(wait())
    }
}

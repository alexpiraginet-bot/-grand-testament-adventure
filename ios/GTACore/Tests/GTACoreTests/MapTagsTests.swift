import XCTest
@testable import GTACore

/// The names of the great map: GTACore/Game/MapTags.swift.
final class MapTagsTests: XCTestCase {
    /// The towns of the lake as the first screen of the map shows them on an iPhone, with the port of each one near it.
    func testTheTownsDoNotCoverEachOther() {
        let towns: [(String, Double, Double, Double)] = [("Corazim", 155, 130, 52), ("Betsaida", 222, 131, 56), ("Cafarnaum", 166, 166, 68), ("Genesaré", 98, 190, 62), ("Magdala", 105, 230, 54), ("Tibérias", 137, 293, 54)]
        let ports = [(202.0, 157.0), (120, 207), (109, 229), (138, 292)], tags = towns.map { MapTag($0.0, at: ($0.1, $0.2), size: ($0.3 + 16, 21)) }
        let marks = towns.map { ($0.1, $0.2) } + ports, plates = MapTag.lay(tags, marks: marks, width: 330, height: 330)
        XCTAssertEqual(plates.count, tags.count)
        for (i, a) in plates.enumerated() {
            XCTAssertGreaterThanOrEqual(a.x, 0)
            XCTAssertLessThanOrEqual(a.x + a.w, 330)
            for (j, b) in plates.enumerated() where j > i { XCTAssertEqual(a.shared(b), 0, "\(towns[i].0) over \(towns[j].0)") }
            for m in marks { XCTAssertFalse(a.x < m.0 && m.0 < a.x + a.w && a.y < m.1 && m.1 < a.y + a.h, "\(towns[i].0) hides a mark at \(m)") }
        }
    }

    func testANameAloneStaysBelowItsMark() {
        let p = MapTag.lay([MapTag("Magdala", at: (100, 100), size: (60, 20))], marks: [(100, 100)], width: 300, height: 300)[0]
        XCTAssertEqual(p, .init(x: 70, y: 109, w: 60, h: 20))
    }
}

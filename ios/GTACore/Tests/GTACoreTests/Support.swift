import Foundation
import XCTest
@testable import GTACore

enum Repo {
    /// ios/GTACore/Tests/GTACoreTests/Support.swift is five levels below the repository root.
    static let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
    static func data(_ path: String) throws -> Data { try Data(contentsOf: root.appendingPathComponent(path)) }
}

/// The real map and episode, read from the files the web game ships.
enum Shared {
    static let meta = try! JSONDecoder().decode(WorldMeta.self, from: Repo.data("public/world/cafarnaum.json"))
    static let nearFile = try! JSONDecoder().decode(HeightsFile.self, from: Repo.data("public/world/cafarnaum-heights.json"))
    static let farFile = try! JSONDecoder().decode(HeightsFile.self, from: Repo.data("public/world/far-heights.json"))
    static let terrain = try! Terrain(meta: meta, cm: decodeHeights(nearFile))
    static let episode = try! JSONDecoder().decode(EpisodeData.self, from: Repo.data("src/data/mc-pescadores.json"))
    static let routes = try! missionRoutes(terrain)
    static let lots = settlementLayout(terrain, routes)
    static let houses = lots.enumerated().map { planDwelling(terrain, $0.element, id: $0.offset) }
    static let flat = try! Terrain(meta: meta, cm: [Int16](repeating: 0, count: meta.n * meta.n))
    /// A fresh village for each test: doors are mutable.
    static func world() throws -> Cafarnaum {
        try Cafarnaum(meta: Repo.data("public/world/cafarnaum.json"), heights: Repo.data("public/world/cafarnaum-heights.json"),
                      episode: Repo.data("src/data/mc-pescadores.json"))
    }
}

func near(_ a: Double, _ b: Double, _ eps: Double = 1e-7, _ what: String = "", file: StaticString = #filePath, line: UInt = #line) {
    XCTAssert(abs(a - b) <= eps, "\(what) \(a) != \(b)", file: file, line: line)
}
func near(_ a: Vec2, _ b: Vec2, _ eps: Double = 1e-7, _ what: String = "", file: StaticString = #filePath, line: UInt = #line) {
    near(a.x, b.x, eps, what + " x", file: file, line: line)
    near(a.z, b.z, eps, what + " z", file: file, line: line)
}

final class MemoryStore: KeyValueStore {
    struct Refused: Error {}
    var items: [String: String] = [:]
    var failWrites = false
    func getItem(_ key: String) -> String? { items[key] }
    func setItem(_ key: String, _ value: String) throws { if failWrites { throw Refused() }; items[key] = value }
    func removeItem(_ key: String) { items[key] = nil }
}

/// A number or a word of a fixture.
enum Cell: Decodable {
    case number(Double), text(String)
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        self = try (try? c.decode(Double.self)).map(Cell.number) ?? .text(c.decode(String.self))
    }
    var number: Double { if case .number(let v) = self { return v }; return .nan }
    var text: String { if case .text(let s) = self { return s }; return "" }
    var int: Int { Int(number) }
}

/// Seconds on a clock that nobody sets. The one on the wall jumped by minutes in the machine where the tests run.
func uptime() -> Double { ProcessInfo.processInfo.systemUptime }

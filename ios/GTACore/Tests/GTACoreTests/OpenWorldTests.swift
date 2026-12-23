// How far the world goes: nothing that cannot be seen may stop him, on foot or on the lake.
import Foundation
import XCTest
@testable import GTACore

final class OpenWorldTests: XCTestCase {
    /// `RAIOS=folder PARTE=2/6` writes every ray of that part as JSON, for ios/tools/mundo/raios.mjs, which draws the map of them.
    func testSurvey() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["RAIOS"] else { throw XCTSkip("only on request: RAIOS=folder") }
        let part = (env["PARTE"] ?? "1/1").split(separator: "/").compactMap { Int($0) }
        let g = try GameVillageTests.game(region: true, begins: false)
        g.visit(resume: false, now: 1)
        let walker = WalkedRays(g)
        var rays: [WalkedRay] = [], k = 0
        for (from, seconds) in walker.origins() {
            for i in 0..<8 {
                k += 1
                if k % part[1] != part[0] - 1 { continue }
                rays.append(walker.walk(from: from, (Double(i) + 0.13) * .pi / 4, seconds: seconds))
            }
        }
        for i in 0..<16 where (k + i) % part[1] == part[0] - 1 { if let r = walker.sail(Double(i) * .pi / 8, seconds: 900) { rays.append(r) } }
        try JSONEncoder().encode(rays).write(to: URL(fileURLWithPath: folder).appendingPathComponent("raios-\(part[0]).json"))
        var causes: [String: Int] = [:]
        for r in rays { for s in r.stops { causes[s.cause, default: 0] += 1 } }
        print("RASTRO", rays.count, "raios,", rays.filter(\.isTrapped).count, "presos,", causes.sorted { $0.value > $1.value }.map { "\($0.key): \($0.value)" }.joined(separator: "; "))
    }
}

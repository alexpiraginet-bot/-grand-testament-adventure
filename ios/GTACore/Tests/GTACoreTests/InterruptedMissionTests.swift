// What players do that no mission asks for: they walk away while somebody speaks, press too early, carry things about, and come back
// in the night. Nothing of that may leave a mission without an end.
import Foundation
import XCTest
@testable import GTACore

final class InterruptedMissionTests: XCTestCase {
    /// Steps in which he only listens. He goes away in the middle of the first words, comes back much later and passes them over.
    func testWhoeverComesBackToTheWordsCanGoOn() throws {
        var checked = 0
        for e in try MissionPlayer.book() {
            for (i, s) in e.script.passos.enumerated() where s.tipo == .escutar && s.ate != nil {
                let p = try MissionPlayer(e.id, step: i + 1), g = p.g, at = p.place(s.ate!)
                guard g.ride?.isActive != true, p.run(20, until: { p.play.line != nil && p.play.clock > 1 }) else { continue }
                let back = (g.hero.pos, g.hero.heading)
                g.put(at: g.stage!.ground.standing(near: Vec2(at.x + 40, at.z)), heading: 0)
                p.run(30)
                g.put(at: back.0, heading: back.1)
                for _ in 0..<40 where p.play.phase == .play && p.play.step.id == s.id { if p.offers("Continuar") { p.run(1.0 / 30, action: true) }; p.run(1.5) }
                XCTAssertFalse(p.play.phase == .play && p.play.step.id == s.id, "\(e.id)/\(s.id) never ends: \(p.where)")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 6)
    }
}

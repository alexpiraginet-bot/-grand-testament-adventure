// What the tests of the five missions from Marcos 5 to 8 share: questions that may be asked after the mission is over, and walks
// that somebody else leads.
import Foundation
import XCTest
@testable import GTACore

extension MissionPlayer {
    var isOver: Bool { g.episodes?.play.map { $0.phase == .done } ?? true }
    /// The open step, or nothing when the mission is over.
    var stepID: String { g.episodes?.play?.step.id ?? "" }
    func isAt(_ step: String) -> Bool { stepID == step && g.episodes?.play?.phase == .play }
    @discardableResult
    func arrives(_ step: String, seconds: Double = 60) -> Bool { run(seconds) { self.isAt(step) } }

    /// Beside somebody who walks, for as long as the step lasts.
    @discardableResult
    func stays(with who: StagedPerson, during step: String, within d: Double = 1.7, seconds: Double = 150) -> Bool {
        let end = g.time + seconds
        while isAt(step), g.time < end {
            go(to: who.pos, within: d, seconds: 2) { !self.isAt(step) }
            run(0.2) { !self.isAt(step) }
        }
        return !isAt(step)
    }
    /// Turns to somebody in front of him and presses the button.
    @discardableResult
    func press(_ label: String, on who: StagedPerson, within d: Double = 1.4, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        XCTAssertTrue(go(to: who.pos, within: d, seconds: 60), "\(who.name) \(self.where)", file: file, line: line)
        g.hero.heading = heading(from: g.hero.pos, to: who.pos)
        // Several people around him may offer the same button. The mark stands over the one it speaks of.
        run(6) { self.offers(label) }
        for _ in 0..<12 {
            if let t = g.target, t.label == label, distance(t.anchor, who.pos) < 0.5 { break }
            g.switchTarget()
            run(1.0 / 30)
        }
        return press(label, file: file, line: line)
    }
    func has(_ ref: String) -> Bool { heard.contains { $0.ref == ref } }
    /// For the log of the build: how long it took.
    func note(_ what: String) { print("RASTRO \(what): \(Int(g.time)) s of play, \(heard.count) lines, step \(stepID)") }
}

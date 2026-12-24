import XCTest
@testable import GTACore

/// The scene the owner measures the game by, 11 to 14.5 s of his film: two fishermen bent over their net, who burst out of the water and slow down on the sand.
final class WadingTests: XCTestCase {
    private let numbers = ProcessInfo.processInfo.environment["NUMEROS"] != nil

    struct Look {
        var time = 0.0, speed = 0.0, depth = 0.0
        /// Degrees that the line from the hips to the neck leans ahead, and metres of the hips over the soles.
        var lean = 0.0, hips = 0.0
        /// Metres: each knee over the ground and each hand out from the shoulder, left and right, and each ankle over the bed.
        var knees = [0.0, 0.0], hands = [0.0, 0.0], ankles = [0.0, 0.0]
        var isDown = [true, true]

        init(_ d: Disciple, _ time: Double) {
            let rig = d.body.rig, away = Rotation3(yaw: d.heading), floor = Triple(d.place)
            func at(_ name: String) -> Triple { away.turning(rig[name]!.world.position - floor) }
            let hip = at("Hips"), neck = at("Neck")
            (self.time, speed, depth) = (time, d.speed, d.water)
            (lean, hips) = (atan2(hip.z - neck.z, neck.y - hip.y) * 180 / .pi, hip.y)
            for (i, (side, sign)) in [("Left", -1.0), ("Right", 1)].enumerated() {
                knees[i] = at(side + "Leg").y
                hands[i] = (at(side + "Hand").x - at(side + "Arm").x) * sign
                ankles[i] = at(side + "Foot").y
                isDown[i] = d.body.feet!.legs[i].isStance
            }
        }
    }

    /// Everything that both do from the word until they stand before him, `after` seconds of work at the net.
    static func called(after: Double) throws -> (work: [Look], coming: [[Look]], game: GameSimulation) {
        let g = try DiscipleTests.game(mission: 1, at: Vec2(-204.5, 433.8), looking: 1.67, walks: try Walks.library.get()), calling = try XCTUnwrap(g.calling)
        let two = [try XCTUnwrap(calling[.simao]), try XCTUnwrap(calling[.andre])]
        var work: [Look] = [], coming: [[Look]] = [[], []]
        for f in 0..<Int(after * 60) { _ = g.update(1.0 / 60, GameInput(), now: 1); work.append(Look(two[f % 2], Double(f) / 60)) }
        var press = GameInput()
        press.action = true
        _ = g.update(1.0 / 60, press, now: 1)
        for f in 0..<300 {
            _ = g.update(1.0 / 60, GameInput(), now: 1)
            for i in 0..<2 { coming[i].append(Look(two[i], Double(f) / 60)) }
        }
        return (work, coming, g)
    }

    func testTheyBurstOutOfTheirWork() throws {
        let (_, coming, _) = try Self.called(after: 9)
        for (name, way) in zip(["simao", "andre"], coming) {
            if numbers {
                for m in way where Int((m.time * 60).rounded()) % 6 == 0 {
                    print("NUMEROS \(name)", ([m.time, m.speed, m.depth, m.lean, m.hips] + m.knees + m.hands + m.ankles).map { String(format: "%.2f", $0) }.joined(separator: " "), m.isDown)
                }
            }
        }
    }
}

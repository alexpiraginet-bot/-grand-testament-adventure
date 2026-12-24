// How the four wait (Hero/RestingPose.swift). The bodies are private: without them these tests are skipped.
import XCTest
@testable import GTACore

final class RestingPoseTests: XCTestCase {
    private static let manners: [String: Manner] = ["simao": .heavy, "andre": .common, "tiago": .hurried, "joao": .cheerful]

    private func body(_ name: String) throws -> (SkinnedModel, HeroBody) {
        let model = try DiscipleTests.model(name), walks = try Walks.library.get()
        return (model, try XCTUnwrap(HeroBody(model, hasWeight: true, walks: walks, manner: Self.manners[name]!) { _, _ in 0 }))
    }

    /// A minute and a half of waiting: hands on the robe and not in it, nothing that jumps, and all habits.
    func testTheHandsLieOnTheRobeAndNothingJumps() throws {
        for name in Self.manners.keys.sorted() {
            let (model, body) = try body(name), resting = try XCTUnwrap(body.resting, name)
            let hand = model.joints.indices.filter { body.rig.joints[model.joints[$0]].name.contains("Hand") }
            var isHand = [Bool](repeating: false, count: model.joints.count)
            for j in hand { isHand[j] = true }
            var s = HeroPoseState(), last: [Point3] = [], seen: [String: Int] = [:], fastest = 0.0, worst: [String: Double] = [:]
            for i in 0..<(95 * 30) {
                let joints = body.pose(1.0 / 30, s), wrists = body.points.wrists
                if i > 5 { for (a, b) in zip(last, wrists) { fastest = max(fastest, ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) + (a.z - b.z) * (a.z - b.z)).squareRoot() * 30) } }
                last = wrists
                let habit = "\(resting.habit)"
                seen[habit, default: 0] += 1
                guard i % 45 == 30 else { continue }
                // Bins of 2 cm: how far ahead the clothes come, and how much of a hand is behind that and still before the back.
                var front: [Int: Float] = [:], tips: [Float3] = []
                for v in model.vertices {
                    let p = SkinnedModel.skin(v, joints), j = Int(v.joints[0])
                    if isHand[j] { tips.append(p) } else if !body.rig.joints[model.joints[j]].name.contains("Arm") {
                        let b = Int((p.x * 50).rounded(.down)) * 1000 + Int((p.y * 50).rounded(.down))
                        front[b] = min(front[b] ?? .infinity, p.z)
                    }
                }
                let deep = tips.reduce(Float(0)) { d, p in
                    guard let z = front[Int((p.x * 50).rounded(.down)) * 1000 + Int((p.y * 50).rounded(.down))], p.z < 0.05 else { return d }
                    return max(d, p.z - z)
                }
                worst[habit] = max(worst[habit] ?? 0, Double(deep))
            }
            print("REPOUSO \(name) · \(seen.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value / 30) s" }.joined(separator: ", ")) · mão no pano \(worst.sorted { $0.key < $1.key }.map { "\($0.key) \(Int($0.value * 1000)) mm" }.joined(separator: ", ")) · até \((fastest * 100).rounded() / 100) m/s")
            XCTAssertGreaterThan(seen.count, 2, name)
            XCTAssertLessThan(fastest, 1.3, name)
            // Beside the thigh the robe falls away steeply: there the same millimetres to the side count as more in depth.
            for (habit, d) in worst { XCTAssertLessThan(d, habit == "hanging" ? 0.075 : 0.065, "\(name) \(habit)") }
            // He walks off, and his hands are his own again at once.
            s.motion.speed = 1.4
            for i in 1...30 { s.position.z = -1.4 * Double(i) / 30; _ = body.pose(1.0 / 30, s) }
            XCTAssertLessThan(resting.weight, 0.02, name)
        }
    }

    /// Four who wait together do not do it alike, and Jesus keeps the bearing that is his.
    func testNobodyWaitsLikeTheOther() throws {
        let four = try Self.manners.keys.sorted().map { try body($0).1 }, s = HeroPoseState()
        var alike = 0, seen = 0
        for i in 0..<(60 * 30) {
            for b in four { _ = b.pose(1.0 / 30, s) }
            guard i > 240, i % 30 == 0 else { continue }
            seen += 1
            let habits = four.map { $0.resting!.habit }
            if habits.allSatisfy({ $0 == habits[0] }) { alike += 1 }
        }
        XCTAssertLessThan(Double(alike) / Double(seen), 0.12)
        let jesus = try HeroWalkTests.body("jesus-medio", .upright, .command)
        XCTAssertNil(jesus.resting)
    }

    /// Whatever the fingers are called, the thumb is beside the index, and the palms of a waiting man look at his thighs.
    func testThePalmsOfWaitingMenLookInward() throws {
        for man in HeroWalkTests.men {
            let body = try HeroWalkTests.body(man.0, man.1, man.2), figure = StandingFigure(body.rig)
            for side in [-1.0, 1] {
                let arm = try XCTUnwrap(StandingArm(figure, side: side)), name = side > 0 ? "Right" : "Left"
                let named = try XCTUnwrap(body.rig[name + "HandIndex1"]) === arm.digits[0][0].joint
                XCTAssertLessThan(arm.digits[0][0].point.distance(to: arm.digits[4][1].point), arm.digits[3][0].point.distance(to: arm.digits[4][1].point), man.0)
                print("DEDOS", man.0, name, named ? "na ordem dos nomes" : "com os nomes trocados")
            }
        }
    }
}

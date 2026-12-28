// How he goes down to the ground and how his robe lies when he sits there: one piece of cloth, closed all around, with his weight on something the whole way.
import Foundation
import XCTest
@testable import GTACore

final class SeatedRobeTests: XCTestCase {
    private struct Moment {
        let time, seat: Double
        let body: HeroBody
        func place(_ name: String) throws -> Triple { try XCTUnwrap(body.rig[name]).livePosition }
    }

    /// Stands a second, sits down, sits still, and gets up again after 4.5 s, on a plane that rises by `slope` towards +x.
    private func way(_ file: String = "jesus-medio", hz: Double = 30, turned: Double = 0, slope: Double = 0, _ look: (Moment, SkinnedModel) throws -> Void) throws {
        guard let glb = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
        let model = try SkinnedModel(glb: glb, walk: "walk")
        let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), ground: { x, _ in x * slope }))
        var s = HeroPoseState(), seat = 0.0
        s.heading = turned
        for f in 0..<Int(6.5 * hz) {
            let t = Double(f) / hz
            if t > 1, t < 4.5 { seat = min(1, seat + 1 / hz / FreeGestures.down) } else if t >= 4.5 { seat = max(0, seat - 1 / hz / FreeGestures.up) }
            s.grounded = ease(seat)
            body.update(1 / hz, s)
            body.rig.root.refresh()
            try look(Moment(time: t, seat: seat, body: body), model)
        }
    }

    /// The nodes of the skirt, one ring under the other, from the belt to the hem.
    private func rings(_ body: HeroBody) throws -> [[Triple]] {
        var all: [[Triple?]] = []
        for j in body.rig.joints where j.name.hasPrefix("cloth_tunic") {
            let p = j.name.split(separator: "_").suffix(2).compactMap { Int($0) }
            while all.count <= p[1] { all.append([]) }
            while all[p[1]].count <= p[0] { all[p[1]].append(nil) }
            all[p[1]][p[0]] = j.livePosition
        }
        return all.filter { !$0.isEmpty }.map { $0.compactMap { $0 } }
    }

    /// Left to itself the cloth turned inside out over his shins, stood open there and let the ground be seen between them.
    func testSeatedHisRobeIsOnePieceAllAround() throws {
        for (file, hz, turned, slope) in [("jesus-medio", 30.0, 0.0, 0.0), ("jesus-medio", 60, 2.9, 0), ("jesus-medio", 30, 4.4, 0.18), ("jesus", 60, 3.0, 0)] {
            var looked = 0
            try way(file, hz: hz, turned: turned, slope: slope) { now, _ in
                guard now.time > 1 + FreeGestures.down + 0.1, now.time < 4.4 else { return }
                looked += 1
                let r = try rings(now.body)
                // Seen from above every patch between four nodes shows the same side.
                var right = 0.0, wrong = 0.0
                for (a, b) in zip(r, r.dropFirst()) { for c in a.indices {
                    let d = (c + 1) % a.count, p = b[d] - a[c], q = b[c] - a[d], size = (p.x * q.z - p.z * q.x) / 2
                    if size > 0 { right += size } else { wrong -= size }
                } }
                let folded = min(right, wrong) / max(right, wrong)
                XCTAssertLessThan(folded, 0.02, "\(file): the cloth is turned over at \(now.time) s")
                let hem = r.last!, high = hem.map { $0.y - $0.x * slope }.max()!
                XCTAssertLessThan(high, 0.05, "\(file): the hem stands off the ground")
                XCTAssertGreaterThan(hem.map { $0.y - $0.x * slope }.min()!, 0, "\(file): the hem is in the ground")
                // His feet and knees are inside the hem.
                for name in ["LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase", "LeftLeg", "RightLeg"] {
                    let p = try now.place(name)
                    var isIn = false, d = hem.count - 1
                    for c in hem.indices { if (hem[c].z > p.z) != (hem[d].z > p.z), p.x < (hem[d].x - hem[c].x) * (p.z - hem[c].z) / (hem[d].z - hem[c].z) + hem[c].x { isIn.toggle() }; d = c }
                    XCTAssertTrue(isIn, "\(file): \(name) is out of the robe")
                }
            }
            XCTAssertGreaterThan(looked, 20)
        }
    }

    /// He came down like a lift: straight, with both feet far before him and neither knee nor hand on the ground.
    func testHisWeightIsCarriedAllTheWay() throws {
        for up in [false, true] {
            var knee = 1.0, hand = 1.0, held = 0, open = 0
            try way { now, _ in
                guard up ? now.time > 4.5 : now.time < 4, now.seat > 0, now.seat < 1 else { return }
                let hips = try now.place("Hips"), k = try now.place("RightLeg").y, h = try now.place("RightHandMiddle4").y
                (knee, hand) = (min(knee, k), min(hand, h))
                // Upright above his feet the legs carry him, on the ground he sits. In between it is a foot under him, a foot before and one behind him, a knee or his fingers.
                guard hips.y < 0.62, hips.y > 0.22 else { return }
                let feet = try [now.place("LeftToeBase"), now.place("RightToeBase")].filter { $0.y < 0.06 }.map { $0.z - hips.z }
                let isStride = feet.count == 2 && feet.min()! < 0 && feet.max()! > 0
                if k < 0.14 || h < 0.05 || isStride || feet.contains(where: { abs($0) < 0.2 }) { held += 1 } else { open += 1 }
            }
            XCTAssertLessThan(knee, 0.14, "no knee on the ground")
            XCTAssertLessThan(hand, 0.05, "no hand on the ground")
            XCTAssertGreaterThan(held, 5)
            XCTAssertEqual(open, 0, "nothing carries him")
        }
    }

    /// The right knee stood up like a column before his breast while the foot came round.
    func testHisKneeStaysLowWhileTheFootComesRound() throws {
        var high = 0.0, low = 1.0, last: Triple?, jump = 0.0, log = ""
        try way { now, _ in
            guard now.seat > 0, now.seat < 1 else { return }
            let hips = try now.place("Hips"), knee = try now.place("RightLeg"), foot = try now.place("RightFoot")
            log += String(format: "\n   %.2f %.2f quadril %.2f joelho %.2f %.2f %.2f pe %.2f %.2f %.2f", now.time, ease(now.seat), hips.y, knee.x - hips.x, knee.y, knee.z - hips.z, foot.x - hips.x, foot.y, foot.z - hips.z)
            if let last { jump = max(jump, (knee - last).length) }
            last = knee
            guard hips.y < 0.32 else { return }
            (high, low) = (max(high, knee.y), min(low, knee.y))
        }
        print("MEDIDA joelho", high, low, jump, log)
        XCTAssertLessThan(jump, 0.12, "it leaps")
        XCTAssertLessThan(high, 0.3)
        XCTAssertGreaterThan(low, 0.04, "it is in the ground")
    }

    /// The soles of his sandals came through the front of the robe on the way, and a hand sank into the cloth over the thigh.
    func testNoSoleComesThroughTheRobeAndHisHandsStayOnIt() throws {
        for (hz, turned) in [(30.0, 0.0), (60, 2.9), (30, 4.4)] {
            var most = 0, least = Int.max, n = 0
            try way(hz: hz, turned: turned) { now, model in
                n += 1
                guard now.seat > 0, n % Int(hz / 15) == 0 else { return }
                let names = now.body.rig.joints.map(\.name), feet = model.joints.map { names[$0].hasSuffix("Foot") || names[$0].contains("Toe") }, hands = model.joints.map { names[$0].contains("Hand") }
                let shown = model.jointMatrices(of: now.body.rig, seenFrom: Placement(position: Triple(), turn: Rotation3(yaw: -turned)))
                // Under the hem a foot may be seen, as at a walk.
                most = max(most, inSight(model, feet, shown, above: 0.17, seated: ease(now.seat)))
                least = min(least, inSight(model, hands, shown, seated: ease(now.seat)))
            }
            print("MEDIDA solas", hz, turned, most, "maos", least)
            XCTAssertLessThan(most, 25, "he looks to \(turned)")
            XCTAssertGreaterThan(least, 900, "a hand is in the cloth, he looks to \(turned)")
        }
    }

    /// His knee and the robe over it came out through the end of the mantle that lies there.
    func testNoRobeComesThroughTheMantle() throws {
        for (hz, turned) in [(30.0, 0.0), (60, 2.9), (30, 4.4)] {
            var worst = 0.0, n = 0
            try way(hz: hz, turned: turned) { now, model in
                n += 1
                // As long as he kneels nothing of him stands before it. On the ground his other knee does, a little.
                guard ease(now.seat) > 0.1, n % Int(hz / 15) == 0 else { return }
                let names = now.body.rig.joints.map(\.name), front = model.joints.map { names[$0].hasPrefix("cloth_mantle_front") }, robe = model.joints.map { names[$0].hasPrefix("cloth_tunic") }
                guard front.contains(true) else { throw XCTSkip("no joints of the mantle") }
                let shown = model.jointMatrices(of: now.body.rig, seenFrom: Placement(position: Triple(), turn: Rotation3(yaw: -turned)))
                let all = inSight(model, front, shown, without: robe, from: [0, 3], seated: ease(now.seat)), seen = inSight(model, front, shown, from: [0, 3], seated: ease(now.seat))
                worst = max(worst, Double(all - seen) / Double(all) * (ease(now.seat) < 0.66 ? 1 : 0.3))
            }
            print("MEDIDA furo", hz, turned, worst)
            XCTAssertLessThan(worst, 0.03, "he looks to \(turned)")
        }
    }

    /// The end of his mantle lies on his lap, not under the robe.
    func testHisMantleLiesOnTheRobe() throws {
        try way(turned: 1) { now, model in
            guard abs(now.time - 4.2) < 0.02 else { return }
            let names = now.body.rig.joints.map(\.name), front = model.joints.map { names[$0].hasPrefix("cloth_mantle_front") }
            guard front.contains(true) else { throw XCTSkip("no joints of the mantle") }
            let shown = model.jointMatrices(of: now.body.rig, seenFrom: Placement(position: Triple(), turn: Rotation3(yaw: -1)))
            print("MEDIDA manto", inSight(model, front, shown))
            XCTAssertGreaterThan(inSight(model, front, shown), 600)
        }
    }
}

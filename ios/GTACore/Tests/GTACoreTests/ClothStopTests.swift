import Foundation
import XCTest
@testable import GTACore

/// What the robe does when he is stopped or turned all at once at a run: a wall, a shoulder, the stick thrown to the other side.
/// Height of the hem and opening of the skirt, against what the same robe shows in an even run. The worst of several moments of the stride.
final class ClothStopTests: XCTestCase {
    /// Of the lowest row: how high above the floor, and how far from the middle of the hips, on the whole and at one place. Metres.
    private struct Hem {
        var high = 0.0, highest = 0.0, open = 0.0, widest = 0.0
        /// The highest place of the lowest row of the mantle, where there is one.
        var mantle = 0.0
        mutating func take(_ h: Hem) { (high, highest, open, widest, mantle) = (max(high, h.high), max(highest, h.highest), max(open, h.open), max(widest, h.widest), max(mantle, h.mantle)) }
        var text: String { String(format: "barra a %.1f cm (um ponto a %.1f), abertura %.1f cm (um ponto %.1f), manto a %.1f", high * 100, highest * 100, open * 100, widest * 100, mantle * 100) }
    }
    private enum End: String, CaseIterable {
        case wall = "parede em um passo", tenth = "parada em 0,1 s", about = "meia-volta em um passo", quarter = "meia-volta em 0,25 s"
        /// Share of his speed and of the turn, `t` seconds after it began.
        func way(_ t: Double) -> (speed: Double, turned: Double) {
            switch self {
            case .wall: (0, 0)
            case .tenth: (max(0, 1 - t / 0.1), 0)
            case .about: (1, 1)
            case .quarter: (1, min(1, t / 0.25))
            }
        }
    }

    private func lowest(_ rig: Rig) -> [Joint] {
        let skirt = rig.joints.filter { $0.name.hasPrefix("cloth_tunic") }, row = skirt.compactMap { Int($0.name.split(separator: "_").last!) }.max()!
        return skirt.filter { $0.name.hasSuffix("_\(row)") }
    }
    private func mantles(_ rig: Rig) -> [Joint] {
        ["front", "back"].flatMap { end -> [Joint] in
            let all = rig.joints.filter { $0.name.hasPrefix("cloth_mantle_\(end)") }, row = all.compactMap { Int($0.name.split(separator: "_").last!) }.max() ?? 0
            return all.filter { $0.name.hasSuffix("_\(row)") }
        }
    }
    private func hem(_ rig: Rig, _ joints: [Joint]) -> Hem {
        rig.root.refresh()
        let middle = rig["Hips"]!.world.position, places = joints.map(\.world.position), n = Double(places.count), wide = places.map { hypot($0.x - middle.x, $0.z - middle.z) }
        return Hem(high: places.reduce(0) { $0 + $1.y } / n, highest: places.map(\.y).max()!, open: wide.reduce(0, +) / n, widest: wide.max()!, mantle: mantles(rig).map(\.world.position.y).max() ?? 0)
    }

    /// He runs at 4.6 m/s, `end` comes at one of the moments of his stride, and the robe is watched for 0.9 s.
    private func measure(_ end: End, _ name: String, rises: Double = 0.03, _ make: () throws -> (rig: Rig, move: (_ z: Double, _ turned: Double, _ speed: Double, _ time: Double) -> Void)) rethrows {
        var run = Hem(), after = Hem()
        for moment in 0..<6 {
            let (rig, move) = try make(), joints = lowest(rig), stop = 168 + 6 * moment
            var z = 0.0
            for i in 0..<(stop + 54) {
                // He starts as fast as his steps let him, 6.2 m/s².
                let now = i < stop ? (speed: min(1, Double(i) / 60 * 6.2 / 4.6), turned: 0.0) : end.way(Double(i - stop + 1) / 60)
                z += 4.6 * now.speed * cos(now.turned * .pi) / 60
                move(z, now.turned, 4.6 * now.speed, Double(i) / 60)
                if i >= stop { after.take(hem(rig, joints)) } else if i >= 84 { run.take(hem(rig, joints)) }
            }
        }
        print("MEDIDA \(name), \(end.rawValue): correndo", run.text, "| depois", after.text)
        let what = "\(name), \(end.rawValue)"
        XCTAssertLessThan(after.high, run.high + rises, "\(what): the hem goes up")
        XCTAssertLessThan(after.highest, run.highest + rises + 0.01, "\(what): one place of the hem goes up")
        // Turning round in a quarter of a second is more than his steps allow; there the mantle may swing, but not to the breast.
        XCTAssertLessThan(after.mantle, end == .quarter ? 1.10 : max(run.mantle, 0.80) + 0.08, "\(what): the mantle flies up")
        XCTAssertLessThan(after.open, run.open * 1.18, "\(what): the skirt opens")
        // In that same turn one place of the hem goes out to 64 cm, as it did when the hem of a run was as wide as 58.
        XCTAssertLessThan(after.widest, max(run.widest, end == .quarter ? 0.58 : 0.52) + 0.07, "\(what): one place of the skirt is thrown out")
    }

    func testAWallDoesNotBlowUpTheRobe() throws {
        for end in End.allCases {
            // Its legs are two sines, and the hem goes 38 or 44 cm high on them in the same run.
            try measure(end, "figura", rises: 0.08) {
                let rig = Rig(ClothSheetTests.nodes)
                rig.root.refresh()
                let cloth = try XCTUnwrap(ClothSheet(rig, bind: Rig(ClothSheetTests.nodes)))
                return (rig, { z, turned, speed, time in
                    let a = time * 2 * .pi * 1.4, k = speed / 4.6
                    for (s, sign) in [("Left", 1.0), ("Right", -1.0)] {
                        rig[s + "UpLeg"]!.turn = Rotation3(axis: .right, k * (-0.10 - 0.62 * sign * sin(a)))
                        rig[s + "Leg"]!.turn = Rotation3(axis: .right, k * (0.35 + 0.95 * max(0, sign * cos(a))))
                    }
                    rig.root.position = Triple(0, 0, z)
                    rig.root.turn = Rotation3(yaw: turned * .pi)
                    rig.root.refresh()
                    cloth.update(1 / 60, wind: Triple())
                })
            }
        }
    }

    func testAWallDoesNotBlowUpTheRobeOfTheWorkshop() throws {
        guard let data = try? Repo.data("ios/oficina-privada/novo/heroi-medio.glb") else { throw XCTSkip("no private model here") }
        let model = try SkinnedModel(glb: data)
        for end in End.allCases {
            try measure(end, "heroi") {
                let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, ground: { _, _ in 0 }))
                var s = HeroPoseState()
                return (body.rig, { z, turned, speed, _ in
                    // Heading 0 looks along −z.
                    s.position = Point3(x: 0, y: 0, z: -z)
                    s.heading = turned * .pi
                    s.motion.speed = speed
                    body.update(1 / 60, s)
                })
            }
        }
    }

    /// He turns a quarter in a third of a second at a walk. The front end of the mantle swings, and once it whipped up to the height of his hand and hung there like a ribbon.
    func testAQuarterTurnAtAWalkLeavesTheMantleHanging() throws {
        guard let data = try? Repo.data("ios/oficina-privada/novo/heroi-medio.glb") else { throw XCTSkip("no private model here") }
        let model = try SkinnedModel(glb: data)
        for speed in [0.86, 1.95] {
            for way in [1.0, -1.0] {
                var straight = 0.0, turning = 0.0
                for moment in 0..<3 {
                    let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, ground: { _, _ in 0 })), rig = body.rig, weight = Weight()
                    let front = rig.joints.filter { $0.name.hasPrefix("cloth_mantle_front") }, row = front.compactMap { Int($0.name.split(separator: "_").last!) }.max()!
                    let ends = front.filter { $0.name.hasSuffix("_\(row)") }, stop = 120 + 20 * moment
                    var s = HeroPoseState(), vx = 0.0, vz = 0.0, rate = 0.0
                    for i in 0..<(stop + 48) {
                        let turned = i >= stop
                        (vx, vz) = weight.step(vx, vz, to: turned ? speed * way : 0, turned ? 0 : -speed, heading: s.heading, runs: false, 1 / 60)
                        (s.heading, rate) = weight.turn(s.heading, rate, towards: turned ? way * .pi / 2 : 0, speed: hypot(vx, vz), 1 / 60)
                        s.position = Point3(x: s.position.x + vx / 60, y: 0, z: s.position.z + vz / 60)
                        s.motion.speed = hypot(vx, vz)
                        body.update(1 / 60, s)
                        guard i >= 60 else { continue }
                        rig.root.refresh()
                        let high = ends.reduce(0) { $0 + $1.world.position.y } / Double(ends.count)
                        if turned { turning = max(turning, high) } else { straight = max(straight, high) }
                    }
                }
                print(String(format: "MEDIDA volta de 90 graus a %.2f m/s: ponta do manto a %.1f cm, reto %.1f cm", speed, turning * 100, straight * 100))
                XCTAssertLessThan(turning, straight + 0.07, "at \(speed) m/s the end of the mantle whips up")
            }
        }
    }

    /// The front end of the mantle is kicked up by the knee. Against the wind of his own run it falls back on the thigh and does not fly ahead of him.
    func testTheMantleDoesNotFlyAheadOfHim() throws {
        guard let data = try? Repo.data("ios/oficina-privada/novo/heroi-medio.glb") else { throw XCTSkip("no private model here") }
        let model = try SkinnedModel(glb: data)
        for top in [4.6, 5.2] {
            let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, ground: { _, _ in 0 })), rig = body.rig
            let front = rig.joints.filter { $0.name.hasPrefix("cloth_mantle_front") }, row = front.compactMap { Int($0.name.split(separator: "_").last!) }.max()!
            let ends = front.filter { $0.name.hasSuffix("_\(row)") }, knees = ["LeftLeg", "RightLeg"].map { rig[$0]! }
            var s = HeroPoseState(), z = 0.0, v = 0.0, ahead = 0, most = 0.0
            for i in 0..<360 {
                // As fast as his steps let him.
                if i >= 60 { v = min(top, v + 6.2 / 60) }
                z -= v / 60
                s.position = Point3(x: 0, y: 0, z: z)
                s.motion.speed = v
                body.update(1 / 60, s)
                rig.root.refresh()
                guard i >= 60 else { continue }
                let past = knees.map(\.world.position.z).min()! - ends.map(\.world.position.z).min()!
                most = max(most, past)
                if past > 0.20 { ahead += 1 }
            }
            print(String(format: "MEDIDA manto a %.1f m/s: ponta além do joelho no máximo %.1f cm, mais de 20 cm em %.1f %% dos quadros", top, most * 100, Double(ahead) / 3))
            XCTAssertLessThan(ahead, 9, "at \(top) m/s the end of the mantle flies ahead of the knee")
        }
    }

    /// The leg that swings over the donkey takes the skirt along. In one mount of three it was dragged over his hips, lay down on them under the belt,
    /// and he rode with the whole robe a hand too high and bare legs.
    func testTheRobeOfARiderHangsFromTheBelt() throws {
        guard let data = try? Repo.data("ios/oficina-privada/novo/heroi-medio.glb"), let beast = try? Repo.data("ios/PrivateAssets/jumento-512.glb") else { throw XCTSkip("no private model here") }
        let model = try SkinnedModel(glb: data), donkey = try AnimalModel(.donkey, glb: beast), walks = try Walks.library.get()
        for (wait, heading, back) in [(60, 2.71, 0.0), (66, 2.71, 0), (78, 2.71, 0), (84, 2.71, 1), (90, -0.43, 0), (102, 2.71, 1)] {
            let g = try GameVillageTests.game(), at = Vec2(-13.4 - sin(heading) * 1.15, 45 + cos(heading) * 1.15)
            XCTAssertTrue(g.wear(model, walks: walks))
            g.bring([donkey])
            (g.hero.pos, g.hero.heading, g.yaw) = (at, heading, heading)
            g.motion.reset(at, floor: g.world.floor(at.x, at.z))
            let rig = try XCTUnwrap(g.body?.rig), ring = (0..<20).compactMap { rig[String(format: "cloth_tunic_%02d_1", $0)] }, hips = try XCTUnwrap(rig["Hips"])
            XCTAssertEqual(ring.count, 20)
            var seated = 0
            for i in 0..<(wait + 330) where seated < 90 {
                var input = GameInput()
                if i < 40 { input.moveY = back }
                if i > wait, g.animals?.trip.isActive != true { if g.target?.label == "Montar jumento" { input.action = true } else { g.switchTarget() } }
                g.update(1.0 / 60, input, now: 1)
                _ = g.camera(portrait: true)
                if let r = g.animals?.rider, r.mount > 0.99 { seated += 1 }
            }
            XCTAssertEqual(seated, 90, "he never sat, \(wait) \(heading)")
            let high = ring.map { $0.world.position.y - hips.world.position.y }.max()!
            print("MEDIDA rider \(wait) \(heading): the first ring at most \(high) over the hips")
            XCTAssertLessThan(high, 0.09, "\(wait) \(heading)")
        }
    }
}

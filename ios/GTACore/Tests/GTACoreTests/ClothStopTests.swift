import Foundation
import XCTest
@testable import GTACore

/// What the robe does when he is stopped or turned all at once at a run: a wall, a shoulder, the stick thrown to the other side.
/// Height of the hem and opening of the skirt, against what the same robe shows in an even run. The worst of several moments of the stride.
final class ClothStopTests: XCTestCase {
    /// Of the lowest row: how high above the floor, and how far from the middle of the hips, on the whole and at one place. Metres.
    private struct Hem {
        var high = 0.0, highest = 0.0, open = 0.0, widest = 0.0
        /// How high each end of a thread of the mantle comes, where there is one. One by one: those at his right hip are tucked in at the belt and would hide the others.
        var mantle: [Double] = []
        mutating func take(_ h: Hem) { (high, highest, open, widest, mantle) = (max(high, h.high), max(highest, h.highest), max(open, h.open), max(widest, h.widest), mantle.isEmpty ? h.mantle : zip(mantle, h.mantle).map { max($0, $1) }) }
        var text: String { String(format: "barra a %.1f cm (um ponto a %.1f), abertura %.1f cm (um ponto %.1f), pontas do manto a ", high * 100, highest * 100, open * 100, widest * 100) + mantle.map { String(Int(($0 * 100).rounded())) }.joined(separator: " ") }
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
        return Hem(high: places.reduce(0) { $0 + $1.y } / n, highest: places.map(\.y).max()!, open: wide.reduce(0, +) / n, widest: wide.max()!, mantle: mantles(rig).map(\.world.position.y))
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
        for (was, now) in zip(run.mantle, after.mantle) { XCTAssertLessThan(now, end == .quarter ? max(1.10, was + 0.08) : max(was, 0.80) + 0.08, "\(what): the mantle flies up") }
        // A robe that falls closer in the run is allowed what a stop gave the wider one: 27 cm in the run, one place 55.
        XCTAssertLessThan(after.open, max(run.open, 0.27) * 1.18, "\(what): the skirt opens")
        // In that same turn one place of the hem goes out to 64 cm, as it did when the hem of a run was as wide as 58.
        XCTAssertLessThan(after.widest, max(run.widest, end == .quarter ? 0.59 : 0.55) + 0.07, "\(what): one place of the skirt is thrown out")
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
        guard let data = try? Repo.data(ProcessInfo.processInfo.environment["HEROI"].map { "ios/PrivateAssets/\($0).glb" } ?? "ios/oficina-privada/novo/heroi-medio.glb") else { throw XCTSkip("no private model here") }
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

    /// Over a wall his hips go up at 4 m/s and are at rest four frames later, seven times as fast as a man falls. The robe keeps only what a fall would leave it; a jump is a fall, and there it is not touched.
    func testTheRobeIsNotThrownUpByHipsThatStopShort() {
        func left(_ hips: [Double]) -> Double {
            var way = Carriage(fall: 12), robe = 0.0
            for (i, y) in hips.enumerated() { robe += way.step(Triple(0, y, -4), 1.0 / 60).y; if i == 0 { robe = y } }
            return robe - hips.last!
        }
        XCTAssertEqual(left([4.2, 3.0, 1.5, 0.5, 0, 0, 0]), 4 * 12.0 / 60, accuracy: 1e-9)
        let jump = (0..<30).map { 3 - 9.81 * Double($0) / 60 }
        XCTAssertEqual(left(jump), jump[0] - jump.last!, accuracy: 1e-9)
        XCTAssertEqual(left([0, 5, 5]), -5, accuracy: 1e-9)
    }

    /// He turns a quarter in a third of a second at a walk. The front end of the mantle swings, and once it whipped up to the height of his hand and hung there like a ribbon.
    func testAQuarterTurnAtAWalkLeavesTheMantleHanging() throws {
        guard let data = try? Repo.data(ProcessInfo.processInfo.environment["HEROI"].map { "ios/PrivateAssets/\($0).glb" } ?? "ios/oficina-privada/novo/heroi-medio.glb") else { throw XCTSkip("no private model here") }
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
        guard let data = try? Repo.data(ProcessInfo.processInfo.environment["HEROI"].map { "ios/PrivateAssets/\($0).glb" } ?? "ios/oficina-privada/novo/heroi-medio.glb") else { throw XCTSkip("no private model here") }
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
        guard let data = try? Repo.data(ProcessInfo.processInfo.environment["HEROI"].map { "ios/PrivateAssets/\($0).glb" } ?? "ios/oficina-privada/novo/heroi-medio.glb"), let beast = try? Repo.data("ios/PrivateAssets/jumento-512.glb") else { throw XCTSkip("no private model here") }
        let model = try SkinnedModel(glb: data), donkey = try AnimalModel(.donkey, glb: beast), walks = try Walks.library.get()
        for (wait, heading, back) in [(60, 2.71, 0.0), (66, 2.71, 0), (78, 2.71, 0), (84, 2.71, 1), (90, -0.43, 0), (102, 2.71, 1)] {
            let g = try GameVillageTests.game(), at = Vec2(-13.4 - sin(heading) * 1.15, 45 + cos(heading) * 1.15)
            XCTAssertTrue(g.wear(model, walks: walks))
            g.bring([donkey])
            (g.hero.pos, g.hero.heading, g.yaw) = (at, heading, heading)
            g.motion.reset(at, floor: g.world.floor(at.x, at.z))
            let rig = try XCTUnwrap(g.body?.rig), ring = ClothGirthTests.pleats(rig).map { $0[0] }, hips = try XCTUnwrap(rig["Hips"])
            XCTAssertGreaterThanOrEqual(ring.count, 20)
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
            // The hem has come down over the shins. A robe that was cut shorter once stayed rolled up behind the calf for three seconds, with the leg looking out of the roll.
            let pleats = ClothGirthTests.pleats(rig), ankles = ["Left", "Right"].map { rig[$0 + "Foot"]!.world.position }
            let hem = pleats.map(\.last!.world.position), up = hem.map { p in p.y - ankles.min { $0.distance(to: p) < $1.distance(to: p) }!.y }
            let rolled = pleats.reduce(0) { n, p in n + zip(p.dropFirst(4), p.dropFirst(5)).filter { $1.world.position.y > $0.world.position.y - 0.02 }.count }
            print("MEDIDA rider \(wait) \(heading): hem over the ankles at most \(up.max()!), on average \(up.reduce(0, +) / Double(up.count)); \(rolled) places of the pleats rolled up")
            XCTAssertLessThan(up.max()!, 0.03, "\(wait) \(heading): the hem hangs above the ankle")
            XCTAssertEqual(rolled, 0, "\(wait) \(heading): the robe is rolled up on the shin")
            // Both legs are in the robe: seen from above, its threads go round the knee, and the shin as far down as there is cloth.
            for side in ["Left", "Right"] {
                let knee = rig[side + "Leg"]!.world.position, thigh = rig[side + "UpLeg"]!.world.position, foot = rig[side + "Foot"]!.world.position
                for (part, p) in [("thigh", thigh.mixed(with: knee, 0.85)), ("shin", knee.mixed(with: foot, 0.2))] {
                    let turns = Self.turns(of: ClothGirthTests.pleats(rig), around: p)
                    print("MEDIDA rider \(wait) \(heading): \(side) \(part), \(turns) turns of the robe")
                    XCTAssertEqual(abs(turns), 1, accuracy: 0.3, "\(wait) \(heading): \(side) \(part) is outside the robe")
                }
            }
        }
    }

    /// In bed the robe lies down with him. The belly that it hangs around on a donkey once went straight up from his hips, also when he lay on his back:
    /// the skirt stood on him like a box, a hand over the belt. The body is the one that the game wears, so that an old copy in the workshop decides nothing.
    func testTheRobeLiesDownWithHim() throws {
        guard let data = try? Repo.data(ProcessInfo.processInfo.environment["HEROI"].map { "ios/PrivateAssets/\($0).glb" } ?? "ios/PrivateAssets/jesus-medio.glb") else { throw XCTSkip("no private model here") }
        let g = try GameVillageTests.game(), home = try XCTUnwrap(g.world.home), bed = try XCTUnwrap(g.bed)
        XCTAssertTrue(g.wear(try SkinnedModel(glb: data), walks: try Walks.library.get()))
        g.home.set(20)
        let at = buildingPoint(home.plan, 1.7, -1.1), way = heading(from: at, to: bed.edge)
        (g.hero.pos, g.hero.heading, g.yaw) = (at, way, way)
        g.motion.reset(at, floor: g.world.floor(at.x, at.z))
        let rig = try XCTUnwrap(g.body?.rig), pleats = ClothGirthTests.pleats(rig), hips = try XCTUnwrap(rig["Hips"])
        let legs = try ["Left", "Right"].map { side in try ["UpLeg", "Leg", "Foot"].map { try XCTUnwrap(rig[side + $0]) } }
        XCTAssertGreaterThanOrEqual(pleats.count, 10)
        var asleep = 0, waist = 0.0, hem = -Double.infinity, bare = Double.infinity
        for i in 0..<(30 * 60) where asleep < 120 {
            var input = GameInput()
            if i > 30, !bed.isActive { if g.target?.label == "Deitar-se" { input.action = true } else { g.switchTarget() } }
            g.update(1.0 / 60, input, now: 1)
            _ = g.camera(portrait: false)
            guard bed.isAsleep else { continue }
            asleep += 1
            let cloth = pleats.map { $0.map(\.world.position) }, knees = legs.map { $0[1].world.position.y }.max()!
            waist = max(waist, cloth.map { $0[0].y }.max()! - hips.world.position.y)
            hem = max(hem, cloth.map { $0[$0.count - 1].y }.max()! - knees)
            // The middle of a thigh and of a shin, and the cloth right over them.
            for leg in legs {
                for (a, b) in zip(leg, leg.dropFirst()) {
                    let p = a.world.position.mixed(with: b.world.position, 0.5)
                    bare = min(bare, (cloth.joined().filter { ($0 - p).across(.up).length < 0.10 }.map(\.y).max() ?? -1) - p.y)
                }
            }
        }
        XCTAssertEqual(asleep, 120, "he never slept")
        print("MEDIDA bed: the skirt \(waist) over the hips at the belt, its hem \(hem) over the knees, at least \(bare) over the bones of his legs")
        XCTAssertLessThan(waist, 0.18, "it stands on his belly")
        XCTAssertLessThan(hem, 0.06, "it stands over his shins like a hoop")
        XCTAssertGreaterThan(bare, 0.04, "a leg shows")
    }

    /// How often the skirt goes round an upright line through `p`, at its height. A pleat that ends higher counts with its hem.
    private static func turns(of pleats: [[Joint]], around p: Triple) -> Double {
        let ring = pleats.map { pleat -> Triple in
            let at = pleat.map(\.world.position)
            for (a, b) in zip(at, at.dropFirst()) where (a.y - p.y) * (b.y - p.y) <= 0 && a.y != b.y { return a.mixed(with: b, (a.y - p.y) / (a.y - b.y)) - p }
            return (at[0].y < p.y ? at[0] : at[at.count - 1]) - p
        }
        return ring.indices.reduce(0.0) { sum, i in
            let a = ring[i], b = ring[(i + 1) % ring.count]
            return sum + atan2(a.x * b.z - a.z * b.x, a.x * b.x + a.z * b.z)
        } / (2 * .pi)
    }
}

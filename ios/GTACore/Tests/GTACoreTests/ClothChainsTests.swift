import Foundation
import XCTest
@testable import GTACore

final class ClothChainsTests: XCTestCase {
    /// Hips, legs and head with the joints of the character workshop: eight chains of three, one sleeve, one lock, a face.
    private static let nodes: [Rig.Node] = {
        var out: [Rig.Node] = []
        func add(_ name: String, _ parent: Int, _ x: Double, _ y: Double, _ z: Double) -> Int {
            out.append(Rig.Node(name: name, parent: parent, position: SIMD3(x, y, z), turn: Rotation3()))
            return out.count - 1
        }
        let hips = add("mixamorig:Hips", -1, 0, 1, 0), head = add("mixamorig:Head", hips, 0, 0.55, 0)
        for (side, x) in [("Left", 0.10), ("Right", -0.10)] {
            let up = add("mixamorig:\(side)UpLeg", hips, x, -0.06, 0), knee = add("mixamorig:\(side)Leg", up, 0, -0.42, 0.01)
            _ = add("mixamorig:\(side)Foot", knee, 0, -0.42, -0.01)
        }
        for c in 0..<8 {
            let a = (Double(c) + 0.5) * .pi / 4
            var parent = add(String(format: "cloth_tunic_%02d_0", c), hips, sin(a) * 0.19, 0.03, cos(a) * 0.16)
            for l in 1..<3 { parent = add(String(format: "cloth_tunic_%02d_%d", c, l), parent, sin(a) * 0.03, -0.29, cos(a) * 0.03) }
        }
        _ = add("cloth_sleeve_L", hips, 0.3, 0.3, 0)
        _ = add("hair_back", head, 0, 0.05, -0.08)
        _ = add("face_jaw", head, 0, 0.03, 0.02)
        for (s, x) in [("L", 0.033), ("R", -0.033)] {
            _ = add("face_lid_\(s)", head, x, 0.08, 0.075)
            _ = add("face_eye_\(s)", head, x, 0.08, 0.075)
            _ = add("face_brow_\(s)", head, x, 0.095, 0.09)
            _ = add("face_mouth_\(s)", head, x * 0.8, 0.02, 0.085)
        }
        return out
    }()
    private func make() throws -> (Rig, ClothChains) {
        let rig = Rig(Self.nodes)
        return (rig, try XCTUnwrap(ClothChains(rig, bind: Rig(Self.nodes))))
    }
    private func stride(_ rig: Rig, _ t: Double) {
        rig["LeftUpLeg"]!.turn = Rotation3(axis: .right, -0.45 * sin(t * 5.4))
        rig["RightUpLeg"]!.turn = Rotation3(axis: .right, 0.45 * sin(t * 5.4))
        rig["LeftLeg"]!.turn = Rotation3(axis: .right, 0.35 * max(0, cos(t * 5.4)))
        rig.root.position = Triple(0, 0, t * 1.4)
    }

    func testAModelWithoutTheJointsHasNoCloth() {
        let plain = Array(Self.nodes.prefix(8))
        XCTAssertNil(ClothChains(Rig(plain), bind: Rig(plain)))
        XCTAssertNil(Face(Rig(plain), bind: Rig(plain)))
    }

    func testStillClothKeepsTheShapeOfTheFile() throws {
        let (rig, cloth) = try make(), bind = Rig(Self.nodes)
        for _ in 0..<240 { cloth.update(1 / 60) }
        rig.root.refresh()
        for name in cloth.names { XCTAssertLessThan(rig[name]!.world.position.distance(to: bind[name]!.world.position), 0.05, name) }
    }

    /// How far each place of the skirt is from its place in the bind pose, seen from the hips: the worst on his left and on his right.
    private func bulge(_ rig: Rig, _ cloth: ClothChains, _ bind: Rig, _ first: [Triple]) throws -> (left: Double, right: Double, where: String) {
        rig.root.refresh()
        let now = try XCTUnwrap(rig["Hips"]).world.inverse, was = try XCTUnwrap(bind["Hips"]).world.inverse
        var out = (left: 0.0, right: 0.0, where: "")
        for (i, name) in cloth.names.enumerated() where name.hasPrefix("cloth_tunic") {
            for (p, q) in [(rig[name]!.world.position, bind[name]!.world.position), (cloth.ends[i], first[i])] {
                let place = was.point(q), away = now.point(p).distance(to: place)
                if away > max(out.left, out.right) { out.where = name }
                if place.x > 0 { out.left = max(out.left, away) } else { out.right = max(out.right, away) }
            }
        }
        return out
    }

    /// A robe at rest hangs as it was cut. A guard that pushes a chain to the wrong side of a thigh shows here as a lump on one hip.
    func testStandingTheRobeHasNoBulge() throws {
        let airs = [Point3(x: 0, y: 0, z: 0), Point3(x: 1, y: 0, z: 0), Point3(x: -1, y: 0, z: 0), Point3(x: 0, y: 0, z: 1), Point3(x: 0, y: 0, z: -1)]
        for heading in [0, 1.3, 4.07] {
            for air in airs {
                let limit = air.x == 0 && air.z == 0 ? 0.04 : 0.13   // eight chains sway in a light air; the woven robe has to keep to 4 cm
                let (rig, cloth) = try make(), bind = Rig(Self.nodes)
                cloth.update(0)
                let first = cloth.ends
                rig.root.turn = Rotation3(yaw: heading)
                for _ in 0..<180 { cloth.update(1 / 60, wind: air) }
                let b = try bulge(rig, cloth, bind, first)
                XCTAssertLessThan(max(b.left, b.right), limit, "\(b.where), heading \(heading), wind \(air)")
                if air.x == 0, air.z == 0 { XCTAssertEqual(b.left, b.right, accuracy: 0.005, "one side hangs otherwise than the other") }
            }
            for name in ["heroi", "andre", "joao", "tiago", "simao"] {
                guard let data = try? Repo.data("ios/oficina-privada/novo/\(name).glb") else { continue }
                let model = try SkinnedModel(glb: data, walk: name == "simao" ? "simao-walk-r11" : "walk"), bind = model.makeRig()
                guard bind["cloth_tunic_00_3"] == nil else { continue }   // woven: ClothSheetTests measures those, in metres
                guard let still = ClothChains(model.makeRig(), bind: bind) else { continue }
                still.update(0)
                for air in airs {
                    let body = try XCTUnwrap(HeroBody(model, bearing: name == "heroi" ? .command : .recorded, ground: { _, _ in 0 }))
                    let cloth = try XCTUnwrap(ClothChains(body.rig, bind: bind))
                    var s = HeroPoseState()
                    s.heading = heading; s.wind = air
                    for _ in 0..<180 { body.update(1 / 60, s); cloth.update(1 / 60, wind: air) }
                    let woven = bind["cloth_tunic_00_3"] != nil, limit = woven || (air.x == 0 && air.z == 0) ? 0.04 : 0.065
                    let b = try bulge(body.rig, cloth, bind, still.ends)
                    XCTAssertLessThan(max(b.left, b.right), limit, "\(name), \(b.where), heading \(heading), wind \(air)")
                }
            }
        }
    }

    func testOnASeatTheSkirtLiesOnTheThighsAndFallsFromTheKnees() throws {
        let (rig, cloth) = try make()
        for frame in 0..<150 {
            let turn = min(1, Double(frame) / 40) * 1.5
            for side in ["Left", "Right"] {
                rig["\(side)UpLeg"]!.turn = Rotation3(axis: .right, -turn)
                rig["\(side)Leg"]!.turn = Rotation3(axis: .right, turn)
            }
            cloth.update(1 / 60)
        }
        rig.root.refresh()
        let knee = rig["LeftLeg"]!.world.position, end = cloth.ends[try XCTUnwrap(cloth.names.firstIndex(of: "cloth_tunic_00_2"))]
        let fold = rig["cloth_tunic_00_2"]!.world.position
        XCTAssertGreaterThan(fold.z, knee.z - 0.12, "the cloth reaches the knees")
        XCTAssertGreaterThan(fold.y, knee.y - 0.06, "it lies on the thigh, not under it")
        XCTAssertLessThan(end.y, fold.y - 0.12, "and it falls from there")
        for name in cloth.names where name.hasPrefix("cloth_tunic") { XCTAssertLessThan(rig[name]!.world.position.y, 1.2, name) }
    }

    func testTheSameFramesGiveTheSameCloth() throws {
        func run() throws -> [Triple] {
            let (rig, cloth) = try make()
            for i in 0..<300 { stride(rig, Double(i) / 60); cloth.update(1 / 60, wind: Point3(x: 2, y: 0, z: -1)) }
            return cloth.ends
        }
        XCTAssertEqual(try run(), try run())
    }

    func testTheRateOfTheScreenHardlyChangesTheCloth() throws {
        func run(_ rate: Double) throws -> [Triple] {
            let (rig, cloth) = try make()
            for i in 0...Int(3 * rate) { stride(rig, Double(i) / rate); cloth.update(i == 0 ? 0 : 1 / rate) }
            return cloth.ends
        }
        let slow = try run(30), quick = try run(120)
        for (a, b) in zip(slow, quick) { XCTAssertLessThan(a.distance(to: b), 0.06) }
    }

    func testTheLegsStayUnderTheSkirt() throws {
        let (rig, cloth) = try make()
        // He sits down: both thighs come up to the front, the shins hang.
        for i in 0..<180 {
            let k = min(1, Double(i) / 60) * 1.45
            for s in ["Left", "Right"] { rig[s + "UpLeg"]!.turn = Rotation3(axis: .right, -k); rig[s + "Leg"]!.turn = Rotation3(axis: .right, k) }
            cloth.update(1 / 60)
        }
        rig.root.refresh()
        for (name, end) in zip(cloth.names, cloth.ends) where name.hasPrefix("cloth_tunic") {
            for s in ["Left", "Right"] {
                let a = rig[s + "UpLeg"]!.world.position, b = rig[s + "Leg"]!.world.position, d = b - a, t = clamp((end - a).dot(d) / d.dot(d))
                XCTAssertGreaterThan((end - a - d * t).length, 0.055, "\(name) inside the thigh")
            }
        }
        // The front of the skirt lies over the knees instead of hanging through them.
        let front = zip(cloth.names, cloth.ends).first { $0.0 == "cloth_tunic_00_1" }!.1
        XCTAssertGreaterThan(front.z, 0.25)
    }

    func testAJumpToAnotherPlaceDoesNotTearIt() throws {
        let (rig, cloth) = try make()
        for i in 0..<60 { stride(rig, Double(i) / 60); cloth.update(1 / 60) }
        rig.root.position = Triple(80, 3, -40)
        cloth.update(1 / 60)
        for e in cloth.ends { XCTAssertLessThan(e.distance(to: Triple(80, 3.6, -40)), 1.2) }
    }

    func testTurnsStaySoundInAStorm() throws {
        let (rig, cloth) = try make()
        for i in 0..<600 {
            stride(rig, Double(i) / 20)
            rig.root.turn = Rotation3(yaw: Double(i) * 0.21)
            cloth.update([0, 0.004, 0.016, 0.05, 0.3][i % 5], wind: Point3(x: 25 * sin(Double(i)), y: 6, z: -18))
            for name in cloth.names {
                let q = rig[name]!.turn, l = (q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w).squareRoot()
                XCTAssertEqual(l, 1, accuracy: 1e-6)
            }
        }
    }

    func testHeBlinksAndSpeaks() throws {
        let rig = Rig(Self.nodes), face = try XCTUnwrap(Face(rig, bind: Rig(Self.nodes), seed: 3))
        func closed() -> Double { let q = rig["face_lid_L"]!.turn; return 2 * acos(min(1, abs(q.w))) }
        var blinks = 0, was = false
        for _ in 0..<1800 {
            face.update(1 / 60, speech: 0)
            let now = closed() > 0.5
            if now && !was { blinks += 1 }
            was = now
        }
        XCTAssertTrue((5...14).contains(blinks), "\(blinks) blinks in 30 s")
        XCTAssertEqual(rig["face_jaw"]!.turn.w, 1, accuracy: 1e-6)
        for _ in 0..<30 { face.update(1 / 60, speech: 1) }
        rig.root.refresh()
        let chin = rig["face_jaw"]!.world.point(Triple(0, -0.04, 0.07))
        XCTAssertLessThan(chin.y, 1.55 + 0.03 - 0.04 - 0.005, "the chin goes down, not up")
        for _ in 0..<120 { face.update(1 / 60, speech: 0) }
        XCTAssertEqual(rig["face_jaw"]!.turn.w, 1, accuracy: 1e-4)
        // The upper lid comes down.
        for _ in 0..<2 { face.update(1 / 60, speech: 0, closed: 1) }
        rig.root.refresh()
        XCTAssertLessThan(rig["face_lid_L"]!.world.point(Triple(0, 0.004, 0.0125)).y, 1.63 - 0.002)
    }

    func testHisEyesFollowAFriendAndStopAtTheCorner() throws {
        let rig = Rig(Self.nodes), face = try XCTUnwrap(Face(rig, bind: Rig(Self.nodes)))
        rig.root.turn = Rotation3(yaw: 1.1)
        func ahead(_ target: Point3?) -> (Triple, Triple) {
            for _ in 0..<60 { rig.root.refresh(); face.update(1 / 60, speech: 0, gaze: target) }
            rig.root.refresh()
            let eye = rig["face_eye_L"]!.world
            return (eye.position, eye.turn.turning(Triple(0, 0, 1)))
        }
        let (from, straight) = ahead(nil), front = rig.root.world.turn.turning(Triple(0, 0, 1))
        XCTAssertGreaterThan(straight.dot(front), cos(2.5.radians))
        let side = rig.root.world.turn.turning(Triple(0.3, 0.05, 1).unit), friend = from + side * 2
        XCTAssertGreaterThan(ahead(Point3(friend)).1.dot(side), cos(3.0.radians), "he looks at him")
        let far = rig.root.world.turn.turning(Triple(1, 0, 0.2).unit)
        XCTAssertGreaterThan(ahead(Point3(from + far * 2)).1.dot(front), cos(27.0.radians), "no eye turns out of its socket")
    }

    /// The private models, where they are: names, order and parents are those that the layers know, and the new joints fit in the shader.
    /// All five have new bodies: the same bones in other proportions. The friends also rest with their arms at another angle.
    func testTheNewModelsKeepTheOldSkeleton() throws {
        for (new, old, clip) in [("heroi", "heroi", "walk"), ("andre", "andre-fina", "walk"), ("joao", "joao-fina", "walk"), ("tiago", "tiago-fina", "walk"), ("simao", "simao-fina", "simao-walk-r11")] {
            for far in ["", "-4096", "-medio", "-longe"] {
                let isHero = new == "heroi"
                guard let data = try? Repo.data("ios/oficina-privada/novo/\(isHero ? "" : "discipulos/")\(new)\(far).glb"),
                      let before = try? Repo.data(isHero ? "ios/PrivateAssets/heroi.glb" : "ios/oficina-privada/antigos/\(old).glb") else { continue }
                let a = try SkinnedModel(glb: before, walk: clip), b = try SkinnedModel(glb: data, walk: clip)
                XCTAssertLessThanOrEqual(b.jointCount, 256)
                XCTAssertEqual(b.duration, a.duration, accuracy: 1e-3, new)
                let was = a.makeRig(), now = b.makeRig()
                for joint in was.joints where joint.name.hasPrefix("mixamorig") && !joint.name.contains("HandIndex") && !joint.name.contains("HandMiddle") && !joint.name.contains("HandRing") && !joint.name.contains("HandPinky") && !joint.name.contains("HandThumb") {
                    let same = try XCTUnwrap(now.joints.first { $0.name == joint.name }, "\(new) lost \(joint.name)")
                    let isFree = ["Arm", "Hand", "_End"].contains { joint.name.contains($0) }
                    if isHero || !isFree { XCTAssertLessThan(same.world.position.distance(to: joint.world.position), 0.16, "\(new) \(joint.name)") }
                    // The node above the hips has the name of the file it came from.
                    if joint.parent?.name.hasPrefix("mixamorig") == true { XCTAssertEqual(same.parent?.name, joint.parent?.name) }
                }
                XCTAssertNotNil(ClothChains(now, bind: b.makeRig()), new)
                XCTAssertNotNil(Face(now, bind: b.makeRig()), new)
                for v in b.vertices { XCTAssertEqual(v.weights.x + v.weights.y + v.weights.z + v.weights.w, 1, accuracy: 1e-3) }
                XCTAssertNotNil(b.baseColor); XCTAssertNotNil(b.normalMap); XCTAssertNotNil(b.roughness)
                XCTAssertNotNil(HeroBody(b, bearing: new == "heroi" ? .command : .recorded, ground: { _, _ in 0 }), "\(new) has all the joints that the layers need")
            }
        }
    }
}

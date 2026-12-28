import Foundation
import XCTest
@testable import GTACore

/// The face while nothing moves it, and that everything else goes on from there.
final class FaceRestTests: XCTestCase {
    private static let nodes: [Rig.Node] = {
        var out = [Rig.Node(name: "mixamorig:Head", parent: -1, position: SIMD3(0, 1.6, 0), turn: Rotation3())]
        func add(_ name: String, _ x: Double, _ y: Double, _ z: Double) { out.append(Rig.Node(name: name, parent: 0, position: SIMD3(x, y, z), turn: Rotation3())) }
        add("face_jaw", 0, 0.03, 0.02)
        for (s, x) in [("L", 0.029), ("R", -0.029)] {
            add("face_lid_\(s)", x, 0.08, 0.075)
            add("face_eye_\(s)", x, 0.08, 0.075)
            add("face_brow_\(s)", x, 0.095, 0.092)
            add("face_mouth_\(s)", x * 0.9, 0.015, 0.104)
        }
        return out
    }()
    /// Degrees that a joint has turned about `axis` since the pose of the file.
    private func turned(_ rig: Rig, _ name: String, _ bind: Rig, about axis: Triple = .right) -> Double {
        let q = (rig[name]!.turn * bind[name]!.turn.inverse).normalized, s = q.w < 0 ? -1.0 : 1.0
        return 2 * atan2(s * Triple(q.x, q.y, q.z).dot(axis), s * q.w) * 180 / .pi
    }
    private func still(_ rest: Face.Rest) throws -> (Rig, Rig, Face) {
        let rig = Rig(Self.nodes), bind = Rig(Self.nodes)
        return (rig, bind, try XCTUnwrap(Face(rig, bind: bind, rest: rest)))
    }
    private static let faces: [(String, Face.Rest)] = [("jesus", .calm)] + Disciple.Name.allCases.map { ($0.rawValue, $0.rest) }

    func testAtRestTheLidsStandBetweenTheStareOfTheFileAndClosed() throws {
        for (name, rest) in Self.faces {
            let (rig, bind, face) = try still(rest)
            for _ in 0..<60 {
                face.update(1 / 60, speech: 0)
                for s in "LR" {
                    let lid = turned(rig, "face_lid_\(s)", bind)
                    XCTAssertGreaterThan(lid, 2, "\(name) stares"); XCTAssertLessThan(lid, 9, "\(name) sleeps")
                }
            }
        }
        XCTAssertGreaterThan(Face.Rest.calm.lids, 5)
    }

    func testTheBrowsLetGoAndTheCornersOfTheMouthRise() throws {
        let (rig, bind, face) = try still(.calm)
        face.update(1 / 60, speech: 0)
        rig.root.refresh(); bind.root.refresh()
        for (s, side) in [("L", 1.0), ("R", -1.0)] {
            // Millimetres that a point of the brow goes up, `x` metres from its joint towards his ear.
            func up(_ x: Double) -> Double { (rig["face_brow_\(s)"]!.world.point(Triple(side * x, 0, 0)).y - bind["face_brow_\(s)"]!.world.point(Triple(side * x, 0, 0)).y) * 1000 }
            XCTAssertGreaterThan(up(0), 2); XCTAssertLessThan(up(0), 5, "he is not surprised")
            XCTAssertGreaterThan(up(-0.015), up(0.015) + 3, "the inner end is let go, on both sides")
            let corner = (rig["face_mouth_\(s)"]!.world.position.y - bind["face_mouth_\(s)"]!.world.position.y) * 1000
            XCTAssertGreaterThan(corner, 3); XCTAssertLessThan(corner, 7, "less than a smile: from there on his lips part")
        }
    }

    /// Seen from the front the shade of his nose lies on the inner whites, and straight eyes looked crossed and lowered.
    func testLookingAtNobodyHisEyesRestOnTheHorizonAndWithSomebodyBothGoToHim() throws {
        let (rig, bind, face) = try still(.calm), ahead = Triple(0, 0, 1)
        /// Degrees that the eye of a side looks outwards and up, over the small steps that eyes always make.
        func looks(_ s: String, _ side: Double, at gaze: Point3?) -> (out: Double, up: Double) {
            var sum = Triple(0, 0, 0)
            for i in 0..<1200 {
                rig.root.refresh(); face.update(1 / 60, speech: 0, gaze: gaze); rig.root.refresh()
                if i > 60 { sum = sum + (rig["face_eye_\(s)"]!.world.turn * bind["face_eye_\(s)"]!.world.turn.inverse).turning(ahead) }
            }
            return (atan2(sum.x * side, sum.z) * 180 / .pi, atan2(sum.y, hypot(sum.x, sum.z)) * 180 / .pi)
        }
        for (s, side) in [("L", 1.0), ("R", -1.0)] {
            let far = looks(s, side, at: nil), near = looks(s, side, at: Point3(Triple(0, 1.68, 3)))
            print("\(s): \(far.out) degrees outwards and \(far.up) up at rest, \(near.out) and \(near.up) with somebody")
            XCTAssertGreaterThan(far.out, 1.5); XCTAssertLessThan(far.out, 5, "not wall-eyed"); XCTAssertGreaterThan(far.up, 1.5); XCTAssertLessThan(far.up, 5)
            XCTAssertLessThan(abs(near.out), 1.5, "he looks at him with both eyes"); XCTAssertLessThan(abs(near.up), 1.5)
        }
    }

    func testABlinkClosesFullyFromTheRestAndNoFurtherThanBefore() throws {
        for (name, rest) in Self.faces {
            let (rig, bind, face) = try still(rest)
            var most = 0.0, least = 90.0
            for _ in 0..<3600 { face.update(1 / 120, speech: 0); let l = turned(rig, "face_lid_L", bind); most = max(most, l); least = min(least, l) }
            XCTAssertEqual(most, 33, accuracy: 0.05, name)
            XCTAssertGreaterThan(least, rest.lids - 1.5, "\(name) opens no wider after a blink")
            // Asleep: closed and still.
            for i in 0..<600 {
                face.update(1 / 60, speech: 0, closed: 1, gaze: Point3(x: 0, y: i % 200 < 100 ? 9 : -9, z: 3))
                XCTAssertEqual(turned(rig, "face_lid_R", bind), 33, accuracy: 0.05, name)
            }
        }
    }

    func testTheLidsGoWithTheEyes() throws {
        for (name, rest) in Self.faces {
            let (rig, bind, face) = try still(rest)
            func lid(_ y: Double) -> Double {
                var out = 0.0, n = 0.0
                for i in 0..<240 {
                    rig.root.refresh(); face.update(1 / 60, speech: 0, gaze: Point3(x: 0, y: y, z: 4))
                    let l = turned(rig, "face_lid_L", bind)
                    if i > 60, l < 25 { out += l; n += 1 }
                }
                return out / max(1, n)
            }
            let level = lid(1.68), high = lid(4), low = lid(-2)
            XCTAssertLessThan(high, level - 4, "\(name) looks up"); XCTAssertGreaterThan(low, level + 10, "\(name) looks down: the lids follow, or white shows above the iris")
        }
    }

    func testSpeechStillMovesWhatItMoved() throws {
        let (rig, bind, face) = try still(.calm), (plain, _, old) = try still(.sculpted)
        for i in 0..<600 {
            let loud = Face.murmur(Double(i) / 60)
            face.update(1 / 60, speech: loud); old.update(1 / 60, speech: loud)
            XCTAssertEqual(turned(rig, "face_jaw", bind), turned(plain, "face_jaw", bind), accuracy: 1e-9)
            for (part, base) in [("face_brow_L", Face.Rest.calm.brows), ("face_mouth_R", Face.Rest.calm.corners)] {
                let now = rig[part]!.position, was = plain[part]!.position
                XCTAssertEqual((now.y - was.y) * 1000, base, accuracy: 1e-6, "the same way, from the rest on")
                XCTAssertEqual(now.z, was.z, accuracy: 1e-9)
            }
        }
    }

    func testWithoutARestTheFaceIsTheOneOfTheFile() throws {
        let (rig, bind, face) = try still(.sculpted)
        face.update(1 / 60, speech: 0)
        for (now, was) in zip(rig.joints, bind.joints) { XCTAssertEqual(now.position, was.position, now.name) }
        XCTAssertEqual(turned(rig, "face_lid_L", bind), 0, accuracy: 0.5)
        XCTAssertEqual(turned(rig, "face_brow_L", bind, about: Triple(0, 0, 1)), 0, accuracy: 1e-6)
    }

    func testNoTwoFacesAreAlike() {
        for (i, a) in Self.faces.enumerated() { for b in Self.faces[(i + 1)...] { XCTAssertNotEqual(a.1, b.1, "\(a.0) and \(b.0)") } }
    }

    // MARK: The private bodies

    private func model(_ file: String) throws -> SkinnedModel {
        guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
        return try SkinnedModel(glb: data, walk: "walk")
    }
    private func parts(_ v: SkinnedVertex) -> [(joint: Int, weight: Double)] {
        zip(0..<4, [v.weights.x, v.weights.y, v.weights.z, v.weights.w]).filter { $0.1 > 0 }.map { (Int(v.joints[$0.0]), Double($0.1)) }
    }
    private func place(_ v: SkinnedVertex, _ model: SkinnedModel, _ rig: Rig) -> Triple {
        parts(v).reduce(Triple(0, 0, 0)) { sum, part in
            let q = model.inverseBind[part.joint].point(Float3(v.px, v.py, v.pz))
            return sum + rig.joints[model.joints[part.joint]].world.point(Triple(Double(q.x), Double(q.y), Double(q.z))) * part.weight
        }
    }
    /// How many millimetres of the iris the upper lid covers, seen from the front. The iris is as far from the middle of the eye as its picture has it: 5.9 mm.
    private func covered(_ model: SkinnedModel, _ rig: Rig, _ side: String) -> Double {
        rig.root.refresh()
        let lid = model.jointNames.firstIndex(of: "face_lid_\(side)")!, eye = rig["face_eye_\(side)"]!.world.position
        // The edge of the upper lid is the lowest of what the lid moves most, over the pupil.
        var edge = Double.infinity
        for v in model.vertices {
            guard parts(v).contains(where: { $0.joint == lid && $0.weight > 0.6 }) else { continue }
            let p = place(v, model, rig)
            if abs(p.x - eye.x) < 0.004 { edge = min(edge, p.y) }
        }
        return 5.9 - (edge - eye.y) * 1000
    }

    func testTheUpperLidCoversTheTopOfTheIris() throws {
        for file in ["jesus-4096", "jesus"] {
            let m = try model(file), rig = m.makeRig(), face = try XCTUnwrap(Face(rig, bind: m.makeRig(), rest: .calm))
            let stare = covered(m, rig, "L")
            face.update(1 / 60, speech: 0)
            for s in ["L", "R"] {
                let now = covered(m, rig, s)
                print("\(file) \(s): \(stare) mm of the iris covered in the file, \(now) at rest")
                XCTAssertGreaterThan(now, stare + 0.8, file)
            }
        }
    }

    /// A quarter of the skin of a face goes with the neck. Eyes that go with the head alone stood out of it like white balls when he bent over somebody or prayed.
    func testTheEyesStayInTheFaceWhenTheHeadTurns() throws {
        let painted = try model("jesus-medio")
        XCTAssertNil(painted.neckAtEyes, "its eyes are painted")
        for file in ["jesus-4096", "jesus", "simao", "andre", "tiago", "joao"] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
            let m = try SkinnedModel(glb: data, walk: file == "simao" ? "simao-walk-r11" : "walk"), rig = m.makeRig(), bind = m.makeRig(), neck = try XCTUnwrap(m.neckAtEyes)
            XCTAssertTrue((0.1...0.3).contains(neck), "\(file) \(neck)")
            let face = try XCTUnwrap(Face(rig, bind: m.makeRig(), neck: neck)), head = rig["Head"]!, still = head.turn
            bind.root.refresh()
            let own = Set(m.jointNames.indices.filter { m.jointNames[$0].hasPrefix("face_") }), names = ["face_eye_L", "face_eye_R"]
            // The skin around the balls that nothing in the face moves, and how far from the middle of the eye it lies.
            let near = m.vertices.filter { v in !parts(v).contains { own.contains($0.joint) } }.compactMap { v -> (SkinnedVertex, String, Double)? in
                let p = place(v, m, bind)
                return names.map { (v, $0, p.distance(to: bind[$0]!.world.position)) }.first { $0.2 < 0.019 }
            }
            XCTAssertGreaterThan(near.count, 40, file)
            var worst = 0.0
            for (nod, side) in [(22.0, 0.0), (-22, 0), (0, 40), (0, -40), (15, 30), (-15, -30)] {
                head.turn = still
                rig.root.refresh()
                // Turned in the world, so that a nod is a nod, however the joint of the head lies.
                let back = head.parent!.world.turn.inverse, wanted = Rotation3(yaw: side.radians) * Rotation3(axis: .right, nod.radians) * head.world.turn
                head.turn = (back * wanted).normalized
                rig.root.refresh(); face.update(1 / 60, speech: 0); rig.root.refresh()
                for (v, eye, far) in near { worst = max(worst, abs(place(v, m, rig).distance(to: rig[eye]!.world.position) - far) * 1000) }
            }
            print("\(file): \(neck) of the skin goes with the neck, the eyes move \(worst) mm in the face")
            XCTAssertLessThan(worst, 2, file)
        }
    }

    func testTheBodiesGetTheirOwnFaces() throws {
        for (file, bearing, rest) in [("jesus-4096", Bearing.command, Face.Rest.calm), ("jesus", .command, .calm), ("jesus-medio", .command, Face.Rest.calm.painted), ("jesus", .recorded, .sculpted)] {
            // Outside of the assertion: there a skip for want of the private model would count as a failure.
            let m = try model(file)
            XCTAssertEqual(try XCTUnwrap(HeroBody(m, bearing: bearing, ground: { _, _ in 0 })?.face).rest, rest, file)
        }
        XCTAssertEqual(Face.Rest.calm.painted.lids, 0, "painted eyes are half closed already")
        for name in Disciple.Name.allCases {
            guard let data = try? Repo.data("ios/PrivateAssets/\(name.rawValue).glb") else { throw XCTSkip("no private model here") }
            let m = try SkinnedModel(glb: data, walk: name.clip)
            XCTAssertEqual(try XCTUnwrap(Disciple(name, m, wake: SwimWake(Street.village.terrain) { _, _, _ in 0 }, ground: { _, _ in 0 })?.body.face).rest, name.rest)
        }
    }

    /// The brow of one side lies nearer to the nose than its eye: with one side alone all of them looked five degrees past everybody.
    func testTheyLookAtHimAndNotPastHim() throws {
        for file in ["jesus-4096", "jesus", "simao", "andre", "tiago", "joao"] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
            let m = try SkinnedModel(glb: data, walk: file == "simao" ? "simao-walk-r11" : "walk"), rig = m.makeRig(), bind = m.makeRig()
            bind.root.refresh()
            let face = try XCTUnwrap(Face(rig, bind: bind)), l = bind["face_eye_L"]!.world.position, r = bind["face_eye_R"]!.world.position, middle = (l + r) * 0.5
            // From eye to eye is his right hand, so this is straight ahead, whatever the brows do.
            let ahead = (l - r).unit.cross(.up).unit * ((bind["face_mouth_L"]!.world.position - middle).dot((l - r).unit.cross(.up)) < 0 ? -1 : 1)
            var sum = Triple(0, 0, 0)
            for i in 0..<1200 {
                rig.root.refresh(); face.update(1 / 60, speech: 0, gaze: Point3(middle + ahead * 3))
                rig.root.refresh()
                if i > 60 { sum = sum + (rig["face_eye_L"]!.world.turn * bind["face_eye_L"]!.world.turn.inverse).turning(ahead) }
            }
            let off = acos(min(1, sum.across(.up).unit.dot(ahead))) * 180 / .pi
            print("\(file): \(off) degrees past who stands before him")
            XCTAssertLessThan(off, 1.5, file)
        }
    }
}

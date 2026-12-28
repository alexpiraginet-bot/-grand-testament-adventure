import Foundation
import XCTest
@testable import GTACore

/// What the workshop hung on the legs although it belongs to the robe, on the plain figure of the cloth tests.
final class RobeLiningTests: XCTestCase {
    private let names = ["mixamorig:LeftUpLeg", "mixamorig:LeftLeg", "cloth_tunic_05_4", "cloth_tunic_05_5"]

    private func vertex(_ x: Double, _ y: Double, _ z: Double, on joint: UInt8) -> SkinnedVertex {
        SkinnedVertex(px: Float(x), py: Float(y), pz: Float(z), nx: 1, ny: 0, nz: 0, u: 0, v: 0, joints: SIMD4(UInt16(joint), 0, 0, 0), weights: Float4Packed(x: 1, y: 0, z: 0, w: 0))
    }
    private func bones() -> Rig {
        let rig = Rig(ClothSheetTests.nodes)
        rig.root.refresh()
        return rig
    }
    private let still = [Mat4](repeating: .identity, count: 4)

    func testTheLiningGoesWithTheRobeAndTheLegStays() {
        // The hem at 16 cm, the robe 20 cm from the middle. A lining lies a centimetre inside it, the calf around its bone.
        let robe = stride(from: 0.16, to: 0.60, by: 0.02).map { vertex(0.20, $0, 0, on: 3) }
        let lining = vertex(0.19, 0.30, 0, on: 1), calf = vertex(0.09 + 0.055, 0.17, 0, on: 1), bare = vertex(0.19, 0.08, 0, on: 1)
        let out = RobeLining.mended(robe + [lining, calf, bare], names: names, places: still, bones: bones())
        let n = robe.count
        XCTAssertEqual(out.moved, 1)
        XCTAssertEqual(out.vertices[n].joints.x, 3, "the lining still hangs on the shin")
        XCTAssertGreaterThan(out.vertices[n].weights.x, 0.95)
        XCTAssertEqual(out.vertices[n + 1].joints.x, 1, "the calf left the leg")
        XCTAssertEqual(out.vertices[n + 2].joints.x, 1, "under the hem nothing is a lining")
        XCTAssertEqual(RobeLining.hem(out.vertices, names: names), 0.16, accuracy: 1e-6)
    }

    func testWithoutARobeNothingChanges() {
        let plain = ["mixamorig:LeftUpLeg", "mixamorig:LeftLeg", "a", "b"], out = RobeLining.mended([vertex(0.19, 0.30, 0, on: 1)], names: plain, places: still, bones: bones())
        XCTAssertEqual(out.moved, 0)
        XCTAssertEqual(RobeLining.hem(out.vertices, names: plain), 0)
        XCTAssertTrue(RobeLining.legs(out.vertices, names: plain, places: still, bones: bones()).isEmpty)
    }

    /// On the ground first the shins are left out from the ankle up, then the feet, and nothing else. A tunic that ends at the knee covers nobody's shins.
    func testOnlyALongRobeCoversTheLegs() {
        let foot = [vertex(0.09, 0.05, 0, on: 1), vertex(0.12, 0.05, 0, on: 1), vertex(0.09, 0.09, 0, on: 1)], shin = [vertex(0.09, 0.30, 0, on: 1), vertex(0.12, 0.30, 0, on: 1), vertex(0.09, 0.34, 0, on: 1)]
        func robe(_ hem: Double) -> [SkinnedVertex] { [vertex(0.20, hem, 0, on: 3), vertex(0.24, hem, 0, on: 3), vertex(0.20, 0.60, 0, on: 3)] }
        let order: [UInt32] = [3, 4, 5, 0, 1, 2, 6, 7, 8]
        let long = RobeLining.inOrder(order, foot + shin + robe(0.04), names: names, places: still, bones: bones())
        XCTAssertEqual(long.indices, [6, 7, 8, 0, 1, 2, 3, 4, 5])
        XCTAssertEqual(long.down, 3)
        XCTAssertEqual(long.shins, 6)
        let short = RobeLining.inOrder(order, foot + shin + robe(0.45), names: names, places: still, bones: bones())
        XCTAssertEqual(short.indices, order)
        XCTAssertEqual(short.down, 9)
        XCTAssertEqual(short.shins, 9)
    }

    /// A calf that lies three centimetres behind its bone is found there, and one that lies around it keeps the shape of every man.
    func testALegIsFoundWhereItIs() throws {
        let cloth = [vertex(0.20, 0.3, 0, on: 3)]
        func shin(_ behind: Double) -> [SkinnedVertex] {
            (1..<20).flatMap { i in (0..<36).map { k in
                let t = Double(i) / 20, a = Double(k) * .pi / 18, r = 0.068 - 0.012 * t
                return vertex(0.09 + sin(a) * r, 0.52 - 0.42 * t, 0.01 - 0.02 * t + behind + cos(a) * r, on: 1)
            } }
        }
        let found = RobeLining.legs(cloth + shin(0.03), names: names, places: still, bones: bones()), leg = try XCTUnwrap(found["LeftLeg"])
        XCTAssertEqual(leg.aside.z, 0.03, accuracy: 0.008)
        XCTAssertEqual(leg.aside.x, 0, accuracy: 0.004)
        XCTAssertLessThan(leg.upper, 1.2)
        XCTAssertNil(found["RightLeg"])
        XCTAssertTrue(RobeLining.legs(cloth + shin(0), names: names, places: still, bones: bones()).isEmpty)
    }

    /// The joint matrices take along how deep the folds of the robe are. Whoever lays the robe over a saddle must not take that for a place:
    /// far from the middle of the world the robe of a rider was thrown away and stayed inside the donkey.
    func testTheRobeOfARiderLiesOverTheSaddleWhateverItsFolds() {
        let grip = PadGrip(seat: Double3(0, 1.05, 0), leftHand: Double3(0.1, 1.1, 0.4), rightHand: Double3(-0.1, 1.1, 0.4), leftKnee: Double3(0.3, 0.9, 0.2), rightKnee: Double3(-0.3, 0.9, 0.2))
        let place = Frame3(at: Double3(-300, 1.2, 392), turn: Rotation3(yaw: -0.7), size: 1)
        let rider = RidingSeat(place: place, grip: grip, stride: DonkeyStride(phase: 0, speed: 1, turn: 0, trot: 0)).rider(mount: 1, from: nil)
        let saddle = place * Frame3(at: Double3(rider.seat), turn: SaddleFrame.saddle(rider))
        let cloth = (-6...6).flatMap { x in (-6...2).map { y in vertex(Double(x) * 0.04, Double(y) * 0.04, 0.1, on: 2) } }, tunic = HeroTunic(cloth, names: names)
        let plain = tunic.drape(still, saddle.matrix, over: rider)
        XCTAssertGreaterThan(plain.count, 20)
        var folded = still
        for i in folded.indices { (folded[i].c0.w, folded[i].c2.w) = (0.02, 0.1) }
        XCTAssertEqual(tunic.drape(folded, saddle.matrix, over: rider), plain)
    }
}

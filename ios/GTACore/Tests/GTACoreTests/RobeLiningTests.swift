import Foundation
import XCTest
@testable import GTACore

/// What the workshop hung on the legs although it belongs to the robe, on the plain figure of the cloth tests.
final class RobeLiningTests: XCTestCase {
    private let names = ["mixamorig:LeftUpLeg", "mixamorig:LeftLeg", "cloth_tunic_05_4", "cloth_tunic_05_5"]

    private func vertex(_ x: Double, _ y: Double, _ z: Double, on joint: UInt8) -> SkinnedVertex {
        SkinnedVertex(px: Float(x), py: Float(y), pz: Float(z), nx: 1, ny: 0, nz: 0, u: 0, v: 0, joints: SIMD4(joint, 0, 0, 0), weights: Float4Packed(x: 1, y: 0, z: 0, w: 0))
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
}

import XCTest
@testable import GTACore

final class ShipwrightTests: XCTestCase {
    private func corners(_ m: HouseMesh) -> [Float3] {
        m.vertices.withUnsafeBytes { raw in
            (0..<m.vertices.count / SceneryFile.vertexStride).map { i in
                let at = i * SceneryFile.vertexStride
                func part(_ k: Int) -> Float { Float(UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: at + k * 2, as: UInt16.self))) / 65535 }
                return m.low + m.size * Float3(part(0), part(1), part(2))
            }
        }
    }

    func testHullsKeepTheShapeThatTheWaterAndTheFeetKnow() {
        for kind in Shipwright.Kind.allCases {
            let near = Shipwright.build(kind, isFine: true), far = Shipwright.build(kind, isFine: false)
            XCTAssertLessThan(near.triangles, 12000)
            XCTAssertLessThan(far.triangles, 1700)
            for m in [near, far] {
                // As long and as wide as the hull of the physics; only the stern post rises above.
                XCTAssertEqual(m.low.y, -0.36, accuracy: 0.12)
                XCTAssertEqual(m.low.y + m.size.y, 2.42, accuracy: 0.12)
                XCTAssertEqual(m.low.x + m.size.x, 4.33, accuracy: 0.12)
                XCTAssertEqual(m.low.x, -4.45, accuracy: 0.12)
                XCTAssertEqual(m.size.z, 2.4, accuracy: 0.32)
                let all = corners(m), high = all.filter { $0.y > 1.5 }
                XCTAssertFalse(high.isEmpty)
                XCTAssertTrue(high.allSatisfy { $0.x < -3.9 }, "só a popa sobe")
            }
            // The boards where the crew stands.
            let floor: Float = kind == .skiff ? 0.438 : 0.177
            XCTAssertTrue(corners(near).contains { abs($0.y - floor) < 0.004 && abs($0.x - 0.5) < 2.3 && abs($0.z) < 0.8 })
        }
    }

    /// A face that looks inwards would be a hole in the planks.
    func testOuterPlanksFaceTheWater() {
        let m = Shipwright.build(.working, isFine: true), at = corners(m)
        var out = 0, inward = 0
        for t in stride(from: 0, to: m.indices.count, by: 3) {
            let (a, b, c) = (at[Int(m.indices[t])], at[Int(m.indices[t + 1])], at[Int(m.indices[t + 2])]), mid = (a + b + c) / 3
            guard abs(mid.x) < 3, mid.y > -0.1, mid.y < 0.6, abs(mid.z) > Float(Shipwright.breadth(Double(mid.x))) * 0.9 else { continue }
            let n = cross(b - a, c - a)
            if n.z * mid.z > 0 { out += 1 } else { inward += 1 }
        }
        XCTAssertGreaterThan(out, 300)
    }

    func testEveryBoatInSightHasItsHull() {
        let poses = Fleet.plans.map { BoatPose(x: $0.x, y: 0, z: $0.z, yaw: $0.rot, pitch: 0, roll: 0) }, beach = Vec2(0, 350)
        let all = Shipwright.inSight(BoatPicture(poses: poses), landed: [poses[0]], cargo: [], beached: [], hero: beach, detail: 1)
        XCTAssertEqual(all.count, Fleet.plans.filter { hypot($0.x - beach.x, $0.z - beach.z) <= 286 }.count + 1)
        XCTAssertEqual(all.filter { $0.kind == .skiff }.count, 1)
        XCTAssertTrue(all.contains { $0.isFine } && all.contains { !$0.isFine })
    }
}

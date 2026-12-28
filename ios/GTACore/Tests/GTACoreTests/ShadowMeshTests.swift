import XCTest
@testable import GTACore

/// The cheaper shadow of the animals must fall on the same ground as the dear one.
final class ShadowMeshTests: XCTestCase {
    /// What the sun leaves dark, in squares of 4 thousandths of the file.
    static func shade(_ v: [SkinnedVertex], _ indices: [UInt32], sun: Double3) -> Set<SIMD2<Int32>> {
        let step = 0.004, flat = v.map { p -> Vec2 in Vec2((Double(p.px) - sun.x / sun.y * Double(p.py)) / step, (Double(p.pz) - sun.z / sun.y * Double(p.py)) / step) }
        var dark = Set<SIMD2<Int32>>()
        for t in stride(from: 0, to: indices.count, by: 3) {
            let a = flat[Int(indices[t])], b = flat[Int(indices[t + 1])], c = flat[Int(indices[t + 2])]
            func side(_ p: Vec2, _ q: Vec2, _ x: Double, _ z: Double) -> Double { (q.x - p.x) * (z - p.z) - (q.z - p.z) * (x - p.x) }
            for x in Int(min(a.x, b.x, c.x).rounded(.down))...Int(max(a.x, b.x, c.x).rounded(.up)) { for z in Int(min(a.z, b.z, c.z).rounded(.down))...Int(max(a.z, b.z, c.z).rounded(.up)) {
                let s = [side(a, b, Double(x), Double(z)), side(b, c, Double(x), Double(z)), side(c, a, Double(x), Double(z))]
                if s.allSatisfy({ $0 >= 0 }) || s.allSatisfy({ $0 <= 0 }) { dark.insert(SIMD2(Int32(x), Int32(z))) }
            } }
        }
        return dark
    }

    func testTheShadowOfAnAnimalIsTheSameWithFewerTriangles() throws {
        for (file, kind) in [("galinha-512", AnimalKind.chicken), ("galinha-1024", .chicken), ("jumento-512", .donkey), ("jumento-1024", .donkey)] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { continue }
            let model = try AnimalModel(kind, glb: data), few = model.shadowIndices
            var worst = 0.0
            for sun in [Double3(0.5, 0.7, 0.2), Double3(-0.1, 0.9, 0.3), Double3(0.8, 0.45, -0.3)] {
                let a = Self.shade(model.vertices, model.indices, sun: sun), b = Self.shade(model.vertices, few, sun: sun)
                worst = max(worst, Double(a.symmetricDifference(b).count) / Double(a.count))
            }
            print("SOMBRA \(file): \(model.indices.count / 3) triângulos, agora \(few.count / 3), diferença \(String(format: "%.1f", worst * 100)) %")
            XCTAssertLessThan(few.count, model.indices.count * 60 / 100, file)
            XCTAssertLessThan(worst, 0.045, file)
        }
    }

    func testWhatIsApartStaysApart() {
        func corner(_ x: Float, _ y: Float, _ bone: UInt16) -> SkinnedVertex {
            SkinnedVertex(px: x, py: y, pz: 0, nx: 0, ny: 0, nz: 1, u: 0, v: 0, joints: SIMD4(bone, 0, 0, 0), weights: Float4Packed(x: 1, y: 0, z: 0, w: 0))
        }
        let v = [corner(0, 0, 0), corner(0.001, 0, 0), corner(1, 0, 0), corner(0, 1, 0), corner(0.001, 0.001, 1)]
        XCTAssertEqual(ShadowMesh.indices(v, [0, 2, 3, 1, 2, 3, 0, 1, 3], cell: 0.01), [0, 2, 3], "a double and a line go away")
        XCTAssertEqual(ShadowMesh.indices(v, [4, 2, 3], cell: 0.01), [4, 2, 3], "another bone is another corner")
    }
}

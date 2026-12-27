import XCTest
@testable import GTACore

/// No corner of a figure may reach the painter without a direction: the light on it would be no number.
final class SurfaceNormalsTests: XCTestCase {
    private func corner(_ x: Float, _ y: Float, _ z: Float, _ n: Float3 = Float3(0, 0, 0)) -> SkinnedVertex {
        SkinnedVertex(px: x, py: y, pz: z, nx: n.x, ny: n.y, nz: n.z, u: 0, v: 0, joints: SIMD4(0, 0, 0, 0), weights: Float4Packed(x: 1, y: 0, z: 0, w: 0))
    }

    func testALostDirectionComesFromTheTriangle() {
        let v = SurfaceNormals.mended([corner(0, 0, 0), corner(1, 0, 0), corner(0, 1, 0, Float3(0, 1, 0)), corner(5, 5, 5)], [0, 1, 2, 3, 3, 3])
        XCTAssertEqual([v[0].nx, v[0].ny, v[0].nz], [0, 0, 1])
        XCTAssertEqual([v[2].nx, v[2].ny, v[2].nz], [0, 1, 0], "one that is there stays")
        XCTAssertEqual([v[3].nx, v[3].ny, v[3].nz], [0, 1, 0], "without an area it looks up")
    }

    func testNoFigureHasALostDirection() throws {
        var told: [String] = []
        // The eight of the private folder with the ten that everybody may have.
        let own = (try? JSONDecoder().decode([PersonSpec].self, from: Repo.data("ios/Dados/pessoas.json"))) ?? []
        let everyone = People.catalog.people.values.map { ($0, "public/") } + own.map { ($0, "ios/") }
        for (spec, folder) in everyone.sorted(by: { $0.0.id < $1.0.id }) { for detail in [PersonDetail.street, .portrait] {
            let id = spec.id
            guard let file = try? Repo.data(folder + (detail == .street ? spec.street : spec.full).url), let mesh = try? PersonMesh(file: file, spec: spec, detail: detail) else { continue }
            let surfaces = mesh.levels.flatMap { [$0.body, $0.face] }
            told.append("\(id) \(detail): \(surfaces.map { SurfaceNormals.lost($0.vertices).count })")
            for s in surfaces { XCTAssertEqual(SurfaceNormals.lost(SurfaceNormals.mended(s.vertices, s.indices)).count, 0, id) }
        } }
        let folder = Repo.root.appendingPathComponent("ios/PrivateAssets")
        for file in (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.sorted() ?? [] where file.hasSuffix(".glb") {
            let data = try Data(contentsOf: folder.appendingPathComponent(file))
            let isAnimal = file.hasPrefix("galinha") || file.hasPrefix("jumento")
            let v = isAnimal ? try AnimalModel(file.hasPrefix("galinha") ? .chicken : .donkey, glb: data).vertices : try SkinnedModel(glb: data).vertices
            XCTAssertEqual(SurfaceNormals.lost(v).count, 0, file)
        }
        XCTAssertFalse(told.isEmpty)
        print("SEM DIREÇÃO " + told.joined(separator: " | "))
    }
}

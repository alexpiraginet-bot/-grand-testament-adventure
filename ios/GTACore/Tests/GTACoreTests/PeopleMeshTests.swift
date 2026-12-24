import Foundation
import XCTest
@testable import GTACore

/// Written by ios/tools/gerar-referencias-pessoas.mjs, which runs the original TypeScript.
struct PeopleReference: Decodable {
    struct Dye: Decodable { let palette: Int; let count: Int; let samples: [[Double]] }
    struct Mesh: Decodable { let id: String; let street: [[Int]]; let full: [[Int]]; let dyes: [Dye] }
    struct Shot: Decodable { let level: Int; let root, joints: [Double]; let basket: [Double]? }
    struct Figure: Decodable { let id: String; let shots: [Shot] }
    struct Frame: Decodable {
        let dt, distance, attention, speed, stride, time, look: Double
        let gesture, lod, level: Int
        let joints: [Double]
    }
    struct Blend: Decodable { let id: String; let frames: [Frame] }
    struct Basket: Decodable { let kind: String; let level, count, indices, order: Int; let samples: [[Double]] }
    /// A row of words and numbers.
    enum Cell: Decodable {
        case number(Double), text(String)
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let v = try? c.decode(Double.self) { self = .number(v) } else { self = .text(try c.decode(String.self)) }
        }
        var number: Double { if case .number(let v) = self { return v } else { return .nan } }
        var int: Int { Int(number) }
        var text: String { if case .text(let v) = self { return v } else { return "" } }
    }
    struct Town: Decodable { let name: String; let stations: [[Cell]]; let obstacles, count, every: Int; let people: [[Double]] }
    struct Sample: Decodable { let frame: Int; let hero: [Double]; let near: [[Double]] }
    struct Walk: Decodable {
        let name: String, stops: [[Double]], seconds: Int, speed: Double, level: String, talk, friends: Int
        let events: [[Cell]], samples: [Sample]
    }
    struct Request: Decodable { let place: [Double]; let tries: [[Double]] }
    struct Scene: Decodable { let frame: Int; let seen: [[Int]]; let cargo: [[Cell]] }
    struct View: Decodable { let level: String; let place: [Double]; let frames: [Scene] }
    let views: [View]
    let meshes: [Mesh]
    let wardrobes: [[Int]]
    let poses: [Figure]
    let blend: Blend
    let baskets: [Basket]
    let towns: [Town]
    let walks: [Walk]
    let contacts: [[Double]]
    let requests: [Request]

    static let shared: PeopleReference = {
        let url = Bundle.module.url(forResource: "people", withExtension: "json", subdirectory: "Fixtures")!
        return try! JSONDecoder().decode(PeopleReference.self, from: Data(contentsOf: url))
    }()
}

enum People {
    static let catalog = try! PersonCatalog(json: Repo.data("src/data/portraits.json"))
    static func mesh(_ id: String, _ detail: PersonDetail) throws -> PersonMesh {
        let spec = catalog.people[id]!
        return try PersonMesh(file: Repo.data("public/" + (detail == .street ? spec.street : spec.full).url), spec: spec, detail: detail)
    }
}

/// As the web version turns sRGB into light, in double precision.
private func webLinear(_ hex: UInt32) -> SIMD3<Double> {
    func channel(_ shift: UInt32) -> Double {
        let c = Double(hex >> shift & 255) / 255
        return c < 0.04045 ? c * 0.0773993808 : pow(c * 0.9478672986 + 0.0521327014, 2.4)
    }
    return SIMD3(channel(16), channel(8), channel(0))
}
private let maleDyes = [0xF8F2DE, 0xAF7850, 0x839087, 0xA47D6E, 0x778595, 0xCCC5B2, 0x884930, 0xC1A766].map { webLinear($0) * 1.07 }
private let femaleDyes = [0xFFB2A4, 0xA5E5FD, 0xF1C888, 0xDBB790, 0xCCDFBF, 0xF3D8B6, 0xDBC3D0, 0xA0AC89].map { webLinear($0) * 1.18 }

/// The dyes of the web version, only to compare how much of them each vertex takes.
private func personDye(palette: Int, male: Bool) -> Float3 {
    let c = (male ? maleDyes : femaleDyes)[palette % 8]
    return Float3(Float(c.x), Float(c.y), Float(c.z))
}

final class PeopleMeshTests: XCTestCase {
    private func checksum<T>(_ list: [T]) -> Int { list.withUnsafeBytes { Int(crc32([UInt8]($0))) } }

    private func compare(_ mesh: PersonMesh, _ expected: [[Int]], _ id: String) {
        let surfaces = mesh.levels.flatMap { [$0.body, $0.face] }
        XCTAssertEqual(surfaces.count, expected.count, id)
        for (s, e) in zip(surfaces, expected) {
            let v = s.vertices
            XCTAssertEqual([v.count, s.indices.count], Array(e[0...1]), id)
            XCTAssertEqual(checksum(v.flatMap { [$0.px, $0.py, $0.pz] }), e[2], "\(id) positions")
            XCTAssertEqual(checksum(v.flatMap { [$0.nx, $0.ny, $0.nz] }), e[3], "\(id) normals")
            XCTAssertEqual(checksum(v.flatMap { [UInt16(($0.u * 65535).rounded()), UInt16(($0.v * 65535).rounded())] }), e[4], "\(id) uv")
            XCTAssertEqual(checksum(v.flatMap { [$0.joints.x, $0.joints.y, $0.joints.z, $0.joints.w].map { UInt8($0) } }), e[5], "\(id) joints")
            XCTAssertEqual(checksum(v.flatMap { [$0.weights.x, $0.weights.y, $0.weights.z, $0.weights.w].map { UInt8(($0 * 255).rounded()) } }), e[6], "\(id) weights")
            XCTAssertEqual(checksum(s.indices), e[7], "\(id) indices")
        }
    }

    func testStreetMeshesMatchTheOriginalReader() throws {
        XCTAssertEqual(PeopleReference.shared.meshes.count, 10)
        for e in PeopleReference.shared.meshes {
            let mesh = try People.mesh(e.id, .street), rig = People.catalog.people[e.id]!.rig
            XCTAssertEqual(mesh.levels.count, 3)
            compare(mesh, e.street, e.id)
            for dye in e.dyes {
                let body = mesh.levels[2].body, color = personDye(palette: dye.palette, male: rig.male)
                XCTAssertEqual(body.dye.count, dye.count)
                for s in dye.samples {
                    let k = body.dye[Int(s[0])], rgb = Float3(repeating: 1) + (color - 1) * k
                    for c in 0..<3 { near(Double(rgb[c]), s[c + 1], 1e-5, "\(e.id) dye \(dye.palette)") }
                }
            }
        }
    }

    /// GTACore/Fair/Cloth.swift: nobody is left in black, and those who share a dye are not all alike.
    func testClothesHaveTheColourOfWoolAndLinen() throws {
        for id in PersonCatalog.cast {
            let male = try XCTUnwrap(People.catalog.people[id]).rig.male
            var seen = Set<Int>(), banded = 0, skins = Set<Int>(), old = 0
            for k in 0..<80 {
                let c = clothLook(figure: id, palette: k % 8, male: male, id: k), mid = clothLook(figure: "", palette: k % 8, male: male, id: k).gain * 0.25
                let light = mid.x * 0.2126 + mid.y * 0.7152 + mid.z * 0.0722
                XCTAssertTrue(light > 0.13 && light < 0.75, "\(id) \(k): \(light)")
                XCTAssertTrue(c.gain.x > 0 && c.gain.x < 40 && c.mean > 0.02)
                seen.insert(Int(light * 1000))
                if c.hasBands { banded += 1 }
                XCTAssertTrue(c.skin >= 0.7 && c.skin <= 1.2 && c.grey >= 0 && c.grey < 0.9)
                XCTAssertTrue(c.lift >= 1 && c.lift < 5 && c.limb * c.lift > 0.1 && c.limb * c.lift < 0.25, id)
                skins.insert(Int(c.skin * 100))
                if c.grey > 0 { old += 1 }
            }
            XCTAssertGreaterThan(seen.count, 40)
            XCTAssertTrue(banded > 15 && banded < 65)
            XCTAssertTrue(skins.count > 25 && old > 8 && old < 40, "\(id): \(skins.count) \(old)")
        }
    }

    func testPortraitMeshesMatchTheOriginalReader() throws {
        for e in PeopleReference.shared.meshes { compare(try People.mesh(e.id, .portrait), e.full, e.id) }
    }

    func testEveryFigureOfTheCastHasItsFiles() throws {
        XCTAssertEqual(Set(PersonCatalog.cast).count, 10)
        for i in 0..<10 {
            let maps = People.catalog.person(model: i).maps
            for p in [maps.face, maps.smallFace, maps.light, maps.high, maps.ultra, maps.normal, maps.orm] {
                let data = try Repo.data("public/" + p.url)
                XCTAssertEqual(data.count, p.bytes)
                XCTAssertEqual([UInt8](data.prefix(4)), Array("RIFF".utf8))
            }
        }
    }

    func testDamagedArchivesAreRefused() throws {
        let spec = People.catalog.people["padeira"]!, good = try Repo.data("public/" + spec.street.url)
        XCTAssertThrowsError(try PersonMesh(file: good.dropLast(), spec: spec, detail: .street))
        XCTAssertThrowsError(try PersonMesh(file: good, spec: spec, detail: .portrait))
        for at in [3, 40, good.count / 2, good.count - 6] {
            var bad = good
            bad[at] ^= 0x55
            XCTAssertThrowsError(try PersonMesh(file: bad, spec: spec, detail: .street), "byte \(at)")
        }
        // stored block, a fixed block with a repeated run, and two ways of being wrong
        let stored: [UInt8] = [0x1F, 0x8B, 8, 0, 0, 0, 0, 0, 0, 3, 1, 3, 0, 0xFC, 0xFF, 97, 98, 99, 0xC2, 0x41, 0x24, 0x35, 3, 0, 0, 0]
        XCTAssertEqual(try gunzip(Data(stored), size: 3), Array("abc".utf8))
        XCTAssertThrowsError(try gunzip(Data(stored), size: 4))
        XCTAssertThrowsError(try gunzip(Data(stored.dropLast(9)), size: 3))
    }
}

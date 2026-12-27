import XCTest
@testable import GTACore

/// The houses are raised from the plans where people walk: these tests hold the walls to them.
final class HouseTests: XCTestCase {
    private static let homes = try! GameVillageTests.game().world.homes

    /// Places and light of a mesh, out of its records.
    private func unpack(_ m: HouseMesh) -> (places: [Float3], normals: [Float3], kinds: [UInt16], covers: [UInt8]) {
        var places: [Float3] = [], normals: [Float3] = [], kinds: [UInt16] = [], covers: [UInt8] = []
        m.vertices.withUnsafeBytes { raw in
            for i in 0..<raw.count / SceneryFile.vertexStride {
                func word(_ at: Int) -> UInt16 { raw.loadUnaligned(fromByteOffset: i * SceneryFile.vertexStride + at, as: UInt16.self) }
                let share = Float3(Float(word(0)), Float(word(2)), Float(word(4))) / 65535
                places.append(m.low + m.size * share)
                let u = Float(Int16(bitPattern: word(8))) / 32767, v = Float(Int16(bitPattern: word(10))) / 32767
                var n = Float3(u, v, 1 - abs(u) - abs(v))
                if n.z < 0 { (n.x, n.y) = ((1 - abs(v)) * (u < 0 ? -1 : 1), (1 - abs(u)) * (v < 0 ? -1 : 1)) }
                normals.append(n)
                kinds.append(word(6))
                covers.append(raw[i * SceneryFile.vertexStride + 15])
            }
        }
        return (places, normals, kinds, covers)
    }

    /// Where a ray from `a` along `way` meets the mesh, nearest first, with whether it was the front of the triangle.
    private func hits(_ m: HouseMesh, _ places: [Float3], _ a: Float3, _ way: Float3) -> [(far: Float, front: Bool)] {
        var out: [(far: Float, front: Bool)] = []
        for t in stride(from: 0, to: m.indices.count, by: 3) {
            let p = places[Int(m.indices[t])], u = places[Int(m.indices[t + 1])] - p, v = places[Int(m.indices[t + 2])] - p
            let q = cross(way, v), det = dot(u, q)
            if abs(det) < 1e-9 { continue }
            let s = a - p, x = dot(s, q) / det, r = cross(s, u), y = dot(way, r) / det, far = dot(v, r) / det
            if x >= 0 && y >= 0 && x + y <= 1 && far > 0 { out.append((far, det > 0)) }
        }
        return out.sorted { $0.far < $1.far }
    }

    private func place(_ h: Dwelling, _ x: Double, _ y: Double, _ z: Double) -> Float3 {
        let p = buildingPoint(h.plan, x, z)
        return Float3(Float(p.x), Float(h.plan.y + y), Float(p.z))
    }

    func testWallsStandWhereThePlanHasThemAndDoorsAreOpen() {
        for h in Self.homes.prefix(12) {
            for detail in [HouseDetail.fine, .plain] {
                let m = HouseBuilder.build([h], detail), places = unpack(m).places, d = h.plan.d / 2, what = "house \(h.id) \(detail)"
                let inward = place(h, 0, 0, 0) - place(h, 0, 0, 1)
                // Through the middle of the door one reaches the court without touching anything.
                let door = hits(m, places, place(h, h.gate.x, 1.2, d + 1), inward).first?.far ?? .infinity
                XCTAssertGreaterThan(door, 1.4, what)
                // Beside it stands the wall, no more than a hand from the plan.
                for x in [-h.plan.w / 2 + 0.6, h.plan.w / 2 - 0.6] {
                    if h.openings.contains(where: { $0.z == h.gate.z && abs($0.x - x) < $0.width / 2 + 0.3 }) { continue }
                    let wall = hits(m, places, place(h, x, 1.0, d + 1), inward).first
                    XCTAssertEqual(Double(wall?.far ?? 0), 1, accuracy: 0.08, what)
                    XCTAssertEqual(wall?.front, true, what)
                }
                // The roof carries who walks on it.
                let roof = h.roofs[0], above = hits(m, places, place(h, roof.x + 0.7, roof.top + 1, roof.z), Float3(0, -1, 0)).first
                XCTAssertEqual(Double(above?.far ?? 0), 1, accuracy: 0.03, what)
                // And so does the floor of the court.
                let court = hits(m, places, place(h, h.gate.x, 0.5, h.partition + 1.1), Float3(0, -1, 0)).first
                XCTAssertEqual(Double(court?.far ?? 0), 0.5, accuracy: 0.03, what)
            }
        }
    }

    func testEveryFaceLooksOutOfItsMatter() {
        for h in Self.homes.prefix(5) {
            for detail in HouseDetail.allCases {
                let m = HouseBuilder.build([h], detail), v = unpack(m)
                var wrong = 0
                for t in stride(from: 0, to: m.indices.count, by: 3) {
                    let i = (0..<3).map { Int(m.indices[t + $0]) }, face = cross(v.places[i[1]] - v.places[i[0]], v.places[i[2]] - v.places[i[0]])
                    if dot(face, face).squareRoot() < 2e-5 { continue }
                    if dot(face, v.normals[i[0]] + v.normals[i[1]] + v.normals[i[2]]) < 0 { wrong += 1 }
                }
                XCTAssertLessThan(Double(wrong), Double(m.triangles) * 0.004, "house \(h.id) \(detail): \(wrong) of \(m.triangles)")
                for k in v.kinds {
                    XCTAssertLessThan(Int(k & 15), Matter.allCases.count)
                    XCTAssertLessThan(Int(k >> 4 & 15), Matter.allCases.count)
                }
            }
        }
    }

    func testAPhoneCanAffordTheStreet() {
        let homes = Array(Self.homes.prefix(40)), n = homes.count
        let start = Date(), fine = HouseBuilder.build(homes, .fine), took = Date().timeIntervalSince(start)
        let plain = HouseBuilder.build(homes, .plain), far = HouseBuilder.build(homes, .far)
        print("casas: \(fine.triangles / n) triângulos de perto, \(plain.triangles / n) no meio, \(far.triangles / n) de longe; \(fine.vertices.count / n / 1024) kB; \(took / Double(n) * 1000) ms cada")
        XCTAssertLessThan(fine.triangles / n, 14000)
        XCTAssertLessThan(plain.triangles / n, 1500)
        XCTAssertLessThan(far.triangles / n, 160)
        // Nothing of a house leaves its lot by more than the ends of the beams, the threshold and the steps.
        for h in homes.prefix(10) {
            let m = HouseBuilder.build([h], .fine), room = Float((h.plan.w * h.plan.w + h.plan.d * h.plan.d).squareRoot()) / 2 + 0.6 + Float(h.steps.count) * 0.3
            for p in unpack(m).places { XCTAssertLessThan(max(abs(p.x - Float(h.plan.x)), abs(p.z - Float(h.plan.z))), room) }
        }
    }

    func testStonesNearWallsFurtherAndOutlinesBeyond() {
        for mobile in [true, false] {
            let s = HouseSectors(Self.homes, mobile: mobile)
            XCTAssertEqual(s.blocks.reduce(0) { $0 + $1.homes.count }, Self.homes.count)
            XCTAssertLessThanOrEqual(s.blocks.map(\.homes.count).max() ?? 0, 5)
            for p in [Vec2(-9.1, 35.1), Vec2(0.2, 107.2), Vec2(-5.3, 266.1), Vec2(-204, 433)] {
                guard let needs = s.update(p) else { return XCTFail("he moved") }
                XCTAssertNil(s.update(Vec2(p.x + 0.5, p.z)))
                XCTAssertEqual(Set(needs).count, needs.count)
                XCTAssertLessThanOrEqual(needs.count, max(s.limit, s.blocks.filter { $0.detail != nil && $0.detail != .far }.count))
                for (i, b) in s.blocks.enumerated() {
                    switch b.detail {
                    case .fine: XCTAssertLessThan(b.distance, s.fine + 4)
                    case .plain: XCTAssertLessThan(b.distance, s.plain + 4)
                    case .far: XCTAssertLessThan(b.distance, s.reach)
                    case nil: XCTAssertGreaterThanOrEqual(b.distance, s.reach)
                    }
                    if let level = b.detail, level != .far { XCTAssertTrue(needs.contains(.init(block: i, detail: level))) }
                }
            }
        }
    }

    /// The answer to a phone that is short of memory. The walls for later weigh as much as those that are drawn.
    func testWithoutRoomOnlyTheWallsThatAreDrawnStay() throws {
        let s = HouseSectors(Self.homes, mobile: true), p = Vec2(-3.6, 77)
        let before = try XCTUnwrap(s.update(p))
        XCTAssertNil(s.update(p))
        s.limit = 0
        // He need not take a step first.
        let after = try XCTUnwrap(s.update(p))
        let drawn = s.blocks.enumerated().compactMap { i, b in b.detail.flatMap { $0 == .far ? nil : HouseSectors.Need(block: i, detail: $0) } }
        XCTAssertEqual(Set(after), Set(drawn))
        XCTAssertTrue(Set(after).isSubset(of: before))
        func weight(_ needs: [HouseSectors.Need]) -> Int {
            needs.reduce(0) { sum, n in let m = HouseBuilder.build(s.blocks[n.block].homes, n.detail); return sum + m.vertices.count + m.indices.count * (m.shortIndices == nil ? 4 : 2) }
        }
        let all = weight(before), few = weight(after)
        print("paredes: \(before.count) malhas com \(all / 1000) kB; sem espaço, \(after.count) com \(few / 1000) kB")
        XCTAssertLessThan(few, all * 6 / 10)
    }
}

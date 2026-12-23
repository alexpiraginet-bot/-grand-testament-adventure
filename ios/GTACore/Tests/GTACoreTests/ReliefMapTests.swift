import XCTest
@testable import GTACore

final class ReliefMapTests: XCTestCase {
    static let map = ReliefMap(Lake.village.terrain, lanes: Lake.galilee.lanes)

    private func ink(_ m: ReliefMap, _ p: Vec2) -> (r: Double, g: Double, b: Double) {
        let i = Int((p.x / m.metres + 0.5) * Double(m.side)), j = Int((p.z / m.metres + 0.5) * Double(m.side)), k = (j * m.side + i) * 4
        return (Double(m.rgba[k]), Double(m.rgba[k + 1]), Double(m.rgba[k + 2]))
    }

    func testThePictureHasItsSizeAndIsTheSameEachTime() {
        let m = Self.map
        XCTAssertEqual(m.side, 768)
        XCTAssertEqual(m.metres, 30720)
        XCTAssertEqual(m.rgba.count, 768 * 768 * 4)
        XCTAssert(stride(from: 3, to: m.rgba.count, by: 4).allSatisfy { m.rgba[$0] == 255 })
        let small = ReliefMap(Lake.village.terrain, lanes: Lake.galilee.lanes, side: 160)
        XCTAssertEqual(small.rgba, ReliefMap(Lake.village.terrain, lanes: Lake.galilee.lanes, side: 160).rgba)
        if let path = ProcessInfo.processInfo.environment["RELEVO"] {
            var file = Data("P6 \(m.side) \(m.side) 255\n".utf8)
            for k in stride(from: 0, to: m.rgba.count, by: 4) { file.append(contentsOf: m.rgba[k..<k + 3]) }
            XCTAssertNoThrow(try file.write(to: URL(fileURLWithPath: path)))
        }
    }

    func testTheLakeIsBlueAndTheLandIsPaper() {
        let m = Self.map
        for p in [Vec2(1405, 6922), Vec2(0, 5000), Vec2(4000, 9000), Vec2(500, 12000)] {
            let c = ink(m, p)
            XCTAssertLessThan(Lake.village.terrain.heightAt(p), -5)
            XCTAssertGreaterThan(c.b, c.r + 25, "\(p) \(c)")
        }
        // Each pixel of land and of water, away from the shore, has the colour of its own kind.
        var wrong = 0, counted = 0
        for j in stride(from: 6, to: m.side, by: 12) {
            for i in stride(from: 6, to: m.side, by: 12) {
                let p = Vec2((Double(i) + 0.5) * 40 - 15360, (Double(j) + 0.5) * 40 - 15360), y = Lake.village.terrain.heightAt(p)
                guard y > 4 || y < -7 else { continue }
                let c = ink(m, p)
                counted += 1
                if (c.r > c.b) != (y > 0) { wrong += 1 }
            }
        }
        XCTAssertGreaterThan(counted, 3500)
        XCTAssertEqual(wrong, 0)
    }

    func testHillsHaveALitAndAShadedSide() {
        let m = Self.map, terrain = Lake.village.terrain
        var lit = [Double](), shaded = [Double]()
        for j in stride(from: 4, to: m.side - 4, by: 5) {
            for i in stride(from: 4, to: m.side - 4, by: 5) {
                let p = Vec2((Double(i) + 0.5) * 40 - 15360, (Double(j) + 0.5) * 40 - 15360)
                guard terrain.heightAt(p) > 20 else { continue }
                let east = terrain.heightAt(p.x + 40, p.z) - terrain.heightAt(p.x - 40, p.z)
                let south = terrain.heightAt(p.x, p.z + 40) - terrain.heightAt(p.x, p.z - 40)
                let c = ink(m, p), rise = (east + south) / 80
                if rise > 0.18 { lit.append(c.r) } else if rise < -0.18 { shaded.append(c.r) }
            }
        }
        let bright = lit.reduce(0, +) / Double(lit.count), dark = shaded.reduce(0, +) / Double(shaded.count)
        XCTAssertGreaterThan(min(lit.count, shaded.count), 100)
        XCTAssertGreaterThan(bright, dark + 60, "\(bright) \(dark)")
    }

    func testRoadsAreDrawnOnTheirWay() {
        let terrain = Lake.village.terrain
        let bare = ReliefMap(terrain, side: 384), inked = ReliefMap(terrain, lanes: Lake.galilee.lanes, side: 384)
        let far = Lake.galilee.roads.flatMap(\.points).filter { hypot($0.x, $0.z) > 3000 && terrain.heightAt($0) > 3 && max(abs($0.x), abs($0.z)) < 15000 }
        XCTAssertGreaterThan(far.count, 100)
        let darker = far.filter { ink(inked, $0).b < ink(bare, $0).b - 12 }
        XCTAssertGreaterThan(Double(darker.count), 0.9 * Double(far.count))
        XCTAssertEqual(ink(inked, Vec2(1405, 6922)).b, ink(bare, Vec2(1405, 6922)).b)
    }

    func testThePieceInSightWaitsAndThenGoesWithHim() {
        XCTAssertEqual(ReliefMap.middle(Vec2(300, 420), extent: 30720), Vec2(0, 0))
        XCTAssertEqual(ReliefMap.middle(Vec2(300, 420), extent: 3072), Vec2(0, 0))
        for site in GalileeSite.all {
            let c = ReliefMap.middle(site.square, extent: 30720)
            XCTAssertLessThan(max(abs(site.square.x - c.x), abs(site.square.z - c.z)), 6400, site.name)
            XCTAssertLessThanOrEqual(max(abs(c.x), abs(c.z)) + 9000, 15360, site.name)
        }
    }

    func testLatitudeAndLongitudeAreThoseOfTheRegion() throws {
        struct File: Decodable { struct Place: Decodable { let nome: String, lon: Double, lat: Double, x: Double, z: Double }; let places: [Place] }
        for p in try JSONDecoder().decode(File.self, from: Repo.data("public/world/galilee-r17.json")).places {
            let g = Geography(Vec2(p.x, p.z))
            XCTAssertEqual(g.latitude, p.lat, accuracy: 0.0002, p.nome)
            XCTAssertEqual(g.longitude, p.lon, accuracy: 0.0002, p.nome)
        }
        XCTAssertEqual(Geography(Vec2(20, 0)).text, "≈ 32,88° N · 35,58° L")
    }

    func testNothingOfThePanelLiesUnderTheStickOrTheButtons() {
        // Safe areas: iPhone SE, 17, 17 Pro Max, and the first two on their side. The captions need their room too.
        for (w, h, wide) in [(375.0, 667.0, false), (402, 778, false), (440, 860, false), (667, 375, true), (750, 382, true), (956 - 124, 420, true)] {
            let l = PanelLayout(width: w, height: h, isWide: wide), name = "\(w)×\(h)"
            for part in [l.map, l.progress, l.words] {
                XCTAssert(part.x >= 0 && part.y >= 0 && part.x + part.width <= w && part.y + part.height <= h, name)
                for (i, c) in l.controls.enumerated() { XCTAssertFalse(part.meets(c), "\(name) \(part) \(i) \(c)") }
            }
            XCTAssertFalse(l.map.meets(l.words), name)
            XCTAssertGreaterThanOrEqual(l.side, 100, name)
            let banner = PanelLayout.Box(x: 16, y: 16, width: l.bannerWidth(hasHaste: true), height: 150)
            for part in [l.map, l.words] + l.controls { XCTAssertFalse(part.meets(banner), "\(name) \(part)") }
            XCTAssertGreaterThanOrEqual(banner.width, 230, name)
            if !wide { XCTAssertGreaterThan(h - 16 - l.reserve - 166, 190, name) }
        }
    }

    func testTheDotsAreThoseWhoGoWithHim() throws {
        let g = try GameVillageTests.game()
        XCTAssertEqual(g.disciples, [false, false, false, false])
        var s = MissionState(restoring: g.world.episode, goals: g.world.goals, missionsDone: 2)
        s.phase = .play
        g.missions = s
        XCTAssertEqual(g.disciples, [true, true, false, false])
    }
}

import XCTest
@testable import GTACore

final class LakeTests: XCTestCase {
    func testReflectionOnlyNearWater() {
        let t = Shared.terrain, shore = LakeShore(t)
        for (x, z) in [(-9.1, 35.1), (20.0, 340), (-60, 330), (0, 700), (-700, -700), (300, 100), (0, 210)] {
            var closest = Double.infinity
            for j in stride(from: -t.size / 2, through: t.size / 2, by: t.step) {
                for i in stride(from: -t.size / 2, through: t.size / 2, by: t.step) where t.heightAt(i, j) <= 0 { closest = min(closest, hypot(i - x, j - z)) }
            }
            // Between the range and the margin of one and a half cells both answers are right.
            if closest < LakeShore.range { XCTAssertTrue(shore.near(x, z), "\(x), \(z): \(closest)") }
            if closest > LakeShore.range + 45 { XCTAssertFalse(shore.near(x, z), "\(x), \(z): \(closest)") }
        }
    }

    /// In a closed room the lake behind the walls is not drawn a second time for its mirror; through the open door it is.
    func testNoMirrorWhereNoWaterShows() {
        let t = Shared.terrain, shore = LakeShore(t), eye = Vec2(-18.5, 321.1)
        XCTAssertFalse(shore.shows(from: -9.1, 35.1, rough: 0) { _ in true })
        // Whatever is under water within the range lies in one of its squares, and the nearest come first.
        var squares: [Bulk] = [], wet = 0
        XCTAssertFalse(shore.shows(from: eye.x, eye.z, rough: 0.055) { squares.append($0); return false })
        for x in stride(from: -140.0, through: 140, by: 3.7) {
            for z in stride(from: -140.0, through: 140, by: 3.7) where hypot(x, z) < LakeShore.range && t.heightAt(eye.x + x, eye.z + z) < 0.1 {
                wet += 1
                let p = Float3(Float(eye.x + x), 0, Float(eye.z + z))
                XCTAssertTrue(squares.contains { abs($0.center.x - p.x) <= $0.half.x && abs($0.center.z - p.z) <= $0.half.z && $0.top > 0.1 }, "\(p)")
            }
        }
        XCTAssertGreaterThan(wet, 100)
        let away = squares.map { hypot($0.center.x - Float(eye.x), $0.center.z - Float(eye.z)) }
        XCTAssertLessThan(away[0], away.min()! + 17)
        XCTAssertLessThan(away.prefix(20).max()!, away.suffix(20).min()!)

        // Four walls of a room of five metres around the eye, and the same with a door towards the water.
        let floor = t.heightAt(eye.x, eye.z), first = Float3(Float(eye.x), Float(floor) + 1.6, Float(eye.z)), middle = squares.last!.center
        let toLake = normalized(Float3(middle.x - first.x, 0, middle.z - first.z)), turn = atan2(-Double(toLake.z), Double(toLake.x))
        func sees(door: Bool) -> Bool {
            let veil = Veil(), picture = Mat4.perspective(fovY: 0.96, aspect: 2.1, near: 0.1) * Mat4.look(from: first, to: first + toLake)
            veil.begin(picture, origin: Float3(0, 0, 0), columns: 256, rows: 128)
            func wall(_ along: Double, _ across: Double, _ hx: Double, _ hz: Double) {
                let c = cos(turn), s = sin(turn)
                veil.add(Blind(Obstacle(x: eye.x + along * c + across * s, z: eye.z - along * s + across * c, hx: hx, hz: hz, rot: turn, bottom: floor - 2, top: floor + 3)))
            }
            if door { wall(2.5, -1.9, 0.2, 1.3); wall(2.5, 1.9, 0.2, 1.3) } else { wall(2.5, 0, 0.2, 3.2) }
            for side in [-2.8, 2.8] { wall(0, side, 3.2, 0.2) }
            wall(-2.5, 0, 0.2, 3.2)
            veil.close()
            return shore.shows(from: eye.x, eye.z, rough: 0.055) { b in
                let on = picture * Float4(b.center.x, b.center.y, b.center.z, 1)
                return on.w > 0 && abs(on.x) < on.w && abs(on.y) < on.w && !veil.hides(b)
            }
        }
        XCTAssertFalse(sees(door: false))
        XCTAssertTrue(sees(door: true))
    }

    func testTheLakeKeepsTheLastFourTouches() {
        var c = LakeContacts()
        c.strike(1, 1, strength: 0, time: 1)
        XCTAssertEqual(c.rings.map(\.w).max(), 0)
        for i in 1...6 { c.strike(Double(i), 0, strength: 2, time: Double(i)) }
        XCTAssertEqual(Set(c.rings.map(\.x)), [3, 4, 5, 6])
        XCTAssertTrue(c.rings.allSatisfy { $0.w == 1 })
    }
}

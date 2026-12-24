import Foundation
import XCTest
@testable import GTACore

/// Cloth hangs: at each step the thigh and the knee push it, and from there it falls. The tunic once stayed as wide as the longest step and swelled around the knees, with the hem drawn in under it.
final class ClothGirthTests: XCTestCase {
    private typealias Flat = SIMD2<Double>
    private struct Girth { var overLegs = 0.0, overHem = 0.0, widest = 0.0 }

    /// The way around the outermost of the points.
    private func around(_ points: [Flat]) -> Double {
        let sorted = points.sorted { ($0.x, $0.y) < ($1.x, $1.y) }
        guard sorted.count > 2 else { return 0 }
        func half(_ all: [Flat]) -> [Flat] {
            var kept: [Flat] = []
            for p in all {
                while kept.count > 1 {
                    let u = kept[kept.count - 1] - kept[kept.count - 2], w = p - kept[kept.count - 2]
                    if u.x * w.y - u.y * w.x <= 0 { kept.removeLast() } else { break }
                }
                kept.append(p)
            }
            return Array(kept.dropLast())
        }
        let hull = half(sorted) + half(sorted.reversed())
        return hull.indices.reduce(0) { sum, i in let d = hull[(i + 1) % hull.count] - hull[i]; return sum + (d.x * d.x + d.y * d.y).squareRoot() }
    }

    /// The skin of a man's legs, as places. `size` is one for a thigh of 40 cm. Legs that lie beside their bones in the mesh are taken where they are.
    private func skin(_ rig: Rig, _ bind: Rig, _ size: Double) -> [Triple] {
        var out: [Triple] = []
        for s in ["Left", "Right"] {
            let at = ["UpLeg", "Leg", "Foot"].map { rig[s + $0]!.world.position }, thick = [[0.090, 0.060], [0.060, 0.040]]
            for part in 0..<2 {
                let way = (at[part + 1] - at[part]).unit, u = way.cross(.back).unit, v = way.cross(u), name = s + ["UpLeg", "Leg"][part]
                let own = rig.legs[name], aside = own.map { (rig[name]!.world.turn * bind[name]!.world.turn.inverse).turning($0.aside) } ?? Triple()
                for i in 0...20 {
                    let t = Double(i) / 20, wide = own.map { $0.upper + ($0.lower - $0.upper) * t } ?? 1
                    let r = (thick[part][0] + (thick[part][1] - thick[part][0]) * t) * size * wide, middle = at[part].mixed(with: at[part + 1], t) + aside
                    for k in 0..<16 { let a = Double(k) * .pi / 8; out.append(middle + (u * cos(a) + v * sin(a)) * r) }
                }
            }
        }
        return out
    }

    /// The way around the smallest cloth that can hang around these legs at a height: plumb from what is above it, and taut from there to what sticks out below, down to the hem.
    private func draped(_ skin: [Triple], at y: Double, hem: Double, top: Double) -> Double {
        let ways = 48, levels = 24, middle = skin.reduce(Triple()) { $0 + $1 } * (1 / Double(skin.count))
        func level(_ y: Double) -> Int { max(0, min(levels, Int(((y - hem) / (top - hem) * Double(levels)).rounded()))) }
        var far = [[Double?]](repeating: [Double?](repeating: nil, count: levels + 1), count: ways)
        for p in skin where p.y > hem - 0.03 {
            let l = level(p.y)
            for k in 0..<ways {
                let a = Double(k) * 2 * .pi / Double(ways), d = (p.x - middle.x) * cos(a) + (p.z - middle.z) * sin(a)
                far[k][l] = max(far[k][l] ?? d, d)
            }
        }
        let here = level(y)
        var sum = 0.0
        for k in 0..<ways {
            var most = -1.0
            for a in here...levels {
                guard let above = far[k][a] else { continue }
                most = max(most, above)
                for b in 0..<here { if let below = far[k][b] { most = max(most, above + (below - above) * Double(a - here) / Double(a - b)) } }
            }
            sum += most * 2 * .pi / Double(ways)
        }
        return sum
    }

    /// The columns of the skirt, each from the belt to the hem. His linen has more of them than the wool of the four.
    static func pleats(_ rig: Rig) -> [[Joint]] {
        (0..<99).prefix { rig[String(format: "cloth_tunic_%02d_1", $0)] != nil }.map { c in (1..<20).compactMap { rig[String(format: "cloth_tunic_%02d_%d", c, $0)] } }
    }

    /// The tunic at a height: where each of its columns passes it.
    private func ring(_ rig: Rig, at y: Double) -> [Flat] {
        Self.pleats(rig).compactMap { column in
            let pleat = column.map(\.world.position)
            for r in 0..<(pleat.count - 1) where pleat[r].y >= y && pleat[r + 1].y <= y {
                let p = pleat[r].mixed(with: pleat[r + 1], (pleat[r].y - y) / max(1e-9, pleat[r].y - pleat[r + 1].y))
                return Flat(p.x, p.z)
            }
            return nil
        }
    }

    /// `pose` puts the body where it is in a frame of an even walk, with its cloth. Two seconds are measured after four, which is more than one stride at every speed.
    private func measure(_ rig: Rig, standing bind: Rig, _ pose: (Int) -> Void) -> Girth {
        bind.root.refresh()
        let size = bind["LeftUpLeg"]!.world.position.distance(to: bind["LeftLeg"]!.world.position) / 0.40, knee = bind["LeftLeg"]!.world.position.y
        let hemHeight = Self.pleats(bind).map { $0.last!.world.position.y }.min()!, ease = 2 * .pi * 0.012, cut = around(ring(bind, at: knee))
        var worst = Girth()
        for frame in 0..<360 {
            pose(frame)
            guard frame >= 240 else { continue }
            rig.root.refresh()
            // The knee that is in front: that is the one that pushes.
            let left = rig["LeftLeg"]!.world.position, right = rig["RightLeg"]!.world.position, ahead = rig["LeftToeBase"]!.world.position - rig["LeftFoot"]!.world.position
            let height = (left - right).dot(ahead.across(.up)) > 0 ? left.y : right.y
            let cloth = around(ring(rig, at: height)), hem = around(Self.pleats(rig).map { let p = $0.last!.world.position; return Flat(p.x, p.z) })
            let legs = draped(skin(rig, bind, size), at: height, hem: hemHeight, top: rig["LeftUpLeg"]!.world.position.y)
            worst.overLegs = max(worst.overLegs, cloth / max(cut, legs + ease))
            worst.overHem = max(worst.overHem, cloth / hem)
            worst.widest = max(worst.widest, cloth)
        }
        return worst
    }

    private func check(_ name: String, _ g: Girth, _ line: UInt = #line) {
        print("MEDIDA \(name): volta no joelho", String(format: "%.1f cm, %.2f das pernas com folga, %.2f da barra", g.widest * 100, g.overLegs, g.overHem))
        XCTAssertLessThan(g.overLegs, 1.13, "\(name): a balloon around the knees", line: line)
        XCTAssertLessThan(g.overHem, 1.12, "\(name): the hem is drawn in under the knees", line: line)
    }

    func testAPlainFigureWalksWithoutABalloon() throws {
        let rig = Rig(ClothSheetTests.nodes)
        rig.root.refresh()
        let cloth = try XCTUnwrap(ClothSheet(rig, bind: Rig(ClothSheetTests.nodes)))
        check("figura", measure(rig, standing: Rig(ClothSheetTests.nodes)) { i in
            let t = Double(i) / 60 * 5.4
            for (s, way) in [("Left", 1.0), ("Right", -1.0)] {
                rig[s + "UpLeg"]!.turn = Rotation3(axis: .right, -0.45 * way * sin(t))
                rig[s + "Leg"]!.turn = Rotation3(axis: .right, 0.5 * max(0, way * cos(t)))
            }
            rig.root.position = Triple(0, 0, Double(i) / 60 * 1.4)
            rig.root.refresh()
            cloth.update(1 / 60, wind: Triple())
        })
    }

    /// The private bodies, at the speeds of people who walk.
    func testTheRobesOfTheWorkshopWalkWithoutABalloon() throws {
        var seen = 0
        for name in ["heroi", "andre", "joao", "tiago", "simao"] {
            guard let data = try? Repo.data("ios/oficina-privada/novo/\(name).glb") else { continue }
            let model = try SkinnedModel(glb: data, walk: name == "simao" ? "simao-walk-r11" : "walk")
            guard model.makeRig()["cloth_tunic_00_3"] != nil else { continue }
            seen += 1
            for speed in [1.1, 1.5, 2.5] {
                let body = try XCTUnwrap(HeroBody(model, bearing: name == "heroi" ? .command : .recorded, ground: { _, _ in 0 }))
                var s = HeroPoseState()
                check("\(name) a \(speed) m/s", measure(body.rig, standing: model.makeRig()) { i in
                    s.motion.speed = min(speed, Double(i) * 0.1)
                    s.position = Point3(x: 0, y: 0, z: s.position.z - s.motion.speed / 60)
                    body.update(1 / 60, s)
                })
            }
        }
        if seen == 0 { throw XCTSkip("no private model with a cloth grid here") }
    }
}

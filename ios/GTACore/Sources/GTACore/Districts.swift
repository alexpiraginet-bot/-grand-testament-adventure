// Port of src/districts.ts.
import Foundation

public struct Yard: Sendable {
    public let name: String
    public let x, z, radius: Double
}

public let yards = [
    Yard(name: "Mercado das oliveiras", x: -93, z: 19, radius: 12),
    Yard(name: "Praça do poço", x: 92, z: 47, radius: 12),
    Yard(name: "Pátio dos oleiros", x: 2, z: -90, radius: 12),
    Yard(name: "Pátio do trigo", x: -55, z: 245, radius: 11),
    Yard(name: "Feira dos pescadores", x: -95, z: 305, radius: 11),
]

public let districtStreets = [
    Segment(ax: -10, az: 39, bx: -21, bz: 52, r: 2.1),
    Segment(ax: -21, az: 52, bx: -39, bz: 86, r: 2.1),
    Segment(ax: -39, az: 86, bx: -39, bz: 86, r: 10.8),
    Segment(ax: -42, az: 84, bx: -102, bz: 87, r: 1.62),
    Segment(ax: -98, az: 88, bx: -93, bz: 19, r: 1.65),
    Segment(ax: 66, az: 47, bx: 122, bz: 47, r: 1.56),
    Segment(ax: -75, az: -94, bx: 82, bz: -90, r: 1.5),
    Segment(ax: -53, az: 248, bx: -17, bz: 241, r: 1.68),
    Segment(ax: -96, az: 301, bx: -6, bz: 291, r: 1.57),
]

public func districts(_ t: Terrain, original: [Building], routes: [Segment]) -> [Building] {
    var all = original
    var random = SeededRandom(2977)
    func r() -> Double { random.next() }
    let clear = routes + districtStreets + yards.map { Segment(ax: $0.x, az: $0.z, bx: $0.x, bz: $0.z, r: $0.radius) }

    func add(_ x: Double, _ z: Double, _ rot: Double, _ w: Double, _ d: Double) {
        if t.heightAt(x, z) < 0.35 || t.slopeAt(x, z) > 0.125 || !t.inside(x, z, margin: 60) { return }
        let print = Footprint(x: x, z: z, hx: w / 2 + 0.55, hz: d / 2 + 0.65, rot: rot)
        if clear.contains(where: { pathIntersects($0, print) }) { return }
        let size = (w + d) * 0.68
        var lot = Building(x: x, z: z, w: w, d: d, rot: rot)
        lot.h = 2.71 + r() * 0.87
        lot.variant = Int(r() * 3)
        var padded = lot
        padded.w = w + 0.7
        padded.d = d + 1.1
        if all.contains(where: { abs($0.x - x) < size + 9 && abs($0.z - z) < size + 9 && buildingsOverlap($0, padded) }) { return }
        let range = footprintHeightRange(t, lot)
        if range.min < 0.05 || range.max - range.min > 1.15 { return }
        lot.y = range.max + 0.045
        lot.foundation = range.max - range.min + 0.165
        all.append(lot)
    }

    func block(_ x: Double, _ z: Double, _ rot: Double, _ rows: Int, _ cols: Int, _ probability: Double) {
        let offset = r() * 0.54
        let frame = Frame(x: x, z: z, rot: rot)
        for j in 0..<rows {
            let cell = Double(j) - Double(rows - 1) / 2
            for i in 0..<cols {
                let edge = i == 0 || i == cols - 1
                if r() > probability + (edge ? -0.11 : 0) { continue }
                let side = j % 2 != 0 ? -1.0 : 1.0
                let lx = (Double(i) - Double(cols - 1) / 2) * 11.68 + Double(j % 3) * 0.41 + r() * 0.42
                let lz = cell * 11.1 + side * (0.76 + r() * 0.28) + offset
                let base = buildingPoint(frame, lx, lz)
                let turn = rot + (side == 1 ? Double.pi : 0) + (r() - 0.5) * 0.096
                let w = 7.28 + r() * 1.96
                let d = 5.94 + r() * 1.91
                add(base.x, base.z, turn, w, d)
            }
        }
    }
    block(-95, 6, 0.055, 15, 5, 0.96)
    block(94, 5, -0.041, 16, 5, 0.96)
    block(1, -103, -0.059, 6, 19, 0.96)
    block(66, 104, 0.09, 5, 11, 0.87)
    block(-67, 106, 0.07, 5, 9, 0.84)
    block(-52, 236, -0.14, 8, 5, 0.84)
    block(32, 252, -0.026, 9, 5, 0.78)
    block(-92, 301, -0.06, 5, 10, 0.89)
    block(-191, 374, 0.34, 4, 6, 0.88)
    return all
}

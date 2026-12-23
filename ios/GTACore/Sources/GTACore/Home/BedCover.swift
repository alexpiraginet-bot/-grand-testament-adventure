// The wool blanket of his bed. By day it lies folded at the foot. At night it is drawn up over him, and what lies under it gives it its
// shape: the vertices of his body and of his clothes, as the shader moves them, and the straw around them.
import Foundation

public final class BedCover {
    private typealias B = HomeHouse.Bed
    private let house: Dwelling
    /// The vertices of trunk and legs with their clothes. The right arm lies over the wool and the head beyond it.
    private var skin: [(at: Float3, joints: [(Int, Float)])] = []

    /// Cells of the relief under the wool, and where they begin in the metres of the house.
    private static let cell = 0.025, left = B.foot + 0.03, back = B.z - B.half + 0.02, long = 68, wide = 34
    /// Where its hem is by day and at night, and how far it hangs over the edge.
    private static let folded = 1.40, drawn = 2.69, hang = 0.21

    public init(_ house: Dwelling, _ model: SkinnedModel?) {
        self.house = house
        guard let model else { return }
        let away = ["Arm", "Hand", "Shoulder", "Head", "Neck", "sleeve", "hair", "beard", "Eye", "Jaw", "Lid", "Lip", "Brow", "Cheek"]
        // His left arm rests beside him, under the wool.
        let isOver = model.jointNames.map { name in !name.contains(":Left") && !name.hasSuffix("sleeve_L") && away.contains { name.localizedCaseInsensitiveContains($0) } }
        for v in model.vertices {
            let w = [v.weights.x, v.weights.y, v.weights.z, v.weights.w], used = (0..<4).filter { w[$0] > 0.004 }
            guard let first = used.max(by: { w[$0] < w[$1] }), !isOver[Int(v.joints[first])] else { continue }
            skin.append((Float3(v.px, v.py, v.pz), used.map { (Int(v.joints[$0]), w[$0]) }))
        }
    }

    /// `cover` from 0, folded, to 1. `joints` move his body and `place` brings it into the world.
    public func mesh(_ cover: Double, joints: [Mat4] = [], place: Mat4? = nil) -> HouseMesh {
        var m = Mason(fine: true)
        m.setFrame(Building(x: house.plan.x, z: house.plan.z, y: house.plan.y, w: house.plan.w, d: house.plan.d, h: house.plan.h, rot: house.plan.rot), 3)
        let c = clamp(cover)
        lay(&m, c, place.map { relief(joints, $0) } ?? [])
        if c < 0.98 { fold(&m, c) }
        return m.packed()
    }

    // MARK: What is under it

    /// How high he lies over the floor of the house, cell by cell.
    private func relief(_ joints: [Mat4], _ place: Mat4) -> [Double] {
        var high = [Double](repeating: 0, count: Self.long * Self.wide)
        let plan = house.plan, c = cos(plan.rot), s = sin(plan.rot), maps = joints.map { place * $0 }
        for v in skin {
            var p = Float3(repeating: 0)
            for (j, w) in v.joints where j < maps.count { p += maps[j].point(v.at) * w }
            let dx = Double(p.x) - plan.x, dz = Double(p.z) - plan.z, x = dx * c - dz * s, z = dx * s + dz * c, y = Double(p.y) - plan.y
            let i = Int((x - Self.left) / Self.cell), j = Int((z - Self.back) / Self.cell)
            guard x > Self.left, z > Self.back, i < Self.long, j < Self.wide, y < B.top + 0.42 else { continue }
            high[i * Self.wide + j] = max(high[i * Self.wide + j], y)
        }
        // No holes between two vertices.
        var full = high
        for i in 0..<Self.long { for j in 0..<Self.wide {
            for a in max(0, i - 1)...min(Self.long - 1, i + 1) { for b in max(0, j - 1)...min(Self.wide - 1, j + 1) { full[i * Self.wide + j] = max(full[i * Self.wide + j], high[a * Self.wide + b] - 0.006) } }
        } }
        return full
    }

    /// The straw without him.
    private func straw(_ x: Double, _ z: Double) -> Double {
        let u = clamp((x - B.foot) / (B.head - B.foot)), v = clamp(abs(z - B.z) / B.half)
        return B.top - 0.02 - 0.05 * pow(v, 6) - 0.05 * pow(abs(2 * u - 1), 9)
    }

    // MARK: The wool

    private static let wool = Triple(1.18, 1.0, 0.76), madder = Triple(0.86, 0.36, 0.27), dark = Triple(0.42, 0.33, 0.26)
    /// Its bands, by the way along the cloth from the foot.
    private func tint(_ t: Double) -> Triple {
        for (at, half, color) in [(0.17, 0.034, Self.dark), (0.26, 0.05, Self.madder), (0.35, 0.034, Self.dark), (1.26, 0.034, Self.dark), (1.35, 0.05, Self.madder), (1.44, 0.034, Self.dark)] where abs(t - at) < half {
            return color
        }
        return Self.wool
    }

    /// The part that is spread, from the foot to the hem.
    private func lay(_ m: inout Mason, _ c: Double, _ body: [Double]) {
        let hem = mix(Self.folded, Self.drawn, c), rows = max(3, Int(((hem - Self.left) / Self.cell).rounded(.up))), n = Self.wide
        func at(_ i: Int) -> Double { Self.left + (hem - Self.left) * Double(i) / Double(rows) }
        func side(_ j: Int) -> Double { Self.back + (Double(j) + 0.5) * Self.cell }
        var low = [Double](repeating: 0, count: (rows + 1) * n)
        for i in 0...rows { for j in 0..<n {
            let x = at(i), k = min(Self.long - 1, max(0, Int((x - Self.left) / Self.cell)))
            low[i * n + j] = max(straw(x, side(j)), body.isEmpty ? 0 : body[k * n + j]) + 0.012
        } }
        // It is held up between two high places and hangs a little there.
        var y = low
        for _ in 0..<44 {
            var next = y
            for i in 0...rows { for j in 0..<n {
                let a = y[max(0, i - 1) * n + j], b = y[min(rows, i + 1) * n + j], d = y[i * n + max(0, j - 1)], e = y[i * n + min(n - 1, j + 1)]
                next[i * n + j] = max(low[i * n + j], (a + b + d + e) * 0.25 - 0.0011)
            } }
            y = next
        }
        let drops = 7, front = B.z + B.half + 0.012
        func light(_ up: Double) -> Double { 0.36 * (0.72 + 0.28 * clamp((up - 0.25) / 0.3)) }
        var sheet: [[Triple]] = [], shades: [(Triple, Double)] = []
        for i in 0...rows {
            let x = at(i), t = x - Self.left, near = smoothstep(x, hem - 0.16, hem), tone = near > 0 && c > 0.9 ? Self.wool * 1.06 : tint(t)
            var row: [Triple] = []
            for j in 0..<n {
                let z = side(j), crease = 0.007 * m.swell(Triple(x * 2.4, 1, z * 0.9), 0.32) + 0.004 * m.swell(Triple(x, 5, z * 2), 0.11)
                // At night the hem is turned back once.
                row.append(Triple(x + 0.012 * m.swell(Triple(3, 2, z), 0.2) * near, y[i * n + j] + crease + 0.013 * near * c, z))
            }
            let edge = row[n - 1]
            for k in 1...drops {
                let s = Double(k) / Double(drops), wave = m.swell(Triple(x, 9, 0), 0.17)
                let end = Self.hang * (0.93 + 0.10 * m.swell(Triple(x, 3, 0), 0.4))
                row.append(Triple(x + 0.01 * wave * s, edge.y - end * s, front + 0.02 * sin(.pi * min(1, s * 1.4)) + 0.022 * wave * s))
            }
            sheet.append(row)
            shades.append((tone, 0))
        }
        // The hem closes down onto what is under it.
        for (out, down) in [(0.012, 0.35), (0.014, 1.0)] {
            let last = sheet[rows]
            sheet.append(last.enumerated().map { j, p in
                let floor = j < n ? low[rows * n + j] - 0.012 : p.y - 0.004
                return Triple(p.x + out, p.y + (floor - p.y) * down, p.z)
            })
            shades.append((Self.wool, 0))
        }
        m.weave(sheet, Finish(.wool, Self.wool), uv: { i, j in (sheet[i][min(j, n - 1)].x * 1.9, (sheet[i][min(j, n - 1)].z + Double(max(0, j - n + 1)) * 0.03) * 1.9) },
                look: { i, j in (shades[i].0, light(sheet[i][j].y)) })
    }

    /// What is not drawn up yet lies in folds at the hem.
    private func fold(_ m: inout Mason, _ c: Double) {
        let hem = mix(Self.folded, Self.drawn, c), thick = 0.085 * (1 - c), long = mix(0.235, 0.11, c), n = 24, turns = 14
        guard thick > 0.004 else { return }
        let base = straw(hem, B.z) + 0.012
        let rows = (0...n).map { k -> [Triple] in
            let z = B.z + B.half * (Double(k) / Double(n) * 2 - 1) * 0.985, wave = 0.006 * m.swell(Triple(z * 2, 4, 1), 0.3)
            return (0...turns).map { i in
                let a = Double(i % turns) / Double(turns) * 2 * .pi, square = 1 / pow(pow(abs(cos(a)), 5) + pow(abs(sin(a)), 5), 0.2)
                // Three layers show at the side.
                let layer = abs(cos(a)) > 0.75 ? 0.006 * cos(3 * .pi * sin(a)) : 0
                return Triple(hem - long / 2 + (cos(a) * long / 2 + layer * cos(a)) * square, base + thick / 2 + sin(a) * thick / 2 * square + wave, z)
            }
        }
        m.weave(rows, Finish(.wool, Self.wool), uv: { (($0.x + $0.y) * 1.9, $0.z * 1.9) }, look: { i, j in
            let x = rows[i][j].x - hem + long / 2
            return (abs(x + 0.03) < 0.022 ? Self.madder : abs(x - 0.02) < 0.012 ? Self.dark : Self.wool, 0.34)
        })
    }
}

extension Mason {
    mutating func weave(_ rows: [[Triple]], _ f: Finish, uv: (Triple) -> (Double, Double), look: (Int, Int) -> (tint: Triple, sky: Double)) {
        weave(rows, f, uv: { uv(rows[$0][$1]) }, look: look)
    }
}

// Under a short robe the workshop left cloth that hangs on the legs: a lining as wide as the robe itself. With every step it
// walked out through the cloth over it, and looked like bare legs. What is as far from the bones as the robe and lies close
// under it goes with the robe. The same look at the mesh tells how thick the legs are that the cloth has to go around.
import Foundation

enum RobeLining {
    /// Metres: a lining lies this close under the robe; beyond the second number it is something else.
    static let near = 0.018, far = 0.030
    /// Well above the hem nobody sees what is under the robe, and the skin next to it goes along too: a thigh cannot walk through what it is part of.
    static let hiddenNear = 0.035, hiddenFar = 0.060
    /// In thicknesses of a leg: near the hem, where bare legs come out, a lining has to be wider than this. What is far wider is no leg, however far it hangs from the robe.
    static let skin = 1.20, hidden = 0.85, soft = 0.25

    /// Shapes of a man with a thigh of 40 cm, as the cloth knows them: thigh and shin, at their upper and lower ends.
    static let thigh = (0.086, 0.068), shin = (0.068, 0.056)

    /// `names` and `places` are those of the skin; `bones` stands as the mesh was bound.
    static func mended(_ vertices: [SkinnedVertex], names: [String], places: [Mat4], bones: Rig) -> (vertices: [SkinnedVertex], moved: Int) {
        let robe = names.map { $0.hasPrefix("cloth_tunic") }, leg = names.map { $0.hasSuffix("Leg") }
        guard robe.contains(true), let segments = limbs(bones) else { return (vertices, 0) }
        var out = vertices, moved = 0
        func share(_ v: SkinnedVertex, _ of: [Bool]) -> Float { pairs(v).reduce(0) { $0 + (of[$1.0] ? $1.1 : 0) } }
        func place(_ v: SkinnedVertex) -> Triple { let p = SkinnedModel.skin(v, places); return Triple(Double(p.x), Double(p.y), Double(p.z)) }
        let cloth = vertices.indices.filter { share(vertices[$0], robe) > 0.5 }.map { (at: place(vertices[$0]), index: $0) }.sorted { $0.at.y < $1.at.y }
        guard let hem = cloth.first?.at.y else { return (vertices, 0) }
        let heights = cloth.map(\.at.y)
        for i in vertices.indices where share(vertices[i], leg) > 0.3 {
            let p = place(vertices[i])
            guard p.y > hem - 0.01 else { continue }
            let thick = segments.map { s in thickness(p, s) }.min() ?? 0
            let above = smoothstep(p.y - hem, 0.05, 0.11), bare = mix(skin, hidden, above), sure = max(above, smoothstep(thick, 1.3, 1.8))
            let still = mix(near, hiddenNear, sure), over = mix(far, hiddenFar, sure)
            // Only the cloth at about this height can be the nearest.
            var best = over * over, found = -1, k = heights.partitioningIndex { $0 >= p.y - over }
            while k < cloth.count, heights[k] <= p.y + over {
                let d = cloth[k].at - p, l = d.dot(d)
                if l < best { (best, found) = (l, cloth[k].index) }
                k += 1
            }
            guard found >= 0 else { continue }
            // What lies on the inside of the robe like a coat of paint is its lining, even where a leg could be as wide.
            let away = best.squareRoot(), coat = 1 - smoothstep(away, 0.010, 0.016), least = bare - 0.16 * coat
            let close = 1 - smoothstep(away, still, over), much = Float(close * smoothstep(thick, least, least + mix(soft, 0.08, coat)))
            guard much > 0.02 else { continue }
            out[i] = blended(vertices[i], vertices[found], much)
            moved += 1
        }
        return (out, moved)
    }

    /// The lowest place of the tunic in the file.
    static func hem(_ vertices: [SkinnedVertex], names: [String]) -> Float {
        let robe = names.map { $0.hasPrefix("cloth_tunic") }
        guard robe.contains(true) else { return 0 }
        return vertices.filter { v in pairs(v).reduce(Float(0)) { $0 + (robe[$1.0] ? $1.1 : 0) } > 0.5 }.map(\.py).min() ?? 0
    }

    /// The triangles in three parts: the feet and the shins come last. Who sits on the ground has them wholly under his robe, and with the knees so high
    /// one fold that slips off would show them. `down` is where the feet begin and `shins` where the shins do. Only under a robe that reaches the ankles.
    static func inOrder(_ indices: [UInt32], _ vertices: [SkinnedVertex], names: [String], places: [Mat4], bones: Rig) -> (indices: [UInt32], down: Int, shins: Int) {
        let leg = names.map { $0.hasSuffix("Leg") }, whole = names.map { $0.hasSuffix("Leg") || $0.hasSuffix("Foot") || $0.contains("Toe") }
        guard names.contains(where: { $0.hasPrefix("cloth_tunic") }), let knee = bones["LeftLeg"]?.world.position.y, let foot = bones["LeftFoot"]?.world.position.y, Double(hem(vertices, names: names)) < foot else { return (indices, indices.count, indices.count) }
        func share(_ v: SkinnedVertex, _ of: [Bool]) -> Float { pairs(v).reduce(0) { $0 + (of[$1.0] ? $1.1 : 0) } }
        let from = Float(foot + (knee - foot) * 0.25), isBare = vertices.map { share($0, whole) > 0.5 }
        let isShin = vertices.map { share($0, leg) > 0.5 && SkinnedModel.skin($0, places).y > from }
        var always: [UInt32] = [], feet: [UInt32] = [], shins: [UInt32] = []
        always.reserveCapacity(indices.count)
        for t in stride(from: 0, to: indices.count, by: 3) {
            let own = indices[t..<(t + 3)]
            // One corner is enough: here and there the workshop's mesh has grown from the shin into the robe, and such a web is drawn long when he sits.
            if own.contains(where: { isShin[Int($0)] }) { shins += own } else if own.contains(where: { isBare[Int($0)] }) { feet += own } else { always += own }
        }
        return (always + feet + shins, always.count, always.count + feet.count)
    }

    /// How a leg of this mesh lies around its bone: `aside` in metres where the bones stand, `upper` and `lower` in thicknesses of the shape above, at both ends.
    struct Limb { let aside: Triple, upper, lower: Double }

    /// Only of the legs that come out of that shape by more than a thumb: the others keep it.
    static func legs(_ vertices: [SkinnedVertex], names: [String], places: [Mat4], bones: Rig) -> [String: Limb] {
        guard names.contains(where: { $0.hasPrefix("cloth_tunic") }), let segments = limbs(bones) else { return [:] }
        var found: [String: Limb] = [:]
        for (k, part) in ["LeftUpLeg", "LeftLeg", "RightUpLeg", "RightLeg"].enumerated() {
            let own = names.map { $0.hasSuffix(part) }, s = segments[k], way = (s.b - s.a).unit, long = s.a.distance(to: s.b)
            let one = way.cross(.right).unit, two = way.cross(one)
            let skin = vertices.filter { pairs($0).reduce(Float(0)) { $0 + (own[$1.0] ? $1.1 : 0) } > 0.6 }.map { v -> (along: Double, x: Double, y: Double) in
                let q = SkinnedModel.skin(v, places), p = Triple(Double(q.x), Double(q.y), Double(q.z)) - s.a
                return (p.dot(way) / long, p.dot(one), p.dot(two))
            }
            /// How far the leg reaches to twelve sides of a middle, in thicknesses.
            func reach(_ x: Double, _ y: Double, _ from: Double, _ to: Double) -> [Double] {
                var out = [Double](repeating: 0, count: 12)
                for p in skin where p.along > from && p.along < to {
                    let side = Int((atan2(p.y - y, p.x - x) / (2 * .pi) + 1) * 12) % 12
                    out[side] = max(out[side], hypot(p.x - x, p.y - y) / (s.ra + (s.rb - s.ra) * p.along))
                }
                return out
            }
            let all = reach(0, 0, 0.1, 0.95)
            // A leg of which the workshop took away what the robe hides says nothing.
            guard all.allSatisfy({ $0 > 0.4 }), let most = all.max(), (most - 1) * s.rb > 0.012 else { continue }
            var x = 0.0, y = 0.0
            for (i, r) in all.enumerated() {
                let turn = (Double(i) + 0.5) / 12 * 2 * .pi, far = r / 6 * (s.ra + s.rb) * 0.5
                x += cos(turn) * far; y += sin(turn) * far
            }
            // A leg is not round. Between its mean and its widest side the cloth lies on it and does not stand off.
            func wide(_ from: Double, _ to: Double) -> Double {
                let r = reach(x, y, from, to).filter { $0 > 0 }
                return max(1, ((r.max() ?? 1) + r.reduce(0, +) / Double(max(1, r.count))) / 2)
            }
            found[part] = Limb(aside: one * x + two * y, upper: wide(0.1, 0.5), lower: wide(0.5, 0.95))
        }
        return found
    }

    /// Hip to knee and knee to ankle of both legs, with their thickness.
    private static func limbs(_ bones: Rig) -> [(a: Triple, b: Triple, ra: Double, rb: Double)]? {
        var all: [(a: Triple, b: Triple, ra: Double, rb: Double)] = []
        for side in ["Left", "Right"] {
            guard let hip = bones[side + "UpLeg"]?.world.position, let knee = bones[side + "Leg"]?.world.position, let foot = bones[side + "Foot"]?.world.position else { return nil }
            let size = hip.distance(to: knee) / 0.40
            all.append((hip, knee, thigh.0 * size, thigh.1 * size))
            all.append((knee, foot, shin.0 * size, shin.1 * size))
        }
        return all
    }

    private static func thickness(_ p: Triple, _ s: (a: Triple, b: Triple, ra: Double, rb: Double)) -> Double {
        let way = s.b - s.a, t = clamp((p - s.a).dot(way) / max(1e-9, way.dot(way)))
        return p.distance(to: s.a + way * t) / (s.ra + (s.rb - s.ra) * t)
    }

    private static func pairs(_ v: SkinnedVertex) -> [(Int, Float)] {
        [(Int(v.joints.x), v.weights.x), (Int(v.joints.y), v.weights.y), (Int(v.joints.z), v.weights.z), (Int(v.joints.w), v.weights.w)]
    }

    /// The four strongest joints of both.
    private static func blended(_ a: SkinnedVertex, _ b: SkinnedVertex, _ much: Float) -> SkinnedVertex {
        var sum: [Int: Float] = [:]
        for (j, w) in pairs(a) where w > 0 { sum[j, default: 0] += w * (1 - much) }
        for (j, w) in pairs(b) where w > 0 { sum[j, default: 0] += w * much }
        let kept = sum.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(4), all = kept.reduce(Float(0)) { $0 + $1.value }
        var v = a, joints = SIMD4<UInt16>(), weights = SIMD4<Float>()
        for (k, e) in kept.enumerated() { joints[k] = UInt16(e.key); weights[k] = e.value / all }
        v.joints = joints
        v.weights = Float4Packed(x: weights.x, y: weights.y, z: weights.z, w: weights.w)
        return v
    }
}

private extension Array {
    /// First index whose element passes, in an array where all that pass come last.
    func partitioningIndex(_ passes: (Element) -> Bool) -> Int {
        var low = 0, high = count
        while low < high { let mid = (low + high) / 2; if passes(self[mid]) { high = mid } else { low = mid + 1 } }
        return low
    }
}

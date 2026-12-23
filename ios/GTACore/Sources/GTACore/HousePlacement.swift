// Port of the ground sampling in src/village-house-placement.ts.
import Foundation

/// Height of the triangles that are actually drawn, not of the bilinear surface.
public func renderedGroundHeight(_ t: Terrain, _ x: Double, _ z: Double, segments: Int? = nil) -> Double {
    // Outside the village the land near the player is drawn with the same cells, over the whole region.
    let wider = max(abs(x), abs(z)) > t.size / 2 && t.region != nil
    let size = wider ? t.extent : t.size
    let step = wider ? t.step : t.size / Double(segments ?? t.n - 1)
    let isEndless = wider && t.wider != nil, first = isEndless ? -Double.infinity : 0
    let limit = isEndless ? .infinity : (wider ? size / step : Double(segments ?? t.n - 1)) - 1e-8
    let gx = min(limit, max(first, (x + size / 2) / step))
    let gz = min(limit, max(first, (z + size / 2) / step))
    let ix = floor(gx), iz = floor(gz)
    let fx = gx - ix, fz = gz - iz
    let x0 = ix * step - size / 2, z0 = iz * step - size / 2
    let b = t.heightAt(x0 + step, z0)
    let c = t.heightAt(x0, z0 + step)
    // Triangles a,c,b and c,d,b: the +X/-Z diagonal.
    if fx + fz <= 1 {
        let a = t.heightAt(x0, z0)
        return a + fx * (b - a) + fz * (c - a)
    }
    let d = t.heightAt(x0 + step, z0 + step)
    return d + (1 - fz) * (b - d) + (1 - fx) * (c - d)
}

private func edgeStops(_ t: Terrain, _ a: Vec2, _ b: Vec2, _ spacings: [Double], _ rendered: Double) -> [Double] {
    var stops = [0.0, 1.0]
    func crossings(_ start: Double, _ end: Double, _ spacing: Double, _ offset: Double) {
        if abs(end - start) < 1e-10 { return }
        let lo = Int(ceil((min(start, end) + offset) / spacing))
        let hi = Int(floor((max(start, end) + offset) / spacing))
        guard lo <= hi else { return }
        for i in lo...hi {
            let u = (Double(i) * spacing - offset - start) / (end - start)
            if u > 1e-8 && u < 1 - 1e-8 { stops.append(u) }
        }
    }
    for spacing in spacings {
        crossings(a.x, b.x, spacing, t.size / 2)
        crossings(a.z, b.z, spacing, t.size / 2)
    }
    crossings(a.x + a.z, b.x + b.z, rendered, t.size)
    stops.sort()
    var out: [Double] = []
    for i in stops.indices where i == 0 || stops[i] - stops[i - 1] > 1e-8 { out.append(stops[i]) }
    return out
}

/// Exact extrema of the ground under a rotated rectangle.
public func footprintHeightRange(_ t: Terrain, _ b: Building, segments: Int? = nil,
                                 renderedOnly: Bool = false) -> (min: Double, max: Double) {
    let cells = segments ?? t.n - 1
    let rendered = t.size / Double(cells)
    let spacings = rendered == t.step ? [t.step] : [t.step, rendered]
    let signs = [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)]
    let corners = signs.map { buildingPoint(b, $0.0 * b.w / 2, $0.1 * b.d / 2) }
    var low = Double.infinity, high = -Double.infinity

    @discardableResult func sample(_ p: Vec2) -> Double {
        let drawn = renderedGroundHeight(t, p.x, p.z, segments: cells)
        let measured = renderedOnly ? drawn : t.heightAt(p)
        low = min(low, drawn, measured)
        high = max(high, drawn, measured)
        return measured
    }
    for e in 0..<4 {
        let a = corners[e], c = corners[(e + 1) % 4]
        let stops = edgeStops(t, a, c, spacings, rendered)
        func at(_ u: Double) -> Vec2 { Vec2(x: a.x + (c.x - a.x) * u, z: a.z + (c.z - a.z) * u) }
        for i in 0..<(stops.count - 1) {
            let lo = stops[i], hi = stops[i + 1]
            let h0 = sample(at(lo)), h1 = sample(at(hi)), hm = sample(at((lo + hi) / 2))
            let quadratic = 2 * (h0 + h1 - 2 * hm)
            let linear = h1 - h0 - quadratic
            if abs(quadratic) > 1e-10 {
                let u = -linear / (2 * quadratic)
                if u > 0 && u < 1 { sample(at(lo + u * (hi - lo))) }
            }
        }
    }
    let xs = corners.map(\.x), zs = corners.map(\.z)
    let half = t.size / 2
    for spacing in spacings {
        let x0 = Int(ceil((xs.min()! + half) / spacing)), x1 = Int(floor((xs.max()! + half) / spacing))
        let z0 = Int(ceil((zs.min()! + half) / spacing)), z1 = Int(floor((zs.max()! + half) / spacing))
        if x0 > x1 || z0 > z1 { continue }
        for iz in z0...z1 {
            for ix in x0...x1 {
                let p = Vec2(x: Double(ix) * spacing - half, z: Double(iz) * spacing - half)
                let q = localPoint(b, p.x, p.z)
                if abs(q.x) <= b.w / 2 + 1e-8 && abs(q.z) <= b.d / 2 + 1e-8 { sample(p) }
            }
        }
    }
    return (low, high)
}

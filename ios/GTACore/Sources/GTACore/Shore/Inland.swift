// How far every point of the ground is from the water. The plain beside the lake is almost level, so its height alone would make a beach
// of a hundred metres: sand and shingle lie where the waves have been.
import Foundation

/// Metres to the nearest water for each height of a square, row by row, 0 in the lake and never more than `most`.
public func metresInland(_ h: [Float], side n: Int, step: Double, most: Double = 400) -> [Float] {
    guard n > 1, h.count == n * n else { return [Float](repeating: Float(most), count: h.count) }
    let cap = Float(most), s = Float(step), slant = s * Float(2).squareRoot()
    var d = [Float](repeating: cap, count: h.count)
    // Beside the lake the edge lies where the ground between two heights goes through zero.
    for j in 0..<n {
        for i in 0..<n {
            let k = j * n + i, a = h[k]
            if a < 0 { d[k] = 0; continue }
            func edge(_ other: Int) { let b = h[other]; if b < 0 { d[k] = min(d[k], s * a / (a - b)) } }
            if i > 0 { edge(k - 1) }
            if i < n - 1 { edge(k + 1) }
            if j > 0 { edge(k - n) }
            if j < n - 1 { edge(k + n) }
        }
    }
    // Two sweeps carry it over the land.
    for j in 0..<n {
        for i in 0..<n {
            let k = j * n + i
            var best = d[k]
            if i > 0 { best = min(best, d[k - 1] + s) }
            if j > 0 {
                best = min(best, d[k - n] + s)
                if i > 0 { best = min(best, d[k - n - 1] + slant) }
                if i < n - 1 { best = min(best, d[k - n + 1] + slant) }
            }
            d[k] = best
        }
    }
    for j in stride(from: n - 1, through: 0, by: -1) {
        for i in stride(from: n - 1, through: 0, by: -1) {
            let k = j * n + i
            var best = d[k]
            if i < n - 1 { best = min(best, d[k + 1] + s) }
            if j < n - 1 {
                best = min(best, d[k + n] + s)
                if i > 0 { best = min(best, d[k + n - 1] + slant) }
                if i < n - 1 { best = min(best, d[k + n + 1] + slant) }
            }
            d[k] = best
        }
    }
    // The steps of the grid would show in the line where the grass begins.
    for _ in 0..<2 {
        let old = d
        for j in 1..<n - 1 {
            for i in 1..<n - 1 where old[j * n + i] > s * 0.5 && old[j * n + i] < cap {
                let k = j * n + i
                let around = old[k - 1] + old[k + 1] + old[k - n] + old[k + n]
                let corners = old[k - n - 1] + old[k - n + 1] + old[k + n - 1] + old[k + n + 1]
                d[k] = old[k] * 0.25 + around * 0.125 + corners * 0.0625
            }
        }
    }
    return d
}

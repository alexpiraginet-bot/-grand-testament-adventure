// The simple motion of the automatic walk: port of `move` in src/village-physics.ts. No jump, no flight, no body volume.
import Foundation

extension VillagePhysics {
    /// Slides along walls in slices of at most 10.5 cm and climbs one step at a time. `other` is what the village does not know:
    /// water, trees, boats and people.
    public func move(_ start: Vec2, dx: Double, dz: Double, other: (Double, Double) -> Bool = { _, _ in false }) -> Vec2 {
        var out = start
        let n = max(1, Int(ceil(hypot(dx, dz) / 0.105)))
        func tryStep(_ mx: Double, _ mz: Double) -> Bool {
            var x = out.x + mx, z = out.z + mz
            for _ in 0..<4 {
                var changed = false
                for box in walkSolids(x, z) {
                    guard let push = contact(x, z, box, bodyRadius) else { continue }
                    x += push.x
                    z += push.z
                    changed = true
                }
                if !changed { break }
            }
            // Near a rounded corner the push can make the step longer. Keep its direction, not its length.
            let sx = x - out.x, sz = z - out.z, travel = sx * sx + sz * sz, budget = mx * mx + mz * mz
            if travel > budget + 1e-12 {
                let scale = (budget / travel).squareRoot()
                x = out.x + sx * scale
                z = out.z + sz * scale
            }
            if other(x, z) || blocked(x, z) || hypot(x - out.x, z - out.z) > 0.115 { return false }
            if abs(heightAt(x, z) - heightAt(out.x, out.z)) > 0.265 { return false }
            out = Vec2(x, z)
            return true
        }
        let sx = dx / Double(n), sz = dz / Double(n)
        for _ in 0..<n where !tryStep(sx, sz) && !tryStep(sx, 0) { _ = tryStep(0, sz) }
        return out
    }
}

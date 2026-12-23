// By day a room has no lamp: its light comes through the passage from the yard, and fades towards the corners.
import Foundation

extension Dwelling {
    /// The middle of the opening that lights the room of this place, in the world.
    public func doorway(for p: Vec2) -> Point3? {
        let x = localPoint(plan, p.x, p.z).x
        guard let o = openings.filter({ $0.kind == .passage }).min(by: { abs($0.x - x) < abs($1.x - x) }) else { return nil }
        return Point3(buildingPoint(plan, o.x, o.z), y: plan.y + mix(o.bottom, o.top, 0.6))
    }
}

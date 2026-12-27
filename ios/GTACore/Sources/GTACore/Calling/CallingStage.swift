// Where a call happens: the edge of the water, the way out into the lake and the boat of Zebedee on its bed. The side of the
// lake is found as `companionNets` of src/companions-landing.ts does; how far out each one stands comes from the depth.
import Foundation

struct CallingStage {
    /// The point of the mission, on the sand.
    let at: Vec2
    /// Of length 1: into the lake, and to the right of who looks there.
    let out: Vec2, along: Vec2

    /// `tangent` runs along the shore.
    init(_ terrain: Terrain, at: Vec2, tangent: Vec2) {
        self.at = at
        let side = Vec2(tangent.z, -tangent.x)
        func height(_ o: Double) -> Double { terrain.heightAt(at.x + side.x * o, at.z + side.z * o) }
        out = height(3.2) < height(-3.2) ? side : Vec2(-side.x, -side.z)
        along = Vec2(-out.z, out.x)
    }

    func place(_ o: Double, _ a: Double = 0) -> Vec2 { Vec2(at.x + out.x * o + along.x * a, at.z + out.z * o + along.z * a) }

    /// How far out the water is so deep for the first time.
    func reach(_ terrain: Terrain, depth: Double, within limit: Double = 18) -> Double {
        var o = 2.0
        while o < limit && terrain.heightAt(place(o)) > -depth { o += 0.25 }
        return o
    }
}

/// The boat of Zebedee, aground in the shallows with its side to the beach. Nobody rows it. Simon has one like it (Luke 5:3), which lies beside the
/// place where he and Andrew throw their net.
public struct ZebedeeBoat {
    static let scale = 0.94, planks = 0.174
    /// Which hull of the fleet draws it: the bare one.
    public static let plan = 1
    public let pose: BoatPose
    let solid: Obstacle

    /// `aside` metres along the shore. `turn` brings the bow towards the sand, or out into the lake when it is less than nothing.
    init(_ terrain: Terrain, _ stage: CallingStage, aside: Double = 0, turn: Double = 0.2) {
        let center = stage.place(stage.reach(terrain, depth: 0.19) + 0.4, aside), bow = Vec2(stage.along.x * cos(turn) - stage.out.x * sin(turn), stage.along.z * cos(turn) - stage.out.z * sin(turn))
        let yaw = atan2(-bow.z, bow.x)
        var y = -Double.infinity
        for i in -8...8 {
            for side in [-1.0, 0, 1] {
                let p = Fleet.hull(Double(i) / 9, side == 0 ? 0 : 0.2, side), x = p.x * Self.scale, z = side == 0 ? 0 : p.z * Self.scale
                y = max(y, terrain.heightAt(center.x + x * cos(yaw) + z * sin(yaw), center.z - x * sin(yaw) + z * cos(yaw)) - p.y * Self.scale)
            }
        }
        // A few millimetres of settling hide the seam under the keel.
        pose = BoatPose(x: center.x, y: y - 0.012, z: center.z, yaw: yaw, pitch: 0.012, roll: 0.035)
        solid = Obstacle(x: center.x, z: center.z, hx: Fleet.length / 2 * Self.scale * 0.93, hz: Fleet.beam / 2 * Self.scale * 0.86, rot: yaw,
                         bottom: y - 0.4, top: y + 0.78 * Self.scale)
    }

    /// A place in the boat: metres towards the bow, towards the lake side of the hull and above its waterline.
    func point(_ x: Double, _ y: Double, _ z: Double) -> Point3 {
        let p = pose.rotation.turning(Point3(x: x, y: y, z: z))
        return Point3(x: pose.x + p.x, y: pose.y + p.y, z: pose.z + p.z)
    }
    /// 1 when the beach is on the side of positive z of the hull, -1 otherwise.
    func beachSide(_ stage: CallingStage) -> Double {
        let a = point(0, 0, 1)
        return (a.x - pose.x) * stage.out.x + (a.z - pose.z) * stage.out.z < 0 ? 1 : -1
    }
    /// Whether a body there touches the hull.
    func holds(_ x: Double, _ z: Double, pad: Double = bodyRadius) -> Bool {
        let dx = x - pose.x, dz = z - pose.z, c = cos(pose.yaw), s = sin(pose.yaw)
        return abs(dx * c - dz * s) < solid.hx + pad && abs(dx * s + dz * c) < solid.hz + pad
    }
    var deck: Double { pose.y + Self.planks * Self.scale }
}

// The small cargo boats that lie at the four piers and the way on board: port of src/regional-boat.ts, src/regional-pier-access.ts
// and `fishingBerth` in src/lake-quay-rig.ts.
import Foundation

public struct CargoBoat: Sendable {
    /// Numbers beyond those of `Fleet.plans`: 41 Genesaré, 42 Magdala, 43 Tibérias, 44 Betsaida.
    public let id: Int
    public let port: RegionalPort
    public let plan: BoatPlan
    static let pushSeconds = 1.90, seconds = pushSeconds + 10.40
    /// The place at the helm of a boat without a crew.
    private static let station = Point3(x: -0.4, y: 0.176, z: 0), rope = colorBytes(0xb89059)
    private static let ids = ["port-gennesaret": 41, "port-magdala": 42, "port-tiberias": 43, "port-bethsaida": 44]

    public init(_ port: RegionalPort) {
        self.port = port
        id = Self.ids[port.site.id]!
        let m = port.mooring
        plan = BoatPlan(m.at.x, m.at.z, m.rot, m.scale, .reefed)
        foot = m.u - 1.45
    }

    /// On its ropes, rocked by the lake.
    public func pose(time t: Double, _ wave: BoatPose.Wave) -> BoatPose { .moored(plan, id, time: t, wave) }

    // MARK: Leaving the pier

    /// Where the player takes the helm.
    var gate: (at: Vec2, heading: Double) { (port.point(port.length + 1.5, -9.5), port.heading) }
    /// Where the pole pushes against the pier, and away from it.
    var brace: (at: Point3, away: Vec2) { (Point3(port.point(port.length - 9 + 0.046, -0.965), y: 0.552), Vec2(-port.right.x, -port.right.z)) }
    static func push(_ seconds: Double) -> Double { ease(seconds / pushSeconds) }
    /// First broadside away from the pier, then forward in a curve that begins and ends parallel to it.
    func passage(_ seconds: Double, bob: Double) -> (at: Vec2, heading: Double) {
        let r = ease((seconds - Self.pushSeconds) / (Self.seconds - Self.pushSeconds))
        let u = port.length - 9 + 10.5 * r, v = -2.58 - 0.95 * Self.push(seconds) - 5.97 * ease(r)
        return (port.point(u, v), port.heading - atan2(5.97 * 6 * r * (1 - r), 10.5) - bob)
    }

    // MARK: Going on board

    /// Metres along the pier.
    private let foot: Double
    private var length: Double { port.length + RegionalPort.end }
    /// Distance between two posts.
    private var step: Double { (length - 0.42) / (length / 3.36).rounded() }
    private func post(_ i: Double) -> Point3 {
        let u = 0.28 + step * i
        return Point3(port.point(u, -RegionalPort.width / 2 - 0.03), y: port.top(u) + 0.61)
    }

    var spot: Point3 { Point3(port.point(foot, -0.42), y: port.top(foot)) }
    func isNear(_ p: Vec2) -> Bool {
        let (u, v) = port.coords(p.x, p.z)
        return abs(u - foot) < 0.85 && v > -0.60 && v < 0.32
    }
    /// The rope between two posts that opens for him, and how far it hangs down then.
    var opening: (a: Point3, b: Point3, down: Double) {
        let i = floor((foot - 0.28) / step)
        return (post(i), post(i + 1), 0.57)
    }
    /// Three steps on the pier, four over the rail and the stored oars, and the place at the helm.
    func steps(_ pose: BoatPose) -> [Point3] {
        let turn = pose.rotation, s = plan.scale
        func dock(_ v: Double, _ h: Double) -> Point3 { Point3(port.point(foot, v), y: port.top(foot) + h) }
        func board(_ x: Double, _ y: Double, _ z: Double) -> Point3 {
            let p = turn.turning(Point3(x: x * s, y: y * s, z: z * s))
            return Point3(x: p.x + pose.x, y: p.y + pose.y, z: p.z + pose.z)
        }
        return [dock(-0.42, 0), dock(-0.7, 0.058), dock(-0.985, 0.122), board(-0.526, 0.865, 1.07), board(-0.602, 0.719, 0.35),
                board(-0.656, 0.436, 0.129), board(-0.635, 0.176, -0.112), board(Self.station.x, Self.station.y, Self.station.z)]
    }

    // MARK: Its ropes

    /// Two ropes from the rail to the posts, drawn within 126 m.
    public func ropes(_ pose: BoatPose) -> [CordSegment] {
        let turn = pose.rotation, s = plan.scale, u = port.mooring.u
        return [-1.0, 1].flatMap { side -> [CordSegment] in
            let n = ((u + side * 2.39 - 0.28) / step + 0.5).rounded(.down), at = 0.28 + step * n
            let pile = Point3(port.point(at, -RegionalPort.width / 2 - 0.03), y: port.top(at) + 0.523), rail = Fleet.hull(0.764 * side, 1, 1)
            let p = turn.turning(Point3(x: rail.x * s, y: rail.y * s, z: rail.z * s)), end = Point3(x: p.x + pose.x, y: p.y + pose.y, z: p.z + pose.z)
            var last = pile
            return (1...7).map { j in
                let k = Double(j) / 7
                let next = Point3(x: mix(pile.x, end.x, k), y: mix(pile.y, end.y, k) - 0.62 * k * (1 - k), z: mix(pile.z, end.z, k))
                defer { last = next }
                return CordSegment(last, next, 0.023, color: Self.rope)
            }
        }
    }
}

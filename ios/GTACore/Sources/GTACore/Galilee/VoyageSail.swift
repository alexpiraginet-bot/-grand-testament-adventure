// The square sail of the skiff on the passages between the towns: port of `squareSail` in src/lake-voyage-rig.ts. The mast, the
// yard and their stays are baked in galileia.bin; the cloth changes its shape in every frame, so its corners are computed here.
import Foundation

/// The cloth in the frame of the yard, in the records of a `SceneryChunk`.
public struct SailCloth: Sendable {
    /// `packed_ushort4` place, `packed_short2` octahedral normal, `packed_uchar4` root of the colour, `packed_float2` uv.
    public let vertices: [UInt8]
    public let low, size: Float3
    public let brightness: Float
}

public struct VoyageSail {
    static let mast = 1.91, height = 5.33

    /// The frame of mast and stays, and the one of the yard with its cloth.
    public let frame, yard: SceneryInstance
    /// From the lower corners of the cloth to the thwart, then through the hands of the sailor when he holds them.
    public let sheets: [CordSegment]
    private let hoist, time: Double
    private let grid: (w: Int, h: Int)

    /// The faces never change: upload them once.
    public static func indices(mobile: Bool) -> [UInt16] {
        let (w, h) = grid(mobile)
        return (1...h).flatMap { j in
            (1...w).flatMap { i -> [UInt16] in
                let k = j * (w + 1) + i, (a, b, c, d) = (k - w - 2, k - w - 1, k, k - 1)
                return [a, b, d, b, c, d].map(UInt16.init)
            }
        }
    }
    private static func grid(_ mobile: Bool) -> (w: Int, h: Int) { mobile ? (12, 8) : (24, 15) }

    /// `palms` in the world, left then right.
    init(_ pilot: SkiffPilot, _ pose: BoatPose, time: Double, mobile: Bool, palms: [Point3]? = nil) {
        let s = SkiffPilot.berth.scale, turn = pose.rotation, size = Float3(Float(s), Float(s), Float(s))
        let trim = Rotation3(yaw: pilot.hoist * (0.092 + 9.5 * pilot.windHeel)), top = Point3(x: Self.mast + 0.137, y: Self.height, z: 0)
        /// From the frame of the boat to the lake.
        func world(_ p: Point3) -> Point3 {
            let q = turn.turning(Point3(x: p.x * s, y: p.y * s, z: p.z * s))
            return Point3(x: pose.x + q.x, y: pose.y + q.y, z: pose.z + q.z)
        }
        frame = SceneryInstance(at: pose.at, turn, scale: size)
        yard = SceneryInstance(at: world(top), turn * trim, scale: size)
        (hoist, self.time, grid) = (pilot.hoist, time, Self.grid(mobile))
        let color = colorBytes(0xb89059), (w, h) = grid
        var cords: [CordSegment] = []
        for (i, side) in [-1.0, 1.0].enumerated() {
            let c = trim.turning(Self.point(i * w, h, grid, pilot.hoist, time))
            let lead = world(Point3(x: 1.43, y: 0.833, z: side * 1.018))
            cords.append(CordSegment(world(Point3(x: c.x + top.x, y: c.y + top.y, z: c.z + top.z)), lead, 0.013 * s, color: color))
            guard let palms else { continue }
            cords.append(CordSegment(lead, palms[i], 0.012 * s, color: color))
            cords.append(CordSegment(palms[i], world(Point3(x: 0.263, y: 0.704, z: side * 1.03)), 0.012 * s, color: color))
        }
        sheets = cords
    }

    private static func point(_ i: Int, _ j: Int, _ grid: (w: Int, h: Int), _ k: Double, _ t: Double) -> Point3 {
        let u: Double = Double(i) / Double(grid.w), v: Double = Double(j) / Double(grid.h), n = Double(i)
        let s: Double = u * 2 - 1, full: Double = 1 - s * s, curve: Double = sin(v * .pi)
        let ripple: Double = 0.042 * sin(n * 1.91 + 0.44 * v - 2.7 * t), flutter: Double = 0.031 * cos(n * 4.8 + v - 1.2 * t)
        let billow: Double = curve * (0.16 + 0.46 * full + ripple + flutter) + v * (0.41 + 0.053 * full)
        let fold: Double = 0.129 * sin(2 * .pi * v) + 0.019 * sin(33 * u)
        let drop: Double = v * (0.238 + k * 2.99 + k * 0.123 * full)
        let y: Double = 0.052 * s * (2.079 + k * v * 0.25) - 0.047 - drop - 0.034 * sin(n * 1.846) * v
        return Point3(x: fold * (1 - k) + k * billow, y: y, z: s * (2.079 + k * v * 0.25))
    }

    /// Hems in red ochre, a band above the lower one, and a seam at every fourth thread.
    private static func color(_ i: Int, _ j: Int, _ grid: (w: Int, h: Int)) -> Float3 {
        let isHem = j == 0 || j == grid.h || i == 0 || i == grid.w
        let seam: Double = (i % 4 == 0 ? 0.91 : 1) * (0.95 + 0.05 * sin(Double(i) * 2.39 + Double(j) * 3.45))
        return linearColor(isHem ? 0x903e2a : j == grid.h - 1 ? 0xc68c52 : 0xffecd0) * Float(seam)
    }

    func corners() -> (places: [Float3], normals: [Float3]) {
        let (w, h) = grid
        let places = (0...h).flatMap { j in (0...w).map { i -> Float3 in
            let p = Self.point(i, j, grid, hoist, time)
            return Float3(Float(p.x), Float(p.y), Float(p.z))
        } }
        var normals = [Float3](repeating: Float3(0, 0, 0), count: places.count)
        for j in 1...h {
            for i in 1...w {
                let k = j * (w + 1) + i, (a, b, c, d) = (k - w - 2, k - w - 1, k, k - 1)
                for (p, q, r) in [(a, b, d), (b, c, d)] {
                    let n = cross(places[r] - places[q], places[p] - places[q])
                    for v in [p, q, r] { normals[v] += n }
                }
            }
        }
        return (places, normals)
    }

    /// Drawn with the instance `yard` and the material `GalileeScenery.linen`, both sides.
    public func cloth() -> SailCloth {
        let (w, h) = grid, (places, normals) = corners()
        var colors: [Float3] = [], uvs: [SIMD2<Float>] = []
        for j in 0...h {
            for i in 0...w {
                colors.append(Self.color(i, j, grid))
                uvs.append(SIMD2(Float(Double(i) / Double(w) * 4.35), Float(Double(j) / Double(h) * 3.22)))
            }
        }
        let packed = packVertices(places, normals, colors, uvs)
        return SailCloth(vertices: packed.bytes, low: packed.low, size: packed.size, brightness: packed.brightness)
    }
}

extension BoatRide {
    /// The sail of the skiff, near enough to be seen: within 185 m on a phone. `hero` steers it or stands on land.
    public func sail(_ hero: Walker, time: Double, mobile: Bool) -> VoyageSail? {
        guard !ports.isEmpty, hypot(pose.x - hero.pos.x, pose.z - hero.pos.z) < (mobile ? 185 : 286) else { return nil }
        let body = Rotation3(yaw: -hero.heading)
        let palms = pilot.isFlying ? wrists?.map { w -> Point3 in
            let p = body.turning(w)
            return Point3(x: hero.pos.x + p.x, y: seat.y + p.y - 0.031, z: hero.pos.z + p.z)
        } : nil
        return VoyageSail(pilot, pose, time: time, mobile: mobile, palms: palms)
    }

    /// How far the plank of a port is lowered, 1 when he can walk over it.
    func plank(of port: RegionalPort) -> Double {
        guard pilot.port == port else { return 0 }
        switch pilot.phase {
        case .quay: return ease(pilot.elapsed / 0.38)
        case .depart: return 1 - ease(pilot.elapsed / 0.39)
        default: return pilot.isOnPier ? 1 : 0
        }
    }
    /// It hangs on the edge of the pier beside the berth and swings down to the skiff.
    func gangplank(of port: RegionalPort) -> SceneryInstance {
        let hinge = port.point(port.length + Floatation.station * SkiffPilot.berth.scale, 0.83)
        return SceneryInstance(at: Point3(hinge, y: 0.591), Rotation3(yaw: .pi / 2 - port.heading) * .aroundX(-1.6 + 1.437 * plank(of: port)))
    }
}

// The oars, what they stir and the wake of the hull: port of src/harbor-ride-rig.ts.
import Foundation

/// Both oars, from the hands of the rower through the thole pins into the lake.
public struct Oars {
    public struct Oar: Equatable, Sendable { public var palm: Point3; public var turn: Rotation3; var isWet: Bool; public var isShown: Bool }
    /// Broken water where a blade went in.
    public struct Eddy: Equatable, Sendable {
        var at: Vec2; var heading, begin: Double

        /// A flat piece of 2 × 2 m with its strength, nil when it is over.
        func patch(_ time: Double, _ wave: BoatPose.Wave) -> WaterPatch? {
            let k: Double = clamp((time - begin) / 1.8)
            if k >= 1 { return nil }
            let r: Double = 0.27 + 1.17 * k.squareRoot(), y: Double = wave(at.x, at.z) + 0.034, strength: Double = 0.91 * pow(1 - k, 1.42)
            return WaterPatch(at: Point3(at, y: y), heading: heading + 0.2 * k, half: Vec2(1.17 * r, 0.75 * r), strength: strength)
        }
    }

    static let shaft = 3.72
    /// Left, then right.
    public private(set) var pair = [Oar](repeating: Oar(palm: Point3(x: 0, y: 0, z: 0), turn: Rotation3(), isWet: false, isShown: false), count: 2)
    public private(set) var eddies: [Eddy] = []
    /// Where the wrists of the rower should be, in his own frame: right, up, back.
    public private(set) var wrists: [Point3]?
    private var time = 0.0

    mutating func rest(_ dt: Double) {
        time += dt
        wrists = nil
        for i in pair.indices { pair[i].isShown = false; pair[i].isWet = false }
    }

    static func wrist(_ p: SkiffPilot, _ sign: Double) -> Point3 {
        // In a turn on the spot one blade drives ahead while the other backs water.
        let drive = clamp(p.speed / 1.23 - 1.32 * sign * p.turn, -1, 1), pull = 0.5 + 0.5 * sin(p.stroke), k = p.effort
        let motion = k * (0.41 + 0.59 * abs(drive)), reach = sign < 0 ? ease(p.reach / 0.34) : 1
        return Point3(x: mix(-0.24, sign * (0.187 + 0.021 * motion * pull), reach), y: mix(1.055, 1.094 + 0.227 * motion * pull, reach),
                      z: mix(-0.184, -0.335 + 0.115 * cos(p.stroke) * k * drive, reach))
    }

    /// True when a blade enters the water. Without a pose the oars are at rest.
    mutating func update(_ p: SkiffPilot, _ pose: BoatPose?, _ hero: Walker, y: Double, time t: Double, _ wave: BoatPose.Wave) -> Bool {
        time = t
        guard let pose, p.isRowing else { rest(0); time = t; return false }
        wrists = [Self.wrist(p, -1), Self.wrist(p, 1)]
        let hull = pose.rotation, body = Rotation3(yaw: -hero.heading), s = SkiffPilot.berth.scale
        var dipped = false
        for (i, sign) in [-1.0, 1.0].enumerated() {
            let shown = (p.phase != .launch || p.elapsed > 0.225) && (sign > 0 || p.reach > 0.34)
            pair[i].isShown = shown
            guard shown else { pair[i].isWet = false; continue }
            let w = body.turning(wrists![i]), pin = hull.turning(Point3(x: 0.97 * s, y: 1.332 * s, z: 0.97 * sign * s))
            let palm = Point3(x: hero.pos.x + w.x, y: y + w.y - 0.031, z: hero.pos.z + w.z)
            let dx = pin.x + pose.x - palm.x, dy = pin.y + pose.y - palm.y, dz = pin.z + pose.z - palm.z, l = (dx * dx + dy * dy + dz * dz).squareRoot()
            let dir = Point3(x: dx / l, y: dy / l, z: dz / l)
            // The blade turns flat on its way back over the water.
            let feather = ease((-sin(p.stroke) - 0.02) / 0.85) * p.effort
            pair[i].palm = palm
            pair[i].turn = Rotation3.fromForward(dir) * .aroundZ(feather * sign * 1.16)
            let tip = Point3(x: palm.x + dir.x * Self.shaft, y: palm.y + dir.y * Self.shaft, z: palm.z + dir.z * Self.shaft), wet = tip.y < wave(tip.x, tip.z)
            if wet && !pair[i].isWet && p.effort > 0.25 {
                eddies = (eddies + [Eddy(at: Vec2(tip.x, tip.z), heading: pose.yaw + 0.269 * sin(5.62 * t), begin: t)]).suffix(8)
                dipped = true
            }
            pair[i].isWet = wet
        }
        return dipped
    }

    func swirls(_ wave: BoatPose.Wave) -> [WaterPatch] { eddies.compactMap { $0.patch(time, wave) } }

    /// The torn crests around a blade, RGBA8 in sRGB.
    public static func texels(_ n: Int = 160) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: n * n * 4), random = SeededRandom(5581)
        func smooth(_ x: Double, _ a: Double, _ b: Double) -> Double { ease((x - a) / (b - a)) }
        for row in 0..<n {
            for col in 0..<n {
                let u: Double = (Double(col) + 0.5) * 2 / Double(n) - 1, v: Double = (Double(row) + 0.5) * 2 / Double(n) - 1
                let d: Double = hypot(u, v), a: Double = atan2(v, u), fine: Double = sin(19 * a)
                let bend: Double = 0.039 * sin(6 * a + 3 * d), curl: Double = 0.022 * cos(11 * a - 6 * d)
                let r: Double = d + bend + curl + 0.013 * fine
                func crest(_ rad: Double, _ spread: Double) -> Double { exp(-((r - rad) * (r - rad)) / (spread * spread)) }
                let slow: Double = 0.24 * sin(5 * a - 13 * d), quick: Double = 0.13 * cos(12 * a + 4 * d)
                let chop: Double = 0.5 + slow + quick + 0.13 * fine
                let rim: Double = 0.69 * crest(0.755, 0.043), middle: Double = 0.47 * crest(0.578, 0.063)
                let energy: Double = rim + middle + 0.32 * crest(0.36, 0.15)
                let grain: Double = 0.21 + 0.79 * random.next(), foam: Double = grain * (0.24 + 0.76 * chop)
                let light: Double = (0.28 + foam * 0.72) * (0.39 + 0.61 * chop)
                let density: Double = energy * (0.54 + 0.46 * foam) * (1 - smooth(d, 0.82, 1))
                let i = (row * n + col) * 4, colour: [Double] = [62 + 168 * light, 98 + 141 * light, 109 + 123 * light, 255 * density]
                for k in 0..<4 { data[i + k] = UInt8(clamp(colour[k], 0, 255)) }
            }
        }
        return data
    }
}

/// A flat piece of moving water.
public struct WaterPatch: Equatable, Sendable {
    public var at: Point3
    public var heading: Double
    public var half: Vec2
    public var strength: Double
}

/// One strip of foam on each side, left where the hull passed.
public struct BoatWake {
    /// 32 bytes: place on the lake and strength, then the place in the texture.
    public struct Vertex: Equatable, Sendable { public var place: Float4; public var uv: Float4 }
    private struct Mark { var x, z, fx, fz, t, force, s: Double }
    private static let capacity = 37, interval = 3.46 / 37.0
    /// The newest first.
    private var path: [Mark] = []
    private var previous: (x: Double, z: Double, yaw: Double, speed: Double, t: Double, s: Double)?
    private var next = 0.0, time = 0.0

    mutating func update(active: Bool, speed: Double, travelled: Double, _ p: BoatPose, time t: Double) {
        time = t
        guard active else { path = []; previous = nil; return }
        if let q = previous, t >= q.t, t - q.t <= 3.46 {} else { path = []; next = t }
        let q = previous ?? (p.x, p.z, p.yaw, speed, t, travelled), span = t - q.t, turn = atan2(sin(p.yaw - q.yaw), cos(p.yaw - q.yaw))
        while next <= t {
            let k = span > 0 ? (next - q.t) / span : 1, yaw = q.yaw + k * turn, v = q.speed + (speed - q.speed) * k, sign: Double = v < 0 ? -1 : 1
            let fx = cos(yaw) * sign, fz = -sin(yaw) * sign
            var force = clamp((abs(v) - 0.12) / 2.41)
            // Going astern swaps the sides: the strip is broken there.
            if let last = path.first, fx * last.fx + fz * last.fz < 0 { force = 0; path[0].force = 0 }
            path.insert(Mark(x: q.x + k * (p.x - q.x) + 1.24 * fx, z: q.z + k * (p.z - q.z) + 1.24 * fz, fx: fx, fz: fz, t: next, force: force, s: q.s + k * (travelled - q.s)), at: 0)
            if path.count > Self.capacity { path.removeLast() }
            next += Self.interval
        }
        previous = (p.x, p.z, p.yaw, speed, t, travelled)
    }

    /// Triangles of both strips, on the waves; empty when there is no foam to see.
    public func triangles(_ wave: BoatPose.Wave) -> [Vertex] {
        guard path.count > 1 else { return [] }
        let sides: [(sign: Double, edge: Double)] = [(-1, 0), (-1, 1), (1, 0), (1, 1)]
        var total = 0.0, rows: [[Vertex]] = []
        for p in path {
            let age: Double = time - p.t, k: Double = clamp(age / 3.34), opacity: Double = p.force * pow(1 - k, 1.39) * ease(age / 0.27)
            let spread: Double = 0.83 + age * (0.72 + 0.38 * p.force), width: Double = 0.59 + 1.6 * k, along = Float(p.s * 0.33 + age * 0.08)
            total += opacity
            rows.append(sides.map { side -> Vertex in
                let offset: Double = (spread + (side.edge - 0.5) * width) * side.sign
                let x: Double = p.x - p.fz * offset, z: Double = p.z + p.fx * offset
                return Vertex(place: Float4(Float(x), Float(wave(x, z) + 0.026), Float(z), Float(opacity * 0.92)), uv: Float4(Float(side.edge), along, 0, 0))
            })
        }
        if total <= 0.011 { return [] }
        var list: [Vertex] = []
        list.reserveCapacity((rows.count - 1) * 12)
        for (a, b) in zip(rows, rows.dropFirst()) {
            for j in [0, 2] { list += [a[j], b[j], a[j + 1], a[j + 1], b[j], b[j + 1]] }
        }
        return list
    }

    /// The foam of the strips, RGBA8 in sRGB, repeated along the way.
    public static func texels(_ n: Int = 128) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: n * n * 4), random = SeededRandom(1197)
        func smooth(_ x: Double, _ a: Double, _ b: Double) -> Double { ease((x - a) / (b - a)) }
        let tau = 2 * Double.pi
        for y in 0..<n {
            for x in 0..<n {
                let u: Double = Double(x) / Double(n), v: Double = Double(y) / Double(n)
                let wide: Double = 0.065 * sin(v * tau * 2), narrow: Double = 0.058 * sin(v * tau * 5 + 4 * u)
                let k: Double = u + wide + narrow + 0.019 * cos(tau * 16 * v)
                let foam: Double = 1 - smooth(abs(k - 0.36), 0.015, 0.295), fine: Double = 1 - smooth(abs(k - 0.73), 0.01, 0.124)
                let stipple: Double = pow(random.next(), 1.34), density: Double = (0.59 * foam + 0.27 * fine) * (0.32 + 0.68 * stipple)
                let i = (n * y + x) * 4
                data[i] = 211; data[i + 1] = 244; data[i + 2] = 222
                data[i + 3] = UInt8(clamp((255 * density * sin(u * .pi).squareRoot()).rounded(), 0, 255))
            }
        }
        return data
    }
}

extension Rotation3 {
    /// The shortest turn from +z to a direction of length 1.
    static func fromForward(_ d: Point3) -> Rotation3 {
        let w = 1 + d.z
        if w < 1e-9 { return Rotation3(x: 0, y: 1, z: 0, w: 0) }
        let l = (d.y * d.y + d.x * d.x + w * w).squareRoot()
        return Rotation3(x: -d.y / l, y: d.x / l, z: 0, w: w / l)
    }
}

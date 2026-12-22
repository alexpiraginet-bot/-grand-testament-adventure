// The water and the ropes of the well in motion: port of src/well-water.ts and of `rope` in src/well-lift.ts.
import Foundation

/// A lit vertex with its own colour. 32 bytes, same layout as `WellVertex` in Shaders.metal.
public struct WellVertex: Equatable, Sendable {
    public var x, y, z: Float
    /// Four signed bytes, length 127.
    public var normal: SIMD4<Int8>
    /// Linear colour and opacity, four half floats.
    public var color: SIMD4<UInt16>
    public var u, v: Float
}

/// Triangles ready for the graphics card.
public struct WellMesh: Equatable, Sendable {
    public internal(set) var vertices: [WellVertex] = []
    public internal(set) var indices: [UInt16] = []
    public var isEmpty: Bool { indices.isEmpty }

    mutating func add(_ p: Point3, _ n: Point3, _ c: SIMD4<Double>, _ u: Double = 0, _ v: Double = 0) {
        func byte(_ x: Double) -> Int8 { Int8((clamp(x, -1, 1) * 127).rounded()) }
        vertices.append(WellVertex(x: Float(p.x), y: Float(p.y), z: Float(p.z), normal: [byte(n.x), byte(n.y), byte(n.z), 0],
                                   color: [halfFloat(Float(c.x)), halfFloat(Float(c.y)), halfFloat(Float(c.z)), halfFloat(Float(c.w))],
                                   u: Float(u), v: Float(v)))
    }
}

/// Where the well of the drawing stands: +Z points at the hero.
struct WellPlace {
    let at: Point3, rot, yaw: Double, turn: Rotation3
    private let c, s: Double
    init(_ station: Station, side: Double) {
        at = Point3(x: station.x, y: station.y, z: station.z)
        rot = station.rot
        yaw = rot + (side < 0 ? .pi : 0)
        turn = Rotation3(yaw: yaw)
        (c, s) = (cos(yaw), sin(yaw))
    }
    func vector(_ p: Point3) -> Point3 { Point3(x: c * p.x + s * p.z, y: p.y, z: c * p.z - s * p.x) }
    func point(_ p: Point3) -> Point3 {
        let v = vector(p)
        return Point3(x: at.x + v.x, y: at.y + v.y, z: at.z + v.z)
    }
}

/// Rings around an axis, joined into one surface. Its normals come from the neighbours, so the waves catch the sky.
private struct Skin {
    let steps: Int
    var points: [Point3] = [], colors: [SIMD4<Double>] = []
    init(_ steps: Int, rows: Int) {
        self.steps = steps
        points.reserveCapacity(steps * rows)
        colors.reserveCapacity(steps * rows)
    }
    mutating func add(_ x: Double, _ y: Double, _ z: Double, _ c: SIMD4<Double>) { points.append(Point3(x: x, y: y, z: z)); colors.append(c) }

    func draw(_ place: WellPlace, into mesh: inout WellMesh) {
        let n = points.count, base = mesh.vertices.count
        for i in 0..<n {
            let u = i % steps
            let a = points[u == 0 ? i + steps - 1 : i - 1], b = points[u == steps - 1 ? i - steps + 1 : i + 1]
            let l = points[i < steps ? i : i - steps], r = points[i + steps >= n ? i : i + steps]
            let x = b.x - a.x, y = b.y - a.y, z = b.z - a.z, dx = r.x - l.x, dy = r.y - l.y, dz = r.z - l.z
            let nx = dy * z - dz * y, ny = dz * x - dx * z, nz = dx * y - dy * x, size = (nx * nx + ny * ny + nz * nz).squareRoot()
            let normal = size > 1e-12 ? Point3(x: nx / size, y: ny / size, z: nz / size) : Point3(x: 0, y: 1, z: 0)
            mesh.add(place.point(points[i]), place.vector(normal), colors[i])
        }
        for a in 0..<n - steps {
            let b = a % steps == steps - 1 ? a - steps + 1 : a + 1
            mesh.indices += [a, a + steps, b, b, a + steps, b + steps].map { UInt16(base + $0) }
        }
    }
}

/// The water in the pail, in the flask, between them and on the pool, at any instant of the action.
enum WellWater {
    private static let gravity = 9.81, tau = 2 * Double.pi
    private static let floor = Winch.bucketBottom, foot = Winch.bucketFoot, top = Winch.bucketHeight, brim = Winch.bucketInside
    private static let taper = (brim - foot) / (top - floor)
    private static let capacity = Double.pi * (top - floor) * (foot * foot + foot * brim + brim * brim) / 3
    /// Seconds from the lip of the pail to the mouth of the flask.
    private static let flight = Winch.filled - Winch.endFlow
    private static let breakup = Winch.endFlow - 0.025, emerge = 1.499
    private static let rate: Double = {
        let middle = (Winch.startFlow + Winch.endFlow) * 0.5
        return capacity * 0.12 * (Winch.transfer(middle + 0.001) - Winch.transfer(middle - 0.001)) / 0.002
    }()
    private static func smooth(_ x: Double, _ a: Double, _ b: Double) -> Double { Winch.rise(a, b, x) }
    private static func cube(_ x: Double) -> Double { x * x * x }

    /// All the surfaces from the pool up, which is the order in which they are drawn.
    static func draw(_ f: WinchFrame, _ place: WellPlace, into mesh: inout WellMesh) {
        waves(f, hit(f))?.draw(place, into: &mesh)
        pail(f)?.draw(place, into: &mesh)
        flask(f)?.draw(place, into: &mesh)
        if f.t > Winch.startFlow && f.t < Winch.filled + 0.09 { stream(f)?.draw(place, into: &mesh) }
    }

    /// Seconds since the pail fell into the pool.
    private static func hit(_ f: WinchFrame) -> Double { f.t - (f.splashAt ?? (f.releaseAt == nil ? Winch.plunge : .infinity)) }

    /// Height of the level water in a tilted cone cut off at its foot, by its volume.
    static func waterline(_ fraction: Double, _ c: Double, _ tilted: Double) -> Double {
        func segment(_ v: Double) -> Double { v <= -1 ? .pi : v >= 1 ? 0 : acos(v) - v * (1 - v * v).squareRoot() }
        let s = abs(tilted), h = foot / taper, base = (floor - h) * c, depth = (c * c - s * taper * s * taper).squareRoot()
        let spill = top * c - brim * s
        var y = base + depth * cbrt(cube(foot) + fraction * (cube(brim) - cube(foot))) / taper
        if y >= floor * c + foot * s || s < 1e-7 { return min(spill, y) }
        let m = taper * s / c
        for _ in 0..<4 {
            let cut = (floor * c - y) / s, q = y - base, radius = taper * q / depth
            let area = radius * radius / depth * segment(cut * depth / (radius * c) - m), bottom = foot * foot * segment(cut / foot)
            if area < 1e-9 { break }
            y -= ((q * area - h * bottom) / 3 - capacity * fraction) / area
        }
        return min(spill, y)
    }

    private static func pail(_ f: WinchFrame) -> Skin? {
        let c = cos(f.tilt), s = sin(f.tilt), p = f.bucket, y = waterline(f.fill, c, s), steps = 32
        if f.fill < 0.001 || p.y + y < Winch.water - 0.004 { return nil }
        let motion = smooth(f.t, 0.55, 1) * (1 - smooth(f.t, 6.05, Winch.duration)), bands = [0, 0.31, 0.59, 0.79, 0.94, 1]
        var skin = Skin(steps, rows: bands.count)
        for (j, a) in bands.enumerated() {
            for i in 0..<steps {
                let turn = tau * Double(i) / Double(steps), across = sin(turn), along = cos(turn), v = s * along, last = j == bands.count - 1
                func radius(_ wall: Double, _ under: Double) -> Double { wall < floor ? under / v : foot + taper * (wall - floor) }
                let wall = (y + v * (foot - taper * floor)) / (c - v * taper)
                let edge = min(0.0012 * (0.7 + 0.3 * along), top * c - brim * v - y)
                let r = last ? radius(wall + edge / (c - v * taper), floor * c - y - edge) : radius(wall, floor * c - y) * a
                let height = last ? edge : 0, x = r * across, z = ((y + height) * s + r * along) / c
                let crest = sin(x * 48 + z * 51 - f.t * 12) + 0.48 * sin(z * 106 - x * 25 + f.t * 17.4)
                let rise = 0.0015 * motion * crest * (1 - a * a)
                let tint = 0.75 + 0.093 * crest * motion + 0.13 * along * a - 0.18 * a * a
                let wood = cube(a) * (0.5 + 0.5 * sin(Double(i) * .pi / 4))
                skin.add(p.x + x, p.y + y + rise + height, p.z + z,
                         [0.135 * tint + 0.081 * wood, 0.302 * tint + 0.036 * wood, 0.345 * tint, 0.81 - 0.22 * a * a * a * a])
            }
        }
        return skin
    }

    /// The inside of the flask, and its volume up to each ring.
    private static let jarY = [0.012, 0.017, 0.042, 0.070, 0.098, 0.116, 0.129, 0.139, 0.154]
    private static let jarR = [0.030, 0.048, 0.060, 0.064, 0.064, 0.056, 0.043, Winch.jarInside, Winch.jarInside]
    private static let jarVolume: [Double] = {
        var all = [0.0]
        for i in 1..<jarY.count {
            let a = jarR[i - 1], b = jarR[i], h = jarY[i] - jarY[i - 1]
            all.append(all[i - 1] + h * (a * a + a * b + b * b))
        }
        return all
    }()
    private static func jarHeight(_ level: Double) -> Double {
        let amount = 3 / Double.pi * capacity * 0.12 * min(1, level)
        var i = 1
        while amount > jarVolume[i] { i += 1 }
        let a = jarR[i - 1], b = jarR[i], u = (amount - jarVolume[i - 1]) / (jarVolume[i] - jarVolume[i - 1])
        let t = b == a ? u : (cbrt(cube(a) + u * (cube(b) - cube(a))) - a) / (b - a)
        return jarY[i - 1] + (jarY[i] - jarY[i - 1]) * t
    }

    private static func flask(_ f: WinchFrame) -> Skin? {
        if f.level < 0.001 || f.jarWeight < 0.01 { return nil }
        let steps = 20, rows = 4, h = jarHeight(f.level), y = f.jar.y + h, emitted = f.t - flight
        let impact = emitted > (f.releaseAt ?? .infinity) ? 0 : Winch.flow(emitted)
        var j = 1
        while j < jarY.count - 1 && h > jarY[j] { j += 1 }
        let r = jarR[j - 1] + (h - jarY[j - 1]) * (jarR[j] - jarR[j - 1]) / (jarY[j] - jarY[j - 1])
        var skin = Skin(steps, rows: rows + 1)
        for l in 0...rows {
            for i in 0..<steps {
                let u = Double(l) / Double(rows), turn = tau * Double(i) / Double(steps), across = sin(turn), along = cos(turn)
                let wave = cos(u * 11 - f.t * 38 + across * 0.75 * u) * (0.003 * impact + 0.00035)
                let rise = (1 - u) * (wave - 0.008 * impact * pow(1 - u, 4)) + pow(u, 8) * 0.0011, light = 0.81 + 0.17 * along + wave * 41
                skin.add(f.jar.x + r * u * across, max(f.jar.y + 0.012, y + rise), f.jar.z + r * u * along,
                         [0.105 * light, 0.249 * light, 0.267 * light, 0.93 * f.jarWeight])
            }
        }
        return skin
    }

    /// What left the lip `age` ago. The sheet at the lip rounds into a thinner jet as it gains speed.
    private static func stream(_ f: WinchFrame) -> Skin? {
        let aim = Winch.frame(Winch.startFlow, floor: f.floor), lip = aim.lip, mouth = aim.mouth, steps = 18, rows = 25, apron = 3
        let first = max(0, f.t - min(breakup, f.releaseAt ?? .infinity))
        let depth = min(0.145, max(0.025, mouth.y - (f.jar.y + jarHeight(f.level)) + 0.004))
        let terminal = (lip.y - mouth.y) / flight + gravity * flight * 0.5
        let last = min(f.t - Winch.startFlow, flight + 2 * depth / (terminal + (terminal * terminal + 2 * gravity * depth).squareRoot()))
        if last - first < 0.0001 { return nil }
        let vx = (mouth.x - lip.x) / flight, vz = (mouth.z - lip.z) / flight, level = hypot(vx, vz), ux = vx / level, uz = vz / level
        let sine = sin(f.tilt), cosine = cos(f.tilt)
        var skin = Skin(steps, rows: rows + 1)
        for j in 0...rows {
            let age = first + (last - first) * Double(max(0, j - apron)) / Double(rows - apron), feed = f.t - age
            let flux = Winch.flow(feed) * rate, spread = 1 + 0.67 * (1 - smooth(age, 0, 0.083))
            let head = (flux / (.pi * level)).squareRoot() / 1.67
            let vy0 = (mouth.y - lip.y - head) / flight + gravity * flight * 0.5, vy = vy0 - gravity * age
            let speed = (level * level + vy * vy).squareRoot(), y = lip.y + head + age * (vy0 - gravity * age * 0.5)
            let radius = (first > 0 ? smooth(age - first, 0, 0.011) : 1) * (flux / (.pi * speed)).squareRoot()
            let rim = 1 - smooth(age, 0, 0.058), into = first > 0 ? 1 : min(1, Double(j) / Double(apron))
            let pitch = -vy / speed * (1 - rim), vertical = 1 + (level / speed - 1) * (1 - rim)
            let wave = feed * 58 + 0.77 * sin(feed * 35), twist = 0.63 * sin(2.1 + feed * 19) + 0.44 * sin(4.2 + feed * 34)
            for i in 0..<steps {
                let phi = Double(i) * tau / Double(steps), fine = sin(wave + phi * 3) + 0.55 * sin(1.61 * wave - phi)
                let a = radius * spread * sin(phi) * (1 + 0.055 * fine), b = radius / spread * cos(phi) * (1 + 0.071 * fine)
                // The wooden lip curves away on both sides of its low point.
                let sag = rim * (brim - (brim * brim - a * a).squareRoot()), along = b * pitch - sag * cosine - 0.039 * (1 - into)
                let high = max(y + b * vertical, lip.y - 0.5 * gravity * age * age) + sine * sag
                let yy = into == 1 ? high : lip.y - 0.002 + (high - lip.y + 0.002) * smooth(into, 0, 1)
                let ridge = cube(max(0, cos(6 * phi + twist))), bead = pow(max(0, cos(wave * 0.57 - phi * 2)), 9)
                let pulse = 0.45 + 0.112 * fine + 0.125 * cos(phi) + 0.43 * ridge + 0.41 * bead
                skin.add(lip.x + vx * age + uz * a + ux * along, yy, lip.z + vz * age - ux * a + uz * along,
                         [0.55 * pulse, 0.827 * pulse, 0.894 * pulse, (0.44 + 0.061 * fine + 0.285 * ridge + 0.115 * bead) * into])
            }
        }
        return skin
    }

    private static func offCentre(_ f: WinchFrame) -> Double { f.splashAt == Winch.plunge ? 0.039 : 0 }

    /// Rings on the pool: the dip, the pail leaving it, and the fall at the end.
    private static func waves(_ f: WinchFrame, _ hit: Double) -> Skin? {
        let t = f.t, until = f.releaseAt ?? .infinity
        func since(_ at: Double) -> Double { until > at ? t - at : -1 }
        let ages = [since(0.69), since(1.19), since(emerge), hit]
        let strength = 1 - smooth(t, Winch.duration - 0.135, Winch.duration)
        if strength == 0 || !ages.contains(where: { $0 > 0 && $0 < 0.85 }) { return nil }
        func pulse(_ age: Double, _ r: Double, _ velocity: Double) -> Double {
            let d = r - 0.122 - velocity * age
            if age <= 0 || age > 0.85 || d < -0.235 || d > 0.118 { return 0 }
            return smooth(age, 0, 0.093) * (1 - smooth(age, 0.25, 0.85)) * exp(-d * d * 102) * (1 + 0.78 * cos(54 * d)) * 0.56
        }
        let steps = 28, rows = 14, centre = hit > 0 ? offCentre(f) : 0
        var skin = Skin(steps, rows: rows + 1)
        for j in 0...rows {
            let r = 0.084 + 0.423 * Double(j) / Double(rows)
            let rising = 0.69 * pulse(ages[0], r, 0.754) + 0.5 * pulse(ages[1], r, 0.62) + 0.33 * pulse(ages[2], r, 0.51)
            let wave = strength * (rising + pulse(hit, r, 0.86) + 0.56 * pulse(hit - 0.135, r, 0.675))
            let fade = smooth(r, 0.086, 0.131) * (1 - smooth(r, 0.465, 0.52))
            for i in 0..<steps {
                let a = Double(i) / Double(steps) * tau, shimmer = 0.87 + 0.171 * sin(4 * a + t * 6 + r * 21) + 0.122 * sin(7 * a - t * 8)
                let e = wave * shimmer, light = 0.46 + 0.58 * e, radius = r + 0.021 * (shimmer - 1) + 0.007 * sin(3 * a + t * 4)
                skin.add(radius * sin(a), Winch.water + 0.0008 + 0.013 * e, centre + radius * cos(a),
                         [0.126 * light, 0.267 * light, 0.292 * light, fade * min(0.92, 1.38 * e)])
            }
        }
        return skin
    }

    // MARK: Drops

    /// One drop in the air: its long axis follows its way.
    struct Drop { let at: Point3; let turn: Rotation3; let scale: Float3 }

    private static let births = [1.536, 1.628, 1.99, 2.09, 2.177, 2.21, 2.376]
    /// Where the wet foot of the pail lets go of its drops.
    private static let shed: [(at: Point3, dx: Double, dz: Double)] = births.enumerated().map { i, t in
        let f = Winch.frame(t), a = Double(i) * 2.39996, dx = sin(a), dz = cos(a)
        return (Point3(x: f.bucket.x + 0.087 * dx, y: f.bucket.y - 0.087 * dz * sin(f.tilt) - 0.002, z: f.bucket.z + 0.087 * dz * cos(f.tilt)), dx, dz)
    }

    static func drops(_ f: WinchFrame) -> [Drop] {
        let until = f.releaseAt ?? .infinity, hit = hit(f), t = f.t, line = f.jar.y + jarHeight(f.level)
        var out: [Drop] = []
        func drop(_ p: Point3, _ dx: Double, _ dy: Double, _ dz: Double, _ age: Double, _ r: Double, _ limit: Double) {
            let y = p.y + age * (dy - 0.5 * gravity * age), fall = dy - gravity * age, speed = (dx * dx + fall * fall + dz * dz).squareRoot()
            if y < limit { return }
            let stretch = 1 + speed * 0.4, thin = Float(r / stretch.squareRoot())
            out.append(Drop(at: Point3(x: p.x + dx * age, y: y, z: p.z + dz * age),
                            turn: Rotation3(fromUp: Point3(x: dx / speed, y: fall / speed, z: dz / speed)), scale: Float3(thin, Float(r * stretch), thin)))
        }
        if t > emerge && t < 2.8 {
            for (i, birth) in births.enumerated() where t >= birth && t - birth <= 0.38 && birth <= until {
                let p = shed[i]
                drop(p.at, 0.042 * p.dx, -0.04, 0.028 + 0.033 * p.dz, t - birth, 0.0028 + 0.00065 * Double(i % 3), Winch.water)
            }
        }
        if hit > 0 && hit < 0.43 {
            for i in 0..<12 {
                let age = hit - 0.006 * Double(i % 7) - 0.046 * Double(i % 2)
                if age < 0 { continue }
                let a = Double(i) * 2.39996, dx = sin(a), dz = cos(a), r = 0.134 + 0.003 * Double(i % 4), speed = 0.205 + 0.084 * Double(i % 4)
                drop(Point3(x: r * dx, y: Winch.water + 0.003, z: offCentre(f) + r * dz), dx * speed, 0.52 + 0.166 * Double(i % 5), dz * speed, age,
                     0.0024 + 0.00083 * Double(i % 4), Winch.water)
            }
        }
        if t >= breakup && t < Winch.filled + 0.06 {
            let aim = Winch.frame(Winch.startFlow, floor: f.floor), mouth = aim.mouth, lip = aim.lip
            for i in 0..<2 {
                let birth = breakup + 0.008 + Double(i) * 0.016, age = t - birth, r = i == 1 ? 0.0026 : 0.0038
                if birth > until || age < 0 { continue }
                drop(Point3(x: lip.x + (i == 1 ? 0.002 : -0.003), y: lip.y + r, z: lip.z), (mouth.x - lip.x) / flight,
                     (mouth.y - lip.y - r) / flight + 0.5 * gravity * flight, (mouth.z - lip.z) / flight, age, r, line)
            }
        }
        if t > 4 && t < 4.68 && f.jarWeight > 0.01 {
            for i in 0..<5 {
                let birth = 4.013 + Double(i) * 0.082, age = t - birth
                if age < 0 || age > 0.35 || birth - flight > until { continue }
                let a = Double(i) * 2.39996, h = jarHeight(Winch.transfer(birth - flight)), third = Double(i % 3)
                let up = (2 * gravity * (Winch.jarHeight - h + 0.006 + 0.004 * third)).squareRoot()
                drop(Point3(x: f.mouth.x + 0.014 * sin(a), y: f.jar.y + h, z: f.mouth.z + 0.014 * cos(a)), 0.043 * sin(a), up, 0.043 * cos(a), age,
                     0.0018 + 0.0003 * third, line)
            }
        }
        return out
    }
}

extension Rotation3 {
    /// The shortest turn that takes +Y to `v`, which has length 1 (`setFromUnitVectors` of three.js).
    init(fromUp v: Point3) {
        let r = v.y + 1
        if r < 2.220446049250313e-16 { self.init(z: 1, w: 0); return }
        let size = (v.z * v.z + v.x * v.x + r * r).squareRoot()
        self.init(x: v.z / size, z: -v.x / size, w: r / size)
    }
}

/// A rope of three strands along a path. The strands turn with the length that passed, so it runs through the eye without sliding.
struct WellRope {
    private let sides: Int, segments: Int, eye: Int
    private let ring: [(x: Double, y: Double, nx: Double, ny: Double)], shades: [Double]

    /// `eye` is the ring that stays in the bronze eye, at the first bend of the path.
    init(sides: Int, segments: Int, eye: Int) {
        (self.sides, self.segments, self.eye) = (sides, segments, eye)
        let angles = (0..<sides).map { 2 * .pi * Double($0) / Double(sides) }
        ring = angles.map { a in
            let slope = 0.34 * sin(3 * a), l = hypot(1, slope), r = Winch.ropeRadius * (0.904 + 0.096 * cos(3 * a))
            return (r * cos(a), r * sin(a), (cos(a) - slope * sin(a)) / l, (sin(a) + slope * cos(a)) / l)
        }
        shades = angles.map { 2.92 + 0.59 * cos(3 * $0) + 0.25 * sin($0) }
    }

    /// `offset` is the rope that already passed, in metres.
    func draw(_ path: [Point3], offset: Double, phase: Double, _ place: WellPlace, into mesh: inout WellMesh) {
        var lengths = [0.0]
        for (a, b) in zip(path, path.dropFirst()) {
            let x = b.x - a.x, y = b.y - a.y, z = b.z - a.z
            lengths.append(lengths[lengths.count - 1] + (x * x + y * y + z * z).squareRoot())
        }
        let total = lengths[lengths.count - 1], base = mesh.vertices.count, row = sides + 1
        func at(_ t: Double, _ step: Int) -> Point3 {
            let a = path[step - 1], b = path[step], d = lengths[step] - lengths[step - 1], k = d > 1e-7 ? (t - lengths[step - 1]) / d : 0
            return Point3(x: a.x + k * (b.x - a.x), y: a.y + k * (b.y - a.y), z: a.z + k * (b.z - a.z))
        }
        var step = 1, before = 1, after = 1
        for i in 0...segments {
            let t = i <= eye ? lengths[1] * Double(i) / Double(eye) : lengths[1] + (total - lengths[1]) * Double(i - eye) / Double(segments - eye)
            while step < path.count - 1 && lengths[step] < t { step += 1 }
            // The direction over a fixed length, so that a new short piece on the lip does not turn the end in one frame.
            let low = max(0, t - 0.022), high = min(total, t + 0.022)
            while before < step && lengths[before] < low { before += 1 }
            while after < path.count - 1 && lengths[after] < high { after += 1 }
            let p = at(t, step), a = at(low, before), b = at(high, after), dx = b.x - a.x, dy = b.y - a.y, dz = b.z - a.z
            let yz = hypot(dy, dz), length = hypot(dx, yz)
            let ux = length != 0 ? yz / length : 1, vy = yz != 0 ? dz / yz : 1, vz = yz != 0 ? -dy / yz : 0
            let uy = length != 0 ? dx / length * vz : 0, uz = length != 0 ? -dx / length * vy : 0
            let angle = 2 * .pi * (t + offset) / 0.17 + phase, c = cos(angle), s = sin(angle)
            let end = i == segments ? 0.64 : i == segments - 1 ? 0.86 : 1.0, v = Double(i) / Double(segments) * 2.61
            for j in 0...sides {
                let q = ring[j % sides], shade = shades[j % sides] * end
                let u = c * q.x - s * q.y, w = s * q.x + c * q.y, n = c * q.nx - s * q.ny, r = s * q.nx + c * q.ny
                let point = Point3(x: p.x + u * ux, y: p.y + u * uy + w * vy, z: p.z + u * uz + w * vz)
                let normal = Point3(x: n * ux, y: n * uy + r * vy, z: n * uz + r * vz)
                mesh.add(place.point(point), place.vector(normal), [shade, shade * 0.668, shade * 0.327, 1], Double(j) / Double(sides) * 0.145, v)
                if i > 0 && j > 0 {
                    let k = i * row + j
                    mesh.indices += [k - sides - 2, k - sides - 1, k, k - sides - 2, k, k - 1].map { UInt16(base + $0) }
                }
            }
        }
        let last = segments * row
        for j in 1..<sides - 1 { mesh.indices += [last, last + j, last + j + 1].map { UInt16(base + $0) } }
    }
}

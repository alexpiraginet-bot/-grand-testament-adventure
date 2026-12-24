// The round net of Simão and André in the shallows: gathered in the hands, thrown, open in the air, down on the bed, hauled in by
// both. The water there is a hand deep, so it stays in sight all the way. The timing is an authored scene, not a rule of play.
import Foundation

struct RoundNet {
    static let radius = 2.15
    static let cord = colorBytes(0xb39f78), lead = colorBytes(0x5f5a50), rope = colorBytes(0xc2a06a)

    /// Its form in one moment.
    struct Form {
        var center = Point3(x: 0, y: 0, z: 0), radius = 0.17
        /// How far the rim hangs below the middle.
        var drop = 0.9
        /// 0 an open round, 1 gathered in folds.
        var fold = 1.0
        var spin = 0.0
        /// How far the rim stays behind the middle.
        var lag = Vec2(0, 0)
    }

    /// `floor` holds it up: the bed of the lake or the boards. `fine` weaves it closer.
    static func weave(_ f: Form, time t: Double, fine: Bool, floor: (Double, Double) -> Double) -> [CordSegment] {
        let rows = fine ? 11 : 7, spokes = fine ? 40 : 26
        var cords: [CordSegment] = []
        cords.reserveCapacity(rows * spokes * 2 + spokes)
        var knots = [Point3](repeating: f.center, count: spokes * (rows + 1))
        let thick = mix(0.0062, 0.0078, f.fold)
        func draw(_ a: Point3, _ b: Point3, _ r: Double, _ color: UInt32 = cord) {
            let dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z
            if dx * dx + dy * dy + dz * dz > 1e-7 { cords.append(CordSegment(a, b, r, color: color)) }
        }
        for row in 0...rows {
            let share = Double(row) / Double(rows), out = f.radius * mix(share, share.squareRoot(), f.fold)
            for col in 0..<spokes {
                let angle = 2 * .pi * (Double(col) + 0.5 * Double(row % 2)) / Double(spokes) + f.spin
                let folds = 1 + f.fold * 0.42 * cos(5 * angle + 2.2 * share) * share
                let r = out * folds * (1 + 0.02 * cos(angle * 5 + t))
                let flutter = (1 - f.fold) * share * (0.022 * sin(angle * 4 + 2.4 * t) + 0.017 * sin(angle * 2 - 1.7 * t))
                let x = f.center.x + r * cos(angle) + f.lag.x * share * share, z = f.center.z + r * sin(angle) + f.lag.z * share * share
                let y = max(f.center.y - f.drop * pow(share, 1 + 0.6 * (1 - f.fold)) + flutter, floor(x, z) + 0.012)
                let p = Point3(x: x, y: y, z: z)
                knots[row * spokes + col] = p
                if row == 0 { continue }
                let before = (row - 1) * spokes
                draw(knots[before + col], p, col % 5 == 0 ? thick * 1.35 : thick)
                if row < rows { draw(p, knots[before + (col + spokes + (row % 2 == 1 ? 1 : -1)) % spokes], thick) }
            }
        }
        let rim = rows * spokes
        for i in 0..<spokes { draw(knots[rim + i], knots[rim + (i + 1) % spokes], 0.014, i % 2 == 0 ? lead : cord) }
        return cords
    }

    static func line(_ a: Point3, _ b: Point3, sag: Double, floor: (Double, Double) -> Double, radius: Double = 0.011) -> [CordSegment] {
        var from = a, out: [CordSegment] = []
        for i in 1...12 {
            let k = Double(i) / 12
            var to = a.toward(b, k)
            to.y = max(to.y - 4 * sag * k * (1 - k), floor(to.x, to.z) + 0.012)
            out.append(CordSegment(from, to, radius, color: rope))
            from = to
        }
        return out
    }

    /// A net held up between two people who mend it, from hand to hand and down over their knees.
    static func drape(_ a: Point3, _ b: Point3, hang: Double, away: Vec2, time t: Double, fine: Bool, floor: Double) -> [CordSegment] {
        let columns = fine ? 20 : 13, rows = fine ? 9 : 6
        var out: [CordSegment] = [], before: [Point3] = []
        for j in 0...rows {
            let v = Double(j) / Double(rows)
            var row: [Point3] = []
            for i in 0...columns {
                let u = (Double(i) + 0.5 * Double(j % 2)) / (Double(columns) + 0.5), ripple = 0.03 * sin(9 * u + 5 * v + 0.8 * t)
                var p = a.toward(b, u)
                p.y = max(p.y - 0.74 * u * (1 - u) - hang * v * (1 + 0.16 * cos(12 * u)), floor + 0.015 + 0.02 * abs(sin(17 * u + 9 * v)))
                let slide = 0.1 * v + 0.34 * v * v + ripple
                (p.x, p.z) = (p.x + away.x * slide, p.z + away.z * slide)
                row.append(p)
            }
            for i in 0...columns {
                if j > 0 {
                    out.append(CordSegment(before[i], row[i], 0.0066, color: cord))
                    let k = i + (j % 2 == 1 ? 1 : -1)
                    if before.indices.contains(k) { out.append(CordSegment(before[k], row[i], 0.0066, color: cord)) }
                }
                if i > 0 && (j == 0 || j == rows) { out.append(CordSegment(row[i - 1], row[i], j == 0 ? 0.013 : 0.011, color: j == 0 ? rope : lead)) }
            }
            before = row
        }
        return out
    }
}

/// What the two brothers do with it, on a clock that starts again after each haul.
struct CastRound {
    static let hold = 1.9, swing = 0.52, flight = 0.92, sink = 1.7, wait = 1.1, haul = 4.4, lift = 1.0
    static let thrown = hold + swing, landed = thrown + flight, pull = landed + sink + wait, gathered = pull + haul, whole = gathered + lift

    var clock = 0.0
    /// Where the hands let it go.
    var release: Point3?
    /// Seconds since they left it, in the form it had.
    var dropped: (age: Double, form: RoundNet.Form)?

    /// Turn of the thrower away from where he throws: back for the swing, and through it.
    var windup: Double {
        if clock < Self.hold { return -1.05 * smoothstep(clock, 0.75, Self.hold) }
        if clock < Self.thrown { return -1.05 + 1.27 * ease((clock - Self.hold) / Self.swing) }
        return 0.22 * (1 - smoothstep(clock, Self.thrown, Self.landed))
    }
    private var pulling: Double { (clock - Self.pull) / Self.haul }

    /// His arms.
    var thrower: HandGesture? {
        if dropped != nil { return nil }
        if clock < Self.hold { return HandGesture(reach: 0.34 + 0.12 * smoothstep(clock, 0.75, Self.hold), lift: 0.2 + 0.22 * smoothstep(clock, 0.75, Self.hold)) }
        if clock < Self.thrown { let u = (clock - Self.hold) / Self.swing; return HandGesture(reach: 0.46 + 0.54 * ease(u), lift: 0.42 + 0.56 * sin(u * 1.57)) }
        if clock < Self.pull { let k = clamp((clock - Self.thrown) / 0.7); return HandGesture(reach: 1 - 0.38 * k, lift: 0.98 - 0.72 * k) }
        return hauling(0)
    }
    /// The arms of the other one, who takes the line with him.
    var helper: HandGesture? {
        if dropped != nil || clock < Self.landed + 0.7 { return nil }
        let k = smoothstep(clock, Self.landed + 0.7, Self.pull)
        return clock < Self.pull ? HandGesture(reach: 0.62 * k, lift: 0.22 * k) : hauling(.pi)
    }
    /// How far the thrower bends: over the net that he gathers, upright to throw it, and low over the line and the net that he hauls in.
    var stoop: Double {
        let gathers = 0.55 * (1 - smoothstep(clock, 0.9, Self.hold)), hauls = smoothstep(clock, Self.landed + 0.5, Self.pull + 0.4)
        return max(gathers, hauls * mix(0.55, 1, 1 - smoothstep(clock, Self.gathered, Self.whole)))
    }
    /// The other one stands ready with his knees bent, and hauls as low.
    var helperStoop: Double { mix(0.4, 0.95, smoothstep(clock, Self.landed + 0.3, Self.pull)) - 0.5 * smoothstep(clock, Self.gathered, Self.whole) }
    private func hauling(_ phase: Double) -> HandGesture {
        let k = 1 - smoothstep(clock, Self.gathered, Self.whole), beat = 2 * .pi * (clock - Self.pull) / 1.1 + phase
        return HandGesture(reach: mix(0.34, 0.6 + 0.26 * cos(beat), k), lift: mix(0.2, 0.17 + 0.3 * pow(sin(beat / 2), 2), k))
    }
    var isHauling: Bool { dropped == nil && clock > Self.pull && clock < Self.gathered }
    var isLying: Bool { clock > Self.landed && clock < Self.gathered }

    /// `grip` is between the hands of the thrower, `aim` where it comes down, `front` the water right before the two.
    func form(grip: Point3, aim: Vec2, front: Vec2, toward d: Vec2, surface: Double, bed: Double) -> RoundNet.Form {
        var f = RoundNet.Form()
        if let left = dropped {
            f = left.form
            let k = ease(left.age / 0.75), low = min(f.center.y, bed + 0.02)
            // What was in their hands falls where it is and spreads a little.
            f.center.y = mix(f.center.y, bed + 0.05, k)
            f.drop = mix(f.drop, 0.03, k)
            if left.form.radius < 0.7 { f.radius = mix(f.radius, 0.72, k); f.fold = mix(f.fold, 0.55, k) }
            f.lag = Vec2(f.lag.x * (1 - k), f.lag.z * (1 - k))
            f.center.y = max(f.center.y, low)
            return f
        }
        let hands = Point3(x: grip.x, y: grip.y + 0.03, z: grip.z)
        if clock < Self.thrown {
            let u = clamp((clock - Self.hold) / Self.swing), back = 0.34 * smoothstep(clock, 0.75, Self.hold) * (1 - u) - 0.3 * u * u
            f.center = hands
            f.radius = 0.17 + 0.2 * u * u
            f.drop = 0.86 - 0.24 * u
            f.lag = Vec2(-d.x * back, -d.z * back)
        } else if clock < Self.landed {
            let u = (clock - Self.thrown) / Self.flight, from = release ?? hands, open = ease(min(1, u * 1.22))
            f.center = Point3(x: mix(from.x, aim.x, u), y: mix(from.y, surface + 0.02, u) + 0.5 * 9.81 * Self.flight * Self.flight * u * (1 - u), z: mix(from.z, aim.z, u))
            f.radius = mix(0.37, RoundNet.radius, open)
            f.fold = 1 - open
            // The leads fly ahead of the middle, then the round comes down flat.
            f.drop = 0.62 * (1 - open) + 0.34 * sin(.pi * open) * (1 - u)
            f.lag = Vec2(d.x * 0.3 * (1 - open), d.z * 0.3 * (1 - open))
            f.spin = 1.9 * u
        } else if clock < Self.pull {
            let t = clock - Self.landed, low = smoothstep(t, 0.1, Self.sink)
            f = RoundNet.Form(center: Point3(x: aim.x, y: mix(surface + 0.02, bed + 0.03, low * low), z: aim.z), radius: RoundNet.radius * (1 - 0.05 * low),
                              drop: 0.1 * sin(.pi * low), fold: 0, spin: 1.9)
        } else {
            // In pulls, not at one speed.
            let u = clamp(pulling), way = clamp(u + 0.019 * sin(2 * .pi * u * Self.haul / 1.1)), rise = smoothstep(clock, Self.gathered - 0.7, Self.whole - 0.1)
            let x = mix(aim.x, front.x, way), z = mix(aim.z, front.z, way), near = smoothstep(way, 0.72, 1)
            f.center = Point3(x: mix(x, hands.x, rise), y: mix(bed + 0.03 + 0.2 * near, hands.y, rise), z: mix(z, hands.z, rise))
            f.radius = mix(RoundNet.radius * 0.95, 0.24, ease(way * 1.06)) - 0.07 * rise
            f.fold = smoothstep(way, 0.2, 0.95)
            f.drop = mix(0.02 + 0.16 * near, 0.86, rise)
            f.lag = Vec2(d.x * 0.7 * f.fold * (1 - rise), d.z * 0.7 * f.fold * (1 - rise))
            f.spin = 1.9
        }
        return f
    }
}

/// The ring of water that the leads throw up all around, and the foam that runs from it.
struct RingSplash {
    static let segments = 44, life = 1.7, most = 96
    static let mostVertices = segments * 2 * 12
    private struct Drop { let x, y, z, vx, vy, vz, r, drag: Double }
    private var drops: [Drop] = [], random = SeededRandom(8821)
    private(set) var center = Vec2(0, 0), radius = 0.0, age = 99.0

    mutating func strike(_ at: Vec2, radius r: Double, surface: Double) {
        (center, radius, age) = (at, r, 0)
        drops = (0..<Self.most).map { i in
            let a = 2 * .pi * (Double(i) + random.next()) / Double(Self.most), out = r * (0.93 + 0.1 * random.next()), speed = 0.35 + 1.15 * random.next()
            let size = 0.006 + 0.012 * random.next() * random.next()
            return Drop(x: at.x + out * cos(a), y: surface + 0.02, z: at.z + out * sin(a), vx: speed * cos(a), vy: 1.15 + 1.75 * random.next(), vz: speed * sin(a), r: size, drag: 0.5 + 0.007 / size)
        }
    }
    mutating func update(_ dt: Double) { age += dt }
    mutating func clear() { age = 99 }

    func droplets(surface: (Double, Double) -> Double) -> [SceneryInstance] {
        guard age < 1.1 else { return [] }
        return drops.compactMap { p in
            let decay = exp(-age * p.drag), way = (1 - decay) / p.drag, g = 9.81 / p.drag
            let x = p.x + p.vx * way, z = p.z + p.vz * way, y = p.y + (p.vy + g) * way - g * age
            guard y > surface(x, z) else { return nil }
            let v = Point3(x: p.vx * decay, y: (p.vy + g) * decay - g, z: p.vz * decay), speed = v.size
            let stretch = 1 + min(2.4, speed * 0.54), r = Float(p.r / stretch.squareRoot())
            let turn = speed > 1e-6 ? Rotation3.fromForward(Point3(x: v.x / speed, y: v.y / speed, z: v.z / speed)) : Rotation3(yaw: 0)
            return SceneryInstance(at: Point3(x: x, y: y, z: z), turn, scale: Float3(r, r, Float(p.r * stretch)))
        }
    }

    /// Two broken rings: the one of the leads, which opens and runs out, and one that closes over the middle.
    func foam(surface: (Double, Double) -> Double) -> [BoatWake.Vertex] {
        guard age < Self.life, radius > 0 else { return [] }
        let k = age / Self.life
        var out: [BoatWake.Vertex] = []
        for (r, width, strength) in [(radius + 0.95 * age / (1 + 0.5 * age), 0.24 + 0.3 * k, 1.0), (radius * max(0.05, 0.96 - 0.62 * k), 0.17 + 0.2 * k, 0.5)] {
            let crown = max(0, (1.5 - 4.9 * age) * age) * strength
            var before: [BoatWake.Vertex]?
            for j in 0...Self.segments {
                let u = Double(j) / Double(Self.segments), a = 2 * .pi * u, rough = 1 + 0.035 * sin(5 * a + 1.3) + 0.02 * cos(9 * a), alpha = strength * pow(1 - k, 1.3) * (0.8 + 0.2 * sin(13 * a))
                let row = [-1.0, 0, 1].map { s -> BoatWake.Vertex in
                    let d = r * rough + s * width / 2, x = center.x + d * cos(a), z = center.z + d * sin(a)
                    return BoatWake.Vertex(place: Float4(Float(x), Float(surface(x, z) + 0.01 + (s == 0 ? crown * (0.7 + 0.3 * sin(17 * a)) : 0)), Float(z), Float(clamp(alpha))),
                                           uv: Float4(Float((s + 1) / 2), Float(u * 11 + 0.2 * age), s == 0 ? 0 : 0.28, 0))
                }
                if let b = before { for i in 0..<2 { out += [b[i], b[i + 1], row[i], row[i], b[i + 1], row[i + 1]] } }
                before = row
            }
        }
        return out
    }
}

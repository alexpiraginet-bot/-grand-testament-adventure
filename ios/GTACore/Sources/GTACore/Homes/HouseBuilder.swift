// The houses of the lake raised from their plans: unhewn basalt laid by eye, mud plaster where it still holds, dressed stone only at the
// doors, beams, reeds and rolled mud above. The walls, openings and heights are those of the plan, where people walk and collide.
import Foundation

/// How one family left its house.
struct HouseLook {
    var rock, mud, roof, beam, trim: Triple
    /// How much plaster is left outside, in the court and in the rooms.
    var coat: (street: Double, back: Double, court: Double, room: Double)
    var random: SeededRandom

    init(_ h: Dwelling) {
        var r = SeededRandom(UInt32(truncatingIfNeeded: h.id * 24571 + 477))
        func tone(_ warm: Double, _ light: Double) -> Triple { Triple(light * (1 + warm), light, light * (1 - warm)) }
        rock = tone(-0.03 + r.next() * 0.09, 1.0 + r.next() * 0.42)
        mud = tone(-0.05 + r.next() * 0.09, 0.8 + r.next() * 0.34)
        roof = tone(-0.02 + r.next() * 0.06, 0.82 + r.next() * 0.28)
        beam = tone(-0.02 + r.next() * 0.1, 0.72 + r.next() * 0.5)
        trim = tone(-0.02 + r.next() * 0.05, 1.05 + r.next() * 0.5)
        let kept = [0.72, 0.4, 0.2, 0.56, 0.08][h.id % 5] + r.next() * 0.12
        coat = (kept, h.id % 5 == 0 ? kept * 0.8 : 0.12, 0.3 + kept * 0.5, 0.86)
        random = r
    }
}

public enum HouseDetail: Int, CaseIterable, Sendable {
    /// Uneven walls, single stones, loose reeds; whole but straight; only what shows from afar.
    case fine, plain, far
}

public enum HouseBuilder {
    /// Takes a few milliseconds a house: call it outside the frame.
    public static func build(_ homes: [Dwelling], _ detail: HouseDetail, hatch: RoofHatch? = nil) -> HouseMesh {
        var m = Mason(fine: detail == .fine)
        for var h in homes {
            if h.id == hatch?.home { h.hatch = hatch }
            detail == .far ? m.outline(h) : m.raise(h)
        }
        return m.packed()
    }
}

extension Mason {
    private enum Side { case outside, court, room }

    /// Every wall, beam and stone of a house.
    mutating func raise(_ h: Dwelling) {
        let b = h.plan, w = b.w / 2, d = b.d / 2
        var look = HouseLook(h)
        setFrame(b, h.id)
        for q in h.walls { wall(q, h, look) }
        floors(h, look)
        for o in h.openings { opening(o, h, &look) }
        for (i, r) in h.roofs.enumerated() { roof(r, h, main: i == 0, &look) }
        for p in h.posts {
            trunk(Triple(p.x, 0.12, p.z), Triple(p.x, p.top + 0.02, p.z), 0.082, Finish(.wood, look.beam), sides: isFine ? 9 : 5, taper: 0.88, sky: (0.6, 0.45))
            stone(Block(x: p.x, z: p.z, w: 0.34, d: 0.32, bottom: -0.05, top: 0.13), Finish(.dressed, look.trim), sky: (0.5, 0.8), askew: 0.4, round: 0.03)
        }
        for s in h.steps {
            var tread = s
            tread.bottom = max(s.bottom, s.top - 0.62)
            stone(tread, Finish(.dressed, over: .earth, look.trim), sky: (0.55, 1), askew: 0.02, round: 0.025, cover: 0.3)
        }
        flight(h, look)
        guard isFine else { return }
        coping(h, &look)
        corners(h, look, w, d)
        footing(h, &look, w, d)
    }

    /// Stairs outside: a long worn stone for each step over a solid body of basalt, which shows at the open side.
    private mutating func flight(_ h: Dwelling, _ look: HouseLook) {
        guard let first = h.stair.first, let last = h.stair.last else { return }
        let side = first.x > 0 ? 1.0 : -1
        for (k, s) in h.stair.enumerated() {
            let slab = 0.17 + 0.03 * swell(Triple(Double(h.id), Double(k), 0) * 1.3, 1), light = 0.72 + 0.28 * clamp(s.top / 2)
            var body = s, tread = s
            body.w -= 0.06; body.x -= side * 0.03
            body.top = s.top - slab + 0.01
            // Each step reaches under the next one, so that no gap opens between two worn edges.
            tread.d += 0.05; tread.z += (last.z > first.z ? 1 : -1) * 0.012
            tread.bottom = s.top - slab
            stone(body, Finish(.basalt, over: .plaster, look.rock), sky: (0.42, light), askew: 0.02)
            stone(tread, Finish(.dressed, over: .earth, look.trim), sky: (light * 0.85, 1), askew: 0.03, round: 0.03, cover: 0.22)
        }
    }

    // MARK: Light and mud of a place

    /// How much of the sky a place sees.
    private static func sky(_ p: Triple, _ side: Side, _ h: Dwelling) -> Double {
        let b = h.plan
        switch side {
        case .outside:
            let eave = p.z < h.partition + 0.4 ? b.h : 9.0
            return min(0.56 + 0.44 * clamp((p.y + 0.1) / 1.2), 0.6 + 0.4 * clamp((eave - p.y) / 0.55))
        case .court:
            let porch = h.roofs.count > 1 && abs(p.x - h.roofs[1].x) < h.roofs[1].w / 2 ? 0.5 : 1.0
            return (0.42 + 0.4 * clamp(p.y / 2.3)) * porch
        case .room:
            // Day comes in by the passage, and little by the window.
            var best = 0.0
            for o in h.openings where o.kind == .passage {
                let away = Triple(p.x - o.x, p.y - 1.1, p.z - o.z)
                best = max(best, exp(-away.dot(away).squareRoot() / 1.7))
            }
            return 0.14 + 0.4 * best + (h.hatch?.light(at: p, under: b.h) ?? 0)
        }
    }

    private func finish(_ side: Side, _ look: HouseLook) -> Finish { Finish(.basalt, over: .plaster, side == .room ? look.rock * 0.95 : look.rock) }

    // MARK: Walls

    private mutating func wall(_ q: Block, _ h: Dwelling, _ look: HouseLook) {
        let b = h.plan, d = b.d / 2, x = q.x - q.w / 2, X = x + q.w, z = q.z - q.d / 2, Z = z + q.d, top = q.top, tall = q.top - q.bottom
        let ground = q.bottom == 0 ? -b.foundation - 0.08 : q.bottom, shift = Double(h.id % 13) * 0.77
        func amount(_ s: Side, back: Bool) -> Double { s == .room ? look.coat.room : s == .court ? look.coat.court : back ? look.coat.back : look.coat.street }
        func face(_ a: Triple, _ u: Triple, _ s: Side, back: Bool = false, _ along: @escaping (Triple) -> Double) {
            let low = s == .outside ? ground : q.bottom, c = amount(s, back: back)
            var f = finish(s, look)
            f.tint = look.rock
            sheet(Triple(a.x, low, a.z), u, Triple(0, top - low, 0), f, uv: { (along($0) + shift, $0.y) }, light: { Self.sky($0, s, h) }, cover: { _ in c })
        }
        if q.d <= wallThickness + 0.001 && q.w != wallThickness {
            // A row along the street, the partition or the back.
            let street = q.z > h.partition + 0.01, back = q.z < h.partition - 0.01
            face(Triple(x, 0, Z), Triple(q.w, 0, 0), street ? .outside : back ? .room : .court) { $0.x }
            face(Triple(X, 0, z), Triple(-q.w, 0, 0), street ? .court : back ? .outside : .room, back: true) { -$0.x }
            let ends: Side = street || back ? .outside : .room
            face(Triple(X, 0, Z), Triple(0, 0, -q.d), ends, back: true) { -$0.z }
            face(Triple(x, 0, z), Triple(0, 0, q.d), ends, back: true) { $0.z }
        } else {
            let inner: Side = q.z < h.partition ? .room : .court, right = q.x > 0, middle = abs(q.x) < 0.01
            face(Triple(X, 0, Z), Triple(0, 0, -q.d), right && !middle ? .outside : inner, back: true) { -$0.z }
            face(Triple(x, 0, z), Triple(0, 0, q.d), !right && !middle ? .outside : inner, back: true) { $0.z }
        }
        // What is left open above, and the underside of a lintel.
        if top < b.h - 0.01 || q.top == b.h && q.z > d {
            sheet(Triple(x, top, Z), Triple(q.w, 0, 0), Triple(0, 0, -q.d), Finish(.basalt, over: .roof, look.rock), uv: { ($0.x + shift, -$0.z) }, light: { _ in 0.95 }, cover: { _ in 0.7 })
        }
        if q.bottom > 0.5 && tall > 0.02 {
            quad([Triple(x, q.bottom, z), Triple(X, q.bottom, z), Triple(X, q.bottom, Z), Triple(x, q.bottom, Z)], uv: [(x, z), (X, z), (X, Z), (x, Z)],
                 Finish(.basalt, look.rock), sky: [0.3, 0.3, 0.3, 0.3])
        }
    }

    private mutating func floors(_ h: Dwelling, _ look: HouseLook) {
        let w = h.plan.w / 2, d = h.plan.d / 2, middle = h.partition
        sheet(Triple(-w + 0.02, 0, d - 0.02), Triple(2 * w - 0.04, 0, 0), Triple(0, 0, middle - d + 0.02), Finish(.cobbles, over: .earth, Triple(1.2, 1.17, 1.12)), uneven: 0.45, uv: { ($0.x, -$0.z) },
              light: { p in
                  let near = min(w - abs(p.x), d - p.z, p.z - middle)
                  return Self.sky(Triple(p.x, 1.2, p.z), .court, h) * (0.6 + 0.4 * clamp(near / 1.1))
              }, cover: { p in 0.34 + 0.4 * clamp(1 - min(w - abs(p.x), d - p.z, p.z - middle) / 0.9) })
        sheet(Triple(-w + 0.02, 0, middle), Triple(2 * w - 0.04, 0, 0), Triple(0, 0, -d + 0.02 - middle), Finish(.earth, over: .roof, Triple(0.92, 0.9, 0.86)), uneven: 0.3, uv: { ($0.x, -$0.z) },
              light: { Self.sky(Triple($0.x, 0.6, $0.z), .room, h) }, cover: { _ in 0.45 })
    }

    /// The largest stones were laid first and stand out a little, low in the walls.
    private mutating func footing(_ h: Dwelling, _ look: inout HouseLook, _ w: Double, _ d: Double) {
        let deep = -h.plan.foundation - 0.05
        func run(_ from: Double, _ to: Double, _ place: (Double, Double, Double) -> Block) {
            var at = from + look.random.next() * 0.9
            while at < to - 0.5 {
                let long = 0.34 + look.random.next() * 0.3, high = 0.22 + look.random.next() * 0.16, y = deep + look.random.next() * (0.16 - deep)
                var b = place(at + long / 2, long, 0.2 + look.random.next() * 0.05)
                (b.bottom, b.top) = (y - high * 0.4, y + high * 0.6)
                stone(b, Finish(.dressed, look.rock * (0.9 + look.random.next() * 0.35)), sky: (0.5, 0.75), askew: 0.16, round: 0.09)
                at += long + 0.5 + look.random.next() * 1.3
            }
        }
        run(-w, w) { Block(x: $0, z: -d + 0.05, w: $1, d: $2, bottom: 0, top: 0) }
        for (a, b) in [(-w, h.gate.x - gateWidth / 2 - 0.3), (h.gate.x + gateWidth / 2 + 0.3, w)] {
            run(a, b) { Block(x: $0, z: d - 0.05, w: $1, d: $2, bottom: 0, top: 0) }
        }
        for s in [-1.0, 1] { run(-d, d) { Block(x: s * (w - 0.05), z: $0, w: $2, d: $1, bottom: 0, top: 0) } }
    }

    /// Long stones laid across each other where two walls meet.
    private mutating func corners(_ h: Dwelling, _ look: HouseLook, _ w: Double, _ d: Double) {
        var look = look
        let front = h.walls.first { $0.z == h.gate.z }!.top
        for sx in [-1.0, 1] {
            for sz in [-1.0, 1] {
                let top = sz > 0 ? front : h.plan.h
                var y = -h.plan.foundation - 0.1, turned = look.random.next() > 0.5
                while y < top - 0.1 {
                    let high = min(top - y, 0.2 + look.random.next() * 0.22), long = 0.36 + look.random.next() * 0.3, short = 0.24 + look.random.next() * 0.12
                    let (wide, deep) = turned ? (long, short) : (short, long), out = 0.004 + look.random.next() * 0.02
                    // Here and there the corner is of the same small stones as the wall.
                    if look.random.next() > 0.3 {
                        stone(Block(x: sx * (w + out - wide / 2), z: sz * (d + out - deep / 2), w: wide, d: deep, bottom: y + 0.006, top: y + high - 0.012),
                              Finish(.dressed, look.rock * (0.8 + look.random.next() * 0.45)), sky: (0.5 + 0.4 * clamp(y / 1.2), 0.56 + 0.4 * clamp(y / 1.2)), askew: 0.09, round: 0.075)
                    }
                    y += high
                    turned.toggle()
                }
            }
        }
    }

    /// Loose stones pressed into mud along the top of the walls of the court.
    private mutating func coping(_ h: Dwelling, _ look: inout HouseLook) {
        let b = h.plan, w = b.w / 2, d = b.d / 2, t = wallThickness, top = h.walls.first { $0.z == h.gate.z }!.top
        func run(_ from: Double, _ to: Double, _ place: (Double, Double, Double, Double) -> Block) {
            var at = from
            while at < to - 0.05 {
                let long = min(to - at, 0.2 + look.random.next() * 0.3), high = 0.04 + look.random.next() * 0.13
                stone(place(at + long / 2, long - 0.01, top + high, t * (0.78 + look.random.next() * 0.3)), Finish(.dressed, look.rock * (0.95 + look.random.next() * 0.6)),
                      sky: (0.75, 1), askew: 0.3, round: 0.055)
                at += long
            }
        }
        run(-w, w) { Block(x: $0, z: d - t / 2, w: $1, d: $3, bottom: top - 0.05, top: $2) }
        let start = h.roofs[0].z + h.roofs[0].d / 2
        for s in [-1.0, 1] {
            if h.roofs.count > 1 && h.roofs[1].x * s > 0 { continue }
            run(start, d - t) { Block(x: s * (w - t / 2), z: $0, w: $3, d: $1, bottom: top - 0.05, top: $2) }
        }
    }

    // MARK: Doors and windows

    private mutating func opening(_ o: Opening, _ h: Dwelling, _ look: inout HouseLook) {
        let t = wallThickness, half = o.width / 2, trim = Finish(.dressed, look.trim)
        func light(_ y: Double) -> Double { o.kind == .passage ? 0.45 : 0.6 + 0.3 * clamp(y / 1.6) }
        if o.kind == .window {
            // Dressed stones close all but a small square: high enough for the air, too small for a thief.
            stone(Block(x: o.x, z: o.z, w: o.width + 0.3, d: t + 0.06, bottom: o.top - 0.02, top: o.top + 0.16), trim, sky: (0.5, 0.9), askew: 0.03, round: 0.02)
            stone(Block(x: o.x, z: o.z, w: o.width + 0.04, d: t + 0.075, bottom: o.bottom - 0.02, top: o.bottom + 0.14), trim, sky: (0.6, 0.95), askew: 0.03, round: 0.02)
            for s in [-1.0, 1] {
                stone(Block(x: o.x + s * (half - 0.06), z: o.z, w: 0.13, d: t + 0.03, bottom: o.bottom + 0.14, top: o.top - 0.02), trim, sky: (0.5, 0.7), askew: 0.03, round: 0.015)
            }
            if h.id % 3 == 1 { return }
            for k in [-0.5, 0.5] {
                let x = o.x + k * (o.width - 0.26) * 0.62
                trunk(Triple(x, o.bottom + 0.13, o.z + 0.05), Triple(x + 0.01, o.top, o.z + 0.05), 0.019, Finish(.wood, look.beam), sides: isFine ? 6 : 3, sky: (0.6, 0.5))
            }
            return
        }
        let gate = o.kind == .gate, courses = gate ? 3 : 4, out = gate ? 0.075 : 0.05
        for s in [-1.0, 1] {
            var y = gate ? -0.2 : 0.0
            for k in 0..<courses {
                let to = k == courses - 1 ? o.top : o.top * (Double(k + 1) / Double(courses) + (look.random.next() - 0.5) * 0.08)
                let wide = (gate ? 0.23 : 0.17) + look.random.next() * 0.09
                stone(Block(x: o.x + s * (half + wide / 2 + 0.002), z: o.z, w: wide, d: t + out, bottom: y, top: to - 0.008), Finish(.dressed, look.trim * (0.9 + look.random.next() * 0.22)),
                      sky: (light(y), light(to)), askew: 0.012, round: 0.022)
                y = to
            }
        }
        if gate {
            stone(Block(x: o.x, z: o.z, w: o.width + 0.66, d: t + 0.1, bottom: o.top, top: o.top + 0.235), trim, sky: (0.55, 0.95), askew: 0.012, round: 0.03)
            stone(Block(x: o.x, z: o.z + 0.03, w: o.width + 0.36, d: t + 0.2, bottom: -h.plan.foundation, top: 0.012), Finish(.dressed, over: .earth, look.trim), sky: (0.5, 0.75), round: 0.02, cover: 0.2)
            return
        }
        for k in [-0.5, 0.5] {
            let z = o.z + k * 0.17, y = o.top + 0.085
            trunk(Triple(o.x - half - 0.24, y, z), Triple(o.x + half + 0.24, y + 0.012, z), 0.088, Finish(.wood, look.beam), sides: isFine ? 9 : 5, sky: (0.35, 0.35))
        }
        if isFine && h.id % 4 != 2 { curtain(o, &look) }
    }

    /// A woven mat of wool drawn to one side of the passage.
    private mutating func curtain(_ o: Opening, _ look: inout HouseLook) {
        let dye = [Triple(0.95, 0.9, 0.82), Triple(0.72, 0.42, 0.3), Triple(0.78, 0.66, 0.44), Triple(0.42, 0.46, 0.5)][Int(look.random.next() * 3.99)]
        let s = look.random.next() > 0.5 ? 1.0 : -1.0, wide = 0.42 + look.random.next() * 0.22, x = o.x + s * (o.width / 2 - 0.02), z = o.z + wallThickness / 2 + 0.03
        let rows = (0...6).map { j -> [Triple] in
            let v = Double(j) / 6, y = o.top - 0.02 - v * (o.top - 0.14)
            return (0...18).map { i in
                let u = Double(i) / 18, fold = 0.034 * sin(u * 26 + 0.6 * sin(v * 3)) * (0.55 + 0.6 * v)
                return Triple(x - s * u * wide * (1 + 0.16 * v), y - 0.03 * sin(u * 8) * v, z + fold + 0.03 * v)
            }
        }
        for back in [false, true] {
            weave((s < 0) != back ? rows : rows.map { $0.reversed() }, Finish(.wool, dye), uv: { p in ((p.x - x) * 1.7, p.y) }, light: { _ in 0.5 })
        }
    }

    // MARK: Roofs

    /// Beams, a bed of reeds and rolled mud with a low rim.
    private mutating func roof(_ r: Block, _ h: Dwelling, main: Bool, _ look: inout HouseLook) {
        let x = r.x - r.w / 2, X = x + r.w, z = r.z - r.d / 2, Z = z + r.d, bed = r.bottom + 0.075, bark = Finish(.wood, look.beam), reed = Finish(.reed, Triple(0.95, 0.93, 0.88) * (0.75 + look.random.next() * 0.35))
        // Beams stand out of the walls at both ends.
        let count = max(3, Int((r.w / 0.74).rounded())), span = r.w / Double(count), hole = main ? h.hatch : nil, gap = hole?.isMended == false ? hole : nil
        for j in 0..<count {
            let at = x + span * (Double(j) + 0.5) + (look.random.next() - 0.5) * 0.12, radius = (main ? 0.082 : 0.062) + look.random.next() * 0.022, y = r.bottom - radius * 0.72
            let from = Triple(at, y, z - 0.08 - look.random.next() * 0.1), to = Triple(at + (look.random.next() - 0.5) * 0.06, y, Z + 0.1 + look.random.next() * 0.16), taper = 0.88 + look.random.next() * 0.1
            let light: (Double, Double) = main ? (0.55, 0.7) : (0.4, 0.7)
            if let gap, abs(at - gap.x) < gap.w / 2 {
                // What is left of it in both walls.
                let near = gap.z - gap.d / 2 - 0.02, far = gap.z + gap.d / 2 + 0.02
                if near > z + 0.2 { trunk(from, Triple(at, y, near), radius, bark, sides: isFine ? 10 : 5, taper: 1, sky: light) }
                if far < Z - 0.2 { trunk(Triple(at, y, far), to, radius, bark, sides: isFine ? 10 : 5, taper: taper, sky: light) }
            } else { trunk(from, to, radius, bark, sides: isFine ? 10 : 5, taper: taper, sky: light) }
        }
        // The reeds lie across the beams, seen from below and along the edge.
        let under = main ? 0.2 : 0.42
        for (a, b, c, e) in gap?.around(x, X, z, Z) ?? [(x, X, z, Z)] {
            func light(_ p: Double, _ q: Double) -> Double { under * (1 + 0.6 * (q - z) / (Z - z)) + 0.5 * (gap?.light(at: Triple(p, 0, q), under: r.bottom) ?? 0) }
            quad([Triple(a, r.bottom, c), Triple(b, r.bottom, c), Triple(b, r.bottom, e), Triple(a, r.bottom, e)], uv: [(c, a), (c, b), (e, b), (e, a)], reed,
                 sky: [light(a, c), light(b, c), light(b, e), light(a, e)])
        }
        for (a, b, along) in [(Triple(x, 0, Z), Triple(X, 0, Z), true), (Triple(X, 0, z), Triple(x, 0, z), true), (Triple(X, 0, Z), Triple(X, 0, z), false), (Triple(x, 0, z), Triple(x, 0, Z), false)] {
            let low = r.bottom, s = along ? a.x : a.z, e = along ? b.x : b.z
            quad([Triple(a.x, low, a.z), Triple(b.x, low, b.z), Triple(b.x, bed + 0.02, b.z), Triple(a.x, bed + 0.02, a.z)],
                 uv: along ? [(low, s), (low, e), (bed, e), (bed, s)] : [(s, low), (e, low), (e, bed), (s, bed)], reed, sky: [0.6, 0.6, 0.8, 0.8])
        }
        if isFine {
            for _ in 0..<(main ? 46 : 18) {
                let u = look.random.next(), edge = look.random.next(), long = 0.1 + look.random.next() * 0.2, y = r.bottom + 0.012 + look.random.next() * 0.06, tilt = (look.random.next() - 0.6) * 0.12
                let radius = 0.006 + look.random.next() * 0.006
                let (a, b) = edge < 0.5 ? (Triple(x + u * r.w, y, Z - 0.06), Triple(x + u * r.w + (look.random.next() - 0.5) * 0.16, y + tilt, Z + long))
                    : (Triple(edge < 0.75 ? x + 0.05 : X - 0.05, y, z + u * r.d), Triple(edge < 0.75 ? x - long : X + long, y + tilt, z + u * r.d + (look.random.next() - 0.5) * 0.1))
                trunk(a, b, radius, reed, sides: 3, taper: 0.6, sky: (0.7, 0.9))
            }
        }
        let mud = Finish(.roof, look.roof)
        cap(x + 0.012, X - 0.012, z + 0.012, Z - 0.012, bed, r.top, rim: main ? 0.085 : 0.03, mud, hole: gap)
        guard let hole else { return }
        brokenEdge(hole, bottom: r.bottom, bed: bed, top: r.top, mud: mud, reed: reed)
        patch(hole, top: r.top, mud: mud)
    }

    /// Mud over the reeds: a worn edge, a low rim and a floor that sheds the rain.
    private mutating func cap(_ x: Double, _ X: Double, _ z: Double, _ Z: Double, _ low: Double, _ top: Double, rim: Double, _ f: Finish, hole: RoofHatch? = nil) {
        // How far in from the edge, and how high.
        let profile: [(Double, Double)] = isFine
            ? [(0.012, low), (-0.008, low + (top - low) * 0.5), (0.03, top + rim * 0.3), (0.085, top + rim * 0.9), (0.16, top + rim), (0.25, top + rim * 0.5), (0.36, top)]
            : [(0, low), (0.02, top), (0.12, top + rim), (0.36, top)]
        func steps(_ length: Double) -> Int { isFine ? max(2, Int((length / 0.46).rounded(.up))) : 1 }
        let nx = steps(X - x), nz = steps(Z - z)
        func ring(_ i: Double, _ y: Double, _ k: Int) -> [Triple] {
            let a = x + i, b = X - i, c = z + i, e = Z - i
            var out: [Triple] = []
            for j in 0..<nx { out.append(Triple(a + (b - a) * Double(j) / Double(nx), y, e)) }
            for j in 0..<nz { out.append(Triple(b, y, e + (c - e) * Double(j) / Double(nz))) }
            for j in 0..<nx { out.append(Triple(b + (a - b) * Double(j) / Double(nx), y, c)) }
            for j in 0..<nz { out.append(Triple(a, y, c + (e - c) * Double(j) / Double(nz))) }
            out.append(out[0])
            guard isFine, k < profile.count - 1 else { return out }
            return out.map { p in
                let v = swell(p * Triple(1, 2, 1), 0.6), q = swell(Triple(p.x + 40, 0, p.z), 0.9)
                return Triple(p.x + v * 0.022, p.y + (k > 0 ? q * rim * 0.42 : 0), p.z + q * 0.022)
            }
        }
        weave(profile.enumerated().map { ring($1.0, $1.1, $0) }, f, uv: { ($0.x + $0.y * 0.8, -$0.z - $0.y * 0.8) }, light: { p in p.y < low + 0.03 ? 0.7 : 1 })
        let i = profile.last!.0
        for (a, b, c, e) in hole?.around(x + i, X - i, z + i, Z - i) ?? [(x + i, X - i, z + i, Z - i)] {
            sheet(Triple(a, top, e), Triple(b - a, 0, 0), Triple(0, 0, c - e), f, uneven: 0, uv: { ($0.x + $0.y * 0.8, -$0.z - $0.y * 0.8) }, light: { p in
                let near = min(p.x - x - i, X - i - p.x, p.z - z - i, Z - i - p.z)
                return 0.86 + 0.14 * clamp(near / 0.5)
            }, cover: { _ in 0 })
        }
    }

    // MARK: From afar

    /// The planes that show beyond the street: one mesh with few corners, the court still open.
    mutating func outline(_ h: Dwelling) {
        let b = h.plan, look = HouseLook(h), w = b.w / 2, d = b.d / 2, shift = Double(h.id % 13) * 0.77
        setFrame(b, h.id)
        func plane(_ a: Triple, _ u: Triple, _ v: Triple, _ f: Finish, _ low: Double, _ high: Double, _ cover: Double = 0) {
            let flat = v.y == 0
            func at(_ p: Triple) -> (Double, Double) { flat ? (p.x, -p.z) : ((u.x != 0 ? p.x : p.z) * (u.x + u.z > 0 ? 1 : -1) + shift, p.y) }
            let p = [a, a + u, a + u + v, a + v]
            quad(p, uv: p.map(at), f, sky: [low, low, high, high], cover: [cover, cover, cover, cover])
        }
        if let a = h.stair.first, let e = h.stair.last {
            // From afar, the slope that the steps make.
            let x = a.x + (a.x > 0 ? a.w : -a.w) / 2, east = a.x > 0, foot = min(a.bottom, e.bottom)
            let p = [Triple(x, foot, a.z), Triple(x, foot, e.z), Triple(x, e.top, e.z), Triple(x, a.top, a.z)], ends = (e.z < a.z) == east ? p : [p[1], p[0], p[3], p[2]]
            quad(ends, uv: ends.map { ($0.z, $0.y) }, Finish(.basalt, look.rock), sky: [0.6, 0.6, 0.9, 0.9], cover: [0, 0, 0, 0])
            let inner = x - (east ? a.w : -a.w), top = [Triple(x, a.top, a.z), Triple(x, e.top, e.z), Triple(inner, e.top, e.z), Triple(inner, a.top, a.z)]
            let up = (e.z < a.z) == east ? top : [top[1], top[0], top[3], top[2]]
            quad(up, uv: up.map { ($0.x, $0.z) }, Finish(.dressed, look.trim), sky: [0.95, 0.95, 0.95, 0.95], cover: [0, 0, 0, 0])
        }
        let bare = finish(.outside, look), dark = Finish(.earth, Triple(0.05, 0.04, 0.03)), top = h.walls.first { $0.z == h.gate.z }!.top, deep = b.foundation
        for q in h.walls where abs(q.x) > 0.01 || q.d == wallThickness {
            let x = q.x - q.w / 2, X = x + q.w, z = q.z - q.d / 2, Z = z + q.d, low = q.bottom == 0 ? -deep : q.bottom, high = q.top - low
            if q.d == wallThickness && q.w != wallThickness {
                if q.z > h.partition - 0.01 {
                    let street = q.z > h.partition + 0.01
                    plane(Triple(x, low, Z), Triple(q.w, 0, 0), Triple(0, high, 0), bare, street ? 0.6 : 0.4, street ? 1 : 0.8, street ? look.coat.street : look.coat.court)
                    if street { plane(Triple(X, low, z), Triple(-q.w, 0, 0), Triple(0, high, 0), bare, 0.4, 0.8, look.coat.court) }
                } else { plane(Triple(X, low, z), Triple(-q.w, 0, 0), Triple(0, high, 0), bare, 0.6, 1, look.coat.back) }
            } else {
                let right = q.x > 0, z = q.z < h.partition ? -d : z, Z = q.z < h.partition ? Z : d
                for outer in [true, false] where outer || q.z > h.partition {
                    let east = right == outer, x = outer ? (right ? w : -w) : (right ? w - wallThickness : -w + wallThickness)
                    plane(Triple(x, low, east ? Z : z), Triple(0, 0, east ? z - Z : Z - z), Triple(0, high, 0), bare, outer ? 0.6 : 0.4, outer ? 1 : 0.8, outer ? look.coat.back : look.coat.court)
                }
            }
            if q.top < b.h - 0.01 { plane(Triple(x, q.top, Z), Triple(q.w, 0, 0), Triple(0, 0, -q.d), Finish(.basalt, look.rock), 1, 1) }
        }
        for o in h.openings where o.kind != .gate {
            let back = o.z < h.partition - 0.01, z = o.z + (back ? 1.0 : -1) * (wallThickness / 2 - 0.02), s = back ? -1.0 : 1
            plane(Triple(o.x - s * o.width / 2, o.bottom, z), Triple(s * o.width, 0, 0), Triple(0, o.top - o.bottom, 0), dark, 0.1, 0.1)
        }
        let paving = Finish(.cobbles, over: .earth), clay = Finish(.roof, look.roof)
        plane(Triple(-w, 0, d), Triple(2 * w, 0, 0), Triple(0, 0, h.partition - d), paving, 0.62, 0.62, 0.5)
        for r in h.roofs {
            let x = r.x - r.w / 2, X = x + r.w, z = r.z - r.d / 2, Z = z + r.d, tall = Triple(0, r.top + 0.05 - r.bottom, 0)
            plane(Triple(x, r.top + 0.05, Z), Triple(r.w, 0, 0), Triple(0, 0, -r.d), clay, 1, 1)
            plane(Triple(x, r.bottom, Z), Triple(r.w, 0, 0), tall, clay, 0.5, 0.95)
            plane(Triple(X, r.bottom, z), Triple(-r.w, 0, 0), tall, clay, 0.5, 0.95)
            plane(Triple(X, r.bottom, Z), Triple(0, 0, -r.d), tall, clay, 0.5, 0.95)
            plane(Triple(x, r.bottom, z), Triple(0, 0, r.d), tall, clay, 0.5, 0.95)
        }
        _ = top
        guard let first = h.steps.first, let last = h.steps.last else { return }
        let x = first.x - first.w / 2, long = Double(h.steps.count) * first.d
        quad([Triple(x, last.top, d + long), Triple(x + first.w, last.top, d + long), Triple(x + first.w, 0, d), Triple(x, 0, d)],
             uv: [(x, 0), (x + first.w, 0), (x + first.w, long), (x, long)], Finish(.dressed, look.trim), sky: [0.8, 0.8, 0.8, 0.8])
    }
}

// Port of src/harbor-fishing.ts: the cast net at the end of the first pier, with its rules, its shape in every moment and
// the rings on the water. Everything runs on the time of the simulation, so a pause cannot consume the moment to pull.
import Foundation

public final class Fishing {
    public enum Phase: String, Sendable { case idle, casting = "throw", waiting = "wait", strike, full, haul, empty }
    enum Timing { static let swing = 0.31, cast = 0.91, bite = 2.35, bonus = 1.1, haul = 1.2, escape = 3.63 }
    static let flightEnd = Timing.swing + Timing.cast
    static let labels: [Phase: String] = [
        .idle: "Lançar a rede", .casting: "Lançando…", .waiting: "Aguarde o peixe", .strike: "Puxar a rede",
        .full: "Puxar agora!", .haul: "Recolhendo…", .empty: "Tentar de novo",
    ]

    public private(set) var phase = Phase.idle
    public private(set) var elapsed = 0.0
    public private(set) var casts = 0, fish = 0
    private(set) var catchCount = 0
    private(set) var biteAt = Timing.bite
    private(set) var hand: Vec2
    let pier: SceneryFile.Quay.Pier
    private let edge: Double
    let aim: Vec2
    private var last = 0.0, begins = 0.0, pullAt = 0.0

    public init(_ pier: SceneryFile.Quay.Pier) {
        self.pier = pier
        edge = pier.z + pier.length - 0.16
        aim = Vec2(pier.x - 2.17, edge + 5.12)
        hand = Vec2(pier.x, pier.z + pier.length - 1.3)
    }

    public var spot: Vec2 { Vec2(pier.x, pier.z + pier.length - 1.3) }
    var hauling: Bool { phase == .haul }
    public var isActive: Bool { phase != .idle && phase != .empty }
    var recovery: Double { hauling ? clamp((elapsed - pullAt) / Timing.haul) : 0 }

    /// How far and how high the arms reach, for the animation of the hero.
    public var gesture: (reach: Double, lift: Double)? {
        guard isActive else { return nil }
        let u = clamp(elapsed / Timing.swing)
        if u < 1 { return (0.78 * u, 0.98 * sin(u * 1.62)) }
        if hauling {
            let r = recovery
            return (0.58 + 0.26 * cos(4 * .pi * r), 0.12 + 0.59 * pow(sin(.pi * r), 2))
        }
        let k = clamp((elapsed - Timing.swing) / 0.46)
        return (1 - 0.36 * k, 0.94 - 0.79 * k)
    }

    private func inReach(_ p: Vec2) -> Bool { abs(p.x - pier.x) < pier.half - 0.32 && p.z >= edge - 1.48 && p.z <= edge + 0.03 }

    func targets(_ p: Vec2) -> [ActionTarget] {
        guard inReach(p) else { return [] }
        return [ActionTarget(action: .net, kind: .act, label: Self.labels[phase]!, anchor: Vec2(p.x, edge), height: pier.top)]
    }

    func use(_ p: Vec2) -> (message: String, coins: Int) {
        guard inReach(p) else { return ("Vá até a ponta do cais.", 0) }
        if !isActive {
            casts += 1
            elapsed = 0
            begins = last
            catchCount = 0
            phase = .casting
            hand = p
            biteAt = Timing.bite + 0.36 * sin(Double(casts - 1) * 2.32)
            return ("Espere os peixes. Puxe a rede quando a água mexer.", 0)
        }
        if hauling { return ("A rede já está voltando.", 0) }
        if phase == .casting || phase == .waiting { return ("Ainda não. Observe as ondulações.", 0) }
        let bonus = phase == .full
        catchCount = bonus ? 3 : 1
        fish += catchCount
        pullAt = elapsed
        phase = .haul
        return bonus ? ("Três peixes na rede! Você recebeu duas moedas.", 2) : ("Você pescou um peixe e recebeu uma moeda.", 1)
    }

    func update(_ t: Double, _ p: Vec2) {
        guard t.isFinite else { return }
        if t < last || !inReach(p) { phase = .idle; catchCount = 0; elapsed = 0 }
        last = t
        guard isActive else { return }
        elapsed = t - begins
        let bite = elapsed - biteAt
        if !hauling {
            if elapsed < Self.flightEnd { phase = .casting }
            else if bite < 0 { phase = .waiting }
            else if bite < Timing.escape { phase = bite >= 0.78 && bite < 0.78 + Timing.bonus ? .full : .strike }
            else { pullAt = biteAt + Timing.escape; phase = .haul }
        }
        if hauling && recovery >= 1 { phase = catchCount > 0 ? .idle : .empty }
    }
}

/// A cord between two points with a real thickness. Same layout as `Thread` in Shaders.metal, 32 bytes.
public struct CordSegment: Equatable, Sendable {
    public var ax, ay, az, radius: Float
    public var bx, by, bz: Float
    /// Four bytes; the drawn colour is the square of each one.
    public var color: UInt32
    init(_ a: Point3, _ b: Point3, _ r: Double, color: UInt32) {
        (ax, ay, az, radius) = (Float(a.x), Float(a.y), Float(a.z), Float(r))
        (bx, by, bz, self.color) = (Float(b.x), Float(b.y), Float(b.z), color)
    }
}

/// A flat ring on the water. Same layout as `Ripple` in Shaders.metal, 32 bytes.
public struct WaterRipple: Equatable, Sendable {
    public var x, y, z, radius: Float
    /// Strength, and what makes the three rings of a catch different.
    public var opacity, kind: Float
    var pad = SIMD2<Float>(0, 0)
}

/// The net in one moment.
public struct NetPicture {
    static let radius = 1.65
    static let cord = colorBytes(0xb89059)
    public var cords: [CordSegment] = []
    public var floats: [SceneryInstance] = []
    public var fish: [SceneryInstance] = []
    public var ripples: [WaterRipple] = []

    /// `fine` weaves the net of the desktop. `wave` is the height of the lake at a place now.
    public init?(_ act: Fishing, hero: Vec2, time t: Double, fine: Bool, wave: (Double, Double) -> Double) {
        guard act.isActive else { return nil }
        let rows = fine ? 12 : 8, spokes = fine ? 48 : 32, pier = act.pier, aim = act.aim
        let elapsed = act.elapsed, pull = act.recovery, gather = ease(pull * 1.45)
        let launch = clamp((elapsed - Fishing.Timing.swing) / Fishing.Timing.cast)
        let placed = elapsed >= Fishing.flightEnd
        let bite = elapsed - act.biteAt, alive = bite > 0 && (!act.hauling || pull < 0.53)
        let lift = 0.416 * sin(.pi * 0.58 * clamp(elapsed / Fishing.Timing.swing))
        let depart = Point3(x: act.hand.x - 0.31, y: pier.top + 0.94 + lift, z: act.hand.z + 0.43)
        let home = Point3(x: pier.x + 0.79, y: pier.top + 0.69, z: pier.z + 29.24)
        let rise = ease((pull - 0.19) / 0.81)
        let x = depart.x + (aim.x - depart.x) * launch + (home.x - aim.x) * rise
        let z = depart.z + (aim.z - depart.z) * launch + (home.z - aim.z) * rise
        // The flight starts at the hands and ends on the water of this moment. The rim sinks before the centre.
        let airborne = depart.y * (1 - launch) + 0.5 * 9.81 * pow(Fishing.Timing.cast, 2) * launch * (1 - launch)
        let cy = airborne + 0.07 + wave(x, z) * launch + rise * home.y + 0.46 * sin(rise * .pi)
        let extent = elapsed >= Fishing.Timing.swing ? ease(launch * 1.09) : 0
        let radius = (0.138 + (Self.radius - 0.138) * extent) * (1 - 0.914 * gather)
        let sag = placed ? 0.047 : 0.19 * (1 - extent) + 0.27 * sin(launch * .pi)

        func draw(_ a: Point3, _ b: Point3, _ r: Double) {
            let d = pow(a.x - b.x, 2) + pow(a.y - b.y, 2) + pow(a.z - b.z, 2)
            if d >= 1e-8 { cords.append(CordSegment(a, b, r, color: Self.cord)) }
        }
        cords.reserveCapacity(rows * spokes * 2 + 13)
        floats.reserveCapacity(spokes / 2)
        var knots = [Point3](repeating: Point3(x: 0, y: 0, z: 0), count: spokes * (rows + 1))
        for row in 0...rows {
            let share = Double(row) / Double(rows), r0 = radius * share, sink = 0.35 * (1 - share * share) * gather
            for col in 0..<spokes {
                let angle = 2 * .pi * (Double(col) + 0.5 * Double(row % 2)) / Double(spokes) + launch * 1.72
                let r = r0 * (1 + 0.017 * cos(angle * 5 + t))
                let wavy = 0.019 * sin(angle * 4 + 2 * t) - sag + 0.015 * sin(2 * angle + t)
                let p = Point3(x: x + r * cos(angle), y: cy + share * wavy - sink, z: z + r * sin(angle))
                knots[row * spokes + col] = p
                if row == 0 { continue }
                let before = (row - 1) * spokes
                draw(knots[before + col], p, col % 6 == 0 ? 0.009 : 0.0055)
                if row < rows { draw(p, knots[before + (col + spokes + (row % 2 == 1 ? 1 : -1)) % spokes], 0.0055) }
                if row == rows && col % 2 == 0 {
                    floats.append(SceneryInstance(at: p, Rotation3(yaw: -angle), scale: Float3(0.032, 0.043, 0.071)))
                }
            }
        }
        let rim = rows * spokes
        for i in 0..<spokes { draw(knots[rim + i], knots[rim + (i + 1) % spokes], 0.015) }
        let hand = Point3(x: hero.x - 0.16, y: pier.top + 1.02, z: hero.z + 0.364)
        var from = hand
        for i in 1...12 {
            let k = Double(i) / 12, low = cy - 0.345 * gather
            let to = Point3(x: mix(hand.x, x, k), y: mix(hand.y, low, k) - 0.156 * sin(k * .pi), z: mix(hand.z, z, k))
            draw(from, to, 0.013)
            from = to
        }
        for i in 0..<3 where act.hauling ? i < act.catchCount && pull < 0.975 : alive && (act.phase == .full || i == 0) {
            let n = Double(i), a = n * 2 * .pi / 3 + t * 3.2
            let at = Point3(x: x + radius * 0.49 * cos(a), y: cy - 0.047 + 0.081 * sin(t * 12 + n * 2) - gather * 0.167, z: z + radius * 0.49 * sin(a))
            fish.append(SceneryInstance(at: at, Rotation3(xyz: 0.56 * sin(t * 11 + n), -a - 1.57, 0.51 * sin(t * 9 + n * 4))))
        }
        for i in 0..<3 {
            let n = Double(i), phase = elapsed - Fishing.flightEnd - n * 0.198
            let k = alive ? max(0, bite + 1 - n * 0.28).truncatingRemainder(dividingBy: 1) : phase / 1.6
            guard placed, k >= 0, k < 1, pull < 0.38 else { continue }
            let size = alive ? 0.3 + 1.81 * k : Self.radius * (1 + 0.91 * k)
            ripples.append(WaterRipple(x: Float(aim.x + (alive ? 0.51 * cos(n * 2) : 0)), y: 0.049, z: Float(aim.z + (alive ? 0.53 * sin(n * 2) : 0)),
                                       radius: Float(size), opacity: Float((1 - k) * (alive ? 0.74 : 0.45)), kind: Float(i)))
        }
    }
}

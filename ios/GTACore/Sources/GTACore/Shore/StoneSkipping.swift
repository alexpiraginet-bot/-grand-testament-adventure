// Port of src/shore-skipping.ts: a flat stone thrown over the lake from the beach or the end of a pier. Only a free lane of
// water makes it possible, the slope of the view decides how it lands, and walking away frees the arm at once.
import Foundation

public final class StoneSkipping {
    public static let recordKey = "grand-testament.galileia.quiques.v1"
    static let action = "Quicar pedrinha"
    static let gravity = 9.81, most = 5, near = 0.90, far = 19.0, water = 4.5, radius = 0.014
    /// The hand opens, and the arm is back, this long after the start.
    static let release = 0.48, settle = 0.93

    /// The throw that is going on.
    private struct Cast {
        let origin: Vec2, foot, heading, pitch: Double, ahead: Vec2, quality: Double
        var time = 0.0, posing = true, speed, rise: Double, skips = 0
    }

    private let terrain: Terrain
    /// Nobody, no animal, hull, pier or wall within the margin.
    var clear: (Double, Double) -> Bool = { _, _ in true }
    var wave: (Double, Double) -> Double = { _, _ in 0 }
    var onSkip: (_ x: Double, _ z: Double, _ strength: Double, _ heading: Double) -> Void = { _, _, _, _ in }
    var say: (String) -> Void = { _ in }
    /// Where the closed hand is at a moment of the throw, when there is a body to ask.
    var hand: ((Double) -> Point3?)?

    private var cast: Cast?
    private weak var store: KeyValueStore?
    public private(set) var record = 0, last = 0, throwsMade = 0, touches = 0
    /// The stone, while it is seen, and how it is turned.
    public private(set) var stone: Point3?
    private(set) var turn = Rotation3(yaw: 0)

    init(_ terrain: Terrain) { self.terrain = terrain }

    func bind(_ store: KeyValueStore?) {
        self.store = store
        let kept = (try? store?.getItem(Self.recordKey)) ?? nil
        record = kept.flatMap { Int($0) }.flatMap { (0...Self.most).contains($0) ? $0 : nil } ?? 0
    }

    public var isBusy: Bool { cast != nil }
    /// The way he has to face while he swings his arm.
    var heading: Double? { cast.flatMap { $0.posing && $0.time < Self.release ? $0.heading : nil } }
    /// Seconds since he started the throw, for the arm.
    public var armTime: Double? { cast.flatMap { $0.posing && $0.time < Self.settle ? $0.time : nil } }
    /// The slope of the throw.
    public var armPitch: Double { cast?.pitch ?? 0 }

    private func isWater(_ x: Double, _ z: Double) -> Bool {
        terrain.inside(x, z, margin: 0.1) && terrain.heightAt(x, z) < -0.035 && renderedGroundHeight(terrain, x, z) < -0.025
    }

    private func isClearLane(_ p: Vec2, _ foot: Double, _ a: Vec2, right: Double, spacing: Double) -> Bool {
        let ox = p.x - a.z * right, oz = p.z + a.x * right
        guard isWater(ox + a.x * Self.water, oz + a.z * Self.water), isWater(ox + a.x * Self.far, oz + a.z * Self.far) else { return false }
        // A little dry beach, or the edge of the pier, may be under the hand.
        var d = Self.near
        while d < Self.far + spacing {
            let x = ox + a.x * min(Self.far, d), z = oz + a.z * min(Self.far, d)
            if d < Self.water ? terrain.heightAt(x, z) > foot + 0.18 : !isWater(x, z) { return false }
            if !clear(x, z) { return false }
            d += spacing
        }
        return true
    }

    func canStart(_ p: Vec2, feet: Double, yaw: Double) -> Bool {
        guard cast == nil, (p.x + p.z + feet + yaw).isFinite, feet >= 0, feet <= 1, terrain.inside(p.x, p.z) else { return false }
        let ground = terrain.heightAt(p)
        if ground > feet + 0.06 || ground < -0.01 && feet < 0.2 { return false }
        return isClearLane(p, feet, Vec2(sin(yaw), -cos(yaw)), right: 0.32, spacing: 0.38)
    }

    @discardableResult
    func start(_ p: Vec2, feet: Double, yaw: Double, pitch: Double) -> Bool {
        guard pitch.isFinite, canStart(p, feet: feet, yaw: yaw) else { return false }
        let ahead = Vec2(sin(yaw), -cos(yaw))
        guard isClearLane(p, feet, ahead, right: 0.32, spacing: 0.1) else { return false }
        let quality = 1 - smoothstep(abs(pitch - 0.14), 0.02, 0.46)
        cast = Cast(origin: p, foot: feet, heading: yaw, pitch: pitch, ahead: ahead, quality: quality,
                    speed: 11.5 + 1.45 * quality, rise: clamp((0.18 - pitch) * 1.45, -0.5, 0.53))
        return true
    }

    func stop() { (cast, stone) = (nil, nil) }

    private func finish(_ a: Cast) {
        last = a.skips
        let best = last > record
        if best {
            record = last
            try? store?.setItem(Self.recordKey, String(record))
        }
        stop()
        let tip = a.pitch > 0.30 ? "Erga um pouco a câmera." : "Abaixe um pouco a câmera."
        say((last == 1 ? "1 quique" : "\(last) quiques") + ". " + (best ? "Novo recorde pessoal!" : last < 3 ? tip : "Seu recorde é \(record)."))
    }

    private func letGo(_ a: Cast) -> Bool {
        let p = a.origin, d = a.ahead
        let q = hand?(Self.release) ?? Point3(x: p.x + 0.58 * d.x - 0.32 * d.z, y: a.foot + 1.06, z: p.z + 0.58 * d.z + 0.32 * d.x)
        let side = (q.z - p.z) * d.x - (q.x - p.x) * d.z
        guard (q.x + q.y + q.z).isFinite, q.y >= a.foot + 0.72, q.y <= a.foot + 1.31, abs(side) <= 0.84,
              isClearLane(p, a.foot, d, right: side, spacing: 0.1) else { return false }
        stone = q
        throwsMade += 1
        return true
    }

    /// Exact parabolas, cut where they meet the water; the rest of the step goes into the next, lower arc.
    private func fly(_ dt: Double, _ player: Vec2) {
        guard var a = cast, var p = stone else { return }
        var left = dt
        while left > 1e-8 {
            let h = min(1.0 / 120, left), x = p.x + a.ahead.x * a.speed * h, z = p.z + a.ahead.z * a.speed * h
            let y = p.y + (a.rise - Self.gravity * h * 0.5) * h, d = (x - a.origin.x) * a.ahead.x + (z - a.origin.z) * a.ahead.z
            if d > Self.far || d < Self.water && terrain.heightAt(x, z) > y - Self.radius || d >= Self.water && !isWater(x, z) { return stop() }
            if d >= Self.near && (!clear(x, z) || hypot(player.x - x, player.z - z) < 0.55) { return stop() }
            let level = wave(x, z) + Self.radius
            guard level.isFinite else { return stop() }
            if y > level || a.rise > 0 {
                p = Point3(x: x, y: y, z: z)
                a.rise -= Self.gravity * h
                left -= h
                continue
            }
            let gap = max(0, p.y - wave(p.x, p.z) - Self.radius), hit = h * gap / max(1e-8, gap + level - y)
            p.x += a.ahead.x * a.speed * hit
            p.z += a.ahead.z * a.speed * hit
            p.y = wave(p.x, p.z) + Self.radius
            guard isWater(p.x, p.z), clear(p.x, p.z) else { return stop() }
            left -= hit
            let impact = Self.gravity * hit - a.rise, kept = a.skips == 0 ? 0.25 + 0.215 * a.quality : 0.63 + 0.14 * a.quality
            let rise = min(1.92, impact * kept), speed = a.speed * (0.61 + 0.19 * a.quality)
            let sinks = rise < 0.62 || speed < 4 || a.skips >= Self.most
            touches += 1
            onSkip(p.x, p.z, sinks ? 0.25 : 0.26 + 0.63 * a.speed / 13, a.heading)
            if sinks { return finish(a) }
            a.skips += 1
            (a.speed, a.rise) = (speed, rise)
        }
        turn = Rotation3(xyz: 0.10 * sin(a.time * 22), a.time * 42, 0.07)
        (cast, stone) = (a, p)
    }

    /// `interrupted`: he does something else, so the arm is free again. A stone in the air goes on.
    func update(_ dt: Double, _ p: Vec2, yaw: Double, interrupted: Bool = false) {
        guard var a = cast else { return }
        guard (dt + p.x + p.z + yaw).isFinite else { return stop() }
        let moved = distance(p, a.origin), before = a.time
        a.time += clamp(dt, 0, 0.25)
        if interrupted || moved > 0.19 || cos(yaw - a.heading) < 0.36 {
            if before < Self.release || moved > 25 { return stop() }
            a.posing = false
        }
        cast = a
        if a.time < Self.release {
            stone = hand?(a.time)
            turn = Rotation3(xyz: 0.22, -a.heading, 0.08)
            return
        }
        if before < Self.release && !letGo(a) { return stop() }
        fly(a.time - max(Self.release, before), p)
    }
}

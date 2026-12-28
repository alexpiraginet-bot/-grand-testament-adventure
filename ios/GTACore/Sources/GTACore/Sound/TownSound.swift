// Steps, water, things and the street: port of src/town-audio.ts. It only decides what is heard; SoundMixer plays it.
// Boats and animals join when they join the game.
import Foundation

/// One short sound, ready to play.
public struct SoundCue: Equatable, Sendable {
    public enum Source: Sendable { case tape, effects }
    public let source: Source
    public let kind: Foley
    /// First sample and length in its recording.
    public let offset, length: Int
    public let gain, rate: Double
    /// Nil plays the same in both ears.
    public let pan: Double?
    /// Seconds from now.
    public let after: Double
}

/// What the ears of the hero need to know in a frame. The movement owns the contacts: each is there for one frame only.
public struct TownMix {
    public struct Passer {
        public var id: Int
        public var pos: Vec2
        public var speed, stride: Double
        public var stall: Service?
        /// What he works with, and the strokes that have landed.
        public var tool: Tool?, strokes = 0
        public init(id: Int, pos: Vec2, speed: Double, stride: Double, stall: Service?) {
            self.id = id; self.pos = pos; self.speed = speed; self.stride = stride; self.stall = stall
        }
    }
    public struct Movement {
        /// He walks on the water.
        public var onLake = false
        public var wet = false, airborne = false, climbing = false, grabbed = false, stone = false, terrace = false, leap = false
        public var swim = 0.0, stroke = 0.0, depth = 0.0, land = 0.0, splash = 0.0
        /// Signed in the stereo field of the camera.
        public var bump = 0.0
        /// The hand on a rung of a ladder: right 1, left -1.
        public var rung = 0.0
        public init() {}
    }
    public var pos = Vec2(0, 0)
    public var yaw = 0.0, heading = 0.0, speed = 0.0, height = 0.0, walkTime = 0.0
    public var deck = false, inside = false, night = false, dialogue = false
    /// Where he is on the mat of the house.
    public var onMat = false
    public var people: [Passer] = []
    /// The nearest fire of wood that a scene has lit.
    public var fire: Vec2?
    /// The cast net: what it does, how many times it was thrown and the seconds since the last throw.
    public var net: (phase: Fishing.Phase, casts: Int, elapsed: Double)?
    public var movement = Movement()
    public init() {}

    var footing: Foley {
        if deck { return .deck }
        if movement.terrace { return .stone }
        if inside { return onMat ? .straw : .stone }
        return movement.wet || movement.onLake ? .wade : height < 0.2 ? .mud : height < 0.8 ? .shore : .dirt
    }
    func pan(_ q: Vec2) -> Double {
        let x = q.x - pos.x, z = q.z - pos.z
        return clamp((x * cos(yaw) + z * sin(yaw)) / max(1, hypot(x, z)), -0.91, 0.91)
    }
    /// A contact beside or ahead of the body, on the right axis of the camera.
    func bodyPan(_ side: Double, _ front: Double) -> Double {
        let a = heading - yaw
        return side * cos(a) + front * sin(a)
    }
}

/// A material in an answer to something he did.
struct DeedCue { let kind: Foley; let gain: Double; var after = 0.0; var rate = 1.0 }

private func goods(_ service: String) -> Foley {
    switch service {
    case "potter": return .clay
    case "well": return .pour
    case "fish": return .wood
    case "grains": return .grain
    case "seat": return .linen
    default: return .basket
    }
}

/// Only for something that worked. The coin follows the real change of the balance.
func deedCues(_ id: String, service: String = "", coins: Int = 0) -> [DeedCue] {
    let parts = id.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
    let code = parts.count > 1 ? parts[1] : ""
    var cues: [DeedCue] = []
    func add(_ kind: Foley, _ gain: Double, _ after: Double = 0, _ rate: Double = 1) { cues.append(DeedCue(kind: kind, gain: gain, after: after, rate: rate)) }
    switch parts[0] {
    case "journey", "station":
        let well = service == "well"
        add(goods(service), well ? 0.089 : 0.105, well ? 0.26 : 0)
        if well { add(.wood, 0.092) }
    case "door": add(.latch, 0.235)
    case "water": add(.clay, 0.073); add(.pour, 0.081, 0.09)
    case "shore": if code == "fill" { add(.pull, 0.041, 0, 1.26); add(.pour, 0.074, 0.124, 0.93) }
    case "basket":
        if code == "pick" { add(.handle, 0.091); add(.pour, 0.054, 0.082, 1.29) }
        if code == "give" { add(.basket, 0.073); add(.corks, 0.061, 0.143, 0.88) }
    case "grain": add(.grain, 0.138)
    case "mill": add(.grind, 0.112); add(.grind, 0.08, 0.74, 0.945)
    case "oven": add(.wood, 0.112); add(.ember, 0.074, 0.17)
    case "lamp": add(.ember, 0.064)
    case "mat": add(.straw, 0.088)
    case "gift": add(.linen, 0.084)
    // Feet, hands and a rope on the roof over him, and the dry mud that falls into the room.
    case "roof":
        if code == "knock" { add(.wood, 0.112, 0, 0.72); add(.dirt, 0.094, 0.31, 0.78) }
        else if code == "clod" { add(.dirt, 0.131, 0, 0.82); add(.stone, 0.052, 0.05, 1.3); add(.grain, 0.071, 0.12, 0.9) }
        else if code == "reeds" { add(.straw, 0.118, 0, 0.86); add(.straw, 0.081, 0.28, 1.12) }
        else if code == "rope" { add(.pull, 0.047, 0, 0.8) }
    // The sleeve and the cloth of who is touched, nothing more.
    case "care": add(.linen, 0.071, 0, 0.88); add(.linen, 0.045, 0.34, 1.12)
    // The same cloth, and when he sits down the ground under it.
    case "gesture":
        add(.linen, 0.062, 0, 0.92)
        if code == FreeGesture.sit.rawValue { add(.linen, 0.055, 0.5, 0.84); add(.settle, 0.075, 1.05, 0.9) }
    // A hoarse breath, iron on stone, and the gust that goes away over dry grass.
    case "tomb":
        if code == "breath" { add(.inhale, 0.15, 0, 0.63); add(.inhale, 0.085, 0.74, 0.5) }
        if code == "iron" { add(.coin, 0.05, 0, 0.55); add(.stone, 0.05, 0.03, 1.2); add(.coin, 0.036, 0.16, 0.47) }
        if code == "gust" { add(.brush, 0.13, 0, 0.62); add(.linen, 0.09, 0.3, 0.6); add(.brush, 0.08, 0.8, 0.55) }
    case "passage": add(.linen, 0.058, 0, 0.94); add(.dirt, 0.052, 0.2, 1.05)
    case "animal":
        if code == "0grain" || code == "0water" { add(.basket, 0.059) } else { add(.linen, 0.065, 0, code == "3release" ? 0.91 : 1.08) }
    case "stride": if code == "catch" { add(.dirt, 0.121, 0, 1.14); add(.settle, 0.102, 0.072, 0.94) }
    case "ride":
        if code == "knock" {
            let pier = service == "pier"
            add(.wood, pier ? 0.176 : 0.138, 0, pier ? 0.77 : 0.84)
            add(pier ? .settle : .wood, pier ? 0.091 : 0.062, 0.072, pier ? 0.8 : 1.16)
            add(.net, 0.051, 0.098, 0.91)
        } else if code == "splash" {
            add(.net, 0.064, 0, 1.32)
            add(.wood, 0.025, 0.09, 0.83)
        }
    case "work":
        if code.hasPrefix("take-") { add(.basket, 0.104) }
        else if code == "loose" || code == "toss" { add(.linen, 0.062, 0, 1.13) }
        else if code == "land" {
            if service == "jar" || service == "bowl" { add(.clay, 0.11, 0, service == "jar" ? 0.87 : 1.14) }
            else { add(service == "basket" ? .basket : .straw, 0.097) }
            add(.dirt, 0.089, 0, 0.86)
        } else if code == "crack" {
            add(.stone, 0.128, 0, 0.96)
            add(.clay, 0.158, 0, service == "jar" ? 0.91 : 1.14)
            add(.clay, 0.103, 0.067, 1.61)
            add(.clay, 0.047, 0.175, 1.37)
        } else if code.hasPrefix("sweep-") { add(.grain, 0.112, 0.02, 0.86) }
        else { add(code == "down" ? .dirt : .wood, 0.154, 0.29, 0.92) }
    default: break
    }
    if coins != 0 {
        add(.coin, 0.102, 0.15, coins > 0 ? 1.02 : 0.95)
        if abs(coins) >= 2 { add(.coin, 0.063, 0.245, 0.88) }
    }
    return cues
}

public final class TownSound {
    /// The takes of a material, in an order that turns slowly.
    private struct Cursor { var next = 0, pair = 1; var order: [Int] }

    private static let stride = 7.0 / 6, loop = 7.0 / 3
    /// Contacts of the feet in the walk of the hero, in seconds. In shallow water the splash comes before the weight.
    private static let contacts = [0.31, 0.91, 1.46, 2.055], wetContacts = (0..<4).map { 0.256 + Double($0) * TownSound.stride / 2 }

    /// What this frame started.
    public private(set) var cues: [SoundCue] = []
    private var seed: UInt32 = 3451891
    private var cursors: [Foley: Cursor] = [:]
    private var voices: [Double] = []
    private var clock = 0.0, time = 0.0, walk = 0.0
    private var standingOn: Foley?
    private var stroke: Double?
    private var contactAt = 0.0, splashAt = 0.0, riseAt = 0.0, bladeAt = -1.0, streetAt = 0.0, marketAt = 1.1, fireAt = 0.0
    private var residentStride: [Int: Int] = [:]
    private var strokes: [Int: Int] = [:]
    private var netPhase = Fishing.Phase.idle, casts = 0

    public init() {}

    /// Starts a frame. The time of the sounds advances with it.
    public func begin(_ dt: Double) {
        clock += dt
        cues.removeAll(keepingCapacity: true)
    }

    /// Silence, as when the game stops.
    public func stop() {
        voices.removeAll()
        residentStride.removeAll()
        standingOn = nil; stroke = nil
        contactAt = 0; splashAt = 0; riseAt = 0
    }

    private func random() -> Double {
        seed = 1664525 &* seed &+ 1013904223
        return Double(seed) / 4294967296
    }

    private func take(_ kind: Foley) -> (SoundCue.Source, Int, Int) {
        guard let takes = SoundTables.tape[kind] else {
            let e = SoundTables.effects[kind]!
            return (.effects, e[0], e[1])
        }
        var c = cursors[kind] ?? Cursor(order: Array(takes.indices))
        let t = takes[c.order[c.next]]
        c.next += 1
        if c.next == c.order.count {
            c.next = 0
            if c.order.count >= 3 {
                c.order.swapAt(c.pair, c.pair + 1)
                c.pair = (c.pair + 1) % (c.order.count - 1)
            }
        }
        cursors[kind] = c
        return (.tape, t[0], t[1])
    }

    /// What surrounds him cannot use the last four voices.
    @discardableResult
    private func play(_ kind: Foley, _ amp: Double, pan: Double? = nil, after: Double = 0, rate: Double = 1, ambient: Bool = false) -> Bool {
        guard amp > 0.0025 else { return false }
        voices.removeAll { $0 <= clock }
        if voices.count >= (ambient ? 4 : 8) { return false }
        let (source, offset, length) = take(kind)
        let speed = rate * (0.969 + 0.062 * random())
        let gain = clamp(amp * 1.48, 0, 0.3) * (0.91 + 0.09 * random())
        voices.append(clock + after + Double(length) / SoundTables.rate / speed)
        cues.append(SoundCue(source: source, kind: kind, offset: offset, length: length, gain: gain, rate: speed, pan: pan.map { clamp($0, -1, 1) }, after: after))
        return true
    }

    /// Steps, wings and chewing of the animals, already placed around him.
    func animals(_ list: [AnimalNoise]) { for n in list { play(n.kind, n.gain, pan: n.pan, after: n.after, rate: n.rate, ambient: n.isAmbient) } }

    /// Something he did, with the identifier that the web version gives it.
    public func deed(_ id: String, service: String = "", coins: Int = 0) {
        let oars = id == "ride:splash"
        if oars { bladeAt = time }
        for c in deedCues(id, service: service, coins: coins) {
            let after = oars && c.kind == .wood ? 0.055 + 0.064 * random() : c.after
            let rate = oars ? c.rate * (0.89 + 0.2 * random()) : c.rate
            play(c.kind, c.gain, after: after, rate: rate)
        }
    }

    /// One bounce of a stone on the water.
    public func skip(_ strength: Double, pan: Double = 0) {
        guard strength.isFinite, pan.isFinite, strength > 0 else { return }
        let energy = min(1, strength)
        play(.skip, 0.074 * energy.squareRoot(), pan: pan, rate: 1.28 - 0.42 * energy)
    }

    public func world(_ dt: Double, _ s: TownMix) {
        guard dt > 0, s.speed.isFinite, s.height.isFinite else { return }
        let dt = min(0.1, dt)
        time += dt
        hero(dt, s)
        fishing(s.net)
        street(s)
    }

    private func fishing(_ net: (phase: Fishing.Phase, casts: Int, elapsed: Double)?) {
        guard let net else { return }
        let previous = netPhase, thrown = casts != net.casts
        (netPhase, casts) = (net.phase, net.casts)
        if net.phase == previous && !thrown { return }
        switch net.phase {
        case .casting where net.elapsed < 0.22: play(.linen, 0.066, after: 0.22 - net.elapsed, rate: 0.88)
        case .waiting where previous == .casting: play(.net, 0.104)
        case .strike where previous == .waiting: play(.pour, 0.054, rate: 1.52)
        case .full where previous == .strike: play(.pour, 0.071, rate: 1.18)
        case .haul where previous == .strike || previous == .full:
            play(.linen, 0.062, rate: 0.79)
            play(.net, 0.083, after: 0.23, rate: 1.12)
        default: break
        }
    }

    // MARK: The hero

    private func hero(_ dt: Double, _ s: TownMix) {
        let phase = s.walkTime.truncatingRemainder(dividingBy: Self.loop)
        let delta = min((phase - walk + Self.loop).truncatingRemainder(dividingBy: Self.loop), dt * 2.55)
        walk = phase
        let surface = s.footing
        // The clock advances even off the ground, so no steps come in a burst after a jump.
        if traversal(dt, s, surface) || s.speed < 0.09 || time < contactAt { return }
        let depth = surface == .wade ? clamp(s.movement.depth, 0, 1) : 0
        for (i, point) in (depth > 0 ? Self.wetContacts : Self.contacts).enumerated() {
            let from = (phase - point + Self.loop + 1e-7).truncatingRemainder(dividingBy: Self.loop)
            if from >= delta { continue }
            let rate = clamp(0.93 + s.speed * 0.036, 0.93, 1.12) - depth * 0.16
            let level = clamp(0.071 + s.speed * 0.021, 0.073, 0.182) * (1 - 0.22 * depth)
            if play(surface, level * (s.dialogue ? 0.68 : 1), pan: s.bodyPan(i % 2 == 1 ? -0.135 : 0.135, 0.058), rate: rate) { contactAt = time + 0.076 }
        }
    }

    private func pulling(_ angle: Double) -> Bool {
        let turns = angle / (2 * .pi) + 1e-8, phase = turns - turns.rounded(.down)
        return phase >= 0.22 && phase < 0.75
    }

    /// True when the feet are not walking.
    private func traversal(_ dt: Double, _ s: TownMix, _ surface: Foley) -> Bool {
        let m = s.movement, takeoff = standingOn ?? surface
        let swimming = m.wet && m.swim > 0.025, level = s.dialogue ? 0.64 : 1
        if !m.wet || m.climbing || m.grabbed || time > riseAt + 0.55 { riseAt = 0 }
        if m.climbing || m.grabbed {
            stroke = nil
            standingOn = nil
            if m.rung != 0, time >= contactAt, play(.wood, 0.081 * level, pan: s.bodyPan(0.13 * m.rung, 0.044), rate: m.rung < 0 ? 0.90 : 1.02) {
                contactAt = time + 0.105
            }
            // The palms take the weight a little later, then the water leaves the sleeves.
            if m.grabbed, play(m.stone ? .stone : .wood, 0.066 * level, after: 0.125 - dt, rate: 0.91) {
                play(m.wet ? .pull : .linen, 0.052 * level, after: 0.24 - dt, rate: 1.06)
            }
            return true
        }
        let land = clamp(m.land, 0, 1), splash = clamp(m.splash, 0, 1)
        if !m.airborne && !swimming { standingOn = surface }
        let last = stroke
        stroke = swimming && m.swim > 0.45 && !m.airborne && s.speed > 0.14 && m.stroke.isFinite ? m.stroke : nil
        if splash > 0, time >= splashAt, !(riseAt != 0 && splash <= 0.25) {
            let plunge = splash > 0.42
            if plunge && m.wet && m.depth >= 0.96 && m.swim < 0.35 { riseAt = time + 0.69 }
            if play(plunge ? .plunge : .pull, (0.052 + 0.114 * splash) * level, rate: 1.14 - 0.25 * splash) {
                play(m.depth < 0.36 ? .wade : .pour, (0.027 + 0.061 * splash) * level, after: 0.048, rate: 1.26 - 0.23 * splash)
            }
            contactAt = time + 0.17
            splashAt = time + 0.23
        } else if m.leap {
            if play(takeoff, 0.101 * level, rate: 1.13) { play(.linen, 0.045 * level, after: 0.043, rate: 1.14) }
            contactAt = time + 0.1
        } else if land > 0, !swimming, !m.wet || time >= splashAt {
            let load = m.wet ? 0 : clamp((land - 0.44) / 0.48, 0, 1)
            if play(surface, (0.067 + 0.128 * land) * level, rate: 1.04 - 0.24 * land), land > 0.12 {
                play(.settle, (0.095 + 0.049 * load) * land * level, after: 0.008 + 0.036 * load, rate: 1.09 - 0.18 * land)
            }
            contactAt = time + 0.115 + 0.108 * load
        }
        // He breathes once when he comes up after a fall into deep water.
        if riseAt != 0, time >= riseAt, m.swim > 0.82, !m.airborne {
            riseAt = 0
            if !s.dialogue { play(.inhale, 0.046, ambient: true) }
        }
        if abs(m.bump) > 0 {
            let side = clamp(m.bump, -1, 1)
            if play(.brush, (0.036 + 0.062 * abs(side)) * level, pan: 0.68 * side) {
                play(.linen, 0.033 * level, pan: 0.39 * side, after: 0.099, rate: 0.86)
            }
        }
        if let last, let now = stroke, time >= contactAt, pulling(last) != pulling(now) {
            let tau = 2 * Double.pi
            let delta = ((now - last).truncatingRemainder(dividingBy: tau) + tau).truncatingRemainder(dividingBy: tau)
            if delta > 0 && delta <= dt * 20 + 0.001 {
                let pace = clamp(s.speed / 2.4, 0, 1), gain = level * clamp(m.swim, 0, 1)
                if pulling(now) {
                    if play(.pull, (0.039 + 0.062 * pace) * gain * 2.0.squareRoot(), pan: s.bodyPan(0, 0.23), rate: 0.91 + 0.22 * pace), riseAt == 0 {
                        play(.pour, (0.019 + 0.021 * pace) * gain, pan: s.bodyPan(0.16, 0.18), after: 0.052, rate: 1.34)
                    }
                } else {
                    play(.pull, (0.021 + 0.033 * pace) * gain, pan: s.bodyPan(-0.08, -0.2), rate: 0.72 + 0.12 * pace)
                }
            }
        }
        return m.airborne || swimming
    }

    // MARK: The street

    /// The mallet, the hoe and the sickle are heard as they land, each from its place.
    private func strike(_ p: TownMix.Passer, _ tool: Tool, _ d: Double, _ s: TownMix, _ level: Double) {
        let before = strokes.updateValue(p.strokes, forKey: p.id), sound = tool.sound, away = d.squareRoot()
        guard let before, p.strokes == before + 1, away < sound.range else { return }
        let near = 1 - away / sound.range, turn = Double((p.strokes &* 7 &+ p.id) % 5) - 2
        play(sound.kind, sound.gain * level * near * near, pan: s.pan(p.pos), rate: sound.rate * (1 + 0.035 * turn), ambient: true)
    }

    /// Wood that burns: a low hiss and, now and then, a crack. The night does not make it quieter.
    private func burn(_ s: TownMix) {
        guard let fire = s.fire, time >= fireAt else { return }
        let near = 1 - distance(fire, s.pos) / 14, level = near * near * (s.inside ? 0.2 : 1) * (s.dialogue ? 0.6 : 1)
        guard near > 0 else { return }
        play(.ember, 0.062 * level, pan: s.pan(fire), rate: 0.78 + 0.3 * random(), ambient: true)
        if random() < 0.42 { play(.wood, 0.034 * level, pan: s.pan(fire), after: 0.1 + 0.2 * random(), rate: 1.7 + 0.7 * random(), ambient: true) }
        fireAt = time + 0.45 + 1.1 * random()
    }

    private func street(_ s: TownMix) {
        burn(s)
        let level = (s.inside ? 0.17 : 1) * (s.night ? 0.46 : 1) * (s.dialogue ? 0.34 : 1)
        var foot: TownMix.Passer?, stand: TownMix.Passer?
        var range = 64.0, marketRange = 196.0, walkers = 0
        for p in s.people {
            let d = squared(s.pos, p.pos)
            if p.stall != nil && d < marketRange { stand = p; marketRange = d }
            if let tool = p.tool { strike(p, tool, d, s, level) }
            if p.speed <= 0.08 || d >= 64 { continue }
            // The sole lands at the end of every half stride. Only the nearest landing is heard.
            let index = Int(((p.stride + .pi * 0.5) / .pi).rounded(.down)), previous = residentStride[p.id]
            residentStride[p.id] = index
            walkers += 1
            if let previous, previous != index, d < range { foot = p; range = d }
        }
        if walkers == 0 || residentStride.count > 128 { residentStride.removeAll(keepingCapacity: true) }
        if strokes.count > 64 { strokes.removeAll(keepingCapacity: true) }
        if let foot, time >= streetAt {
            let near = 1 - range.squareRoot() / 8
            play(.dirt, 0.072 * level * near * near.squareRoot(), pan: s.pan(foot.pos), rate: 0.89 + 0.24 * random(), ambient: true)
            streetAt = time + 0.23
        }
        if let stand, time >= marketAt {
            let amp = 0.078 * level * pow(1 - marketRange.squareRoot() / 14, 1.45)
            let kind: Foley = random() < 0.63 ? goods(stand.stall!.rawValue) : random() < 0.53 ? .linen : .wood
            play(kind, amp, pan: s.pan(stand.pos), rate: 0.87 + 0.24 * random(), ambient: true)
            marketAt = time + 2.7 + random() * 3.25
        }
    }
}

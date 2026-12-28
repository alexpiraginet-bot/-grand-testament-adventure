// The hanging parts of a figure: skirt, free end of the mantle, sleeves and hair. Each is a chain of joints `cloth_…` or
// `hair_…` that the character workshop put below the old skeleton. They are the last layer: they read where the body is
// after all the others, and lag, swing and lie on his legs. The same frames give the same cloth on every machine.
// Models whose robe is a grid of joints get woven cloth for skirt and mantle instead (`ClothSheet`), and wide sleeves that hang
// from the arm (`SleeveCloth`); hair stays here.
import Foundation

public final class ClothChains {
    private struct Link {
        let joint: Joint, parent: Joint
        /// The joint of the body that carries the whole chain.
        let carrier: Joint
        /// Link above in the same chain, or -1, and the same place in the next chain of the skirt, or -1.
        let above: Int, beside: Int
        /// Turn of this joint, and the direction to its end, in the axes of the carrier.
        let rest: Rotation3, way: Triple
        let length: Double, gap: Double
        let feel: Feel
        /// Skirt and mantle: both ends against the bind pose of the hips, for the seat.
        let top: Triple, tip: Triple
    }
    /// The place of the skirt on which the end of a piece of the mantle lies: between two chains, that far down one link of each, and the step from there to the end.
    private struct Bed { var a = -1, b = -1, ta = 0.0, tb = 0.0, share = 1.0, step = Triple() }
    /// How a piece hangs. `stiffness` pulls it back to its shape, `drag` ties it to the air.
    /// `calm` slows it against the body instead of against the air: long hair swings late, but not for long, and he may run.
    private struct Feel { let stiffness, drag, weight: Double, touchesLegs: Bool, thickness: Double; var calm = 0.0 }
    /// A leg as the bind pose has it, in the axes of the hips. The heel is a step from the ankle, in the axes of the foot.
    private struct Leg { let hip, knee, ankle: Joint, side: Double, hip0, knee0, thigh, shin, heel: Triple }
    private struct Capsule { var a = Triple(), b = Triple(), ra = 0.0, rb = 0.0, turn = Rotation3() }
    /// Which side of a part of the leg a place of the cloth belongs to, in the axes of that part, and how near it was made to lie.
    /// A calf that kicks up lifts the cloth behind it, however fast it comes: nothing slips through to the other side.
    /// Only cloth that was made to lie along that part keeps to its side; the rest just goes round it.
    private struct Guard { var out = Triple(), room = 0.0, keepsSide = false }
    private var oldFacing = Rotation3()
    private struct State { var end = Triple(), before = Triple(), anchor = Triple(), oldAnchor = Triple(), goal = Triple(), oldGoal = Triple(), shift = Triple() }

    private static func feel(_ name: String) -> Feel? {
        if name.hasPrefix("cloth_tunic") { return Feel(stiffness: 26, drag: 1.5, weight: 1, touchesLegs: true, thickness: 0.028) }
        if name.hasPrefix("cloth_mantle") { return Feel(stiffness: 34, drag: 1.2, weight: 1, touchesLegs: true, thickness: 0.05) }
        if name.hasPrefix("cloth_sleeve") { return Feel(stiffness: 90, drag: 5, weight: 0.35, touchesLegs: false, thickness: 0) }
        if name.hasPrefix("hair_lock") { return Feel(stiffness: 120, drag: 0.55, weight: 0.3, touchesLegs: false, thickness: 0, calm: 14) }
        if name.hasPrefix("hair_") { return Feel(stiffness: 190, drag: 7, weight: 0.12, touchesLegs: false, thickness: 0) }
        return nil
    }

    static let step = 1.0 / 60
    /// Skirt and mantle as woven cloth, when the model has the joints for it.
    private let sheet: ClothSheet?
    private let sleeves: SleeveCloth?
    private let rig: Rig, links: [Link], legs: [Leg], hips: Joint?, middle: Double, half: Double
    /// How much the cloth lies on raised thighs instead of hanging from the belt, 0…1.
    private var lap = 0.0
    private var states: [State], capsules: [Capsule], oldCapsules: [Capsule]
    /// For each link and each part of the legs: its end, its middle, and both halfway to the next chain. `outs` are the same in the world, now and at the last step.
    private let guards: [Guard]
    private var outs: [Triple], oldOuts: [Triple]
    private let beds: [Bed]
    /// Hair to the shoulders lies on neck, back and shoulders: for each of these rounds, how near the end and the middle of a link were made to it.
    private struct Round { let from, to: Joint, radius: Double }
    private let rounds: [Round], rooms: [Double]
    private var roundsNow: [(a: Triple, b: Triple)] = []
    private var rest = 0.0, isFresh = true
    /// The way of the hips, as the cloth feels it.
    private var carriage = Carriage(), oldHips = Triple(), yaw = 0.0

    /// `bind` is a rig of the same model that no clip has touched. Nil when the model has no such joints.
    public init?(_ rig: Rig, bind: Rig) {
        guard rig.joints.count == bind.joints.count else { return nil }
        bind.root.refresh()
        let woven = ClothSheet(rig, bind: bind), wide = SleeveCloth(rig, bind: bind)
        let own = rig.joints.indices.filter {
            let name = rig.joints[$0].name
            return Self.feel(name) != nil && !(woven != nil && (name.hasPrefix("cloth_tunic") || name.hasPrefix("cloth_mantle"))) && !(wide != nil && name.hasPrefix("cloth_sleeve"))
        }
        guard !own.isEmpty || woven != nil || wide != nil else { return nil }
        let level = bind["Hips"]?.world.turn.inverse ?? Rotation3(), floor = bind["Hips"]?.world.position ?? Triple()
        var made: [Link] = [], shown: [(Triple, Triple)] = [], place: [ObjectIdentifier: Int] = [:]
        func number(_ name: String) -> Int? {
            let p = name.split(separator: "_")
            return p.count == 4 && p[1] == "tunic" ? Int(p[2]) : nil
        }
        let chains = 1 + (own.compactMap { number(rig.joints[$0].name) }.max() ?? -1)
        // Parents come before their children, whatever the order in the file.
        func depth(_ j: Joint) -> Int { j.parent.map { 1 + depth($0) } ?? 0 }
        let order = own.sorted { (depth(rig.joints[$0]), $0) < (depth(rig.joints[$1]), $1) }
        for i in order { place[ObjectIdentifier(rig.joints[i])] = place.count }
        for i in order {
            let joint = rig.joints[i], shape = bind.joints[i]
            guard let parent = joint.parent, let feel = Self.feel(joint.name) else { return nil }
            let above = place[ObjectIdentifier(parent)] ?? -1
            var carrier = joint, still = shape
            while let up = carrier.parent, let up2 = still.parent, Self.feel(carrier.name) != nil { (carrier, still) = (up, up2) }
            // To the next joint below; the last one is as long as the one above it and hangs straight down.
            let here = shape.world.position, back = still.world.turn.inverse, down = bind.root.world.turn.turning(-.up)
            var to = shape.children.first.map { $0.world.position - here } ?? down * (above >= 0 ? made[above].length : joint.name.hasPrefix("hair") ? 0.09 : 0.14)
            if to.length < 0.01 { to = down * 0.1 }
            var beside = -1, gap = 0.0
            if let c = number(joint.name), chains > 2 {
                let next = joint.name.replacingOccurrences(of: String(format: "tunic_%02d", c), with: String(format: "tunic_%02d", (c + 1) % chains))
                if let k = rig.joints.firstIndex(where: { $0.name == next }) {
                    beside = place[ObjectIdentifier(rig.joints[k])] ?? -1
                    gap = bind.joints[k].world.position.distance(to: here)
                }
            }
            shown.append((here, here + to))
            made.append(Link(joint: joint, parent: parent, carrier: carrier, above: above, beside: beside, rest: (back * shape.world.turn).normalized,
                             way: back.turning(to.unit), length: to.length, gap: gap, feel: feel,
                             top: level.turning(here - floor), tip: level.turning(here + to - floor)))
        }
        // The ends of the mantle lie on the skirt and go where it goes.
        beds = made.indices.map { i in
            guard made[i].joint.name.hasPrefix("cloth_mantle") else { return Bed() }
            let end = shown[i].1
            var near: [(link: Int, down: Double, far: Double)] = []
            for c in 0..<max(0, chains) {
                let own = made.indices.filter { number(made[$0].joint.name) == c }
                // The link of this chain at the height of the end, or its last one.
                guard let k = own.first(where: { shown[$0].1.y <= end.y }) ?? own.last else { continue }
                let (top, tip) = shown[k], t = clamp((end.y - top.y) / min(-1e-6, tip.y - top.y))
                near.append((k, t, top.mixed(with: tip, t).distance(to: end)))
            }
            near.sort { ($0.far, $0.link) < ($1.far, $1.link) }
            guard near.count > 1 else { return Bed() }
            let (a, b) = (near[0], near[1]), share = b.far / max(1e-6, a.far + b.far)
            let under = shown[b.link].0.mixed(with: shown[b.link].1, b.down).mixed(with: shown[a.link].0.mixed(with: shown[a.link].1, a.down), share)
            return Bed(a: a.link, b: b.link, ta: a.down, tb: b.down, share: share, step: level.turning(end - under))
        }
        self.rig = rig
        let long = made.contains { $0.joint.name.hasPrefix("hair_lock") }
        let trunk = [("Neck", "Head", 0.062), ("Spine2", "Neck", 0.105), ("LeftArm", "RightArm", 0.080)]
        var around: [Round] = [], still0: [(a: Triple, b: Triple)] = []
        if long {
            for (f, t, r) in trunk {
                guard let from = rig[f], let to = rig[t], let f0 = bind[f], let t0 = bind[t] else { continue }
                around.append(Round(from: from, to: to, radius: r))
                still0.append((f0.world.position, t0.world.position))
            }
        }
        rounds = around
        rooms = made.indices.flatMap { i -> [Double] in
            zip(around, still0).flatMap { round, c -> [Double] in
                [shown[i].1, shown[i].0.mixed(with: shown[i].1, 0.5)].map { p in
                    let d = c.b - c.a, t = clamp((p - c.a).dot(d) / max(1e-9, d.dot(d)))
                    return min(round.radius, (p - (c.a + d * t)).length - 0.004)
                }
            }
        }
        sheet = woven
        sleeves = wide
        links = made
        let base = bind["Hips"], unturn = base?.world.turn.inverse ?? Rotation3(), origin = base?.world.position ?? Triple()
        hips = rig["Hips"]
        let skirt = made.filter { $0.joint.name.hasPrefix("cloth_tunic") }.map(\.top.x)
        let center = ((skirt.min() ?? 0) + (skirt.max() ?? 0)) / 2
        middle = center
        half = max(0.05, ((skirt.max() ?? 0) - (skirt.min() ?? 0)) / 2)
        legs = ["Left", "Right"].compactMap { side in
            guard let hip = rig[side + "UpLeg"], let knee = rig[side + "Leg"], let ankle = rig[side + "Foot"],
                  let h = bind[side + "UpLeg"], let k = bind[side + "Leg"], let a = bind[side + "Foot"] else { return nil }
            let heel = bind[side + "ToeBase"].map { (a.world.position - $0.world.position).across(.up).unit * 0.045 - Triple.up * 0.050 } ?? Triple()
            let h0 = unturn.turning(h.world.position - origin), k0 = unturn.turning(k.world.position - origin), a0 = unturn.turning(a.world.position - origin)
            return Leg(hip: hip, knee: knee, ankle: ankle, side: h0.x < center ? -1 : 1, hip0: h0, knee0: k0, thigh: (k0 - h0).unit, shin: (a0 - k0).unit,
                       heel: a.world.turn.inverse.turning(heel))
        }
        states = Array(repeating: State(), count: made.count)
        capsules = Array(repeating: Capsule(), count: legs.count * 3)
        // The same parts of the legs in the bind pose, against the cloth as it was made.
        var still: [Capsule] = []
        for side in ["Left", "Right"] {
            guard let h = bind[side + "UpLeg"]?.world, let k = bind[side + "Leg"]?.world, let a = bind[side + "Foot"]?.world, still.count < legs.count * 3 else { continue }
            still.append(Capsule(a: h.position, b: k.position, turn: h.turn))
            still.append(Capsule(a: k.position, b: a.position, turn: k.turn))
            still.append(Capsule(a: a.position, b: a.position + a.turn.turning(legs[still.count / 3].heel), turn: a.turn))
        }
        var sides: [Guard] = []
        for i in made.indices {
            let own = shown[i], next = made[i].beside >= 0 ? shown[made[i].beside] : own
            let middle = own.0.mixed(with: own.1, 0.5), other = next.0.mixed(with: next.1, 0.5)
            for c in still {
                for p in [own.1, middle, own.1.mixed(with: next.1, 0.5), middle.mixed(with: other, 0.5)] {
                    let d = c.b - c.a, long = d.dot(d), q = p - (c.a + d * (long > 1e-9 ? clamp((p - c.a).dot(d) / long) : 0))
                    let flat = long > 1e-9 ? q - d * (q.dot(d) / long) : q
                    sides.append(Guard(out: c.turn.inverse.turning(flat.length > 1e-4 ? flat.unit : q.unit), room: q.length,
                                       keepsSide: long > 1e-9 && abs((p - c.a).dot(d) / long - 0.5) * long.squareRoot() < long.squareRoot() / 2 + 0.07))
                }
            }
        }
        guards = sides
        outs = Array(repeating: Triple(), count: sides.count)
        oldOuts = outs
        oldCapsules = capsules
    }

    /// Forget what moved before: after a jump to another place.
    public func reset() { isFresh = true; sheet?.reset() }
    /// How far he has sat down on the ground, 0...1.
    var seated = 0.0 { didSet { sheet?.seated = seated } }
    /// The ground there: its height at a place, and how much it rises for a metre to x and to z.
    var ground: (at: Triple, x: Double, z: Double) = (Triple(), 0, 0) { didSet { sheet?.ground = ground } }

    /// After every other layer has posed the body. `wind` in the world, metres a second. The caller refreshes the rig.
    public func update(_ dt: Double, wind: Point3 = Point3(x: 0, y: 0, z: 0)) {
        rig.root.refresh()
        for i in capsules.indices {
            let leg = legs[i / 3], ankle = leg.ankle.world.position
            switch i % 3 {
            case 0: capsules[i] = Capsule(a: leg.hip.world.position, b: leg.knee.world.position, ra: 0.088, rb: 0.064, turn: leg.hip.world.turn)
            case 1: capsules[i] = Capsule(a: leg.knee.world.position, b: ankle, ra: 0.064, rb: 0.050, turn: leg.knee.world.turn)
            // The heel of the foot that leaves the ground is what a long robe touches first.
            default: capsules[i] = Capsule(a: ankle, b: ankle + leg.ankle.world.turn.turning(leg.heel), ra: 0.050, rb: 0.038, turn: leg.ankle.world.turn)
            }
        }
        for i in guards.indices { outs[i] = capsules[i / 4 % capsules.count].turn.turning(guards[i].out) }
        roundsNow = rounds.map { ($0.from.world.position, $0.to.world.position) }
        measureLap()
        // Nobody turns so far within a frame: he was put there, and the robe with him.
        let facing = links.first?.carrier.world.turn ?? oldFacing
        let turned = abs(facing.x * oldFacing.x + facing.y * oldFacing.y + facing.z * oldFacing.z + facing.w * oldFacing.w) < 0.82
        oldFacing = facing
        var jumped = isFresh || turned
        for i in links.indices {
            let l = links[i], turn = l.carrier.world.turn
            states[i].goal = turn.turning(l.way)
            if lap > 0, l.feel.touchesLegs { states[i].goal = states[i].goal.mixed(with: (laid(l.tip) - laid(l.top)).unit, lap).unit }
            // Only the first link hangs from the body; the others from the end of the one above.
            states[i].anchor = l.above < 0 ? l.joint.world.position : Triple()
            if l.above < 0, states[i].anchor.distance(to: states[i].oldAnchor) > 0.9 { jumped = true }
        }
        if sleeves?.look() == true { jumped = true }
        if jumped { settle() }
        rest = min(rest + max(0, dt), 6 * Self.step)
        let count = Int(rest / Self.step + 1e-9), place = hips?.world.position ?? Triple(), ahead = hips.map { Carriage.yaw($0.world.turn) } ?? 0
        if jumped { (carriage, oldHips, yaw) = (Carriage(), place, ahead) }
        if count > 0 {
            // Without hips to follow nothing is limited.
            let time = Double(count) * Self.step, way = (place - oldHips) * (1 / time), swing = Carriage.between(yaw, ahead), spin = Carriage.unfelt(swing / time)
            for s in 1...count {
                carry(carriage.step(way, Self.step), spin * Self.step, around: oldHips.mixed(with: place, Double(s - 1) / Double(count)))
                advance(Double(s - 1) / Double(count), Double(s) / Double(count), Triple(wind))
            }
            (oldHips, yaw) = (place, ahead)
            rest -= Double(count) * Self.step
            for i in links.indices { (states[i].oldAnchor, states[i].oldGoal) = (states[i].anchor, states[i].goal) }
            for i in capsules.indices { oldCapsules[i] = capsules[i] }
            for i in outs.indices { oldOuts[i] = outs[i] }
            sleeves?.keep()
        }
        // A frame shorter than a step still goes with the body: the cloth is shown there, and the next step finds the whole way.
        for i in links.indices { states[i].shift = links[i].above < 0 ? states[i].anchor - states[i].oldAnchor : states[links[i].above].shift }
        isFresh = false
        write()
        sheet?.update(dt, wind: Triple(wind))
        sleeves?.write()
    }

    private func measureLap() {
        // A seat has both thighs raised. A stride has one, and there the cloth only leaves the way.
        lap = 0
        guard let turn = hips?.world.turn, !legs.isEmpty else { return }
        lap = 1
        for leg in legs {
            let cosine = turn.turning(leg.thigh).dot((leg.knee.world.position - leg.hip.world.position).unit)
            lap = min(lap, smoothstep(acos(min(1, max(-1, cosine))) * 180 / .pi, 42, 72))
        }
    }

    /// A place of the skirt when he sits: along the thighs, and down from the knees.
    private func laid(_ p: Triple) -> Triple {
        guard let turn = hips?.world.turn else { return p }
        var out = Triple()
        for leg in legs {
            let h = leg.hip.world.position, k = leg.knee.world.position, a = leg.ankle.world.position
            let upper = Rotation3(from: turn.turning(leg.thigh), to: (k - h).unit) * turn, lower = Rotation3(from: turn.turning(leg.shin), to: (a - k).unit) * turn
            let share = smoothstep((p.x - middle) / half * leg.side, -0.55, 0.55), below = smoothstep(leg.knee0.y - p.y, -0.07, 0.07)
            out += (h + upper.turning(p - leg.hip0)).mixed(with: k + lower.turning(p - leg.knee0), below) * share
        }
        return out
    }

    private func start(_ i: Int) -> Triple { links[i].above < 0 ? states[i].anchor : states[links[i].above].end }

    /// At rest in the present pose.
    private func settle() {
        for i in links.indices {
            states[i].oldAnchor = states[i].anchor
            states[i].oldGoal = states[i].goal
            states[i].end = start(i) + states[i].goal * links[i].length
            states[i].before = states[i].end
        }
        for i in capsules.indices { oldCapsules[i] = capsules[i] }
            for i in outs.indices { oldOuts[i] = outs[i] }
        sleeves?.settle()
        for _ in 0..<24 { advance(1, 1, Triple()) }
        for i in links.indices { states[i].before = states[i].end }
    }

    /// What he did more suddenly than the cloth may feel, it does with him.
    private func carry(_ push: Triple, _ angle: Double, around c: Triple) {
        if push.x == 0 && push.z == 0 && angle == 0 { return }
        let h = Self.step, turn = Rotation3(yaw: angle), g = carriage.way
        for i in links.indices {
            let v = (states[i].end - states[i].before) * (1 / h) + push
            states[i].end = c + turn.turning(states[i].end - c)
            states[i].before = states[i].end - (g + turn.turning(v - g)) * h
        }
        sleeves?.carry(push, turn, around: c, g, h)
    }

    private func advance(_ from: Double, _ to: Double, _ wind: Triple) {
        let h = Self.step, late = carriage.felt - carriage.way
        sleeves?.advance(from, to, wind, late, h)
        for i in links.indices {
            let l = links[i], f = l.feel
            let a = l.above < 0 ? states[i].oldAnchor.mixed(with: states[i].anchor, to) : states[l.above].end
            let goal = states[i].oldGoal.mixed(with: states[i].goal, to).unit
            let p = states[i].end, v = (p - states[i].before) / h
            var pull = (a + goal * l.length - p) * (f.stiffness + (f.touchesLegs ? 220 * lap : 0))
            pull += (wind - v - late) * f.drag
            if f.calm > 0 {
                // Against the place where it would hang now and hung a step ago: the way of the head, not of the world.
                let b = l.above < 0 ? states[i].oldAnchor.mixed(with: states[i].anchor, from) : states[l.above].before
                let old = states[i].oldGoal.mixed(with: states[i].goal, from).unit
                pull += ((a + goal * l.length - b - old * l.length) / h - v) * f.calm
            }
            pull.y -= 9.81 * f.weight
            var step = v * h + pull * (h * h)
            // Cloth does not outrun the body: at most 9 m/s.
            let far = step.length, most = 9 * h
            if far > most { step = step * (most / far) }
            states[i].before = p
            states[i].end = p + step
        }
        for _ in 0..<4 {
            for i in links.indices {
                let l = links[i]
                let a = l.above < 0 ? states[i].oldAnchor.mixed(with: states[i].anchor, to) : states[l.above].end
                if l.beside >= 0 {
                    // Neighbours of the skirt share their pull, so that it stays one piece.
                    let d = states[l.beside].end - states[i].end, long = d.length, limit = l.gap * 1.28
                    if long > limit {
                        let move = d * ((long - limit) / long * 0.4)
                        states[i].end += move
                        states[l.beside].end -= move
                    }
                }
                if l.feel.touchesLegs {
                    for k in capsules.indices {
                        let c = capsules[k], o = oldCapsules[k], ca = o.a.mixed(with: c.a, to), cb = o.b.mixed(with: c.b, to)
                        let ra = c.ra + l.feel.thickness, rb = c.rb + l.feel.thickness
                        let g = (i * capsules.count + k) * 4
                        // Its end, then its middle, which has to move the end twice as far.
                        states[i].end += push(states[i].end, ca, cb, ra, rb, g, to)
                        states[i].end += push(a.mixed(with: states[i].end, 0.5), ca, cb, ra, rb, g + 1, to) * 2
                        guard l.beside >= 0 else { continue }
                        // The cloth between two chains is as thick as they are: a knee does not come through there either.
                        let n = links[l.beside], b = n.above < 0 ? states[l.beside].oldAnchor.mixed(with: states[l.beside].anchor, to) : states[n.above].end
                        let low = push(states[i].end.mixed(with: states[l.beside].end, 0.5), ca, cb, ra, rb, g + 2, to)
                        let high = push(a.mixed(with: states[i].end, 0.5).mixed(with: b.mixed(with: states[l.beside].end, 0.5), 0.5), ca, cb, ra, rb, g + 3, to) * 2
                        states[i].end += low + high
                        states[l.beside].end += low + high
                    }
                }
                if l.feel.calm > 0 {
                    for k in roundsNow.indices {
                        let c = roundsNow[k], d = c.b - c.a, g = (i * roundsNow.count + k) * 2
                        for half in 0..<2 {
                            let p = half == 0 ? states[i].end : a.mixed(with: states[i].end, 0.5)
                            let q = p - (c.a + d * clamp((p - c.a).dot(d) / max(1e-9, d.dot(d)))), far = q.length, room = rooms[g + half]
                            if far < room, far > 1e-6 { states[i].end += q * ((room - far) / far * (half == 0 ? 1 : 2)) }
                        }
                    }
                }
                if beds[i].a >= 0 { states[i].end = states[i].end.mixed(with: place(beds[i], to), 0.6) }
                let d = states[i].end - a, long = d.length
                states[i].end = a + (long > 1e-6 ? d * (l.length / long) : states[i].goal * l.length)
            }
        }
    }

    /// Where the skirt now holds the end of a piece of the mantle.
    private func place(_ bed: Bed, _ to: Double) -> Triple {
        func on(_ k: Int, _ t: Double) -> (Triple, Rotation3) {
            let l = links[k], turn = l.carrier.world.turn, top = l.above < 0 ? states[k].oldAnchor.mixed(with: states[k].anchor, to) : states[l.above].end
            return (top.mixed(with: states[k].end, t), Rotation3(from: turn.turning(l.way), to: (states[k].end - top).unit) * turn)
        }
        let (a, turnA) = on(bed.a, bed.ta), (b, turnB) = on(bed.b, bed.tb)
        return (b + turnB.turning(bed.step)).mixed(with: a + turnA.turning(bed.step), bed.share)
    }

    /// What a point needs to lie on its own side of a capsule: straight out, from however deep, at most six centimetres at once.
    private func push(_ p: Triple, _ a: Triple, _ b: Triple, _ ra: Double, _ rb: Double, _ g: Int, _ to: Double) -> Triple {
        let d = b - a, t = clamp((p - a).dot(d) / max(1e-9, d.dot(d))), q = p - (a + d * t), r = min(ra + (rb - ra) * t, guards[g].room)
        let long = q.dot(q)
        if long > 0.36 { return Triple() }
        guard guards[g].keepsSide else {
            let far = long.squareRoot()
            return far < r && far > 1e-6 ? q * ((r - far) / far) : Triple()
        }
        let out = oldOuts[g].mixed(with: outs[g], to), up = q.dot(out), aside = long - up * up, high = r * r - aside
        guard high > 0 else { return Triple() }
        let need = high.squareRoot() - up
        return need > 0 ? out * min(need, 0.06) : Triple()
    }

    /// Directions become turns.
    private func write() {
        for i in links.indices {
            let l = links[i], turn = l.carrier.world.turn, a = l.above < 0 ? states[i].oldAnchor : states[l.above].end
            let world = Rotation3(from: turn.turning(l.way), to: (states[i].end - a).unit) * turn * l.rest
            l.joint.turn = (l.parent.world.turn.inverse * world).normalized
            l.joint.refreshAlone()
        }
    }

    /// Ends of all links in the world, for tests and pictures.
    var ends: [Triple] { states.map { $0.end + $0.shift } + (sheet?.places ?? []) }
    var names: [String] { links.map(\.joint.name) + (sheet?.names ?? []) }
}


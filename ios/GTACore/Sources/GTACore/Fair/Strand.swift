// The gear of the fishermen on the beach of the reference film: boats drawn up on the sand, heaps of net, a net over a gunwale,
// sacks, ropes, baskets and rocks at the water. Denser where he arrives and where he calls the four.
import Foundation

extension Furnisher {
    /// The beach of the call: around the places of Simon and of Zebedee, and along the way between them.
    mutating func beach(_ stages: [CallingStage], arrival: Vec2, way: [Segment]) {
        guard stages.count == 2 else { return }
        simao(stages[0])
        zebedeu(stages[1])
        let line = terrain.meta.shoreline.map { Vec2($0[0], $0[1]) }.filter { $0.x < arrival.x + 60 && $0.x > -440 && $0.z > 300 }
        shore(line, near: way, within: 34)
        moles(line, near: way, within: 40, every: 70)
    }

    // MARK: Pieces

    private enum Boat { case plain, spare, skiff, masted }

    /// Aground: it leans on one side of its keel. `yaw` as in `BoatPose`: the bow points to +x.
    @discardableResult
    private mutating func boat(_ kind: Boat, _ p: Vec2, yaw: Double, lean: Double, scale: Double = 0.9, tone: UInt32 = 0xffffff, drape: Double = 0) -> Bool {
        let half = Fleet.length / 2 * scale, beam = Fleet.beam / 2 * scale, area = Footprint(x: p.x, z: p.z, hx: half * 0.96, hz: beam, rot: yaw)
        guard plot.isFree(area, 0.25) else { return false }
        let c = cos(yaw), s = sin(yaw)
        func at(_ x: Double, _ z: Double) -> Vec2 { Vec2(p.x + x * c + z * s, p.z - x * s + z * c) }
        let bow = terrain.heightAt(at(half * 0.6, 0)), stern = terrain.heightAt(at(-half * 0.6, 0)), pitch = atan2(bow - stern, half * 1.2)
        let turn = Rotation3(yaw: yaw) * .aroundZ(pitch) * .aroundX(lean)
        // Down until the lowest plank is a little in the sand.
        var y = -Double.infinity
        for i in -8...8 {
            for side in [-1.0, 0, 1] {
                for level in side == 0 ? [0.0] : [0.12, 0.3] {
                    let h = Fleet.hull(Double(i) / 9, level, side == 0 ? 1 : side), q = turn.turning(Point3(x: h.x * scale, y: h.y * scale, z: side == 0 ? 0 : h.z * scale))
                    y = max(y, terrain.heightAt(p.x + q.x, p.z + q.z) - q.y)
                }
            }
        }
        y -= 0.05
        let base = Point3(p, y: y)
        dressing.beach(kind == .skiff ? .skiff : .working, at: base, turn, scale: scale, tone: tone)
        if kind == .masted {
            dressing.lay("Barco / 8 mastro", at: base, turn, scale: scale, far: 46)
            dressing.lay("Barco / longe 0 mastro", at: base, turn, scale: scale, near: 46, far: 300)
        }
        shade(p, yaw, half * 1.9, beam * 2.5)
        if drape != 0 {
            // The heads of the ropes lie over the gunwale, the rest falls to the sand.
            let rim = Fleet.hull(0.12, 1, drape), q = turn.turning(Point3(x: rim.x * scale, y: rim.y * scale, z: rim.z * scale)), foot = Vec2(p.x + q.x, p.z + q.z)
            let height = y + q.y - terrain.heightAt(foot), facing = Rotation3(yaw: yaw + (drape > 0 ? 0 : .pi))
            dressing.lay("Feira / rede no barco", at: Point3(foot, y: terrain.heightAt(foot)), facing, scale: max(0.6, min(1.2, height / 1.03)), far: 44)
        }
        plot.take(Footprint(x: p.x, z: p.z, hx: half + 0.3, hz: beam + 0.3, rot: yaw))
        dressing.stop(Obstacle(x: p.x, z: p.z, hx: half * 0.92, hz: beam * 0.84, rot: yaw, bottom: y - 0.5, top: y + 0.86 * scale))
        dressing.screen(Obstacle(x: p.x, z: p.z, hx: half * 0.92, hz: beam * 0.84, rot: yaw, bottom: y - 0.5, top: y + 0.8 * scale))
        boats.append(p)
        return true
    }

    /// A small boat drawn up where a scene needs one, its bow up the beach.
    mutating func ashore(_ p: Vec2, yaw: Double) { boat(.skiff, p, yaw: yaw, lean: 0.07) }

    private mutating func small(_ shape: String, _ p: Vec2, _ yaw: Double, scale: Double = 1, tone: UInt32 = 0xffffff, lift: Double = 0, far: Double = 48, radius: Double = 0, top: Double = 0.4) -> Bool {
        if radius > 0 {
            guard plot.isFree(Footprint(x: p.x, z: p.z, hx: radius, hz: radius, rot: yaw), 0.05) else { return false }
            plot.take(Footprint(x: p.x, z: p.z, hx: radius, hz: radius, rot: yaw))
            let y = terrain.heightAt(p)
            dressing.stop(Obstacle(x: p.x, z: p.z, hx: radius * 0.8, hz: radius * 0.8, rot: yaw, bottom: y - 0.3, top: y + top))
            shade(p, yaw, radius * 2.5, radius * 2.2)
        }
        dressing.lay(shape, at: Point3(p, y: terrain.heightAt(p) + lift), plot.slope(p, 0.4) * Rotation3(yaw: yaw), scale: scale, tone: tone, far: far)
        return true
    }

    /// A basket of fish, in the first of these places where nothing else lies.
    private mutating func catchOfTheDay(_ kind: Int, _ places: [Vec2], _ yaw: Double) {
        for p in places where small("Feira / cesto", p, yaw, scale: 1.2, radius: 0.3) {
            _ = small("Mesa de pescados · \(kind)", p, yaw, scale: 0.84, lift: 0.22)
            return
        }
    }

    private mutating func nets(_ p: Vec2, _ yaw: Double, _ scale: Double = 1, barked: Bool = false) {
        let area = Footprint(x: p.x, z: p.z, hx: 0.95 * scale, hz: 0.6 * scale, rot: yaw)
        guard plot.isFree(area, 0.1) else { return }
        plot.take(area)
        let turn = plot.slope(p, 0.7) * Rotation3(yaw: yaw), at = Point3(p, y: terrain.heightAt(p) - 0.01), tone: UInt32 = barked ? 0xd9b48c : 0xffffff
        dressing.layBoth("Feira / monte de rede", at: at, turn, size: Float3(Float(scale), Float(scale), Float(scale)), tone: tone, change: 34, far: 150)
        dressing.lay("Feira / malha do monte", at: at, turn, scale: scale, tone: tone, far: 34)
        dressing.lay("Feira / boias do monte", at: at, turn, scale: scale, far: 34)
        shade(p, yaw, 2.5 * scale, 1.7 * scale)
        dressing.stop(Obstacle(x: p.x, z: p.z, hx: 0.72 * scale, hz: 0.42 * scale, rot: yaw, bottom: at.y - 0.3, top: at.y + 0.36 * scale))
    }

    private mutating func sacks(_ p: Vec2, _ yaw: Double) {
        let c = cos(yaw), s = sin(yaw)
        func at(_ x: Double, _ z: Double) -> Vec2 { Vec2(p.x + x * c + z * s, p.z - x * s + z * c) }
        if random.next() < 0.5, small("Feira / pilha de sacos", p, yaw, far: 60, radius: 0.72, top: 0.66) { return }
        guard small("Feira / saco", at(-0.32, 0.05), yaw + 0.3, radius: 0.42) else { return }
        _ = small("Feira / saco 2", at(0.46, -0.12), yaw - 0.5, scale: 0.92, tone: 0xe8d8bb, radius: 0.36)
    }

    private mutating func rock(_ p: Vec2, _ scale: Double, _ yaw: Double) {
        let y = terrain.heightAt(p), turn = Rotation3(yaw: yaw) * .aroundX((random.next() - 0.5) * 0.36) * .aroundZ((random.next() - 0.5) * 0.36)
        guard plot.isFree(Footprint(x: p.x, z: p.z, hx: 0.7 * scale, hz: 0.7 * scale, rot: yaw), 0.3) else { return }
        dressing.layBoth("Feira / rocha \(1 + Int(random.next() * 3.99))", at: Point3(p, y: y), turn, size: Float3(Float(scale * (0.9 + 0.5 * random.next())), Float(scale * 0.86), Float(scale)), tone: 0xe9dac4, change: 60, far: 420)
        if y > -1.1 { dressing.stop(Obstacle(x: p.x, z: p.z, hx: 0.62 * scale, hz: 0.6 * scale, rot: yaw, bottom: y - 1, top: y + 0.7 * scale)) }
    }

    /// Flat rock that comes out of the ground.
    mutating func outcrop(_ p: Vec2, _ yaw: Double, _ scale: Double = 1) {
        let f = Footprint(x: p.x, z: p.z, hx: 2.6 * scale, hz: 1.4 * scale, rot: yaw)
        guard plot.isFree(f, 0.3) else { return }
        plot.take(f)
        let size = Float(scale), y = terrain.heightAt(p)
        dressing.layBoth("Feira / afloramento \(1 + Int(random.next() * 1.99))", at: Point3(p, y: y), plot.slope(p, 1.8 * scale) * Rotation3(yaw: yaw), size: Float3(size, size, size), tone: 0xe9dac4, change: 70, far: 420)
        dressing.stop(Obstacle(x: p.x, z: p.z, hx: 2.2 * scale, hz: 1 * scale, rot: yaw, bottom: y - 1, top: y + 0.75 * scale))
    }

    /// A ridge of rocks that runs into the lake.
    private mutating func ridge(_ stage: CallingStage, from: (o: Double, a: Double), to: (o: Double, a: Double), count: Int, scale: Double) {
        for i in 0..<count {
            let k = (Double(i) + random.next()) / Double(count), size = scale * (0.55 + 0.9 * random.next()) * (1 - 0.35 * k)
            rock(stage.place(mix(from.o, to.o, k) + (random.next() - 0.5) * 2.6, mix(from.a, to.a, k) + (random.next() - 0.5) * 2.6), size, random.next() * 6.28)
        }
    }

    /// A mole of the first century: unworked boulders of basalt piled up from the bed of the lake, three across, low over the water.
    /// Bent sideways by `bend` at its head. False where something else lies or the lake is not fit for it.
    private mutating func mole(_ stage: CallingStage, length: Double, bend: Double) -> Bool {
        let steps = Int(length / 0.72)
        // Its own numbers, so that the rest of the beach stays where it was.
        var dice = SeededRandom(UInt32(truncatingIfNeeded: Int(stage.at.x * 7) &* 73 &+ Int(stage.at.z * 7)))
        func middle(_ o: Double) -> Vec2 { stage.place(o, bend * (o / length) * (o / length)) }
        // All of it or nothing: half a mole would look like a wreck.
        for i in 0...steps {
            let p = middle(Double(i) * 0.72 - 0.6), bed = terrain.heightAt(p)
            guard bed > -2.6, bed < 0.5, plot.isFree(Footprint(x: p.x, z: p.z, hx: 1.3, hz: 1.3, rot: 0), 0.2) else { return false }
        }
        func boulder(_ p: Vec2, _ y: Double, _ size: Double) {
            let turn = Rotation3(yaw: dice.next() * 6.28) * .aroundX((dice.next() - 0.5) * 0.3) * .aroundZ((dice.next() - 0.5) * 0.3)
            let wide = Float(size * (0.92 + 0.3 * dice.next())), high = Float(size * 0.78), deep = Float(size * (0.92 + 0.3 * dice.next()))
            let shape = "Feira / rocha \(1 + Int(dice.next() * 3.99))", tone: UInt32 = [0x9da0a3, 0x86898d, 0xaba79f][Int(dice.next() * 2.99)]
            dressing.layBoth(shape, at: Point3(p, y: y), turn, size: Float3(wide, high, deep), tone: tone, change: 40, far: 420)
        }
        for i in 0...steps {
            let o = Double(i) * 0.72 - 0.6, end = Double(i) / Double(steps)
            for row in [-1.0, 0, 1] {
                let side = row * (0.74 - 0.12 * end) + (dice.next() - 0.5) * 0.22, q = middle(o + (dice.next() - 0.5) * 0.26)
                let p = Vec2(q.x + stage.along.x * side, q.z + stage.along.z * side), bed = terrain.heightAt(p), size = 0.56 + 0.2 * dice.next()
                // The tops make a path; the ones at the sides lie a little lower.
                let top = 0.44 - 0.2 * abs(row) + 0.1 * dice.next(), y = max(bed - 0.1, top - 0.62 * size)
                boulder(p, y, size)
                // What carries them where the lake is deeper than one stone.
                if y - bed > 0.2 { boulder(Vec2(p.x + stage.along.x * row * 0.42, p.z + stage.along.z * row * 0.42), bed - 0.05, 0.8 + 0.3 * dice.next()) }
            }
            guard i % 2 == 0 else { continue }
            let p = middle(o + 0.36), bed = terrain.heightAt(p), turn = atan2(-stage.out.z, stage.out.x)
            let body = Obstacle(x: p.x, z: p.z, hx: 0.78, hz: 1.02, rot: turn, bottom: bed - 1, top: max(bed, 0) + 0.46)
            dressing.stop(body)
            plot.take(Footprint(x: p.x, z: p.z, hx: 0.9, hz: 1.3, rot: turn))
        }
        return true
    }

    /// The moles of a shore, one for every so many metres where a way passes near. Asked for last: they take what the boats leave.
    mutating func moles(_ line: [Vec2], near way: [Segment], within reach: Double, every gap: Double) {
        var since = gap, k = 0
        for (a, b) in zip(line, line.dropFirst()) {
            let length = distance(a, b)
            guard length > 0.5, length < 40 else { continue }
            let tangent = Vec2((b.x - a.x) / length, (b.z - a.z) / length)
            for step in 0..<max(1, Int(length / 2)) {
                since += min(2, length)
                guard since > gap else { continue }
                let t = (Double(step) + 0.5) * 2, at = Vec2(a.x + tangent.x * min(t, length), a.z + tangent.z * min(t, length))
                guard way.contains(where: { pathDistance($0, at) < reach }) else { continue }
                let stage = CallingStage(terrain, at: at, tangent: tangent), long = 19 + Double(k * 7 % 8)
                // Out there a boat has to float: the lake is shallow here for twenty metres.
                guard terrain.heightAt(stage.place(long)) < -0.42 else { continue }
                if mole(stage, length: long, bend: Double(k * 5 % 7) * 1.4 - 4) { since = 0; k += 1 }
            }
        }
    }

    // MARK: Places

    /// The boat's `yaw` for a bow towards `o` out and `a` along.
    private func heading(_ s: CallingStage, _ o: Double, _ a: Double) -> Double { atan2(-(s.out.z * o + s.along.z * a), s.out.x * o + s.along.x * a) }

    /// Where the net is cast.
    private mutating func simao(_ s: CallingStage) {
        boat(.plain, s.place(1.5, 6.4), yaw: heading(s, 1, -0.55), lean: 0.13, scale: 0.92)
        boat(.masted, s.place(3.1, 11.2), yaw: heading(s, 1, -0.2), lean: -0.1, scale: 0.95)
        boat(.skiff, s.place(-3.1, 4.6), yaw: heading(s, -0.5, 1), lean: 0.17, scale: 0.72, tone: 0xd9d2c4)
        boat(.spare, s.place(-1.6, -7.2), yaw: heading(s, 1, 0.5), lean: -0.16, scale: 0.9, tone: 0xf0dcc4, drape: 1)
        nets(s.place(-1.5, -2.9), 0.7, 1.12)
        nets(s.place(-4.2, -4.4), 2.1, 0.96, barked: true)
        sacks(s.place(-1.7, 2.7), 0.6)
        _ = small("Rolos de corda", s.place(-0.6, 3.9), 0.4, scale: 1.7, lift: 0.03)
        catchOfTheDay(2, [s.place(-2.6, 2.0), s.place(-3.4, 1.2), s.place(-2.2, -0.9)], 0)
        _ = small("Rolos de corda", s.place(-3.3, -1.7), 2.4, scale: 1.9, lift: 0.03)
        outcrop(s.place(-6.5, 12.5), 0.5)
        outcrop(s.place(2.5, 19), 1.9, 1.2)
        ridge(s, from: (2, 21), to: (17, 27), count: 22, scale: 1.5)
        ridge(s, from: (3, -19), to: (11, -24), count: 12, scale: 1.2)
    }

    /// Where the boat of Zebedee lies.
    private mutating func zebedeu(_ s: CallingStage) {
        boat(.spare, s.place(0.4, 9.4), yaw: heading(s, 1, -0.4), lean: 0.14, scale: 0.92)
        boat(.plain, s.place(-0.2, -9.6), yaw: heading(s, 1, 0.3), lean: -0.14, scale: 0.9, tone: 0xe9dcc8, drape: -1)
        boat(.masted, s.place(1.6, 14.6), yaw: heading(s, 1, 0.15), lean: 0.09, scale: 0.94)
        nets(s.place(-2.7, -4.0), 0.3, 1.05)
        nets(s.place(-3.4, 4.7), 1.2, 1.1, barked: true)
        sacks(s.place(-3.9, 2.4), 2.2)
        _ = small("Rolos de corda", s.place(-2.0, -1.9), 1.4, scale: 1.8, lift: 0.03)
        catchOfTheDay(1, [s.place(-3.6, -1.9), s.place(-3.9, -0.7), s.place(-2.4, 1.3)], 1)
        outcrop(s.place(1.5, 19.5), 0.9, 1.1)
        ridge(s, from: (1, 22), to: (15, 30), count: 20, scale: 1.5)
        ridge(s, from: (1, -20), to: (9, -27), count: 12, scale: 1.3)
    }

    /// Boats and their gear along a shore, where a way passes within so many metres.
    mutating func shore(_ line: [Vec2], near way: [Segment], within reach: Double) {
        var since = 6.0, k = Int(random.next() * 6)
        for (a, b) in zip(line, line.dropFirst()) {
            let length = distance(a, b)
            guard length > 0.5, length < 40 else { continue }
            let stage = CallingStage(terrain, at: Vec2((a.x + b.x) / 2, (a.z + b.z) / 2), tangent: Vec2((b.x - a.x) / length, (b.z - a.z) / length))
            // Only where the sand is flat enough to draw a boat up.
            let rise = terrain.heightAt(stage.place(-5)) - terrain.heightAt(stage.place(0))
            since += length
            guard since > 13, rise > 0.05, rise < 1.6 else { continue }
            guard way.contains(where: { pathDistance($0, stage.at) < reach }) else { continue }
            k += 1
            let kind: Boat = [.plain, .masted, .spare, .skiff, .plain, .spare][k % 6], tone: UInt32 = [0xffffff, 0xe6d6c0, 0xf3e2cc, 0xd8cdbc][k % 4]
            var isDown = false
            for out in [-1.4, -2.4, 0.1, -3.6] where !isDown {
                let yaw = heading(stage, k % 3 == 0 ? -1 : 1, (random.next() - 0.5) * 1.5), lean = (k % 2 == 0 ? 1.0 : -1) * (0.09 + 0.08 * random.next())
                isDown = boat(kind, stage.place(out, (random.next() - 0.5) * 3), yaw: yaw, lean: lean, scale: kind == .skiff ? 0.72 : 0.84 + 0.12 * random.next(), tone: tone, drape: k % 3 == 1 ? 1 : 0)
            }
            since = isDown ? 0 : 7
            let side = random.next() < 0.5 ? -1.0 : 1
            nets(stage.place(-3.2 - random.next() * 1.6, side * (4.4 + random.next() * 1.4)), random.next() * 3, 0.9 + 0.3 * random.next(), barked: k % 2 == 0)
            if k % 2 == 0 { sacks(stage.place(-4.4 - random.next(), -side * (3.2 + random.next() * 2)), random.next() * 6) }
            if k % 3 == 0 { ridge(stage, from: (1.5, side * 7), to: (9, side * 9), count: 7, scale: 1.1) }
            if k % 4 == 1 { outcrop(stage.place(-7 - random.next() * 4, side * 5), random.next() * 6, 0.8 + 0.5 * random.next()) }
        }
    }
}

func pathDistance(_ s: Segment, _ p: Vec2) -> Double {
    let dx = s.bx - s.ax, dz = s.bz - s.az, l = dx * dx + dz * dz, k = l > 0 ? max(0, min(1, ((p.x - s.ax) * dx + (p.z - s.az) * dz) / l)) : 0
    return hypot(p.x - s.ax - k * dx, p.z - s.az - k * dz)
}

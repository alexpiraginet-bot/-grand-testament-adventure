// The place of Marcos 5:1-20 on the eastern shore: tombs hewn into knolls of rock at the foot of the steep bank, heaps of stones over
// older graves, thorns, and a boat of that shore drawn up on the gravel. They stand there for everybody, also before and after mc-sepulcros.
//
// Uncertain: the manuscripts call the land that of the Gerasenes, the Gadarenes or the Gergesenes. The Bíblia Livre has Gadarenos. The game
// follows the old tradition of Kursi, where a bank falls steeply to this lake and where a church remembered the event from the fifth century on.
// Tombs hewn into rock are known from the hills of this shore; these three, their form and their number are a choice of the game.
import Foundation

enum EasternTombs {
    /// The middle of each knoll, and where its mouth looks: 0 is north, clockwise.
    static let all: [(at: Vec2, mouth: Double)] = [(Vec2(6500.6, 7229.4), 276), (Vec2(6501.2, 7240.2), 268), (Vec2(6500.4, 7251.6), 258)]
    /// Before the mouth of one of them, this far from its rock.
    static func before(_ i: Int, _ far: Double = 1.1) -> Vec2 {
        let t = all[i], a = t.mouth * .pi / 180, d = 2.1 + far
        return Vec2(t.at.x + sin(a) * d, t.at.z - cos(a) * d)
    }
    /// A boat of this shore, its stern still in the water, and where people stand beside it.
    static let boat = Vec2(6397.4, 7239), beside = Vec2(6401.6, 7236.2)
    /// Heaps of stones over the graves of people whom nobody remembers.
    static let heaps = [Vec2(6452.5, 7226.4), Vec2(6470.8, 7252.6), Vec2(6484.2, 7222.6), Vec2(6446.2, 7249.8), Vec2(6489.6, 7259)]
    /// The rock beside the way with the iron, the flat stone with the jar, the bush with the rag.
    static let iron = Vec2(6446.4, 7236.2), jar = Vec2(6462.6, 7228.6), bush = Vec2(6474.8, 7246.4)
}

extension Monument {
    /// Rock on both sides of the mouth, and the dark behind it, into which nobody goes.
    static func tombSolids(_ rise: Double, _ solid: (Double, Double, Double, Double, Double) -> Obstacle) -> [Obstacle] {
        let top = 2.7 + rise
        return [solid(-1.72, 0, 1.24, 2.0, top), solid(1.72, 0, 1.24, 2.0, top), solid(0, -0.3, 0.5, 1.75, top), solid(1.5, 2.28, 0.5, 0.2, 1.3 + rise)]
    }
}

extension Mason {
    /// A knoll of rock with a face cut flat, a low mouth in it, the chamber behind, and the slab that once closed it.
    mutating func tomb(_ rise: Double) {
        let rock = Finish(.earth, over: .dressed, Triple(1.06, 0.98, 0.88)), cut = Finish(.dressed, Triple(1.5, 1.38, 1.18)), dark = Finish(.dressed, Triple(0.55, 0.5, 0.44))
        let top = 2.75 + rise, front = 2.0, inner = 1.62, end = -1.3, w = 0.8, h = 2.0 + rise, mw = 0.47, mh = 1.44 + rise, sill = 0.1 + rise, foot = -0.7
        func low(_ p: Triple) -> Double { 0.5 + 0.5 * clamp(p.y / 1.8) }
        // Less light with every step into the chamber.
        func inside(_ p: Triple) -> Double { mix(0.5, 0.05, clamp((inner - p.z) / 1.5)) }
        /// A piece that looks out of the rock, to the left, to the right, up or down.
        func piece(_ a: Triple, _ u: Triple, _ v: Triple, _ f: Finish, uneven: Double, _ light: (Triple) -> Double, cover: Double = 0) {
            let isUp = v.y != 0, isAcross = u.x != 0
            sheet(a, u, v, f, uneven: uneven, cell: 0.36, uv: { isUp ? (isAcross ? $0.x : -$0.z, $0.y) : ($0.x, -$0.z) }, light: light, cover: { _ in cover })
        }
        // The knoll: its cut face around the frame, its sides, its back and what lies on it.
        for (x0, x1) in [(-2.95, -w), (w, 2.95)] { piece(Triple(x0, foot, front), Triple(x1 - x0, 0, 0), Triple(0, top - foot, 0), rock, uneven: 3.2, low, cover: 0.35) }
        piece(Triple(-w, h, front), Triple(2 * w, 0, 0), Triple(0, top - h, 0), rock, uneven: 3.2, low, cover: 0.35)
        piece(Triple(2.95, foot, front), Triple(0, 0, -4), Triple(0, top - foot, 0), rock, uneven: 3.2, low, cover: 0.2)
        piece(Triple(-2.95, foot, -front), Triple(0, 0, 4), Triple(0, top - foot, 0), rock, uneven: 3.2, low, cover: 0.2)
        piece(Triple(2.95, foot, -front), Triple(-5.9, 0, 0), Triple(0, top - foot, 0), rock, uneven: 3.2, low)
        piece(Triple(-2.95, top, front), Triple(5.9, 0, 0), Triple(0, 0, -4), rock, uneven: 3.2, { _ in 1 })
        // The frame, a hand deep, with straight edges.
        let edge: (Triple) -> Double = { low($0) * 0.86 }
        piece(Triple(-w, foot, front), Triple(0, 0, inner - front), Triple(0, h - foot, 0), cut, uneven: 0.7, edge)
        piece(Triple(w, foot, inner), Triple(0, 0, front - inner), Triple(0, h - foot, 0), cut, uneven: 0.7, edge)
        piece(Triple(-w, h, inner), Triple(2 * w, 0, 0), Triple(0, 0, front - inner), cut, uneven: 0.7, { _ in 0.42 })
        for (x0, x1) in [(-w, -mw), (mw, w)] { piece(Triple(x0, foot, inner), Triple(x1 - x0, 0, 0), Triple(0, h - foot, 0), cut, uneven: 0.7, edge) }
        piece(Triple(-mw, mh, inner), Triple(2 * mw, 0, 0), Triple(0, h - mh, 0), cut, uneven: 0.7, edge)
        // The mouth and the chamber.
        piece(Triple(-mw, foot, inner), Triple(0, 0, end - inner), Triple(0, mh - foot, 0), dark, uneven: 0.7, inside)
        piece(Triple(mw, foot, end), Triple(0, 0, inner - end), Triple(0, mh - foot, 0), dark, uneven: 0.7, inside)
        piece(Triple(-mw, mh, end), Triple(2 * mw, 0, 0), Triple(0, 0, inner - end), dark, uneven: 0.7, { inside($0) * 0.7 })
        piece(Triple(-mw, sill, inner), Triple(2 * mw, 0, 0), Triple(0, 0, end - inner), dark, uneven: 0.7, inside)
        piece(Triple(-mw, foot, end), Triple(2 * mw, 0, 0), Triple(0, mh - foot, 0), dark, uneven: 0, { _ in 0.03 })
        stone(Block(x: 0, z: inner + 0.12, w: 1.5, d: 0.3, bottom: foot, top: sill), cut, sky: (0.5, 0.7), askew: 0.02, round: 0.03)
        // The slab stands aside, a corner of it broken off long ago.
        stone(Block(x: 1.42, z: front + 0.26, w: 1.02, d: 0.24, bottom: foot, top: 1.32 + rise * 0.5), cut, sky: (0.5, 0.95), askew: 0.12, round: 0.06)
        stone(Block(x: 2.2, z: front + 0.34, w: 0.42, d: 0.26, bottom: foot, top: 0.5 + rise * 0.5), cut, sky: (0.5, 0.8), askew: 0.3, round: 0.06)
    }
}

extension Furnisher {
    mutating func tombsOfTheEast() {
        // Without the lands around the lake there is no eastern shore.
        guard terrain.heightAt(EasternTombs.all[1].at) > 2, terrain.heightAt(EasternTombs.boat) < 0.6 else { return }
        var dice = SeededRandom(51_020)
        func rock(_ p: Vec2, _ size: Float3, tone: UInt32, lift: Double = 0, tilt: Double = 0.3, far: Double) {
            let turn = plot.slope(p, 0.5) * Rotation3(yaw: dice.next() * 6.28) * .aroundX((dice.next() - 0.5) * tilt)
            dressing.layBoth("Feira / rocha \(1 + Int(dice.next() * 3.99))", at: Point3(p, y: terrain.heightAt(p) + lift), turn, size: size, tone: tone, change: 40, far: far)
        }
        let tones: [UInt32] = [0xf2e6d4, 0xe4d8c6, 0xfff4e2]

        for t in EasternTombs.all {
            // The front of a monument looks to +z.
            let yaw = .pi - t.mouth * .pi / 180, f = Footprint(x: t.at.x, z: t.at.z, hx: 3.0, hz: 2.1, rot: yaw), g = plot.ground(f)
            let m = Monument(kind: .tomb, frame: Building(x: t.at.x, z: t.at.z, y: g.min, w: 6, d: 4.2, foundation: min(1.5, g.max - g.min), rot: yaw))
            dressing.raise(m)
            for o in m.solids { dressing.stop(o) }
            plot.take(f)
            // Rocks that fell against the knoll, and more of them on it: no corner of it stays straight.
            for (u, v, s, lift) in [(-3.0, 1.7, 0.95, 0.1), (-3.3, 0.2, 1.25, 0.3), (-3.0, -1.6, 1.2, 0.8), (3.1, 1.3, 1.05, 0.1), (3.3, -0.3, 1.3, 0.4), (2.9, -1.7, 1.15, 0.9), (-2.2, 2.35, 0.5, 0.0), (2.75, 2.2, 0.55, 0.0),
                                    (-2.0, 1.2, 0.95, 2.45), (-0.4, 0.6, 1.1, 2.6), (1.5, 1.1, 0.9, 2.5), (2.2, -0.7, 1.15, 2.4), (-1.6, -0.9, 1.25, 2.5), (0.6, -1.3, 1.2, 2.6)] {
                let p = buildingPoint(m.frame, u, v), k = Float(s * (0.9 + 0.25 * dice.next()))
                dressing.layBoth("Feira / rocha \(1 + Int(dice.next() * 3.99))", at: Point3(p, y: (lift > 2 ? g.min : terrain.heightAt(p)) + lift * (lift > 2 ? 1 : 0.4) - 0.15), Rotation3(yaw: dice.next() * 6.28) * .aroundX((dice.next() - 0.5) * 0.5),
                                 size: Float3(k * 1.25, k * 0.8, k), tone: tones[Int(dice.next() * 2.99)], change: 40, far: 420)
                if lift < 2, s > 0.8 { dressing.stop(Obstacle(x: p.x, z: p.z, hx: 0.75 * s, hz: 0.6 * s, rot: yaw, bottom: g.min - 1, top: g.min + 1.1)) }
            }
            for i in 0..<14 {
                let p = buildingPoint(m.frame, (dice.next() * 2 - 1) * 3.6, 2.5 + 2.6 * dice.next()), s = Float(0.07 + 0.15 * dice.next() * dice.next())
                rock(p, Float3(s * 1.2, s, s), tone: tones[i % 3], far: 50)
            }
        }
        // Heaps of stones over older graves: one long stone upright at the head.
        for h in EasternTombs.heaps {
            for i in 0..<16 {
                let a = dice.next() * 6.28, r = 1.25 * dice.next().squareRoot(), s = Float(0.2 + 0.2 * dice.next())
                rock(Vec2(h.x + cos(a) * r, h.z + sin(a) * r * 0.8), Float3(s * 1.2, s, s), tone: tones[i % 3], lift: 0.42 * (1 - r / 1.3), far: 170)
            }
            rock(Vec2(h.x + 0.7, h.z), Float3(0.26, 0.86, 0.34), tone: 0xf2e6d4, lift: 0.3, tilt: 0.15, far: 260)
            shade(h, 0, 3.4, 3)
            plot.take(Footprint(x: h.x, z: h.z, hx: 1.3, hz: 1.1, rot: 0))
            dressing.stop(Obstacle(x: h.x, z: h.z, hx: 1, hz: 0.8, rot: 0, bottom: terrain.heightAt(h) - 0.5, top: terrain.heightAt(h) + 0.6))
        }
        // The rock with the iron, a flat stone, and thorns between everything.
        let iron = EasternTombs.iron, flat = EasternTombs.jar
        rock(Vec2(iron.x + 0.5, iron.z), Float3(0.95, 0.62, 0.8), tone: 0xe4d8c6, lift: -0.1, tilt: 0, far: 300)
        dressing.stop(Obstacle(x: iron.x + 0.5, z: iron.z, hx: 0.75, hz: 0.6, rot: 0, bottom: terrain.heightAt(iron) - 0.5, top: terrain.heightAt(iron) + 0.5))
        dressing.layBoth("Feira / afloramento 1", at: Point3(flat, y: terrain.heightAt(flat) - 0.02), plot.slope(flat, 0.8) * Rotation3(yaw: 0.4), size: Float3(0.3, 0.26, 0.46), tone: 0xfff4e2, change: 40, far: 200)
        for i in 0..<60 {
            let isAtBush = i < 3, p = isAtBush ? Vec2(EasternTombs.bush.x + 0.5 * Double(i), EasternTombs.bush.z + 0.35 * sin(Double(i) * 2)) : Vec2(6428 + 68 * dice.next(), 7208 + 62 * dice.next())
            // The way from the shore to the middle tomb stays open.
            guard isAtBush || (abs(p.z - 7239.6) > 4.4 && terrain.heightAt(p) < 4.2) else { continue }
            let s = Float(isAtBush ? 0.62 : 0.3 + 0.4 * dice.next())
            shade(p, 0, Double(s) * 1.9, Double(s) * 1.8)
            dressing.lay(i % 3 == 0 ? "bush-detail" : "bush-lane", at: Point3(p, y: terrain.heightAt(p) + Double(s) * 0.3), Rotation3(yaw: dice.next() * 6.28), size: Float3(s, s, s), tone: [0xffffff, 0xfff2c4, 0xffe6a8][i % 3], far: 170)
        }
        for i in 0..<150 {
            let p = Vec2(6426 + 72 * dice.next(), 7212 + 56 * dice.next()), s = Float(0.5 + 0.9 * dice.next())
            guard terrain.heightAt(p) < 4 else { continue }
            dressing.lay("grass-lane", at: Point3(p, y: terrain.heightAt(p) + 0.03), Rotation3(yaw: dice.next() * 6.28), size: Float3(s, s, s), tone: i % 3 == 0 ? 0xffc860 : 0xffe08c, far: 70)
        }
        for i in 0..<70 {
            let p = Vec2(6410 + 84 * dice.next(), 7216 + 48 * dice.next()), s = Float(0.06 + 0.26 * dice.next() * dice.next() * dice.next())
            rock(p, Float3(s * 1.2, s, s), tone: tones[i % 3], far: s > 0.16 ? 120 : 46)
        }
        // Its bow points up the beach.
        ashore(EasternTombs.boat, yaw: 0.12)
    }
}

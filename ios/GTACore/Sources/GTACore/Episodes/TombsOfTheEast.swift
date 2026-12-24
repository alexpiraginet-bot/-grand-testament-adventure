// The place of Marcos 5:1-20 on the eastern shore: tombs hewn into knolls of rock at the foot of the steep bank, heaps of stones over
// older graves, thorns, and a boat of that shore drawn up on the gravel. They stand there for everybody, also before and after mc-sepulcros.
//
// Uncertain: the manuscripts call the land that of the Gerasenes, the Gadarenes or the Gergesenes. The Bíblia Livre has Gadarenos. The game
// follows the old tradition of Kursi, where a bank falls steeply to this lake and where a church remembered the event from the fifth century on.
// Tombs hewn into rock are known from the hills of this shore; these three, their form and their number are a choice of the game.
import Foundation

enum EasternTombs {
    /// The middle of each front with its chamber, where the bank begins to rise, and where its mouth looks: 0 is north, clockwise.
    static let all: [(at: Vec2, mouth: Double)] = [(Vec2(6504.5, 7227.2), 274), (Vec2(6504.4, 7239.8), 269), (Vec2(6504.5, 7252.4), 263)]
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
        return [solid(-1.72, -0.6, 1.24, 2.6, top), solid(1.72, -0.6, 1.24, 2.6, top), solid(0, -0.9, 0.5, 2.35, top), solid(1.5, 2.28, 0.5, 0.2, 1.3 + rise)]
    }
}

extension Mason {
    /// The foot of a bank cut to a flat face, a low mouth in it, the chamber behind, and the slab that once closed it. The bank covers its back.
    mutating func tomb(_ rise: Double) {
        let rock = Finish(.plaster, over: .dressed, Triple(0.74, 0.69, 0.61)), cut = Finish(.plaster, over: .dressed, Triple(0.92, 0.87, 0.78)), dark = Finish(.plaster, Triple(0.4, 0.36, 0.31))
        let top = 2.75 + rise, front = 2.0, back = -3.2, inner = 1.62, end = 0.3, w = 0.8, h = 2.0 + rise, mw = 0.47, mh = 1.44 + rise, sill = 0.16 + rise, foot = -0.7
        func low(_ p: Triple) -> Double { 0.5 + 0.5 * clamp(p.y / 1.8) }
        // Less light with every step into the chamber.
        func inside(_ p: Triple) -> Double { mix(0.42, 0.03, clamp((inner - p.z) / 0.9)) }
        /// A piece that looks out of the rock, to the left, to the right, up or down.
        func piece(_ a: Triple, _ u: Triple, _ v: Triple, _ f: Finish, uneven: Double, _ light: (Triple) -> Double, cover: Double = 0) {
            let isUp = v.y != 0, isAcross = u.x != 0
            sheet(a, u, v, f, uneven: uneven, cell: 0.36, uv: { isUp ? (isAcross ? $0.x : -$0.z, $0.y) : ($0.x, -$0.z) }, light: light, cover: { cover * (1 - 0.6 * clamp($0.y / 2)) })
        }
        // The cut face around the frame, its sides, and what lies on it.
        for (x0, x1) in [(-2.95, -w), (w, 2.95)] { piece(Triple(x0, foot, front), Triple(x1 - x0, 0, 0), Triple(0, top - foot, 0), rock, uneven: 3.6, low, cover: 0.6) }
        piece(Triple(-w, h, front), Triple(2 * w, 0, 0), Triple(0, top - h, 0), rock, uneven: 3.6, low, cover: 0.6)
        piece(Triple(2.95, foot, front), Triple(0, 0, back - front), Triple(0, top - foot, 0), rock, uneven: 3.6, low, cover: 0.6)
        piece(Triple(-2.95, foot, back), Triple(0, 0, front - back), Triple(0, top - foot, 0), rock, uneven: 3.6, low, cover: 0.6)
        piece(Triple(2.95, foot, back), Triple(-5.9, 0, 0), Triple(0, top - foot, 0), rock, uneven: 3.6, low)
        piece(Triple(-2.95, top, front), Triple(5.9, 0, 0), Triple(0, 0, back - front), rock, uneven: 3.6, { _ in 1 })
        // The beds of the stone: ledges that the weather left standing out of the face, none as long as the other.
        for (x0, x1, y0, y1, out) in [(-2.7, -1.0, 2.2, 2.62, 0.17), (-2.85, -1.55, 1.42, 1.9, 0.11), (-2.4, -1.15, 0.5, 0.95, 0.09), (-2.9, -1.7, -0.3, 0.42, 0.2), (0.95, 2.8, 2.28, 2.66, 0.13), (1.7, 2.9, 1.5, 2.1, 0.18), (-0.7, 0.85, 2.3, 2.7, 0.1), (2.2, 2.9, 0.3, 1.2, 0.12)] {
            stone(Block(x: (x0 + x1) / 2, z: front - 0.15 + out / 2, w: x1 - x0, d: 0.3 + out, bottom: y0 + rise, top: y1 + rise), rock, sky: (0.55 + 0.12 * y0, 1), askew: 0.05, round: 0.07, cover: 0.3)
        }
        // The frame, a hand deep, with straight edges.
        let edge: (Triple) -> Double = { low($0) * 0.86 }
        piece(Triple(-w, foot, front), Triple(0, 0, inner - front), Triple(0, h - foot, 0), cut, uneven: 0.7, edge)
        piece(Triple(w, foot, inner), Triple(0, 0, front - inner), Triple(0, h - foot, 0), cut, uneven: 0.7, edge)
        piece(Triple(-w, h, inner), Triple(2 * w, 0, 0), Triple(0, 0, front - inner), cut, uneven: 0.7, { _ in 0.42 })
        for (x0, x1) in [(-w, -mw), (mw, w)] { piece(Triple(x0, foot, inner), Triple(x1 - x0, 0, 0), Triple(0, h - foot, 0), cut, uneven: 0.7, edge, cover: 0.2) }
        piece(Triple(-mw, mh, inner), Triple(2 * mw, 0, 0), Triple(0, h - mh, 0), cut, uneven: 0.7, edge, cover: 0.2)
        // The mouth and the chamber.
        piece(Triple(-mw, foot, inner), Triple(0, 0, end - inner), Triple(0, mh - foot, 0), dark, uneven: 0.7, inside)
        piece(Triple(mw, foot, end), Triple(0, 0, inner - end), Triple(0, mh - foot, 0), dark, uneven: 0.7, inside)
        piece(Triple(-mw, mh, end), Triple(2 * mw, 0, 0), Triple(0, 0, inner - end), dark, uneven: 0.7, { inside($0) * 0.7 })
        piece(Triple(-mw, sill, inner), Triple(2 * mw, 0, 0), Triple(0, 0, end - inner), dark, uneven: 0.7, inside)
        piece(Triple(-mw, foot, end), Triple(2 * mw, 0, 0), Triple(0, mh - foot, 0), Finish(.plaster, Triple(0.1, 0.09, 0.08)), uneven: 0, { _ in 0.02 })
        stone(Block(x: 0, z: inner + 0.12, w: 1.5, d: 0.3, bottom: foot, top: sill), cut, sky: (0.5, 0.7), askew: 0.02, round: 0.03)
        // The slab stands aside, a corner of it broken off long ago.
        stone(Block(x: 1.42, z: front + 0.3, w: 1.02, d: 0.24, bottom: foot, top: 1.32 + rise * 0.5), cut, sky: (0.5, 0.95), askew: 0.12, round: 0.06, cover: 0.25)
        stone(Block(x: 2.2, z: front + 0.38, w: 0.42, d: 0.26, bottom: foot, top: 0.5 + rise * 0.5), cut, sky: (0.5, 0.8), askew: 0.3, round: 0.06, cover: 0.25)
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
            // The front of a monument looks to +z. It stands on the ground before its mouth, and the bank rises over its back.
            let yaw = .pi - t.mouth * .pi / 180, mouth = buildingPoint(Frame(x: t.at.x, z: t.at.z, rot: yaw), 0, 2.2), y = terrain.heightAt(mouth)
            let m = Monument(kind: .tomb, frame: Building(x: t.at.x, z: t.at.z, y: y, w: 6, d: 4.2, foundation: 0, rot: yaw))
            dressing.raise(m)
            for o in m.solids { dressing.stop(o) }
            plot.take(Footprint(x: t.at.x, z: t.at.z, hx: 3.0, hz: 2.6, rot: yaw))
            // The bank on both sides of the cut and over it: boulders that came down and stayed.
            for (u, v, s, lift) in [(-3.2, 1.75, 1.0, -0.15), (-3.55, 0.7, 1.5, 0.0), (-3.3, -0.7, 1.55, 0.1), (3.2, 1.6, 0.95, -0.15), (3.6, 0.5, 1.45, 0.0), (3.3, -0.9, 1.6, 0.1), (-4.4, 1.9, 0.6, -0.1), (4.5, 1.7, 0.7, -0.1)] {
                let p = buildingPoint(m.frame, u, v), k = Float(s * (0.9 + 0.2 * dice.next()))
                dressing.layBoth("Feira / rocha \(1 + Int(dice.next() * 3.99))", at: Point3(p, y: terrain.heightAt(p) + lift), Rotation3(yaw: dice.next() * 6.28) * .aroundX((dice.next() - 0.5) * 0.5),
                                 size: Float3(k * 1.15, k * 1.15, k), tone: tones[Int(dice.next() * 2.99)], change: 40, far: 420)
                if s > 0.8 { dressing.stop(Obstacle(x: p.x, z: p.z, hx: 0.75 * s, hz: 0.6 * s, rot: yaw, bottom: y - 1, top: terrain.heightAt(p) + 1.1)) }
            }
            for (u, v, s) in [(-2.3, 1.35, 1.0), (-1.0, 1.05, 0.75), (0.2, 1.3, 1.15), (1.4, 1.0, 0.8), (2.5, 1.3, 1.05), (-1.7, -0.3, 1.3), (0.6, -0.2, 1.25), (2.2, -0.4, 1.35), (-0.4, -1.5, 1.4), (1.6, -1.8, 1.2)] {
                let p = buildingPoint(m.frame, u, v), k = Float(s * (0.9 + 0.2 * dice.next()))
                dressing.layBoth("Feira / rocha \(1 + Int(dice.next() * 3.99))", at: Point3(p, y: y + 2.55), Rotation3(yaw: dice.next() * 6.28) * .aroundX((dice.next() - 0.5) * 0.4),
                                 size: Float3(k * 1.2, k * 0.85, k * 0.9), tone: tones[Int(dice.next() * 2.99)], change: 40, far: 420)
            }
            for i in 0..<5 {
                // What grows out of the cracks over the mouth.
                let p = buildingPoint(m.frame, -2.6 + 1.25 * Double(i) + 0.4 * dice.next(), 1.2 - 0.9 * dice.next()), s = Float(0.24 + 0.22 * dice.next())
                dressing.lay(i % 2 == 0 ? "bush-lane" : "grass-lane", at: Point3(p, y: y + 3.0), Rotation3(yaw: dice.next() * 6.28), size: Float3(s, s, s) * (i % 2 == 0 ? 1 : 3), tone: 0xfff2c4, far: 150)
            }
            for i in 0..<14 {
                let p = buildingPoint(m.frame, (dice.next() * 2 - 1) * 3.6, 2.6 + 2.6 * dice.next()), s = Float(0.07 + 0.15 * dice.next() * dice.next())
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

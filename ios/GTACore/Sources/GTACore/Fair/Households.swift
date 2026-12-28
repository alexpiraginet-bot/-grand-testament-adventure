// What a family keeps outside: against the walls of its house and in the yard beside it. The web version has these things in a few
// courtyards of Capernaum; here every house of every town has its own.
import Foundation

extension Furnisher {
    private struct Piece { let shape: String; var u = 0.0, v = 0.0, h = 0.0, yaw = 0.0, scale = 1.0; var tone: UInt32 = 0xffffff; var far = 46.0 }
    private struct Thing {
        /// Half of its width along the wall and of its depth.
        let hx, hz: Double
        /// Above the ground; 0 can be walked over.
        let top: Double
        /// Needs room in front of a wall, or stands in the open.
        var stands = false
        let pieces: [Piece]
    }

    private static let clays: [UInt32] = [0xffffff, 0xe8cdb4, 0xf3dfca, 0xd9b99e]
    private static let wools: [UInt32] = [0xe6a05a, 0xf3e6cb, 0xc98a63, 0xa9b48c, 0xe9c06c, 0xb98f8a]

    /// By a wall.
    private mutating func keepsake(_ fishing: Bool) -> Thing {
        let clay = Self.clays[Int(random.next() * 3.99)], wool = Self.wools[Int(random.next() * 5.99)], turn = (random.next() - 0.5) * 0.5
        switch Int(random.next() * 14) {
        case 0, 1: return Thing(hx: 0.74, hz: 0.42, top: 0.75, pieces: [Piece(shape: "Talhas no terraço", v: 0.02, tone: clay, far: 60)])
        case 2: return Thing(hx: 0.88, hz: 0.27, top: 0.5, pieces: [Piece(shape: "Mercado / seat", far: 60)])
        case 3: return Thing(hx: 0.55, hz: 0.55, top: 1.0, pieces: [Piece(shape: "Casa / oven", far: 60)])
        case 4: return Thing(hx: 0.4, hz: 0.4, top: 0.42, pieces: [Piece(shape: "Casa / mill", yaw: turn), Piece(shape: "Casa / rotor", yaw: turn * 4)])
        case 5: return Thing(hx: 0.76, hz: 0.34, top: 0.76, pieces: [Piece(shape: "Feira / lenha", far: 60)])
        case 6 where random.next() < 0.5: return Thing(hx: 0.82, hz: 0.62, top: 0.66, pieces: [Piece(shape: "Feira / pilha de sacos", yaw: turn, tone: 0xf2e6cf, far: 60)])
        case 6: return Thing(hx: 0.8, hz: 0.38, top: 0.45, pieces: [
            Piece(shape: "Feira / saco", u: -0.34, yaw: turn, scale: 0.86, tone: 0xeadcc2), Piece(shape: "Feira / saco aberto", u: 0.44, v: 0.02, scale: 0.94)])
        case 7: return Thing(hx: 0.62, hz: 0.34, top: 0.4, pieces: [
            Piece(shape: "Feira / cesto", u: -0.28, scale: 1.1), Piece(shape: fishing ? "Mesa de pescados · 2" : "Banca de frutas · 1", u: -0.28, h: 0.21, scale: 0.78, far: 30),
            Piece(shape: "Feira / cesto", u: 0.33, v: 0.05, yaw: 1, scale: 0.92, tone: 0xe9d2ae)])
        case 8: return Thing(hx: 0.92, hz: 0.42, top: 0.75, pieces: [
            Piece(shape: "trestle distante", far: 56), Piece(shape: "Ofício / jar distante", u: -0.4, h: 0.745, tone: clay), Piece(shape: "Ofício / bowl distante", u: 0.1, h: 0.745, tone: clay),
            Piece(shape: "Ofício / basket distante", u: 0.52, h: 0.745)])
        case 9 where fishing: return Thing(hx: 0.4, hz: 0.4, top: 0.5, pieces: [Piece(shape: "Rolos de corda", h: 0.03, scale: 1.3), Piece(shape: "Feira / remos", u: 0.2, v: -0.2, far: 56)])
        case 9, 10: return Thing(hx: 0.7, hz: 0.34, top: 0.6, pieces: [
            Piece(shape: "Oficina de cerâmica · 1", u: -0.42, tone: clay), Piece(shape: "Oficina de cerâmica · 2", u: 0.04, v: 0.04, tone: clay), Piece(shape: "Oficina de cerâmica · 3", u: 0.48, tone: clay)])
        case 11: return Thing(hx: 0.36, hz: 0.36, top: 0.6, pieces: [Piece(shape: "Casa / grain", scale: 1.05)])
        case 12: return Thing(hx: 0.3, hz: 0.3, top: 0.45, pieces: [Piece(shape: "Feira / gaiola", yaw: turn)])
        default: return Thing(hx: 1.04, hz: 0.6, top: 0, pieces: [Piece(shape: "Esteira de secagem", tone: wool == 0xa9b48c ? 0xffffff : 0xf6ead2)])
        }
    }

    /// Away from the walls.
    private mutating func yard(_ fishing: Bool) -> Thing {
        let wool = Self.wools[Int(random.next() * 5.99)]
        switch Int(random.next() * 8) {
        case 0, 1: return Thing(hx: 1.55, hz: 0.2, top: 1.3, stands: true, pieces: [Piece(shape: "Estacas do varal", far: 60), Piece(shape: "Panos no varal", tone: random.next() < 0.5 ? 0xffffff : wool, far: 70)])
        case 2, 3: return Thing(hx: 1.55, hz: 1.0, top: 0, stands: true, pieces: [
            Piece(shape: "Madeiramento", far: 80), Piece(shape: "Pano de sombra", tone: wool, far: 90), Piece(shape: "Esteira de secagem", v: 0.05, tone: 0xf6ead2),
            Piece(shape: "Feira / cesto", u: 1.15, v: -0.5)])
        case 4: return Thing(hx: 1.52, hz: 1.02, top: 0, stands: true, pieces: [Piece(shape: "Madeiramento", far: 80), Piece(shape: "Coberta de caniço", far: 90), Piece(shape: "Mercado / seat", v: -0.5)])
        case 5 where fishing: return Thing(hx: 1.1, hz: 0.65, top: 0.4, stands: true, pieces: [
            Piece(shape: "Feira / monte de rede", far: 80), Piece(shape: "Feira / malha do monte", far: 30), Piece(shape: "Feira / boias do monte", far: 30)])
        case 7: return Thing(hx: 0.95, hz: 0.85, top: 1.1, stands: true, pieces: [Piece(shape: "Feira / prensa", far: 80), Piece(shape: "Feira / viga da prensa", far: 80)])
        default: return Thing(hx: 0.8, hz: 0.75, top: 1.0, stands: true, pieces: [Piece(shape: "Feira / feixe", u: -0.35, far: 60), Piece(shape: "Feira / feixe", u: 0.3, v: 0.25, yaw: 2, far: 60),
                                                                               Piece(shape: "Feira / feixe", u: 0.05, v: -0.35, yaw: 4, scale: 0.92, far: 60)])
        }
    }

    private mutating func put(_ thing: Thing, _ p: Vec2, _ rot: Double) -> Bool {
        guard let g = claim(Footprint(x: p.x, z: p.z, hx: thing.hx, hz: thing.hz, rot: rot), top: thing.top, fall: thing.stands ? 0.42 : 0.3) else { return false }
        let frame = Frame(x: p.x, z: p.z, rot: rot), isFlat = thing.top == 0 && !thing.stands
        for piece in thing.pieces {
            let q = buildingPoint(frame, piece.u, piece.v), tall = piece.shape.hasPrefix("Pano") || piece.shape.hasPrefix("Coberta") || piece.shape.hasPrefix("Madeira") || piece.shape.hasPrefix("Estacas")
            let y = (thing.stands && tall ? (g.min + g.max) / 2 : terrain.heightAt(q)) + piece.h
            let turn = Rotation3(yaw: rot + piece.yaw)
            if piece.shape == "Madeiramento" { dressing.posts(q, rot + piece.yaw) }
            // The bench under a roof of reeds: the roof is open, and the bench is not.
            if thing.top == 0, piece.shape == "Mercado / seat" { dressing.stop(Obstacle(x: q.x, z: q.z, hx: 0.8, hz: 0.2, rot: rot + piece.yaw, bottom: y - 0.3, top: y + 0.48)) }
            dressing.lay(piece.shape, at: Point3(q, y: y), isFlat ? plot.slope(q, 0.5) * turn : turn, scale: piece.scale, tone: piece.tone, far: piece.far)
        }
        if thing.top > 0.2 { shade(p, rot, thing.hx * 2.5, thing.hz * 2.9) }
        return true
    }

    /// `share` of the free length of the walls that is used; houses far from the ways keep less outside.
    mutating func households(_ homes: [Building], near way: [Segment], share: Double, fishing: Bool) {
        for b in homes {
            let away = way.map { pathDistance($0, Vec2(b.x, b.z)) }.min() ?? 99, part = share * (away < 9 ? 1 : away < 20 ? 0.75 : 0.45)
            for wall in 0..<4 {
                let turn = b.rot + Double(wall) * .pi / 2, isSide = wall % 2 == 1, long = isSide ? b.d : b.w, deep = (isSide ? b.w : b.d) / 2
                let to = Frame(x: b.x, z: b.z, rot: turn)
                var t = -long / 2 + 0.3
                while t < long / 2 - 0.4 {
                    if random.next() > part { t += 0.9; continue }
                    let thing = keepsake(fishing)
                    if t + thing.hx * 2 < long / 2 - 0.05, put(thing, buildingPoint(to, t + thing.hx, deep + thing.hz + 0.12), turn) { t += thing.hx * 2 + 0.18 } else { t += 0.45 }
                }
                guard random.next() < part * 0.75 else { continue }
                let thing = yard(fishing), out = deep + thing.hz + 1.5 + random.next() * 2.2
                for _ in 0..<3 where put(thing, buildingPoint(to, (random.next() - 0.5) * long, out), turn + (random.next() - 0.5) * 0.3) { break }
            }
        }
    }

    /// Stalls that stand free, their backs to a wall or to nothing, facing the way on both sides. `close` ones leave only the passage.
    mutating func stands(along way: [Segment], from first: Double, to last: Double, every: Double, close: Bool = false, district: String) {
        let kinds: [Service] = [.fruit, .fish, .potter, .bakery, .grains]
        var gone = 0.0, next = [first, first + every / 2], step = Int(random.next() * 5)
        for s in way {
            let length = hypot(s.bx - s.ax, s.bz - s.az)
            guard length > 0.5 else { continue }
            let dx = (s.bx - s.ax) / length, dz = (s.bz - s.az) / length
            var d = 0.0
            while d < length {
                for (k, side) in [-1.0, 1].enumerated() where gone + d > next[k] && gone + d < last {
                    let rot = atan2(-side * dz, side * dx)
                    let nearest = close ? Market.lane + 1.05 : s.r + 1.75
                    for off in stride(from: nearest, through: nearest + 1.65, by: 0.33) {
                        guard stall(kinds[step % 5], Vec2(s.ax + dx * d + side * off * dz, s.az + dz * d - side * off * dx), rot, district,
                                    room: close ? off - Market.lane : 9, wall: 99) else { continue }
                        step += 1
                        next[k] = gone + d + every * (0.8 + 0.5 * random.next())
                        break
                    }
                }
                d += 0.6
            }
            gone += length
        }
    }

    /// The middle of a square: its well with the jars that wait, those who sell from a mat on the ground, and the loads that were set
    /// down behind the stalls. The walks of `square` stay open.
    mutating func heart(_ center: Vec2, fishing: Bool) {
        func at(_ a: Double, _ r: Double) -> Vec2 { Vec2(center.x + cos(a) * r, center.z + sin(a) * r) }
        let turn = random.next() * 6.28
        _ = put(Thing(hx: 0.98, hz: 0.9, top: 1.2, stands: true, pieces: ["well", "waiting", "water"].map { Piece(shape: "Mercado / " + $0, h: $0 == "water" ? 0.62 : 0, far: 110) }), center, turn)
        for i in 0..<4 {
            let p = at(turn + 0.5 + Double(i) * 1.45 + random.next() * 0.4, 1.5 + random.next() * 0.3)
            goods(.pitcher, p, Point3(x: 0.19, y: 0.25, z: 0.18), "Oficina de cerâmica · \(i % 3 + 1)", scale: 1.12, tone: Self.clays[i % 4])
        }
        // Mats, their goods towards who passes.
        var step = Int(random.next() * 5)
        for i in 0..<6 {
            let a = turn + Double(i) * .pi / 3 + (random.next() - 0.5) * 0.25, p = at(a, 3.35), face = atan2(cos(a), sin(a))
            if i % 3 == 2 { _ = put(Thing(hx: 0.88, hz: 0.27, top: 0.5, pieces: [Piece(shape: "Mercado / seat", far: 60)]), p, face); continue }
            let wool = Self.wools[Int(random.next() * 5.99)]
            guard put(Thing(hx: 0.98, hz: 0.62, top: 0, pieces: [Piece(shape: "Casa / mat", yaw: .pi / 2, tone: wool, far: 60)]), p, face) else { continue }
            wares(step, Frame(x: p.x, z: p.z, rot: face), fishing)
            step += 1
        }
        // Behind the first stalls and beyond the second.
        for (radius, count) in [(10.7, 18), (14.6, 12), (19.4, 26), (23.5, 30)] {
            for i in 0..<count {
                let a = turn + 2 * .pi * (Double(i) + random.next() * 0.7) / Double(count), p = at(a, radius + (random.next() - 0.5) * 1.2)
                if radius > 14, i % 9 == 4, tree(p) { continue }
                let thing = radius > 19 && random.next() < 0.4 ? yard(fishing) : keepsake(fishing)
                _ = put(thing, p, atan2(-cos(a), -sin(a)) + (random.next() - 0.5) * 0.7)
            }
        }
    }

    /// One thing that can be pushed and lifted.
    private mutating func goods(_ kind: ObjectKind, _ p: Vec2, _ half: Point3, _ shape: String, scale: Double, tone: UInt32 = 0xffffff, inside: String? = nil) {
        guard plot.isFree(Footprint(x: p.x, z: p.z, hx: half.x, hz: half.z, rot: 0), 0) else { return }
        var parts = [Dressing.Part(name: shape, scale: scale, tone: tone)]
        if let inside { parts.append(Dressing.Part(name: inside, lift: 0.2, scale: 0.8, far: 34)) }
        dressing.set(kind, at: Point3(p, y: terrain.heightAt(p)), yaw: random.next() * 6.28, half: half, parts)
    }

    /// What lies on a mat that was already given its place, so without asking for it again.
    private mutating func wares(_ kind: Int, _ f: Frame, _ fishing: Bool) {
        let basket = Point3(x: 0.27, y: 0.155, z: 0.27)
        func lay(_ kind: ObjectKind, _ u: Double, _ v: Double, _ half: Point3, _ parts: [Dressing.Part]) {
            let p = buildingPoint(f, u, v)
            dressing.set(kind, at: Point3(p, y: terrain.heightAt(p) + 0.03), yaw: random.next() * 6.28, half: half, parts)
        }
        switch kind % 5 {
        case 0:
            for (i, u) in [-0.62, 0.0, 0.62].enumerated() {
                lay(.fruit, u, 0.18, basket, [Dressing.Part(name: "Feira / cesto", scale: 1.12), Dressing.Part(name: "Banca de frutas · \(i + 1)", lift: 0.2, scale: 0.8, far: 34)])
            }
        case 1:
            for (i, u) in [-0.66, -0.22, 0.24, 0.68].enumerated() {
                lay(.pitcher, u, i % 2 == 0 ? 0.2 : -0.16, Point3(x: 0.19, y: 0.25, z: 0.18), [Dressing.Part(name: "Oficina de cerâmica · \(i % 3 + 1)", scale: 1.12, tone: Self.clays[(i + 1) % 4])])
            }
        case 2:
            for (i, u) in [-0.6, 0.02].enumerated() {
                lay(.grain, u, 0.2, basket, [Dressing.Part(name: "Feira / cesto", scale: 1.12), Dressing.Part(name: "Banca de grãos · \(i + 1)", lift: 0.2, scale: 0.8, far: 34)])
            }
            lay(.sack, 0.62, 0.02, Point3(x: 0.26, y: 0.28, z: 0.26), [Dressing.Part(name: "Feira / saco aberto")])
        case 3 where fishing:
            for (i, u) in [-0.62, 0.02, 0.64].enumerated() {
                lay(.fish, u, i == 1 ? -0.1 : 0.18, basket, [Dressing.Part(name: "Feira / cesto", scale: 1.12), Dressing.Part(name: "Mesa de pescados · \(i + 1)", lift: 0.215, scale: 0.8, far: 34)])
            }
        default:
            lay(.sack, -0.5, 0.05, Point3(x: 0.42, y: 0.19, z: 0.32), [Dressing.Part(name: "Feira / saco", tone: 0xeadcc2)])
            lay(.sack, 0.42, 0.16, Point3(x: 0.26, y: 0.28, z: 0.26), [Dressing.Part(name: "Feira / saco aberto")])
        }
    }

    /// Two rings of stalls around a square, both turned to its middle, with the ways into it left open. Returns the walks between them.
    mutating func square(_ center: Vec2, district: String) -> [Fairway] {
        let kinds: [Service] = [.fish, .fruit, .bakery, .potter, .grains, .fruit]
        var step = Int(random.next() * 6)
        for (radius, gap) in [(8.6, 3.9), (16.4, 4.3)] {
            let n = Int(2 * .pi * radius / gap), turn = random.next() * 6
            for i in 0..<n where random.next() < 0.86 {
                let a = turn + 2 * .pi * Double(i) / Double(n)
                for (out, aside) in [(0.0, 0.0), (1.1, 0), (0, 0.12), (0, -0.12), (2.2, 0)] {
                    let b = a + aside, far = radius + out
                    if stall(kinds[step % 6], Vec2(center.x + cos(b) * far, center.z + sin(b) * far), atan2(-cos(b), -sin(b)), district, room: 9, wall: 99) { step += 1; break }
                }
            }
        }
        return [5.2, 12.8, 21].map { radius in
            let points = (0...12).map { i in Vec2(center.x + cos(Double(i) * .pi / 6) * radius, center.z + sin(Double(i) * .pi / 6) * radius) }
            return Fairway(way: zip(points, points.dropFirst()).map { Segment(ax: $0.x, az: $0.z, bx: $1.x, bz: $1.z, r: 1) }, length: .infinity)
        }
    }
}

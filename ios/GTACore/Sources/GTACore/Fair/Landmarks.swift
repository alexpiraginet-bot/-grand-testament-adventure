// Where the monuments of each town stand (GTACore/Homes/Monument.swift) and what people left on them.
import Foundation

extension Furnisher {
    /// The free ground nearest to `r` metres from the middle of the square that takes it, with the front to the middle.
    private mutating func raise(_ kind: Monument.Kind, around c: Vec2, from r: Double, to far: Double, first: Double = 0) -> Monument? {
        let room = Monument.room(kind)
        for away in stride(from: r, through: far, by: 2) {
            let n = max(16, Int(away * 1.4))
            for k in 0..<n {
                // From the wanted side outwards, to one hand and the other.
                let turn = first + Double((k + 1) / 2) * (k % 2 == 0 ? 1 : -1) * 2 * .pi / Double(n)
                let p = Vec2(c.x + sin(turn) * away, c.z - cos(turn) * away), face = atan2(c.x - p.x, c.z - p.z)
                if let m = stand(kind, p, face, room) { return m }
            }
        }
        return nil
    }

    private mutating func stand(_ kind: Monument.Kind, _ p: Vec2, _ face: Double, _ room: (hx: Double, hz: Double, fall: Double)) -> Monument? {
        let f = Footprint(x: p.x, z: p.z, hx: room.hx, hz: room.hz, rot: face)
        guard plot.isFree(f, 0.7), plot.isFree(Self.approach(kind, f)) else { return nil }
        return settle(kind, f, room.fall)
    }
    /// The ground before the front, which stays clear: a step, or the yard where many meet.
    private static func approach(_ kind: Monument.Kind, _ f: Footprint) -> Footprint {
        let (wide, deep) = kind == .hall ? (5.9, 2.4) : (1.2, 0.8)
        return Footprint(x: f.x + sin(f.rot) * (f.hz + deep), z: f.z + cos(f.rot) * (f.hz + deep), hx: wide, hz: deep, rot: f.rot)
    }
    private mutating func settle(_ kind: Monument.Kind, _ f: Footprint, _ fall: Double) -> Monument? {
        let g = plot.ground(f)
        guard g.min > 0.4, g.max - g.min <= fall else { return nil }
        let m = Monument(kind: kind, frame: Building(x: f.x, z: f.z, y: g.min, w: f.hx * 2, d: f.hz * 2, foundation: g.max - g.min, rot: f.rot))
        dressing.raise(m)
        for o in m.solids { dressing.stop(o); plot.take(o, 0.15) }
        if kind != .gate {
            plot.take(f)
            plot.take(Self.approach(kind, f))
        }
        return m
    }

    /// Over a road that leaves the town, where its towers find room on both sides.
    private mutating func gate(_ roads: [[Vec2]], from c: Vec2) -> Monument? {
        let room = Monument.room(.gate)
        var best: (cost: Double, f: Footprint)?
        for road in roads {
            for (start, end) in zip(road, road.dropFirst()) {
                let length = distance(start, end)
                guard length > 0.5 else { continue }
                for d in stride(from: 0.0, to: length, by: 3) {
                    let a = Vec2(mix(start.x, end.x, d / length), mix(start.z, end.z, d / length)), away = distance(a, c)
                    guard away > 26, away < 260, best.map({ away < $0.cost }) ?? true else { continue }
                    // Whoever leaves the town sees its back.
                    let sign = distance(end, c) > distance(start, c) ? 1.0 : -1, face = atan2(sign * (end.x - start.x), sign * (end.z - start.z))
                    let f = Footprint(x: a.x, z: a.z, hx: room.hx, hz: room.hz, rot: face), frame = Building(x: a.x, z: a.z, w: 1, d: 1, rot: face), g = plot.ground(f)
                    guard g.max - g.min < room.fall, g.min > 0.5 else { continue }
                    let isClear = [-5.6, 5.6].allSatisfy { u in
                        let p = buildingPoint(frame, u, 0)
                        return plot.isFree(Footprint(x: p.x, z: p.z, hx: 3.4, hz: 3.4, rot: face), 0.05)
                    }
                    if isClear { best = (away, f) }
                }
            }
        }
        return best.flatMap { settle(.gate, $0.f, room.fall) }
    }

    mutating func landmarks(_ town: String, _ center: Vec2, roads: [[Vec2]]) {
        switch town {
        case "tiberias":
            _ = gate(roads, from: center)
            _ = raise(.hall, around: center, from: 24, to: 140)
        case "magdala":
            _ = raise(.hall, around: center, from: 22, to: 140)
            // Towards the lake, where the boats land.
            for i in 0..<3 { if let v = raise(.vats, around: center, from: 13 + Double(i) * 2, to: 70, first: .pi / 2) { salted(v) } }
        case "chorazin", "corazim":
            for i in 0..<2 { if let t = raise(.threshing, around: center, from: 24 + Double(i) * 12, to: 110, first: 2.2) { sheaves(t) } }
        case "bethsaida", "betsaida":
            for i in 0..<4 { if let r = raise(.racks, around: center, from: 11 + Double(i) * 3, to: 80, first: Double(i) * 1.7) { nets(over: r) } }
        case "gennesaret", "genesare":
            for i in 0..<3 { _ = raise(.watchtower, around: center, from: 58 + Double(i) * 9, to: 170, first: Double(i) * 2.1) }
        default: break
        }
    }

    // MARK: On them

    private mutating func place(_ shape: String, _ m: Monument, _ u: Double, _ v: Double, _ h: Double, yaw: Double = 0, scale: Double = 1, tone: UInt32 = 0xffffff, far: Double = 46) {
        dressing.lay(shape, at: Point3(buildingPoint(m.frame, u, v), y: m.frame.y + h), Rotation3(yaw: m.frame.rot + yaw), scale: scale, tone: tone, far: far)
    }
    private mutating func ground(_ shape: String, _ m: Monument, _ u: Double, _ v: Double, yaw: Double = 0, scale: Double = 1, far: Double = 60) {
        let p = buildingPoint(m.frame, u, v)
        dressing.lay(shape, at: Point3(p, y: terrain.heightAt(p)), Rotation3(yaw: m.frame.rot + yaw), scale: scale, far: far)
    }

    /// Fish between layers of salt.
    private mutating func salted(_ m: Monument) {
        let top = 0.84 + m.frame.foundation
        for (x, z, h) in [(-2.33, -1.1, 0.1), (0, 1.1, 0.2), (2.33, -1.1, 0.16)] {
            for k in 0..<5 {
                let u = x + (random.next() - 0.5) * 1.1, v = z + (random.next() - 0.5) * 0.9
                place("Mesa de pescados · \(1 + k % 2)", m, u, v, top - h, yaw: random.next() * 6, scale: 1.05)
            }
        }
        ground("Feira / cesto", m, 3.1, 2.9, scale: 1.2)
        ground("Feira / saco aberto", m, -2.6, 2.95, yaw: 0.4)
        ground("Feira / saco", m, -3.4, 3.0, yaw: 1.2)
    }

    private mutating func sheaves(_ m: Monument) {
        for k in 0..<7 {
            let a = 0.4 + Double(k) * 0.52 + random.next() * 0.2, r = 2.9 + random.next() * 0.9
            ground("Feira / feixe", m, cos(a) * r, sin(a) * r * 0.9, yaw: random.next() * 6, scale: 0.95 + 0.25 * random.next())
        }
        ground("Feira / cesto", m, -2.7, -0.4, scale: 1.3)
        ground("Feira / saco aberto", m, -2.5, -2.6, yaw: 1)
    }

    /// The hung net has its rope at 1.02 m; the rails are at 1.52.
    private mutating func nets(over m: Monument) {
        for (i, z) in [-1.7, 0.2, 2.1].enumerated() {
            let p = buildingPoint(m.frame, i == 1 ? 0.4 : -0.3, z), scale = 1.47
            dressing.lay("Feira / rede no barco", at: Point3(p, y: m.frame.y + 1.53 - 1.05 * scale), Rotation3(yaw: m.frame.rot + (i % 2 == 0 ? 0 : .pi)), scale: scale, tone: [0xffffff, 0xe3c9a4, 0xf2e2c4][i], far: 70)
        }
        ground("Rolos de corda", m, 2.7, 1.1, scale: 1.5)
        ground("Feira / cesto", m, -2.6, 1.2, scale: 1.2)
    }
}

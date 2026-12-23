// People at their work away from the counters: bent over the plots and the wheat, picking in the vineyards, by the vats and the
// racks, on the walls that grow and along the quay. `Furnisher` finds the places, `RoutinePlanner` the people.
import Foundation

/// The work of one person, or the talk of two.
struct Labour: Sendable {
    enum Kind: Sendable { case low, upright, carry, talk }
    let kind: Kind
    /// One stop after the other; for a talk, the two places.
    let route: [Vec2]
    /// What they face at the first stop; at the others, the same way.
    var watch: Vec2?
    /// A number of `StreetCrowd.label`.
    var trade = 1
    var tool: Tool?
    var men = false
}

extension Furnisher {
    /// Two or three over the furrows of a plot, one or two between the vines.
    mutating func hands(_ m: Monument) {
        var dice = SeededRandom(UInt32(truncatingIfNeeded: Int(m.frame.x * 7) &* 31 &+ Int(m.frame.z * 7)))
        func at(_ x: Double, _ z: Double) -> Vec2 { buildingPoint(m.frame, x, z) }
        let rows = Monument.rows(m.kind)
        switch m.kind {
        case .garden:
            let first = Int(dice.next() * 3)
            for i in 0..<2 + Int(dice.next() * 1.6) {
                let z = rows[min(rows.count - 2, first + i * 3)] + 0.37, x = -3.8 + dice.next() * 1.6
                dressing.labour(Labour(kind: .low, route: [at(x, z), at(x + 1.75, z), at(x + 3.5, z), at(x + 5.25, z)], tool: i % 2 == 0 ? .hoe : nil))
            }
        case .vineyard:
            for i in 0..<1 + Int(dice.next() * 1.7) {
                let z = rows[i * 2] + 0.9, x = -3.6 + dice.next() * 2
                dressing.labour(Labour(kind: .upright, route: [at(x, z), at(x + 2.1, z), at(x + 4.2, z)], watch: at(x, z + 0.9), tool: .sickle))
            }
        case .works:
            dressing.labour(Labour(kind: .upright, route: [at(-1.2, 0.95), at(-3.3, 0.95)], watch: at(-1.2, -0.6), trade: 3, tool: .mallet, men: true))
            dressing.labour(Labour(kind: .low, route: [at(-3.4, 3.42)], watch: at(-3.4, 2.5), trade: 3, tool: .mallet, men: true))
            dressing.labour(Labour(kind: .upright, route: [at(2.2, 1.7)], watch: at(3.7, 1.7), trade: 3, men: true))
        case .vats, .racks:
            let room = Monument.room(m.kind)
            for s in [-0.5, 0.45] { dressing.labour(Labour(kind: .upright, route: [at(s * room.hx, room.hz + 0.55)], watch: at(s * room.hx, 0), trade: 6)) }
        case .quay:
            let half = m.frame.w / 2 - 1.4
            dressing.labour(Labour(kind: .carry, route: [at(-half, 0), at(half * 0.4, 0.1)]))
            dressing.labour(Labour(kind: .carry, route: [at(half, -0.35), at(-half * 0.3, -0.3)]))
            for u in [-0.62, -0.1, 0.5] { dressing.labour(Labour(kind: .talk, route: [at(u * half, 0.2), at(u * half + 1.35, 0.35)], trade: 6)) }
            for u in [-0.35, 0.25, 0.8] { dressing.labour(Labour(kind: .upright, route: [at(u * half, 1.3)], watch: at(u * half, 4), trade: 6)) }
        default: break
        }
    }

    /// Reapers in a row, each with a strip of the field.
    mutating func reapers(_ c: Vec2, _ radius: Double) {
        let from = c.z - radius * 0.5
        for i in -1...1 {
            let x = c.x + Double(i) * 2.4
            dressing.labour(Labour(kind: .low, route: [Vec2(x, from), Vec2(x, from + 2.3), Vec2(x, from + 4.6)], tool: .sickle))
        }
    }
}

extension RoutinePlanner {
    func toil() {
        for l in plan.labours {
            guard let p = l.route.first, free(p, 1.05, vendor: true) else { continue }
            if l.kind == .talk { pair(p, l.route[1], 0, l.trade, stay: true); continue }
            // As far as the way is open.
            var route = [p]
            for q in l.route.dropFirst() { if space.clear(route[route.count - 1], q, vendor: true) { route.append(q) } else { break } }
            if l.kind == .carry {
                if route.count > 1 { add(p, heading(from: p, to: route[1]), Job(purpose: .traveller, occupation: 1, wait: 0, route: route)) }
                continue
            }
            let who = add(p, heading(from: p, to: l.watch ?? (route.count > 1 ? route[1] : Vec2(p.x + 1, p.z))), Job(purpose: .labour, watch: l.watch, occupation: l.trade, wait: 1 + r() * 9, route: route, men: l.men))
            who.isLow = l.kind == .low
            who.tool = l.tool
        }
    }
}

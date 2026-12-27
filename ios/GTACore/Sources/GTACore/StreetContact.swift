// The hero's shoulder against the people of the street: port of src/street-contact.ts.
import Foundation

let shortStep = 0.22, stepAhead = 0.085
public let brushReply = 1.39, brushEnd = 3.38
let brushYield = brushReply + 0.45
/// The clearance of `StreetCrowd.blocks`. The outer range is cloth and shoulder, not another exclusion zone.
private let hull = residentRadius + heroRadius + 0.006
private let shoulder = hull + 0.066

/// An apology after a bump, or the answer to a request for passage. Authored lines: label them "Narrativa do jogo".
public struct StreetBump: Equatable, Sendable {
    public let id: Int
    public let speaker, line, reply: String
    /// The hero's recoil in the frame of the incoming velocity. Right is 1.
    public let side, strength: Double
    public var message: String { line + "  ·  " + speaker + " — " + reply }
}

private let lines = [
    ("Desculpe o esbarrão.", "Não foi nada. Pode passar."),
    ("Perdão, tudo bem?", "Tudo bem, sim. Vá em paz."),
    ("Ah, me desculpe!", "Não se preocupe."),
    ("Perdão, eu me distraí.", "Acontece. Boa viagem!"),
]

typealias HasRoom = (_ r: Resident, _ side: Double, _ dx: Double, _ dz: Double) -> Bool

private func preferred(_ r: Resident, _ cross: Double, _ dx: Double, _ dz: Double, _ room: HasRoom?) -> Double {
    if abs(cross) > shortStep { return cross > 0 ? -1 : 1 }
    // A centred approach is ambiguous. Keep the side already chosen by the walker, or pass to the right.
    var passage = r.passing
    if passage == nil, let reaction = r.reaction, reaction.elapsed < brushYield { passage = reaction }
    if let passage, dx * passage.dx + dz * passage.dz > 0.97 { return passage.side }
    if let detour = r.detour {
        if abs(cross) > 0.02 { return cross > 0 ? -1 : 1 }
        return (detour.at.z - r.pos.z) * dx - (detour.at.x - r.pos.x) * dz > 0.04 ? -1 : 1
    }
    let side = cross > 0.02 ? -1.0 : 1.0
    // Never wedge the hero between a bystander and a counter, nor guide them off a pier.
    if let room, !room(r, side, dx, dz), room(r, -side, dx, dz) { return -side }
    return side
}

/// One short step of the hero before the walls are tested. Keeps the free part and turns some of a frontal approach
/// into a sidestep. A hero who stands still is never displaced.
func passPeople(_ p: Vec2, _ dx: Double, _ dz: Double, _ people: [Resident], room: HasRoom? = nil) -> Vec2 {
    var x = dx, z = dz
    if people.isEmpty { return Vec2(x, z) }
    for i in 0...3 {
        let d = hypot(x, z)
        if d < 1e-7 { break }
        let ux = x / d, uz = z / d
        var first = d, lateral = 0.0
        var body: Resident?
        for r in people {
            let rx = r.pos.x - p.x, rz = r.pos.z - p.z
            let along = rx * ux + rz * uz, cross = rz * ux - rx * uz
            if along <= 1e-8 || abs(cross) >= hull { continue }
            let free = max(0, along - (hull * hull - cross * cross).squareRoot())
            if free < first { first = free; body = r; lateral = cross }
        }
        guard let body else { break }
        // In a closing gap two tangents can keep pointing back into one another. Stop on the free approach.
        if i == 3 { return Vec2(ux * first, uz * first) }
        let side = preferred(body, lateral, ux, uz, room)
        let bx = p.x + ux * first - body.pos.x, bz = p.z + uz * first - body.pos.z
        let radius = hypot(bx, bz)
        if radius < 1e-7 { break }
        let tangent = min(1, abs(lateral) / radius)
        let slide = (d - first) * side * (0.29 + 0.71 * tangent)
        x = ux * first + (bz / radius) * slide
        z = uz * first - (bx / radius) * slide
    }
    return Vec2(x, z)
}

/// Lives on the simulation clock, however many movement probes happen in a frame.
final class StreetContact {
    private let bodies: StreetNeighbours
    private let isNear: (Resident) -> Bool
    private let label: (Resident) -> String
    private let room: HasRoom
    private var close: [Resident] = []
    private var recent: [(who: Resident, until: Double)] = []
    private var now = 0.0, nextLine = 0.0, nextRequest = 0.0
    private var spoken = 0
    private var called: Resident?
    private(set) var count = 0

    init(_ bodies: StreetNeighbours, isNear: @escaping (Resident) -> Bool, label: @escaping (Resident) -> String, room: @escaping HasRoom) {
        self.bodies = bodies; self.isNear = isNear; self.label = label; self.room = room
    }

    private func nearby(_ p: Vec2, _ radius: Double) -> [Resident] {
        bodies.collect(p, radius, into: &close)
        close.removeAll { !isNear($0) || $0 === squeezed }
        return close
    }
    /// Who turns his shoulder to the hero in a narrow gap. He is no body in the way for that moment.
    var squeezed: Resident?
    private func met(_ r: Resident) -> Bool { recent.contains { $0.who === r } }

    func tick(_ p: Vec2, _ dt: Double) {
        if dt <= 0 { return }
        now += dt
        if let r = called {
            let d = squared(r.pos, p)
            if let reaction = r.reaction, reaction.requested {
                reaction.elapsed += dt
                if reaction.elapsed > brushEnd || d > 21 * 21 { r.reaction = nil }
            }
            if now >= nextRequest && d > 2.35 * 2.35 { called = nil }
        }
        if recent.isEmpty { return }
        for (r, _) in recent {
            guard let reaction = r.reaction else { continue }
            reaction.elapsed += dt
            // A runner can be metres away by the first syllable. Finish the short animation anyway.
            let reach = reaction.spoken ? 21 : 5.5
            if reaction.elapsed > (reaction.spoken ? brushEnd : 1.2) || squared(p, r.pos) > reach * reach { r.reaction = nil }
        }
        // No repeat while the player keeps pushing against the same person.
        recent.removeAll { now >= $0.until && squared(p, $0.who.pos) > 1.25 * 1.25 }
    }

    func canAsk(_ r: Resident) -> Bool {
        now >= nextLine && now >= nextRequest && r !== called && !met(r) && r.reaction == nil && r.passing == nil && r.attention == 0
    }

    /// The same nod and open hand as a bump, without recoil.
    func ask(_ r: Resident, _ dx: Double, _ dz: Double, _ side: Double) -> StreetBump {
        called = r
        nextRequest = now + brushEnd + 0.8
        r.reaction = StreetReaction(spoken: true, requested: true, dx: dx, dz: dz, side: side, lean: side, motion: .step)
        return StreetBump(id: r.id, speaker: label(r), line: "Com licença, posso passar?",
                          reply: ["Claro, pode passar.", "Pois não. Vá em paz.", "Fique à vontade."][r.id % 3], side: side, strength: 0)
    }

    func pass(_ p: Vec2, _ dx: Double, _ dz: Double) -> Vec2 {
        if !(dx + dz + p.x + p.z).isFinite { return Vec2(0, 0) }
        return passPeople(p, dx, dz, nearby(p, hull + hypot(dx, dz)), room: room)
    }

    func brush(_ p: Vec2, vx: Double, vz: Double, feetY: Double, clear: ((Vec2, Vec2) -> Bool)?) -> StreetBump? {
        let speed = hypot(vx, vz)
        if !(speed + feetY + p.x + p.z).isFinite || speed < 0.32 { return nil }
        let dx = vx / speed, dz = vz / speed
        var person: Resident?
        var closest = shoulder * shoulder, closing = 0.0
        for r in nearby(p, shoulder) {
            let d2 = squared(p, r.pos)
            if d2 >= closest || d2 < 1e-8 || abs(r.y - feetY) > 0.5 { continue }
            if r.passing != nil || (r.attention > 0 ? r.station != nil || r.deck : met(r)) { continue }
            let d = d2.squareRoot(), rx = (r.pos.x - p.x) / d, rz = (r.pos.z - p.z) / d
            let approach = vx * rx + vz * rz
            // While backing up the chest does not point along the path. Use the path.
            var away = sin(r.heading) * rx - cos(r.heading) * rz
            if let detour = r.detour, detour.backstep == true {
                let x = detour.at.x - r.pos.x, z = detour.at.z - r.pos.z
                away = (x * rx + z * rz) / max(1e-5, hypot(x, z))
            }
            let relative = approach - r.speed * away
            if approach < 0.18 || relative < 0.12 { continue }
            if let clear, !clear(p, r.pos) { continue }
            closest = d2; person = r; closing = relative
        }
        guard let r = person else { return nil }
        let side = preferred(r, (r.pos.z - p.z) * dx - (r.pos.x - p.x) * dz, dx, dz, room)
        // A conversation already going on needs room to pass, never another line.
        if r.attention > 0 { r.passing = StreetReaction(dx: dx, dz: dz, side: side); return nil }
        let strength = min(1, 0.28 + 0.12 * closing + 0.025 * speed)
        let speaks = now >= nextLine
        let c = cos(r.heading), s = sin(r.heading)
        let across = (p.x - r.pos.x) * c + (p.z - r.pos.z) * s
        let lean = abs(across) > 0.08 ? across : -side * (dz * c - dx * s)
        r.reaction = StreetReaction(strength: strength, spoken: speaks, dx: dx, dz: dz, side: side, lean: lean < 0 ? -1 : 1)
        recent.append((r, now + 6))
        count += 1
        if !speaks { return nil }
        nextLine = now + brushEnd + 0.52
        let n = spoken
        spoken += 1
        let (line, plain) = lines[n % lines.count]
        let reply = n % 2 != 0 ? plain : r.deck ? "Tudo bem. Cuidado com o cais." :
            r.station != nil || r.purpose == .shopper ? "Tudo bem. A feira está cheia." :
            r.loop ? "Não foi nada. Boa viagem!" : plain
        return StreetBump(id: r.id, speaker: label(r), line: line, reply: reply, side: side, strength: strength)
    }
}

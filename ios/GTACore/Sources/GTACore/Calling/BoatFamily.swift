// Zebedeu and the two hired men, who stay in the boat ("no barco com os empregados", Marcos 1:20), and the nets that they mend.
import Foundation

final class BoatFamily {
    private struct Man { let id: Int; let figure: String; let palette: Int; let height, x, z, turn, phase: Double }
    static let firstPerson = -101
    private static let men = [
        Man(id: -101, figure: "anciao", palette: 6, height: 1.71, x: -0.72, z: 0.06, turn: .pi, phase: 0.4),
        Man(id: -102, figure: "pescador", palette: 3, height: 1.74, x: -2.02, z: 0.0, turn: 0, phase: 2.7),
        Man(id: -103, figure: "cordoeiro", palette: 1, height: 1.72, x: -2.95, z: -0.05, turn: 0.5, phase: 4.9),
    ]
    private var actors: [Int: PersonActor] = [:], looks: [Int: Double] = [:]
    private(set) var drawn: [DrawnPerson] = []
    var portraits: Set<String> = []

    init(_ catalog: PersonCatalog) {
        for m in Self.men { if let spec = catalog.people[m.figure] { actors[m.id] = PersonActor(PersonFigure(spec)) } }
    }
    func joints(of id: Int) -> [Mat4] { actors[id]?.joints ?? [] }

    func update(_ dt: Double, time: Double, boat: ZebedeeBoat, beach: CallingStage, eye: Vec2, brothers: [Disciple]) {
        drawn.removeAll(keepingCapacity: true)
        let away = distance(eye, Vec2(boat.pose.x, boat.pose.z))
        guard away < 110 else { return }
        let bow = heading(from: Vec2(boat.pose.x, boat.pose.z), to: { Vec2($0.x, $0.z) }(boat.point(1, 0, 0))), shore = heading(from: Vec2(0, 0), to: Vec2(-beach.out.x, -beach.out.z))
        let gone = brothers.filter { $0.duty != .working }
        for m in Self.men {
            guard let actor = actors[m.id] else { continue }
            let p = boat.point(m.x, ZebedeeBoat.planks * ZebedeeBoat.scale, m.z), here = Vec2(p.x, p.z)
            var along = bow + m.turn
            along += turnBetween(along, shore) * 0.5
            // They stop and watch the brothers go, then their hands go on.
            let left = gone.filter { distance($0.pos, here) < 30 && $0.duty != .following }
            let watched = left.first.map { turnBetween(along, heading(from: here, to: $0.pos)) } ?? 0.25 * sin(time * 0.4 + m.phase)
            let look = mix(looks[m.id] ?? 0, clamp(watched, -1, 1), 1 - exp(-4 * dt))
            looks[m.id] = look
            actor.update(FigureState(at: p, height: m.height, build: 1, heading: along + 0.35 * look, time: time, phase: m.phase, look: look,
                                     gesture: left.isEmpty && sin(time * 0.43 + m.phase) > -0.75 ? .work : .idle, isNear: away < 11),
                         dt: dt, distance: away, portrait: portraits.contains(m.figure))
            drawn.append(DrawnPerson(id: m.id, figure: m.figure, palette: m.palette, position: p, heading: along, level: actor.level, root: actor.root, basket: nil))
        }
    }

    private func palms(_ id: Int) -> Point3? {
        guard let a = actors[id], a.level >= 0 else { return nil }
        let l = a.joint(14), r = a.joint(26), p = a.root.point(Float3(Float((l.x + r.x) / 2), Float((l.y + r.y) / 2), Float((l.z + r.z) / 2)))
        return Point3(x: Double(p.x), y: Double(p.y), z: Double(p.z))
    }

    /// One net between the father and a hired man, one between the brothers, which stays over the boards when they leave.
    func net(_ boat: ZebedeeBoat, _ beach: CallingStage, time: Double, fine: Bool, brothers: [Disciple], eye: Vec2) -> [CordSegment] {
        let away = distance(eye, Vec2(boat.pose.x, boat.pose.z))
        guard away < 75 else { return [] }
        let isFine = fine && away < 22, side = boat.beachSide(beach), over = Vec2(-beach.out.x * 0.9, -beach.out.z * 0.9), low = boat.deck
        var out: [CordSegment] = []
        if let a = palms(-101), let b = palms(-102) { out += RoundNet.drape(a, b, hang: 0.62, away: over, time: time, fine: isFine, floor: low) }
        let pair = [Disciple.Name.tiago, .joao].map { n in brothers.first { $0.name == n && $0.duty == .working }?.body.points.grip }
        if let a = pair[0], let b = pair[1] { out += RoundNet.drape(a, b, hang: 0.66, away: over, time: time, fine: isFine, floor: low) }
        else { out += RoundNet.drape(boat.point(0.55, 0.78, side * 0.72), boat.point(1.95, 0.8, side * 0.62), hang: 0.6, away: Vec2(-over.x * 0.9, -over.z * 0.9), time: 0, fine: isFine, floor: low) }
        return out
    }
}

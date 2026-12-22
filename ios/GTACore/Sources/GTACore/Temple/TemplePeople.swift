// The people of the court, the pilgrims beyond the parapets and the door they leave by: port of src/templo/people.ts,
// src/templo/pilgrims.ts and the timing of src/templo/east-door.ts. Nobody is ever touched: when hands go on a table or
// a seat, those at it rise and step clear before it moves, and once it is over they leave by the east.
import Foundation

public final class TemplePerson {
    public enum Mode: Sendable { case home, away, watch, leave, gone }

    public let spot: TempleCourt.Person
    public internal(set) var pos: Vec2
    public internal(set) var heading: Double
    public internal(set) var speed = 0.0
    public internal(set) var stride: Double
    public internal(set) var mode = Mode.home
    /// 1 on the seat, 0 on his feet.
    public internal(set) var seated: Double
    public internal(set) var look = 0.0
    var work: Gesture
    var path: [Vec2] = []
    var wait: Double
    var focus: Vec2?
    /// At the far end of the stroll.
    var isOut = false

    init(_ spot: TempleCourt.Person) {
        self.spot = spot
        (pos, heading, stride, seated) = (spot.at, spot.heading, Double(spot.model) * 1.7, spot.seated ? 1 : 0)
        work = spot.role == .changer ? .work : spot.role == .seller ? .serve : .idle
        wait = spot.stroll == nil ? 0 : 2 + Double(spot.model % 5)
    }

    /// He keeps at his trade while he sits or stays in his place.
    public var gesture: Gesture { seated > 0.5 || mode == .home ? work : .idle }
}

public final class TemplePeople {
    static let radius = 0.3
    private static let rise = 0.45, walk = 1.25, hurry = 2.05, stroll = 0.62

    public let people: [TemplePerson]
    private let pieces: [String: TempleCourt.Furniture]
    private let columns: [TempleObstacle]
    /// Those who leave start one after the other, so that they do not walk in one clump.
    private var queue = 0.0

    init(_ court: TempleCourt) {
        people = court.people.map(TemplePerson.init)
        pieces = Dictionary(uniqueKeysWithValues: (court.tables + court.chairs).map { ($0.id, $0) })
        columns = court.columns.map { TempleObstacle(at: $0.at, radius: $0.radius) }
    }

    private func at(_ anchor: String) -> [TemplePerson] { people.filter { $0.spot.anchor == anchor && $0.mode != .gone } }

    /// Hands are on this piece: whoever is at it rises and steps clear of where it stands.
    func alarm(_ anchor: String) {
        let f = pieces[anchor]!
        for p in at(anchor) where p.mode == .home {
            let dx = p.pos.x - f.at.x, dz = p.pos.z - f.at.z, d = max(hypot(dx, dz), 1e-9)
            // Off the seat, forward and to one side.
            p.path = [p.spot.role == .seller ? f.point(1.25, -2) : Vec2(p.pos.x + dx / d * 1.9, p.pos.z + dz / d * 1.9)]
            (p.mode, p.wait, p.focus, p.work) = (.away, p.seated > 0 ? Self.rise : 0.18, f.at, .idle)
        }
    }

    /// The piece went over: those who were at it leave after a breath, and everyone near turns to look.
    func flipped(_ anchor: String) {
        let f = pieces[anchor]!
        for p in at(anchor) { leave(p, after: 1.1 + 0.5 * queue); queue += 1 }
        for p in people where p.mode == .home && distance(p.pos, f.at) <= 13 {
            p.focus = f.at
            if p.spot.role == .pilgrim { (p.mode, p.wait, p.path) = (.watch, 7, []) }
        }
    }

    /// Everyone who was selling or buying goes; the pilgrims stay and look at the one speaking.
    func finale(_ speaker: Vec2) {
        for p in people where p.mode != .gone {
            if p.spot.role == .pilgrim {
                (p.mode, p.wait, p.path, p.focus) = (.watch, .infinity, [], speaker)
            } else if p.mode != .leave {
                leave(p, after: 0.4 + 0.45 * queue)
                queue += 1
            }
        }
    }

    private func leave(_ p: TemplePerson, after wait: Double) {
        typealias C = TempleCourt
        let lane = C.exit.at.z + Double(p.spot.model % 3 - 1) * 0.9
        (p.mode, p.wait, p.work, p.focus) = (.leave, wait, .idle, nil)
        p.path = [Vec2(C.hx - C.portico - 1.2, lane), Vec2(C.eastStop + 1.2, lane), Vec2(C.hx + 8, lane + 1.5)]
    }

    /// True once nobody sits on the piece or stands where it would fall. A changer is always clear of his table.
    func isReady(_ anchor: String) -> Bool {
        let f = pieces[anchor]!
        return f.kind == .table || at(anchor).allSatisfy { $0.spot.role != .seller || ($0.seated < 0.05 && distance($0.pos, f.at) > 1.35) }
    }

    var bodies: [TempleObstacle] { people.filter { $0.mode != .gone }.map { TempleObstacle(at: $0.pos, radius: Self.radius) } }

    func update(_ dt: Double, hero: Vec2, _ movable: [TempleObstacle]) {
        let around = columns + movable + [TempleObstacle(at: hero, radius: 0.34)]
        for p in people where p.mode != .gone { move(p, dt, around) }
    }

    private func move(_ p: TemplePerson, _ dt: Double, _ around: [TempleObstacle]) {
        var goal: Vec2?, pace = Self.walk
        p.wait = max(0, p.wait - dt)
        switch p.mode {
        case .away, .leave:
            if p.seated > 0 { p.seated = max(0, p.seated - dt / Self.rise) }
            if p.wait <= 0 && p.seated <= 0 { (goal, pace) = (p.path.first, p.mode == .away ? Self.hurry : Self.walk + 0.25) }
            if goal == nil && p.mode == .leave && p.wait <= 0 { (p.mode, p.speed) = (.gone, 0); return }
        case .watch:
            if p.wait <= 0 { (p.mode, p.focus, p.wait) = (.home, nil, 3) }
        default:
            if let end = p.spot.stroll, p.wait <= 0 {
                if p.path.isEmpty { p.path = [p.isOut ? p.spot.at : end] }
                (goal, pace) = (p.path[0], Self.stroll)
            }
        }
        var v = Vec2(0, 0)
        if let goal {
            let d = distance(goal, p.pos)
            if d < 0.22 {
                p.path.removeFirst()
                if p.mode == .home { p.isOut.toggle(); p.wait = 5 + Double(p.spot.model % 4) * 1.5 }
            } else {
                v = Self.steer(p.pos, Vec2((goal.x - p.pos.x) / d, (goal.z - p.pos.z) / d), around)
                let l = max(hypot(v.x, v.z), 1e-9), speed = min(pace, d / max(dt, 1e-3))
                v = Vec2(v.x / l * speed, v.z / l * speed)
            }
        }
        let speed = hypot(v.x, v.z), moved = speed * dt, walks = moved > 1e-4
        p.pos = Vec2(p.pos.x + v.x * dt, p.pos.z + v.z * dt)
        p.speed += (speed - p.speed) * min(1, dt * 9)
        p.stride += moved * 2 * .pi / (1.03 * p.spot.height / 1.73)
        let face = walks ? atan2(v.x, -v.z) : p.mode == .home ? (p.spot.stroll == nil ? p.spot.heading : p.heading) : p.focus.map { GTACore.heading(from: p.pos, to: $0) } ?? p.heading
        p.heading += clamp(wrapped(face - p.heading), -dt * (walks ? 7 : 3.2), dt * (walks ? 7 : 3.2))
        // The head goes first to what is happening; the body follows only once he has stopped to watch.
        let want = p.focus.map { clamp(wrapped(GTACore.heading(from: p.pos, to: $0) - p.heading) / 0.9, -1, 1) } ?? 0
        p.look += (want - p.look) * min(1, dt * 5)
    }

    /// Pushed off what stands in the way, and slid along it.
    private static func steer(_ p: Vec2, _ straight: Vec2, _ around: [TempleObstacle]) -> Vec2 {
        var v = straight
        for o in around {
            let ox = p.x - o.at.x, oz = p.z - o.at.z, d = hypot(ox, oz), keep = o.radius + radius + 0.55
            if d >= keep || d < 1e-4 { continue }
            let w = (keep - d) / keep, side = ox * v.z - oz * v.x >= 0 ? 1.1 : -1.1
            let push = Vec2((ox * 2.2 - oz * side) / d * w, (oz * 2.2 + ox * side) / d * w)
            v = Vec2(v.x + push.x, v.z + push.z)
        }
        return v
    }
}

/// Quiet traffic in the outer galleries, behind the parapets: each person walks a loop with two straight sides.
/// They are not counted by the episode and have no part in it.
public struct GalleryPilgrim: Sendable {
    public enum Side: String, CaseIterable, Sendable {
        case south, east
        fileprivate var loop: (half: Double, radius: Double, pace: Double, offsets: [Double]) {
            self == .south ? (5.40, 1.82, 0.86, [0, 1.22, 10.4, 19.2, 26.9]) : (6.58, 2.22, 0.97, [3.3, 4.68, 17.5, 28.7])
        }
    }
    public let pos: Vec2
    public let heading, height, build, speed, stride, look: Double

    init(_ side: Side, _ index: Int, time: Double) {
        let (half, radius, pace, offsets) = side.loop, straight = 2 * half, arc = Double.pi * radius
        let walked = offsets[index] + pace * time, along = walked.truncatingRemainder(dividingBy: 2 * (straight + arc))
        let back = along >= straight + arc, sign = back ? -1.0 : 1, s = back ? along - straight - arc : along
        let turn = max(0, s - straight) / radius
        let u = sign * (min(s, straight) - half + radius * sin(turn)), v = -sign * radius * cos(turn), a = sign * cos(turn), b = sign * sin(turn)
        (pos, heading) = side == .south ? (Vec2(u, 29.65 + v), atan2(a, -b)) : (Vec2(34.45 - v, TempleCourt.exit.at.z + u), atan2(-b, -a))
        (height, build, speed) = (1.60 + Double(index * 37 % 19) / 100, 0.95 + 0.03 * Double(index % 4), pace)
        stride = walked * 2 * .pi / (1.03 * height / 1.73)
        look = sin(0.61 * time + Double(index)) * 0.28
    }

    /// Three on each side, as the web version draws on a phone.
    static let places: [(side: Side, index: Int)] = Side.allCases.flatMap { side in (0..<3).map { (side, $0) } }
}

/// The two leaves at the end of the east way. They open for those who leave, and close behind them.
public struct TempleDoor {
    /// 0 closed, 1 open.
    public private(set) var open = 0.0
    private var progress = 0.0, hold = 0.0
    /// Hinges, north and south, and how far a leaf turns.
    static let hinges = [-1.0, 1].map { Vec2(TempleCourt.eastStop + 0.17, TempleCourt.exit.at.z + $0 * half) }
    static let half = TempleCourt.exit.half - 0.24, swing = 94 * Double.pi / 180

    mutating func update(_ dt: Double, _ people: [TemplePerson]) {
        guard dt > 0 else { return }
        let stop = TempleCourt.eastStop
        let near = people.filter { $0.mode == .leave && $0.pos.x >= stop - 2.5 && $0.pos.x <= stop + 0.77 + Self.half && abs($0.pos.z - TempleCourt.exit.at.z) <= 3 }
        // Open before the first walker gets here, and through the short gaps of the group.
        if near.isEmpty {
            progress = max(0, progress - max(0, dt - hold) / 1.24)
            hold = max(0, hold - dt)
        } else {
            hold = 0.88
            progress = near.contains { $0.pos.x >= stop - 0.55 } ? 1 : min(1, progress + dt / 0.96)
        }
        open = ease(progress)
    }
}

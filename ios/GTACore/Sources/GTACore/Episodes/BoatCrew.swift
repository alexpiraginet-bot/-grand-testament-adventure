// Those who go out in the skiff with him. They come over the plank one after the other, have a place in the boat, row, bail and wake
// him, and stay aboard until the boat lies at its ropes again, also when the mission that brought them is over. The four come when they
// are with him; otherwise two fishermen of the pier.
import Foundation

/// One of them. His place is in metres along the hull, so that he goes with the boat on every wave.
final class Shipmate {
    /// Towards the bow, up, to starboard, and clockwise from the bow where he looks.
    struct Spot: Equatable {
        var ahead, up, aside, facing: Double
        var sits = false
        init(_ ahead: Double, _ aside: Double, facing: Double = 0, up: Double = 0.165, sits: Bool = false) {
            (self.ahead, self.up, self.aside, self.facing, self.sits) = (ahead, up, aside, facing, sits)
        }
        var flat: Vec2 { Vec2(ahead, aside) }
    }
    enum Task: Equatable { case none, row, bail, wake(Point3) }

    let friend: Disciple?, man: StagedPerson?
    private unowned let ride: BoatRide
    private(set) var at: Spot
    var task = Task.none
    private var way: [Spot] = [], from: Spot, facing = 0.0, sitting = 0.0, reached = 0.0, beat: Double
    /// He throws what is in the bucket: where from, and to which side.
    var onThrow: ((Point3, Double) -> Void)?
    /// How fast he works, 1 at rest and more when he is called to it.
    var haste = 1.0

    init(_ friend: Disciple?, _ man: StagedPerson?, _ ride: BoatRide, at: Spot, beat: Double) {
        (self.friend, self.man, self.ride, self.at, from, self.beat) = (friend, man, ride, at, at, beat)
        facing = at.facing
        sitting = at.sits ? 1 : 0
        man?.stop()
        man?.isCarried = true
        man?.isSolid = false
        show(0)
    }

    var isStill: Bool { way.isEmpty }
    var pos: Point3 { ride.point(at.ahead, at.up, at.aside) }

    func go(_ spots: [Spot]) {
        if way.last ?? at == spots.last { return }
        (way, from) = (spots, at)
        reached = 0
    }
    /// He is there at once.
    func put(_ s: Spot) { (at, from, way, facing, sitting) = (s, s, [], s.facing, s.sits ? 1 : 0) }

    func update(_ dt: Double) {
        beat += dt * haste
        var pace = 0.0
        if let to = way.first {
            sitting = max(0, sitting - dt / 0.8)
            if sitting <= 0 {
                let length = max(0.01, distance(from.flat, to.flat)), dir = atan2(to.aside - from.aside, to.ahead - from.ahead)
                facing += turnBetween(facing, dir) * (1 - exp(-7 * dt))
                pace = 0.95 * (abs(turnBetween(facing, dir)) < 0.9 ? 1 : 0.35)
                reached += pace * dt
                let k = min(1, reached / length)
                (at.ahead, at.up, at.aside) = (mix(from.ahead, to.ahead, k), mix(from.up, to.up, smoothstep(k, 0.15, 0.85)), mix(from.aside, to.aside, k))
                if k >= 1 { (from, reached, at) = (to, 0, to); way.removeFirst() }
            }
        } else {
            facing += turnBetween(facing, at.facing) * (1 - exp(-6 * dt))
            sitting = clamp(sitting + (at.sits && abs(turnBetween(facing, at.facing)) < 0.3 ? dt : at.sits ? 0 : -dt) / 0.9)
        }
        show(pace)
        work(dt)
    }

    /// Body, seat and hands of this moment.
    private func show(_ pace: Double) {
        let p = pos, heading = ride.thwart.heading + facing, isAtWork = way.isEmpty && sitting <= 0
        if let e = friend?.errand {
            e.pace = pace
            e.seat = sitting > 0 ? .init(weight: ease(sitting), surface: Self.bench, inset: Self.inset) : nil
            (e.gesture, e.care) = (nil, nil)
            guard isAtWork else { return }
            switch task {
            case .none: break
            case .row: e.gesture = HandGesture(reach: 0.52, lift: 0.25, oars: ride.oars.wrists)
            case .bail: let k = scoop; e.gesture = HandGesture(reach: 0.42 + 0.3 * k.out, lift: 0.02 + 0.46 * k.up)
            case .wake(let on): e.care = CareHold(.lay, weight: 1, knee: 1, point: on, fingers: nil, gaze: on)
            }
        } else if let man {
            let low = ease(sitting), back = Self.inset * low, h = heading
            man.carry(to: Vec2(p.x - sin(h) * back, p.z + cos(h) * back), y: p.y, heading: h, speed: pace, 0.0)
            if way.isEmpty && at.sits != man.posture.isLow, task == .none || !at.sits { man.take(at.sits ? .seated(Self.bench) : .standing) }
            if !way.isEmpty, man.posture.isLow { man.take(.standing) }
            man.isBusy = isAtWork && task == .bail
            if isAtWork, task == .row, ride.oars.pair.allSatisfy(\.isShown) {
                man.reach(true, to: ride.oars.pair[0].palm)
                man.reach(false, to: ride.oars.pair[1].palm)
            } else if isAtWork, case .wake(let on) = task { man.reach(false, to: on); if man.posture != .oneKnee { man.take(.oneKnee) } } else {
                man.letGo()
                if man.posture == .oneKnee { man.take(.standing) }
            }
        }
    }
    static let bench = 0.4, inset = 0.457

    /// Down into the water of the hull, up, and out over the side.
    private var scoop: (up: Double, out: Double) {
        let t = (beat / Self.round).truncatingRemainder(dividingBy: 1)
        return (smoothstep(t, 0.34, 0.62) - smoothstep(t, 0.8, 1), smoothstep(t, 0.6, 0.74) - smoothstep(t, 0.8, 1) + 0.5 * (1 - smoothstep(t, 0, 0.2)) * smoothstep(t, 0, 0.1))
    }
    private static let round = 1.5
    /// How far the jar is tipped.
    var pour: Double { task == .bail && isStill ? scoop.out : 0 }
    private var last = 0.0
    private func work(_ dt: Double) {
        let t = (beat / Self.round).truncatingRemainder(dividingBy: 1)
        defer { last = t }
        guard task == .bail, isStill, sitting <= 0, last < 0.7, t >= 0.7, let from = bucket else { return }
        onThrow?(from, ride.thwart.heading + facing)
    }
    /// Between his hands.
    var bucket: Point3? {
        guard task == .bail, isStill, sitting <= 0 else { return nil }
        if let friend { return friend.body.points.grip }
        let p = pos, h = ride.thwart.heading + facing, k = scoop
        return Point3(x: p.x + sin(h) * (0.36 + 0.1 * k.out), y: p.y + 0.78 + 0.25 * k.up, z: p.z - cos(h) * (0.36 + 0.1 * k.out))
    }
}

/// Everybody aboard but him, and the waves that a scene wants.
final class BoatCrew: StreetScene {
    typealias Spot = Shipmate.Spot
    private enum Coming { case walking(Double), aboard }
    private struct Member { let friend: Disciple?, man: StagedPerson?, seat: Spot, way: [Spot]; var mate: Shipmate?; var since = 0.0 }

    /// Where they step on the plank, and how they come from there to the middle of the boat.
    static let plank = Vec2(23.7, 356.35)
    private static let gate = Spot(0.44, -0.5, facing: .pi / 2, up: 0.46)
    static let oars = Spot(0.44, 0, up: 0.407)
    /// On the way out: two behind him, two before the mast who look at him. The first rows later, the last sits nearest to the stern.
    private static let first = (Spot(-0.56, 0.5, sits: true), [Spot(-0.25, -0.3)]), last = (Spot(-0.56, -0.5, sits: true), [Spot]())
    private static let bow = [(Spot(1.33, -0.48, facing: .pi, sits: true), [Spot]()), (Spot(1.33, 0.48, facing: .pi, sits: true), [Spot(1.2, -0.42)])]
    private static let looks = [StageLook("estivador", "pescador", palette: 5, height: 1.76), StageLook("oleiro", palette: 2, height: 1.7)]
    private static let ashore = [Vec2(24.1, 350.2), Vec2(24.95, 348.4)]

    private var members: [Member] = [], sinceLast = 9.0, isOver = false
    /// Waves of the scene that is open, against those that the wind makes.
    var sea: Double?
    let spray = Spray()

    private var ride: BoatRide? { game.ride }
    /// They are called to the boat, or in it.
    var isMustered: Bool { !members.isEmpty && !isOver }
    /// Nobody is on the pier or on the plank any more.
    var isAboard: Bool { !members.isEmpty && members.allSatisfy { $0.mate?.isStill == true } }
    /// Who rows, who bails at his side, and who bails in the bow when they are four.
    var rower: Shipmate? { members.first?.mate }
    var second: Shipmate? { members.count > 1 ? members.last?.mate : nil }
    var third: Shipmate? { members.count > 3 ? members[2].mate : nil }
    var all: [Shipmate] { members.compactMap(\.mate) }

    // MARK: Orders of a mission

    /// The two of the pier stand there from the beginning, so that nobody comes out of nothing.
    func meet() {
        guard members.isEmpty else { return }
        for i in 0..<max(0, 2 - friends.count) { hire(i) }
    }
    private var friends: [Disciple] {
        let four = (game.calling?.present ?? []).filter { $0.duty == .following }
        return [Disciple.Name.simao, .andre, .tiago, .joao].compactMap { n in four.first { $0.name == n } }
    }
    @discardableResult
    private func hire(_ i: Int) -> StagedPerson? {
        guard let stage else { return nil }
        let who = stage.enter("barco/\(i + 1)", Self.looks[i], at: Self.ashore[i], heading: 3.6)
        who?.watches = .hero
        return who
    }

    /// They go to the boat, or sit in it already.
    func muster(isSudden: Bool) {
        guard let ride else { return }
        isOver = false
        if members.isEmpty {
            let friends = friends
            let all: [(Disciple?, StagedPerson?)] = friends.map { ($0, nil) } + (0..<max(0, 2 - friends.count)).compactMap { i in hire(i).map { (nil, $0) } }
            for (i, who) in all.enumerated() {
                let place = i == 0 ? Self.first : i == all.count - 1 ? Self.last : Self.bow[(i - 1) % 2]
                members.append(Member(friend: who.0, man: who.1, seat: place.0, way: place.1))
            }
            for i in members.indices where !isSudden { walk(i) }
        }
        if isSudden { for i in members.indices where members[i].mate == nil { embark(i, ride).put(members[i].seat) } }
        for m in members { m.mate?.task = .none; m.mate?.go([m.seat]) }
    }
    /// The mission is over. They sit down, and get off with him.
    func release() {
        isOver = true
        sea = nil
        ride?.pilot.waits = false
        for i in members.indices {
            if let mate = members[i].mate { mate.task = .none; mate.haste = 1; mate.go([members[i].seat]) } else { letGo(i) }
        }
        members.removeAll { $0.mate == nil }
    }
    private func letGo(_ i: Int) {
        members[i].friend?.errand = nil
        if let man = members[i].man { goHome(man) }
    }
    private func goHome(_ man: StagedPerson) {
        (man.isCarried, man.isSolid, man.isBusy, man.watches) = (false, true, false, .nobody)
        if man.posture.isLow { man.take(.standing) }
        man.go(to: Vec2(6, 326), pace: 1.1, within: 1.2)
        man.leavesAtGoal = true
    }

    private func walk(_ i: Int) {
        members[i].friend?.errand = Errand(.walk(to: Self.plank, pace: 1.6, facing: 1.5 * .pi))
        members[i].man?.go(to: Self.plank, pace: 1.3, within: 0.5, facing: 1.5 * .pi)
    }
    @discardableResult
    private func embark(_ i: Int, _ ride: BoatRide) -> Shipmate {
        let m = members[i], p = m.friend?.pos ?? m.man?.pos ?? Self.plank, y = m.friend?.y ?? m.man?.y ?? 0.9
        let q = ride.pose.rotation.inverse.turning(Point3(x: p.x - ride.pose.x, y: y - ride.pose.y, z: p.z - ride.pose.z))
        if let friend = m.friend {
            // He is moved by the boat from here on, also when the mission is over.
            let e = Errand(.held { [weak self, weak friend, unowned ride] in
                let mate = self?.members.first { $0.friend === friend }?.mate
                return (mate?.pos ?? ride.thwart.at, mate?.heading ?? ride.thwart.heading)
            })
            e.isAboard = true
            friend.errand = e
        }
        let mate = Shipmate(m.friend, m.man, ride, at: Spot(q.x, q.z, facing: .pi / 2, up: q.y), beat: Double(i) * 0.43)
        mate.onThrow = { [weak self] at, heading in self?.pour(at, heading) }
        members[i].mate = mate
        return mate
    }
    private func pour(_ at: Point3, _ heading: Double) {
        spray.burst(at: at, toward: heading, speed: 2.6, up: 1.5, spread: 0.35, count: 12, size: 0.022)
        game.did(.init(id: "ride:splash", at: Vec2(at.x, at.z), strength: 0.5))
    }

    // MARK: Every frame

    override func update(_ dt: Double, isFree: Bool) {
        spray.update(dt)
        let goal = sea ?? 1
        if abs(game.climate.swell - goal) > 0.001 { game.climate.swell += (goal - game.climate.swell) * (1 - exp(-dt / (goal > game.climate.swell ? 6 : 2.6))) } else if game.climate.swell != goal { game.climate.swell = goal }
        guard let ride, !members.isEmpty else { return }
        sinceLast += dt
        let isTied = ride.pilot.isSecured
        for i in members.indices {
            members[i].since += dt
            if let mate = members[i].mate { mate.update(dt); continue }
            guard !isOver else { continue }
            let p = members[i].friend?.pos ?? members[i].man?.pos ?? Self.plank
            // He left without them: they are in their places as soon as the boat is away from the pier.
            if !isTied { embark(i, ride).put(members[i].seat); continue }
            guard distance(p, Self.plank) < 0.75 || members[i].since > 22, sinceLast > 1.25 else { continue }
            sinceLast = 0
            embark(i, ride).go([Self.gate] + members[i].way + [members[i].seat])
        }
        if !isOver { ride.pilot.waits = ride.pilot.phase == .board && !isAboard } else { disembark(ride) }
    }

    /// Over the plank behind him, as soon as he is on the pier. In another town they step ashore behind his back.
    private func disembark(_ ride: BoatRide) {
        let isHome = ride.pilot.phase == .tied, isAway = !isHome && ride.pilot.phase == .ashore
        guard isHome || isAway else { return }
        if isAway || distance(game.hero.pos, Self.plank) > 26 {
            for m in members {
                if let d = m.friend { d.errand = nil; game.calling?.join(d, game.hero.pos) }
                if let man = m.man { stage?.leave(man, isSudden: true) }
            }
            members = []
            return
        }
        for i in members.indices {
            guard let mate = members[i].mate else { continue }
            let off = Spot(0.44, -2.45, facing: -.pi / 2, up: 0.9)
            if mate.isStill, distance(mate.at.flat, off.flat) < 0.05 {
                members[i].friend?.errand = nil
                members[i].mate = nil
                if let man = members[i].man { goHome(man) }
            } else if mate.isStill, sinceLast > 1.3, distance(game.hero.pos, Self.plank) > 0.9 || members[i].since > 60 {
                sinceLast = 0
                mate.go(members[i].way + [Self.gate, off])
            }
        }
        members.removeAll { $0.mate == nil }
    }
}

extension Shipmate { var heading: Double { ride.thwart.heading + facing } }

/// Drops that somebody throws or that a wave breaks over the side.
final class Spray {
    private struct Drop { var p, v: Point3; var left, size: Double }
    private var drops: [Drop] = [], dice = SeededRandom(91)
    var isEmpty: Bool { drops.isEmpty }

    func burst(at p: Point3, toward heading: Double, speed: Double, up: Double, spread: Double, count: Int, size: Double, wide: Double = 0.1) {
        for _ in 0..<count where drops.count < 420 {
            let a = heading + (dice.next() - 0.5) * 2 * spread, k = speed * (0.55 + 0.7 * dice.next()), side = (dice.next() - 0.5) * 2 * wide
            drops.append(Drop(p: Point3(x: p.x + cos(heading) * side, y: p.y + 0.05 * dice.next(), z: p.z + sin(heading) * side),
                              v: Point3(x: sin(a) * k, y: up * (0.5 + 0.8 * dice.next()), z: -cos(a) * k), left: 1.6, size: size * (0.4 + 0.8 * dice.next())))
        }
    }
    func update(_ dt: Double) {
        if drops.isEmpty { return }
        for i in drops.indices {
            drops[i].v.y -= 9.8 * dt
            let v = drops[i].v
            drops[i].p = Point3(x: drops[i].p.x + v.x * dt, y: drops[i].p.y + v.y * dt, z: drops[i].p.z + v.z * dt)
            drops[i].left -= dt
        }
        drops.removeAll { $0.left <= 0 || $0.p.y < -0.6 }
    }
    /// Long in the direction in which they fly.
    var goods: [StageGood] {
        drops.map { d in
            let speed = d.v.size, s = Float(d.size)
            return StageGood("Poço / gota", at: d.p, Rotation3.fromForward(speed > 0.01 ? Point3(x: d.v.x / speed, y: d.v.y / speed, z: d.v.z / speed) : Point3(x: 0, y: 0, z: -1)),
                             scale: Float3(s, s, s * Float(1 + 0.35 * speed)), tone: 0xe6f2f4)
        }
    }
}

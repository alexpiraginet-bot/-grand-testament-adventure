// Mark 1:32-34 in the days of the open world: when enough people have been healed for all to talk about it, those who are ill are
// brought to the door of the house of Simon at sunset. It happens once, and again when as many others have been healed.
import Foundation

final class SunsetCrowd {
    /// So many healings since the last evening bring the town to the door.
    static let rumour = 5
    private static let crowd = 8

    unowned let road: RoadOfMercy
    private var game: GameSimulation { road.game }
    private(set) var sick: [Encounter] = []
    private var town: [StagedPerson]?, isRead = false, isOver = false, wait = 0.0
    private lazy var home = game.world.physics.home(at: Vec2(-16.05, 246.15))

    init(_ road: RoadOfMercy) { self.road = road }

    /// The town talks about him, and the evening has not come yet.
    var isExpected: Bool { home != nil && road.healings - road.memory.evening >= Self.rumour }
    var door: Vec2? { home?.doorstep }
    var isOn: Bool { town != nil }
    /// The sun does not go down over them while he is there and some of them still wait.
    var holdsTheSun: Bool { town != nil && !isOver && home.map { distance($0.doorstep, game.hero.pos) < 45 } == true }

    func update(_ dt: Double, isFree: Bool) {
        guard let home, let stage = road.stage else { return }
        let away = distance(home.doorstep, game.hero.pos)
        if town == nil {
            wait -= dt
            guard isFree, isExpected, game.life.period == .sunset, away < 130, wait <= 0 else { return }
            wait = 1.5
            // They are there before he turns the corner, or when the game opens at this hour.
            if !road.isBegun || game.isUnseen(home.doorstep) { gather(home, stage) }
            return
        }
        // A mission has people of its own. The town comes back another evening.
        if game.episodes?.isRunning == true { close(stage); return }
        for e in sick { e.update(dt, mayBegin: isFree) }
        // Before the first of them calls him.
        if !isRead, away < Encounter.notice + 5 { isRead = true; road.quote("Mark.1.32"); road.quote("Mark.1.33") }
        let isDone = sick.allSatisfy { $0.phase == .over }
        if isDone, !isOver {
            isOver = true
            road.memory.evening = road.healings
            road.keep()
            road.quote("Mark.1.34", part: "Ele curou muitos que se achavam mal de diversas enfermidades, e expulsou muitos demônios.")
            for (i, p) in (town ?? []).enumerated() {
                p.hold(.praise)
                p.after(3.5 + 0.7 * Double(i)) { [weak p, weak self] in
                    guard let p, let self else { return }
                    p.hold(.rest)
                    (p.watches, p.faces) = (.nobody, .nobody)
                    p.go(to: self.road.places.farewell(from: p.pos, hero: self.game.hero.pos), pace: 1.2)
                    p.leavesAtGoal = true
                }
            }
        }
        if game.life.period != .sunset || away > 150 || isOver && !stage.people.contains(where: { $0.name.hasPrefix(Encounter.prefix + "porta/") }) { close(stage) }
    }

    private func gather(_ home: Dwelling, _ stage: Stage) {
        let door = home.doorstep, out = home.plan.rot
        // Three of different kinds, one of them tormented when there is one, each with room for him to come.
        var kinds = Set<Ailment>(), chosen: [Int] = [], numbers = road.memory.coming(), next = road.memory.next
        while numbers.count < 14 { numbers.append(next); next += 1 }
        for n in numbers {
            let kind = LifeStory.number(n).story.kind
            if chosen.count < 3, kind != .fever, !kinds.contains(kind) { kinds.insert(kind); chosen.append(n) }
        }
        var spots: [MercySpot] = []
        for r in [2.7, 3.4, 4.2, 5.0, 5.9] {
            for a in [0.95, -0.95, 0.1, 0.5, -0.5, 1.3, -1.3] where spots.count < chosen.count {
                // The front of a house looks along its own +z.
                let h = Double.pi - out + a, p = Vec2(door.x + sin(h) * r, door.z - cos(h) * r)
                if spots.allSatisfy({ distance($0.at, p) > 2.6 }), road.places.isRoomy(p, from: door) {
                    let kin = LifeStory.number(chosen[spots.count]).story.kin != nil ? road.places.beside(p, toward: door, 0.9...1.6) : nil
                    spots.append(MercySpot(at: p, heading: heading(from: p, to: door), lane: door, house: nil, beside: kin))
                }
            }
        }
        guard spots.count == chosen.count else { return }
        for (n, s) in zip(chosen, spots) { if let e = Encounter(road, n, s, isHeard: false) { sick.append(e) } }
        // The others stand at the sides, and the way through the street stays free.
        var people: [StagedPerson] = []
        for (i, p) in road.places.around(door, from: 4.4, to: 9.5, spots.flatMap { [$0.at, $0.beside].compactMap { $0 } }, Self.crowd).enumerated() {
            let look: StageLook = i % 5 == 4 ? .old(40 + i, woman: i % 2 == 0) : i % 2 == 0 ? .woman(41 + i) : .man(41 + i)
            guard let one = stage.enter(Encounter.prefix + "porta/\(i)", look, at: p, heading: heading(from: p, to: door), .standing, i % 3 == 0 ? .folded : .rest) else { continue }
            one.watches = .hero
            people.append(one)
        }
        town = people
        for (i, a) in [0.75, -0.75].enumerated() {
            let h = Double.pi - out + a * 1.9, p = Vec2(door.x + sin(h) * 1.7, door.z - cos(h) * 1.7)
            if stage.ground.isFree(p) { stage.lamp(Encounter.prefix + "porta/luz\(i)", at: p, heading: h) }
        }
        (isRead, isOver) = (false, false)
    }

    private func close(_ stage: Stage) {
        for e in sick where e.phase != .over { e.leave() }
        sick = []
        town = nil
        for p in stage.people where p.name.hasPrefix(Encounter.prefix + "porta/") { stage.leave(p, isSudden: game.isUnseen(p.pos)) }
        for i in 0..<2 { stage.lamp(Encounter.prefix + "porta/luz\(i)", at: nil) }
        // Who did not see it to the end finds them there another evening.
        wait = 4
    }
}

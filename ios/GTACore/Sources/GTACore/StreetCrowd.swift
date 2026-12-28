// The inhabitants of Capernaum and their life around the hero: port of `StreetCrowd` in src/residents.ts.
// The walk to the well with a neighbour is not here. The caravans of the region join through `Travellers`.
import Foundation

/// How many people move at once (src/simulation-settings.ts). It never changes who they are or where they live.
public enum StreetActivity: String, CaseIterable, Sendable {
    case light, high, ultra, max
    public var range: Double { [38, 70, 90, 118][index] }
    public var limit: Int { [40, 100, 156, 240][index] }
    private var index: Int { Self.allCases.firstIndex(of: self)! }
}

/// What to say on a button for the person in front of the hero.
public struct StreetOffer: Equatable, Sendable {
    public let resident: Int
    public let label: String
}

/// People of the crowd who are far away most of the time and take part in the street only near the hero.
protocol Travellers: AnyObject {
    var active: [Resident] { get }
    func update(_ player: Vec2, range: Double, dt: Double, companions: [Companion])
}

public final class StreetCrowd {
    /// Everybody, by id. About a thousand; only the ones in `near` move.
    public let people: [Resident]
    /// The people simulated and drawn now, nearest first.
    public private(set) var near: [Resident] = []
    public var activity: StreetActivity {
        didSet { if activity != oldValue { last = Vec2(.infinity, .infinity) } }
    }

    /// A scene in the dead of night sends the street to bed: nobody is seen, heard or stands in the way.
    var isAsleep = false

    /// Whoever is behind the camera gives way to those before it when there are too many. Not in the web version.
    public var favoursView = false
    /// They need a moment to start and to stop, as `StreetMotion.hasMass`.
    var hasMass: Bool { get { motion.hasMass } set { motion.hasMass = newValue } }

    private let bodies = StreetNeighbours()
    private let space: StreetSpace
    private let motion: StreetMotion
    /// How much the rain hurries those who walk, from 0 to 1.
    var hurry: Double { get { motion.hurry } set { motion.hurry = newValue } }
    private let contact: StreetContact
    private let selection: Selection
    /// Whoever of them shows the hero the way to a well.
    public let guide: WellGuide
    private let travellers: Travellers?
    /// The people of the streets, without the travellers behind them in `people`.
    private let residents: Int
    /// Who is at home at this hour (Home/StreetHours.swift): nobody meets, sees or walks around him. Not in the web version.
    private var atHome: Set<Int> = []
    /// Who walks home or comes from there (Home/WayHome.swift).
    var onTheWay: Set<Int> = []
    /// Who has come to the hero (Game/StreetCircle.swift).
    var guests: Set<Int> = []
    /// The hour that the streets live by.
    var hour: Double?
    /// Who sells at each stall.
    private(set) lazy var keepers = Dictionary(people.prefix(residents).compactMap { r in r.station.map { ($0.id, r.id) } }) { a, _ in a }
    var villagers: Int { residents }
    private var last = Vec2(.infinity, .infinity)
    /// Who turns his shoulder to him in a narrow gap, and for how long still.
    private var squeezed: Resident? { get { contact.squeezed } set { contact.squeezed = newValue } }
    private var squeezing = 0.0
    private var neighbours: [Resident] = [], ranked: [Resident] = []
    private var distances: [Double]

    private final class Selection {
        var on: [Bool]
        init(_ n: Int) { on = [Bool](repeating: false, count: n) }
    }

    public convenience init(_ plan: StreetPlan, wardrobes: [Wardrobe] = Wardrobe.all, activity: StreetActivity = .light) {
        self.init(plan, wardrobes, activity) { _, _, _ in nil }
    }

    /// `join` appends the travellers to the people.
    init(_ plan: StreetPlan, _ wardrobes: [Wardrobe], _ activity: StreetActivity, join: (StreetSpace, StreetNeighbours, inout [Resident]) -> Travellers?) {
        self.activity = activity
        let space = StreetSpace(plan), bodies = bodies
        var people = RoutinePlanner(plan, wardrobes, space, bodies).cast()
        residents = people.count
        travellers = join(space, bodies, &people)
        let selection = Selection(people.count)
        self.space = space
        self.people = people
        self.selection = selection
        distances = [Double](repeating: 0, count: people.count)
        motion = StreetMotion(space, bodies, people, plan.harbor)
        guide = WellGuide(space, bodies, plan.market) { selection.on[$0.id] }
        let harbor = plan.harbor
        contact = StreetContact(bodies, isNear: { selection.on[$0.id] }, label: Self.label) { r, side, dx, dz in
            let x = r.pos.x - dz * side * 0.63, z = r.pos.z + dx * side * 0.63
            if bodies.blocked(x, z, heroRadius) { return false }
            if r.deck { return harbor?.deckHeight(x, z) != nil }
            // The hero may use the approaches reserved for conversations, stalls and the story.
            if !space.blocked(Vec2(x - 0.46 * dx, z - 0.46 * dz), Vec2(x + 0.46 * dx, z + 0.46 * dz), vendor: true) { return true }
            if r.station != nil || r.loop { return false }
            // A narrow aisle may only fit both shoulders if the walker steps across.
            let q = Vec2(r.pos.x + dx * stepAhead + dz * side * shortStep, r.pos.z + dz * stepAhead - dx * side * shortStep)
            let gap = bodyRadius + heroRadius + 0.01 - shortStep
            let h = Vec2(r.pos.x - dz * side * gap, r.pos.z + dx * side * gap)
            return !space.blocked(h, h, vendor: true) && space.clear(r.pos, q) && space.clear(q, r.route[r.next])
        }
        guide.isLed = { [unowned self] in isLed($0) }
    }

    /// Advances everybody near the hero. `eye` is the camera on the ground plane; people avoid standing between it and
    /// the hero. `inLane` is false while the hero is above the street, on a roof. `way`: how far a rider needs the street free.
    public func update(player: Vec2, dt: Double, companions: [Companion] = [], eye: Vec2? = nil, inLane: Bool = true, way: Vec2? = nil) {
        let range = activity.range
        if squared(last, player) > 2.8 * 2.8 || !last.x.isFinite {
            last = player
            neighbours = people.prefix(residents).filter { !atHome.contains($0.id) && squared(player, $0.pos) < (range + 14) * (range + 14) }
        }
        ranked.removeAll(keepingCapacity: true)
        for r in neighbours {
            let d = squared(player, r.pos)
            if d >= range * range { continue }
            distances[r.id] = d
            ranked.append(r)
        }
        let step = dt.isFinite ? max(0, min(dt, 0.105)) : 0
        contact.tick(player, step)
        squeezing = max(0, squeezing - step)
        if squeezing == 0 { squeezed = nil }
        let guided = guide.actor
        guide.tick(player, step, others: companions, inLane: inLane)
        if let travellers {
            travellers.update(player, range: range, dt: step, companions: companions)
            for r in travellers.active {
                let d = squared(player, r.pos)
                distances[r.id] = d
                if d < range * range { ranked.append(r) }
            }
        }
        if isAsleep { ranked.removeAll(keepingCapacity: true) }
        if favoursView, let eye {
            let dx = player.x - eye.x, dz = player.z - eye.z
            for r in ranked where distances[r.id] > 64 && (r.pos.x - eye.x) * dx + (r.pos.z - eye.z) * dz < 0 { distances[r.id] *= 6 }
        }
        // Prefer the previous occupant at the edge of a full budget, so distant people do not flicker.
        func order(_ r: Resident) -> Double { distances[r.id] * (selection.on[r.id] ? 0.95 : 1) }
        ranked.sort { a, b in
            let x = order(a), y = order(b)
            return x == y ? a.id < b.id : x < y
        }
        for r in near { selection.on[r.id] = false }
        near.removeAll(keepingCapacity: true)
        motion.frame(player, step, companions, eye: eye, inLane: inLane, way: way)
        for (i, r) in ranked.prefix(activity.limit).enumerated() {
            let d2 = distances[r.id]
            near.append(r)
            selection.on[r.id] = true
            r.lod = d2 < 100 && i < 12 ? 0 : d2 < 23 * 23 && i < 40 ? 1 : 2
            if step > 0 && r !== guided && !isLed(r) { motion.update(r, step, distance2: d2) }
        }
        // The travellers just outside the visible range walk on.
        if step > 0, let travellers { for r in travellers.active where !selection.on[r.id] { motion.update(r, step, distance2: distances[r.id]) } }
    }

    public func isHome(_ id: Int) -> Bool { atHome.contains(id) }
    /// Something else than his errand moves him now.
    func isLed(_ r: Resident) -> Bool { onTheWay.contains(r.id) || guests.contains(r.id) }

    /// Home for the night, or out again. It waits while somebody stands where he would come out.
    func send(_ r: Resident, home: Bool) {
        guard home != atHome.contains(r.id), home || !bodies.blocked(r.pos.x, r.pos.z, 0) else { return }
        if home { atHome.insert(r.id); bodies.remove(r); neighbours.removeAll { $0 === r } } else { atHome.remove(r.id); bodies.add(r); last = Vec2(.infinity, .infinity) }
    }

    func place(_ r: Resident, at p: Vec2) { if atHome.contains(r.id) { r.pos = p } else { bodies.move(r, to: p) } }
    func isTaken(_ p: Vec2) -> Bool { bodies.blocked(p.x, p.z, 0) }
    func around(_ p: Vec2, _ range: Double, except r: Resident?, into list: inout [Resident]) { bodies.collect(p, range, except: r, into: &list) }
    /// Somebody may stand there: not before a door or a stall, nor where people walk by.
    func isRoom(_ p: Vec2) -> Bool { space.clear(p, p) }
    func ground(_ p: Vec2) -> Double { space.height(p) }
    /// He could go on from there with what he was doing.
    func goesOn(_ r: Resident, from p: Vec2) -> Bool { r.route.indices.contains(r.next) && space.clear(p, r.route[r.next]) }

    // MARK: Contact with the hero

    /// The hero's intended step, bent around the shoulders in the way.
    public func pass(_ p: Vec2, dx: Double, dz: Double) -> Vec2 { contact.pass(p, dx, dz) }

    /// Whoever stands in a gap so narrow that neither can step aside: they turn their shoulders, and he passes.
    func squeeze(_ p: Vec2, _ dx: Double, _ dz: Double) {
        let reach = residentRadius + heroRadius + 0.12
        squeezed = near.filter { distance($0.pos, p) < reach && ($0.pos.x - p.x) * dx + ($0.pos.z - p.z) * dz > 0 }.min { distance($0.pos, p) < distance($1.pos, p) }
        squeezing = squeezed == nil ? 0 : 1.6
    }

    /// Whether somebody stands at (x, z). Moving away from them is always allowed.
    public func blocks(_ x: Double, _ z: Double, from p: Vec2) -> Bool {
        let q = Vec2(x, z), radius = residentRadius + heroRadius
        return near.contains {
            if $0 === squeezed { return false }
            let d = squared($0.pos, q)
            return d < radius * radius && d < squared($0.pos, p)
        }
    }

    /// Any inhabitant, near or not. Ask before placing something in the street.
    public func occupied(_ x: Double, _ z: Double, radius: Double) -> Bool { !isAsleep && bodies.blocked(x, z, radius) }

    /// Takes the place of `physics.moveBody` in the hero's movement: the same walls plus the people. `bend` leads the step around
    /// others who stand in the street.
    public func moveHero(_ physics: VillagePhysics, _ p: Vec2, dx: Double, dz: Double, feetY: Double, grounded: Bool,
                         bend: (Vec2) -> Vec2 = { $0 }, other: (Double, Double) -> Bool = { _, _ in false }) -> Vec2 {
        if isAbove(physics, p, feetY) { return physics.moveBody(p, dx: dx, dz: dz, feetY: feetY, grounded: grounded, other: other) }
        let step = bend(pass(p, dx: dx, dz: dz))
        return physics.moveBody(p, dx: step.x, dz: step.z, feetY: feetY, grounded: grounded) { other($0, $1) || self.blocks($0, $1, from: p) }
    }

    /// On a roof: the people below neither block nor greet.
    public func isAbove(_ physics: VillagePhysics, _ p: Vec2, _ feetY: Double) -> Bool {
        if feetY <= 1.5 { return false }
        let street = physics.heightAt(p.x, p.z)
        return street >= 0 && feetY > street + bodyHeight
    }

    /// After the hero has moved on foot: a shoulder that touched somebody starts an apology. nil most of the time.
    public func brush(_ p: Vec2, vx: Double, vz: Double, feetY: Double, clear: ((Vec2, Vec2) -> Bool)? = nil) -> StreetBump? {
        contact.brush(p, vx: vx, vz: vz, feetY: feetY, clear: clear)
    }

    // MARK: Talking

    public static func label(_ r: Resident) -> String {
        let female = Wardrobe.all.first { $0.id == r.model }?.female == true
        if let kind = r.station?.kind {
            switch kind {
            case .bakery: return female ? "Padeira" : "Padeiro"
            case .fruit: return "Feirante"
            case .grains: return female ? "Mercadora" : "Mercador"
            case .potter: return female ? "Oleira" : "Oleiro"
            case .fish: return female ? "Pescadora" : "Pescador"
            case .well, .seat: return female ? "Moradora" : "Morador"
            }
        }
        let trades = [("Tecelão", "Tecelã"), ("Lavrador", "Lavradora"), ("Morador", "Moradora"), ("Artesão", "Artesã"),
                      ("Pastor", "Pastora"), ("Viajante", "Viajante"), ("Pescador", "Pescadora"), ("Vizinho", "Vizinha")]
        let trade = trades[r.occupation]
        return female ? trade.1 : trade.0
    }

    /// People within reach of a conversation, nearest first.
    public func talkable(_ p: Vec2) -> [StreetOffer] {
        near.filter { squared($0.pos, p) < 2.5 * 2.5 }.map { StreetOffer(resident: $0.id, label: "Falar · " + Self.label($0)) }
    }

    /// They stop, turn to the hero and greet for 4.8 seconds.
    @discardableResult
    public func greet(_ id: Int) -> Resident? {
        guard let r = near.first(where: { $0.id == id }) else { return nil }
        // The greeting replaces an apology, but the shoulders must still separate on the side agreed at contact.
        if let reaction = r.reaction, r.station == nil, !r.deck, reaction.motion != .wait { r.passing = reaction }
        r.reaction = nil
        r.attention = 4.8
        r.greeted = true
        return r
    }

    private func passagePlan(_ p: Vec2, _ bearing: Double, _ height: Double) -> (r: Resident, dx: Double, dz: Double, q: Vec2, side: Double)? {
        if !(p.x + p.z + bearing + height).isFinite || height <= 0.06 { return nil }
        let dx = sin(bearing), dz = -cos(bearing), radius = residentRadius + heroRadius
        var first = Double.infinity
        var found: Resident?
        for a in near where squared(a.pos, p) <= 1.92 * 1.92 {
            let x = a.pos.x - p.x, z = a.pos.z - p.z, along = dx * x + dz * z, cross = dx * z - dz * x
            if along <= 0 || abs(cross) > 0.43 { continue }
            let until = along - (radius * radius - cross * cross).squareRoot()
            if until < first { first = until; found = a }
        }
        guard let r = found, r !== guide.actor, !isLed(r), first >= 0.075, r.station == nil, !r.deck, !r.loop, r.detour == nil, r.y > 0.06, abs(r.y - height) <= 0.31,
              cargo(for: r) == nil, contact.canAsk(r) else { return nil }
        // A traveller already clearing the line needs no intervention.
        if r.route.count > 1 && r.wait < 0.52 {
            let target = r.route[r.next]
            if (target.x - r.pos.x) * dx + (target.z - r.pos.z) * dz >= -0.18 { return nil }
        }
        guard let step = motion.passage(r, p, dx, dz) else { return nil }
        return (r, dx, dz, step.q, step.side)
    }

    /// Somebody in the way who could step aside if asked.
    public func passageOffer(_ p: Vec2, heading: Double, height: Double) -> StreetOffer? {
        passagePlan(p, heading, height).map { StreetOffer(resident: $0.r.id, label: "Pedir passagem · " + Self.label($0.r)) }
    }

    public func askPassage(_ id: Int, _ p: Vec2, heading: Double, height: Double) -> StreetBump? {
        guard let plan = passagePlan(p, heading, height), plan.r.id == id else { return nil }
        plan.r.detour = .init(at: plan.q)
        plan.r.stuck = 0
        plan.r.retry = 0.58
        return contact.ask(plan.r, plan.dx, plan.dz, plan.side)
    }

    /// He keeps walking against somebody. Whoever can steps aside without a button, with a word if there was none just now.
    func press(_ p: Vec2, _ dx: Double, _ dz: Double, height: Double) -> StreetBump? {
        guard (p.x + p.z + dx + dz + height).isFinite, height > 0.06 else { return nil }
        var found: Resident?, first = 1.05
        for a in near where a !== guide.actor && !isLed(a) && a.station == nil && !a.deck && !a.loop && a.detour == nil && abs(a.y - height) <= 0.31 {
            let d = distance(a.pos, p)
            if d < first, (a.pos.x - p.x) * dx + (a.pos.z - p.z) * dz > 0.15 * d { first = d; found = a }
        }
        guard let r = found, let step = motion.aside(r, p, dx, dz) else { return nil }
        r.detour = .init(at: step.q)
        r.stuck = 0
        r.retry = 0.58
        return cargo(for: r) == nil && contact.canAsk(r) ? contact.ask(r, dx, dz, step.side) : nil
    }
}

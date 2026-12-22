// He asks somebody for the well and they walk there together: port of src/well-visit.ts.
import Foundation

private func wrap(_ a: Double) -> Double { atan2(sin(a), cos(a)) }

/// The hero always goes through his ordinary controller. The neighbour walks alone, whatever he does.
public final class WellVisit {
    public enum Action: Equatable, Sendable { case ask(Int), manual, follow, stop, thanks }
    /// What is said, by the keys of `SoundTables.script`: `ask` and `thank` are the hero and an answer, the others are the neighbour.
    public enum Words: String, Sendable { case ask, thank, here, space, wait, sorry }
    public struct World {
        /// Nothing solid between two points, and nothing solid where he would stand.
        public var clear: (Vec2, Vec2) -> Bool
        public var free: (Vec2) -> Bool
        public var notice: (_ text: String, _ seconds: Double) -> Void
        /// False when somebody is still talking. Only `space` and `wait` may be refused.
        public var say: (Words, Resident) -> Bool
        /// Ends what is being said.
        public var hush: () -> Void
        public init(clear: @escaping (Vec2, Vec2) -> Bool, free: @escaping (Vec2) -> Bool, notice: @escaping (String, Double) -> Void,
                    say: @escaping (Words, Resident) -> Bool, hush: @escaping () -> Void) {
            self.clear = clear; self.free = free; self.notice = notice; self.say = say; self.hush = hush
        }
    }

    private let hero: Walker, people: [Resident], guide: WellGuide, world: World
    private var pair = WalkInStep(), leader: Resident?, sidestep: SideStep?, phase = WellGuide.Phase.idle
    private var joined = false, water = false, reached = false, lost = false
    private var hasWaited = false, hasPointed = false, tried = false, sidesteps = 0, lastCall = 0.0
    private var farewell: Resident?, linger = 0.0

    public init(_ hero: Walker, _ people: [Resident], _ guide: WellGuide, _ world: World) {
        self.hero = hero; self.people = people; self.guide = guide; self.world = world
    }

    public var isActive: Bool { leader != nil }
    /// `drive` moves him now.
    public var isAssisted: Bool { leader != nil && joined }
    /// Who should be in the picture with him.
    public var framed: Resident? { linger > 0 ? farewell : joined || water && phase == .there ? leader : nil }
    /// Where the camera may turn while he follows.
    public var facing: Double? {
        guard joined, let r = leader, let well = guide.well else { return nil }
        return heading(from: hero.pos, to: guide.phase == .there && reached ? Vec2(well.x, well.z) : r.pos)
    }
    /// He stands at the kerb beside the guide.
    var hasReachedTheWell: Bool { reached }
    private var apart: Double { leader.map { distance(hero.pos, $0.pos) } ?? .infinity }
    /// The guide still leads this visit.
    private var isLed: Bool { leader != nil && guide.actor === leader && guide.well != nil && guide.phase != .back }
    private var canThank: Bool { phase == .there && apart <= 3.05 && world.clear(hero.pos, leader!.pos) }

    private func detach() { joined = false; pair = WalkInStep(); sidestep = nil }
    private func leave() { detach(); leader = nil; phase = .idle; lastCall = 0 }
    private func join(_ r: Resident) { pair = WalkInStep(hero: hero.pos, guide: r.pos); tried = false; joined = true; lost = false }

    public func cancel() {
        guard isActive else { return }
        if isLed { guide.cancel() }
        leave()
        world.hush()
    }

    // MARK: Buttons

    /// Adds its own buttons to those that he already has. The question comes after the greeting and never replaces it.
    func options(_ list: [ActionTarget], height: Double, offer: Bool, wrap: (Action) -> GameSimulation.Action) -> [ActionTarget] {
        guard let r = leader else {
            guard offer, guide.actor == nil else { return list }
            for (i, t) in list.enumerated() {
                guard case .talk(let id) = t.action, people.indices.contains(id), guide.canGuide(people[id]) else { continue }
                let next = i + 1 < list.count && list[i + 1].action == .passage(id) ? i + 2 : i + 1
                var asking = ActionTarget(action: wrap(.ask(id)), kind: t.kind, label: "Pedir o caminho do poço", anchor: t.anchor, height: t.height, explicit: true)
                asking.reached = t.reached
                return Array(list[..<next]) + [asking] + Array(list[next...])
            }
            return list
        }
        guard isLed, let well = guide.well else { return list }
        func control(_ a: Action, _ label: String, explicit: Bool = false) -> ActionTarget {
            ActionTarget(action: wrap(a), kind: .talk, label: label, anchor: hero.pos, height: height, explicit: explicit, reached: true)
        }
        let rest = list.filter { ![.talk(r.id), .gift(r.id), .passage(r.id)].contains($0.action) }, name = StreetCrowd.label(r)
        if guide.phase == .there {
            var actions: [ActionTarget] = []
            let use = rest.first { $0.action == .station(well.id) }
            if let use, !water { actions.append(use) }
            if canThank { actions.append(control(.thanks, "Agradecer · " + name)) }
            if let use, water { actions.append(use) }
            if actions.isEmpty { actions.append(control(.stop, "Encerrar a caminhada", explicit: !rest.isEmpty)) }
            return actions + rest.filter { $0.action != .station(well.id) }
        }
        let stop = control(.stop, "Dispensar guia")
        if joined { return [control(.manual, "Seguir por conta própria"), stop] + rest }
        return (apart <= 5.2 && world.clear(hero.pos, r.pos) ? [control(.follow, "Acompanhar · " + name)] : []) + rest + [stop]
    }

    @discardableResult
    public func use(_ action: Action) -> Bool {
        guard let r = leader else {
            guard case .ask(let id) = action, people.indices.contains(id), world.clear(hero.pos, people[id].pos), guide.lead(people[id], from: hero.pos) else {
                world.notice("A passagem até o poço está ocupada. Tente outra pessoa ou marque um poço no mapa.", 4)
                return false
            }
            let r = people[id]
            linger = 0; farewell = nil
            leader = r
            phase = .greet
            sidesteps = 0; hasWaited = false; hasPointed = false; reached = false; water = false
            join(r)
            _ = world.say(.ask, r)
            return true
        }
        guard isLed else { return false }
        switch action {
        case .manual:
            detach()
            world.notice("Aproxime-se para retomar a caminhada juntos.", 2.7)
        case .follow where apart <= 5.2 && world.clear(hero.pos, r.pos): join(r)
        case .thanks where canThank:
            cancel()
            farewell = r
            linger = 1.28
            _ = world.say(.thank, r)
        case .stop:
            cancel()
            world.notice("A caminhada terminou.", 1.8)
        default: return false
        }
        return true
    }

    /// He starts to draw water at this well (`WellDraw.World.hold`).
    public func drawing(_ id: Int) { if isLed && guide.well?.id == id { detach(); guide.stayForWater(id) } }
    /// The flask is full (`WellDraw.World.fill`).
    public func filled(_ id: Int) { if isLed && guide.well?.id == id { water = true; detach() } }

    // MARK: Every frame

    /// Before he moves. `allowed` is false off the street; `manual` is a movement or a jump of his own.
    public func prepare(_ dt: Double, allowed: Bool, manual: Bool) {
        guard dt > 0 else { return }
        if farewell != nil {
            linger = manual || !allowed ? 0 : max(0, linger - dt)
            if linger == 0 { farewell = nil }
        }
        guard let r = leader else { return }
        guard isLed else {
            if guide.reason == .blocked {
                if apart < 5 { _ = world.say(.sorry, r) }
                world.notice("A rua ficou cheia. Procure o poço no mapa.", 3)
            } else if guide.reason == .left { world.notice("O guia voltou para a praça.", 2.6) }
            return leave()
        }
        if !allowed { return cancel() }
        if manual && joined { detach() }
        if guide.phase != phase {
            phase = guide.phase
            if phase == .wait { hasWaited = false; tried = false }
        }
        lastCall = max(0, lastCall - dt)
        if phase == .wait && !hasWaited && guide.time > 0.5 && lastCall == 0 {
            hasWaited = world.say(guide.waiting == .hero ? .wait : .space, r)
            if hasWaited { lastCall = 7 }
        } else if phase == .there && guide.time >= 0.14 && !hasPointed {
            _ = world.say(.here, r)
            hasPointed = true
        }
    }

    /// The drive of this frame, instead of the stick, while `isAssisted`.
    public func drive(_ dt: Double) -> Drive {
        guard joined, isLed, let r = leader, dt > 0 else { return Drive() }
        if sidestep != nil || guide.isBlockedByHero && guide.time >= (sidesteps > 0 ? 1.25 : 0.5) && !tried && sidesteps < 3 {
            let free = { [self] (a: Vec2, b: Vec2) -> Bool in
                guide.followClear(a, b) && (1...5).allSatisfy { world.free(Vec2(a.x + (b.x - a.x) * Double($0) / 5, a.z + (b.z - a.z) * Double($0) / 5)) }
            }
            if sidestep == nil {
                tried = true
                sidestep = SideStep(hero.pos, from: r.pos, free: free)
                if sidestep != nil { sidesteps += 1 }
            }
            if sidestep != nil {
                if let move = sidestep!.step(hero.pos, r.pos, dt, free: free) { return move }
                sidestep = nil
                pair = WalkInStep(hero: hero.pos, guide: r.pos)
            }
        }
        if phase == .greet || pair.hasArrived {
            if let facing {
                let d = wrap(facing - hero.heading)
                if d != 0 { hero.heading += (d < 0 ? -1 : 1) * min(3.85 * dt, abs(d) * (1 - exp(-11 * dt))) }
            }
            return Drive()
        }
        let points = guide.path!.points
        let command = pair.step(hero.pos, r.pos, heading: r.heading, dt, clear: guide.followClear, destination: phase == .there ? points[points.count - 2] : nil)
        if pair.isBlocked {
            detach()
            lost = true
            world.notice("Dê um passo para o lado. Depois, escolha Acompanhar.", 3.2)
            return Drive()
        }
        if pair.hasArrived { reached = true }
        return command
    }

    /// The three lines of the interface while somebody shows him the way.
    public var info: (title: String, objective: String, detail: String)? {
        guard isLed, let r = leader, let well = guide.well else { return nil }
        let here = guide.phase == .there, waiting = guide.phase == .wait, forHero = waiting && guide.waiting == .hero, inWay = guide.isBlockedByHero
        let metres = Int((distance(hero.pos, Vec2(well.x, well.z)) + 0.5).rounded(.down))
        let title = here ? "Poço do bairro" : StreetCrowd.label(r) + " · \(metres) m"
        let objective: String, detail: String
        if inWay { objective = "Dê um passo para o lado" } else if here { objective = water ? "Agradeça a quem ajudou" : "Aproxime-se e tire água" }
        else if waiting { objective = forHero ? "Seu guia está esperando" : "Aguarde a passagem" } else { objective = joined ? "A caminho do poço" : "Acompanhe o guia" }
        if inWay { detail = "Dê espaço ao guia e volte a acompanhá-lo." } else if here { detail = "O poço fica ao lado do guia. Use a ação Tirar água." }
        else if forHero { detail = "Aproxime-se para continuar." } else if lost { detail = "Contorne o obstáculo e escolha Acompanhar." }
        else { detail = joined ? "Mova-se para assumir o controle." : "Dê alguns passos na direção do guia." }
        return (title, objective, detail)
    }
}

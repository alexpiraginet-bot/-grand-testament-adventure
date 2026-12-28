// The one button: what it could do here, in the order in which it offers it, and doing it.
import Foundation

extension GameSimulation {
    /// True when it was the call of the mission.
    func use(_ target: ActionTarget?, _ input: GameInput, now: Double) -> Bool {
        guard let target else { return false }
        switch target.action {
        case .talk, .gift, .gesture: break
        default: gestures.stop()
        }
        // On a seat of a scene he goes on with what the scene offers.
        if case .scene = target.action, rest.isOwn {} else if target.action != .standUp { rest.reset() }
        if bed?.isActive == true, target.action.isBed != true { return false }
        if target.action.isAnimal != true { animals?.bond.dismiss() }
        switch target.action {
        case .call: return true
        case .scene(let id):
            episodes?.use(id)
            focus = nil
        case .gesture(let step): gestures.use(step)
        case .teach: teaching = true
        case .openDoor(let id), .closeDoor(let id):
            if life.toggleDoor(id, hero.pos) {
                did(Deed(id: "door:\(id)"))
                if let task = life.task(nil, id, from: hero.pos) { body?.begin(task) }
            }
        case .fixture(let kind, let house):
            if life.use(kind, house) {
                did(Deed(id: "\(kind.rawValue):\(house)"))
                if let task = life.task(kind, house, from: hero.pos) { body?.begin(task) }
            }
        case .station(let id) where market?.stations[id].kind == .well:
            guard let market, handwork?.canTrade(.well) != false else { break }
            if !isInStreet || !motion.standing || animals?.care.calling != nil {
                life.say("Pare junto à borda com as mãos livres.", 2.6)
            } else { _ = draw.begin(hero.pos, market.stations[id]) }
        case .rope(let action): _ = draw.use(action)
        case .well(let action):
            _ = visit?.use(action)
            focus = nil
        case .roof(let action): _ = roofs.use(action)
        case .animal(let action):
            if animals?.use(action, hero, motion.y) == true { did(Deed(id: action.deed)) }
            focus = nil
        case .station(let id):
            let before = life.trade.coins
            if let kind = market?.stations[id].kind, handwork?.canTrade(kind) == false { break }
            if market?.use(id) == true {
                did(Deed(id: "station:\(id)", service: market?.stations[id].kind.rawValue ?? "", coins: life.trade.coins - before))
                if let seat = market?.stations[id], seat.kind == .seat { _ = rest.begin(seat, hero, motion) }
            }
            people?.crowd.near.first { $0.station?.id == id }?.attention = 2.3
        case .journey(let id):
            guard let offer = region?.journey?.offer(hero.pos), offer.id == id, case .station(let counter) = offer.target.action, let s = market?.stations[counter],
                  handwork?.canTrade(s.kind) != false else { break }
            let before = life.trade.coins
            if region?.journey?.use(id, at: hero.pos) == true {
                if s.kind == .well { visit?.filled(s.id) }
                did(Deed(id: id, service: s.kind.rawValue, coins: life.trade.coins - before))
                region?.lastStop = errand?.pin
                pin = errand?.pin
                keepPlace()
            }
            people?.crowd.near.first { $0.station?.id == counter }?.attention = 2.3
        case .hoist(let id):
            guard let yards = region?.yards else { break }
            life.say(yards.use(id, hero.pos, busy: carrying || animals?.care.walkSpeed != nil))
            did(Deed(id: id))
        case .fillAtShore:
            life.bag.water = Satchel.limit
            life.persist()
            life.say("Cantil cheio. Guarde a água para a caminhada.", 2.6)
            did(Deed(id: "shore:fill"))
        case .skipStone: if skipping.start(hero.pos, feet: motion.y, yaw: yaw, pitch: pitch) { did(Deed(id: "shore:skip")) }
        case .standUp: rest.leave()
        case .bed(let action): use(action)
        case .net:
            if carrying { life.say("Deixe sua carga antes de lançar a rede."); break }
            guard let result = fishing?.use(hero.pos) else { break }
            if result.coins > 0 {
                life.trade.coins += result.coins
                life.persist()
            }
            life.say(result.message)
            did(Deed(id: "harbor:net", coins: result.coins))
        case .work(let action):
            if handwork?.use(action, hero, speed: pace) == true { did(Deed(id: action.id)) }
        case .ride(.off(let side)):
            if !leap(side) { life.say("A lateral ficou ocupada. Vire para um trecho livre.") }
            focus = nil
        case .ride(let action):
            guard let said = ride?.use(action, hero, loaded: carrying) else { break }
            life.say(said)
            did(Deed(id: "ride:" + action.name))
            if action == .deck { focus = nil }
        case .greetSailor(let boat): _ = neighbours?.greet(boat, hero.pos, time: time)
        case .loan(let boat, let isReturn):
            if let boats = ride?.others, neighbours?.handOver(boat, isReturn: isReturn, boats, hero.pos, time: time) == true { focus = nil }
        case .creel(let step):
            guard let kept = neighbours?.help(step, waterContext, time: time, now: now) else { break }
            if !kept { life.say("O progresso da busca só vale nesta visita.", 3.5) }
            if step != .help { did(Deed(id: "basket:" + step.rawValue)) }
            focus = nil
        case .object(let action):
            guard let objects, objects.hands.use(action, hero, feet: motion.y, down: input.actionHeld) else { break }
            if case .take = action {
                life.say(ObjectHands.hint)
                did(Deed(id: "work:take-prop"))
            }
        case .talk(let id):
            guard let r = people?.crowd.greet(id) else { break }
            if let known = gestures.greeting(r) {
                talk.tell(SpokenLine(speaker: StreetCrowd.label(r), text: known), r, readingTime(known))
            } else if let news = episodes?.hearsay(r) { talk.tell(SpokenLine(speaker: StreetCrowd.label(r), text: news), r, readingTime(news)) } else { talk.greet(r, label: StreetCrowd.label(r)) }
        case .gift(let id):
            if let r = people?.crowd.greet(id), let line = market?.offer(StreetCrowd.label(r)) {
                talk.thank(line, r, 4.1)
                did(Deed(id: "gift:\(id)"))
            }
            focus = nil
        case .passage(let id):
            if let bump = people?.crowd.askPassage(id, hero.pos, heading: hero.heading, height: motion.y) { meet(bump) }
        }
        return false
    }

    /// The next thing the button could do here.
    public func switchTarget() {
        let list = missions.phase == .intro ? [] : candidates().map(\.action)
        guard list.count > 1 else { return }
        let now = focus.flatMap(list.firstIndex(of:)) ?? 0
        focus = list[(now + 1) % list.count]
        target = availableTarget()
    }

    func availableTarget() -> ActionTarget? {
        let list = candidates()
        hasChoice = list.count > 1
        if let chosen = list.first(where: { $0.action == focus }) { return chosen }
        focus = nil
        return list.first
    }

    /// What he can do here, with the people of the lake. The basket within reach comes first, an offer of help comes last.
    func candidates() -> [ActionTarget] {
        neighbours?.look(waterContext, ride?.others, time: time)
        if care.isActive { return episodes?.grips() ?? [] }
        let scene: (first: [ActionTarget], last: [ActionTarget]) = hasFreeHands && !draw.isActive && !gestures.isSeated ? episodes?.targets() ?? ([], []) : ([], [])
        let own = gestures.targets()
        if let list = exclusive() { return scene.first + list + scene.last }
        return scene.first + own.first + around() + scene.last + own.last
    }

    /// Everything that is not of a mission.
    private func around() -> [ActionTarget] {
        var list = ashore()
        guard let neighbours, list.first?.action != .call else { return list }
        func over(_ action: Action, _ label: String, _ at: Vec2, _ y: Double, _ kind: ActionTarget.Kind) -> ActionTarget {
            ActionTarget(action: action, kind: kind, label: label, anchor: at, height: y, reached: true)
        }
        if let s = neighbours.sailor { list.append(over(.greetSailor(s.boat), "Cumprimentar", s.at, s.height, .talk)) }
        if let o = neighbours.loan { list.append(over(.loan(o.boat, isReturn: o.isReturn), o.label, o.at, o.height, .talk)) }
        if let o = neighbours.offer {
            list.insert(over(.creel(o.step), o.label, o.anchor, o.height, o.step == .pick ? .act : .talk), at: o.step == .help ? list.count : 0)
        }
        return list
    }

    /// Something that he does where he stands.
    func here(_ action: Action, _ label: String) -> ActionTarget { ActionTarget(action: action, kind: .act, label: label, anchor: hero.pos, height: motion.y, reached: true) }

    /// While he draws water, strokes or rides an animal, or is above the street, only what belongs to that. Nil when he is free.
    private func exclusive() -> [ActionTarget]? {
        let feet = motion.y, isListening = !hasFreeHands
        if draw.isActive || draw.hands != nil { return isListening ? [] : draw.actions.map { here(.rope($0.action), $0.label) } }
        if bed?.isActive == true { return isListening ? [] : bedTargets(alone: true) }
        if let list = animals?.only(hero.pos, feet) { return isListening ? [] : list.map(ActionTarget.init) }
        if ride?.isActive == true { return nil }
        return roofs.targets(free: isIdle) { .roof($0) }
    }

    /// What is in his hands, then the mission, then things to do, then people.
    private func ashore() -> [ActionTarget] {
        let feet = motion.y
        if let ride, ride.isActive { return missions.phase == .line ? [] : ride.targets(hero.pos).map { here(.ride($0.action), $0.label) } }
        if let hands = objects?.hands, hands.carrying { return hands.prompts(hero, feet: feet).prefix(1).map { here(.object($0.action), $0.label) } }
        guard motion.standing, missions.phase != .line, story?.isSpeaking != true else { return [] }
        let list = standing()
        // From the ground he reaches nothing, but whoever stands by him can speak with him.
        return gestures.isSeated ? list.filter { $0.kind == .talk } : list
    }

    private func standing() -> [ActionTarget] {
        let feet = motion.y
        if missions.phase == .play, case .call(let at, let radius, _) = world.goals[missions.mission], distance(hero.pos, at) <= radius { return [here(.call, "Chamar")] }
        let wet = motion.depth > 0
        var targets = story?.offersTeaching == true && episodes?.isRunning != true ? [here(.teach, Teaching.action)] : []
        if wet && motion.depth <= 0.82 && life.bag.water < Satchel.limit { targets.append(here(.fillAtShore, "Encher cantil")) }
        if pace < 0.16, talk.current == nil, !carrying, fishing?.isActive != true, skipping.canStart(hero.pos, feet: feet, yaw: yaw) {
            targets.append(here(.skipStone, StoneSkipping.action))
        }
        if world.floor(hero.pos.x, hero.pos.z) < -0.52 { return targets }
        if let label = rest.leaveLabel { targets.insert(here(.standUp, label), at: 0) }
        targets += bedTargets(alone: false)
        targets += life.targets(hero.pos) + (market?.targets(hero.pos) ?? []).filter { t in rest.station.map { t.action != .station($0) } ?? true }
        // Nobody sells while the street sleeps. The well and the benches are there all night.
        if let market, people?.crowd.isAsleep == true {
            targets.removeAll { if case .station(let id) = $0.action { return ![.well, .seat].contains(market.stations[id].kind) } else { return false } }
        }
        targets += (handwork?.targets(hero, speed: pace) ?? []) + (fishing?.targets(hero.pos) ?? [])
        if fishing?.isActive != true { targets += (ride?.targets(hero.pos) ?? []).map { here(.ride($0.action), $0.label) } }
        targets += hoists.map { ActionTarget(action: .hoist($0.id), kind: .act, label: $0.label, anchor: Vec2($0.at.x, $0.at.z), height: feet, reached: true) }
        let free = isIdle && !rest.isActive, street = isInStreet
        if let animals, !carrying {
            targets += animals.targets(hero.pos, feet, mayRide: free && !wet && world.deck(hero.pos.x, hero.pos.z) == nil).map(ActionTarget.init)
        }
        for p in free ? objects?.hands.prompts(hero, feet: feet) ?? [] : [] {
            targets.append(ActionTarget(action: .object(p.action), kind: .act, label: p.label, anchor: p.anchor, height: feet, reached: true))
        }
        if let crowd = people?.crowd {
            let near = Dictionary(uniqueKeysWithValues: crowd.near.prefix(40).map { ($0.id, $0) })
            for o in crowd.talkable(hero.pos) {
                guard let r = near[o.resident] else { continue }
                targets.append(ActionTarget(action: .talk(r.id), kind: .talk, label: o.label, anchor: r.pos, height: r.y))
                if life.trade.figs > 0 {
                    targets.append(ActionTarget(action: .gift(r.id), kind: .talk, label: "Oferecer figos · " + StreetCrowd.label(r), anchor: r.pos, height: r.y, explicit: true))
                }
            }
            if free, !wet, market?.destination == nil, neighbours?.stage != .returned, world.deck(hero.pos.x, hero.pos.z) == nil, let o = crowd.passageOffer(hero.pos, heading: hero.heading, height: feet),
               let r = near[o.resident] { targets.append(ActionTarget(action: .passage(o.resident), kind: .talk, label: o.label, anchor: r.pos, height: r.y)) }
        }
        // The errand comes before the ordinary trade of the same counter.
        if errand != nil, let offer = region?.journey?.offer(hero.pos) {
            let t = offer.target
            targets.insert(ActionTarget(action: .journey(offer.id), kind: t.kind, label: t.label, anchor: t.anchor, height: t.height, sight: t.sight), at: 0)
        }
        var list = ActionTarget.ranked(targets, hero, height: feet) { [physics = world.physics] in physics.clearLine($0, $1) }
        if free, !wet, let stairs = roofs.ladder(wrap: { .roof($0) }) { list.insert(stairs, at: 0) }
        if street {
            let isCalling = animals?.care.calling != nil, isWaited = market?.destination == nil
            if let visit { list = visit.options(list, height: feet, offer: isWaited && !isCalling) { .well($0) } }
            if let animals { list = animals.arrange(list, hero.pos, feet, mayTouch: visit?.isActive != true && isWaited) }
        }
        // The rope is still settling: the same well waits.
        if draw.isBusy, let id = draw.rig?.station.id { list.removeAll { $0.action == .station(id) } }
        return list
    }
}

extension ActionTarget: AnimalOffer {
    public var animalAction: AnimalAction? { if case .animal(let a) = action { return a } else { return nil } }
    public init(_ t: AnimalTarget) { self.init(action: .animal(t.action), kind: t.kind, label: t.label, anchor: t.anchor, height: t.height, explicit: t.explicit) }
}

extension GameSimulation.Action {
    var isAnimal: Bool { if case .animal = self { return true } else { return false } }
    var isBed: Bool { if case .bed = self { return true } else { return false } }
}

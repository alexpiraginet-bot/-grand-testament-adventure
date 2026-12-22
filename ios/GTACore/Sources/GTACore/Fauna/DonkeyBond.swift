// The hand on the donkey's neck and the whistle that brings it back: port of src/donkey-bond.ts.
import Foundation

/// His hand on the neck, for the pose of both and for the camera.
public struct NeckTouch: Equatable {
    public let animal: String
    /// On which side of the donkey he stands: 1 right, -1 left.
    public let side: Double
    /// Seconds since the hand arrived, up to 3.6.
    public internal(set) var t: Double
    /// 1 with the hand on the neck, 0 when the arm is down again.
    public internal(set) var scale: Double
}

/// What the yard lets hear: see `YardSound`.
public enum YardCue: Equatable, Sendable { case whistle, rub, stop }

public final class DonkeyBond {
    static let end = 3.6, exit = 0.24

    private let care: AnimalCare, life: Household
    /// Whether the donkey is drawn, so that a hand can lie on it.
    private let isReady: (Animal) -> Bool
    /// Whether he can walk there with nothing in the way but this donkey.
    private let clear: (Animal, Vec2, Vec2) -> Bool
    private var plan: ApproachWalk?, animal: Animal?
    /// The donkey that knows him.
    private(set) var friend: Animal?
    public private(set) var touch: NeckTouch?
    private var attention = 0.0, release = 0.0, turning = 0.0, lock = 0.0
    public private(set) var side = 1.0
    var cues: [YardCue] = []
    /// What began or ended since the last call.
    public func takeCues() -> [YardCue] { defer { cues = [] }; return cues }

    init(_ care: AnimalCare, _ life: Household, isReady: @escaping (Animal) -> Bool, clear: @escaping (Animal, Vec2, Vec2) -> Bool) {
        (self.care, self.life, self.isReady, self.clear) = (care, life, isReady, clear)
    }

    /// He walks to the neck or strokes it; the stick stops both.
    public var isActive: Bool { plan != nil }
    public var isApproaching: Bool { isActive && touch == nil }
    /// The donkey that must stand still for him.
    var reserved: Animal? { plan != nil || touch != nil ? animal : nil }
    /// After the whistle he looks at the one that comes.
    var waiting: Animal? { attention > 0 ? friend : nil }
    /// -2 while it comes, -1 before the hand arrives.
    var seconds: Double { waiting != nil ? -2 : touch?.t ?? -1 }

    /// Turns him to the donkey that comes while he stands idle.
    func look(_ hero: Walker, _ dt: Double) {
        guard let a = waiting, dt > 0, distance(hero.pos, a.pos) >= 0.45 else { return }
        let r = turnBetween(hero.heading, GTACore.heading(from: hero.pos, to: a.pos))
        hero.heading += (r < 0 ? -1 : 1) * min(abs(r) * (1 - exp(-9 * dt)), 3.54 * dt)
    }

    private func available(_ p: Vec2) -> [Animal] {
        if lock > 0 || touch != nil || plan != nil || care.isGuiding || care.calling != nil { return [] }
        return care.riders(p).filter { isReady($0) && distance($0.pos, p) <= 2.5 }
    }

    /// Adds its own choices to those of the button and keeps the first one first.
    func options<T: AnimalOffer>(_ list: [T], _ p: Vec2, _ y: Double, allowed: Bool) -> [T] {
        func stop(_ label: String) -> T { T(AnimalTarget(action: .stop, label: label, anchor: p, height: y)) }
        if plan != nil { return [stop("Cancelar carinho")] }
        if !allowed || touch != nil { return list }
        if care.calling != nil { return list + [stop("Parar de chamar")] }
        if lock > 0 || care.isGuiding || list.isEmpty && friend == nil { return list }
        var out = list
        for a in available(p) {
            guard let i = list.firstIndex(where: { $0.animalAction?.touched == a.id }) else { continue }
            out.insert(T(AnimalTarget(action: .pat(a.id), kind: list[i].kind, label: "Fazer carinho", anchor: list[i].anchor, height: list[i].height, explicit: true)), at: i + 1)
            break
        }
        if let a = friend, care.canCall(a, from: p) {
            out.append(T(AnimalTarget(action: .call(a.id), kind: .talk, label: "Assobiar para o jumento", anchor: p, height: y,
                                      explicit: out.contains { !$0.explicit })))
        }
        if let a = waiting, let i = out.firstIndex(where: { $0.animalAction == .mount(a.id) }), i > 0 { out.insert(out.remove(at: i), at: 0) }
        return out
    }

    private func deny() { life.say("Aproxime-se pela lateral, com espaço para se mover.", 3.25) }

    func use(_ action: AnimalAction, _ p: Vec2) -> Bool {
        if action == .stop, isActive || care.calling != nil {
            if isActive { cancel(fades: true); return true }
            attention = 0
            care.stopCall()
            cues.append(.stop)
            life.say("O jumento vai esperar aqui perto.", 2)
            return true
        }
        if isActive || care.calling != nil || touch != nil || lock > 0 { return false }
        if let a = friend, action == .call(a.id), care.call(a, from: p) {
            attention = 2.4
            cues.append(.whistle)
            life.say("O jumento ouviu o assobio.", 2.1)
            return true
        }
        guard case .pat(let id) = action, let a = available(p).first(where: { $0.id == id }) else { return false }
        guard let way = ApproachWalk.toNeck(of: a, from: p, clear: { self.clear(a, $0, $1) }) else { deny(); return false }
        (attention, plan, animal, turning, side) = (0, way, a, 0, way.side)
        return true
    }

    private func cancel(fades: Bool = false) {
        guard plan != nil || touch != nil else { return }
        (lock, plan) = (0.42, nil)
        cues.append(.stop)
        if fades && touch != nil { (release, turning) = (Self.exit, 0.55) } else { (touch, release, turning) = (nil, 0, 0) }
    }

    /// Forgets the donkey too, as when a journey takes him away.
    func reset() {
        (turning, attention) = (0, 0)
        cancel()
        care.stopCall()
        (friend, lock) = (nil, 0)
    }

    /// A step ends the caress at once. While the arm comes down he turns slowly, or the hand would pass through the animal.
    func releaseTurn(_ hero: Walker, from previous: Double, _ dt: Double) {
        guard turning > 0, dt > 0 else { return }
        let age = 0.55 - turning, limit = dt * (0.15 + 2.4 * (1 - (touch?.scale ?? 0)) + 8.6 * ease((age - 0.175) / 0.125))
        hero.heading = previous + clamp(turnBetween(previous, hero.heading), -limit, limit)
        turning = max(0, turning - dt)
    }

    func dismiss() { attention = 0 }

    /// Before the movement of the frame. `allowed` while he stands in the street of the village; `manual` when he moves the stick or jumps.
    func prepare(_ dt: Double, allowed: Bool, manual: Bool) {
        guard dt > 0 else { return }
        lock = max(0, lock - dt)
        if !allowed { turning = 0 }
        if let a = friend, care.calling == nil, !isReady(a) { friend = nil }
        if attention > 0 {
            if !allowed || manual || friend.map(isReady) != true { attention = 0 }
            else if care.calling == nil { attention = max(0, attention - dt) }
        }
        if release > 0 && touch != nil {
            release = allowed ? max(0, release - dt) : 0
            if release > 0 { touch!.scale = ease(release / Self.exit) } else { touch = nil }
        }
        if care.calling != nil && !allowed { care.stopCall(); cues.append(.stop) }
        if plan != nil, let a = animal, !allowed || manual || !isReady(a) { cancel(fades: manual && allowed) }
    }

    /// The drive of the hero while the encounter lasts.
    func advance(_ hero: Walker, _ dt: Double) -> Drive {
        guard plan != nil, let a = animal, dt > 0 else { return Drive() }
        if touch != nil {
            touch!.t = min(Self.end, touch!.t + dt)
            if touch!.t >= Self.end {
                if a.cue != nil {
                    a.cue!.settled = max(a.cue!.settled, 9)
                    a.cue!.hold = 3.6
                    a.cue!.isAccompanied = true
                }
                (friend, lock, touch, plan) = (a, 0.5, nil, nil)
                life.say("Ele já conhece você. Afaste-se um pouco e assobie para chamá-lo.", 4.7)
            }
            return Drive()
        }
        if let drive = plan!.step(to: a, hero, dt, clear: { self.clear(a, $0, $1) }) { return drive }
        if plan!.phase == .arrived {
            touch = NeckTouch(animal: a.id, side: side, t: 0, scale: 1)
            cues.append(.rub)
        } else { cancel(); deny() }
        return Drive()
    }
}

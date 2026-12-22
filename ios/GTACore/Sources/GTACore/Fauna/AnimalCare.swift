// Feeding, calming and leading the animals of the yards: port of src/animal-care.ts.
import Foundation

/// What the action button can do with an animal. The text is the identifier of the animal.
public enum AnimalAction: Equatable, Sendable {
    case grain(String), water(String), calm(String), lead(String), release(String)
    /// The hand on the neck of the donkey, the whistle, and the end of either.
    case pat(String), call(String), stop
    case mount(String), cancelMount, stayMounted, dismount

    /// The identifier that the web version gives it, for the sounds and for "Bichos do quintal".
    public var deed: String {
        switch self {
        case .grain(let id): return "animal:0grain:" + id
        case .water(let id): return "animal:0water:" + id
        case .calm(let id): return "animal:1calm:" + id
        case .lead(let id): return "animal:2lead:" + id
        case .release(let id): return "animal:3release:" + id
        case .pat(let id): return "bond:pat:" + id
        case .call(let id): return "bond:call:" + id
        case .stop: return "bond:stop"
        case .mount(let id): return "mount:ride:" + id
        case .cancelMount: return "mount:cancel"
        case .stayMounted: return "mount:stay"
        case .dismount: return "mount:down"
        }
    }

    /// The animal it is about, when the action starts something with one that he can touch.
    var touched: String? {
        switch self {
        case .grain(let id), .water(let id), .calm(let id), .lead(let id), .release(let id), .mount(let id): return id
        default: return nil
        }
    }
}

public struct AnimalTarget: Equatable, Sendable {
    public let action: AnimalAction
    public var kind = ActionTarget.Kind.act
    public let label: String
    public let anchor: Vec2
    public let height: Double
    /// Never before a free choice at the same place.
    public var explicit = false
}

/// An entry of the action button, whoever made it, so that the choices of the animals can take their place among all others.
public protocol AnimalOffer {
    /// What it does with an animal, nil when it has nothing to do with them.
    var animalAction: AnimalAction? { get }
    var kind: ActionTarget.Kind { get }
    var anchor: Vec2 { get }
    var height: Double { get }
    var explicit: Bool { get }
    init(_ target: AnimalTarget)
}
extension AnimalTarget: AnimalOffer {
    public var animalAction: AnimalAction? { action }
    public init(_ target: AnimalTarget) { self = target }
}

/// It gives orders to the animals of the herd and spends the grain and the water of his bag.
public final class AnimalCare {
    static let foodDelay = 32.0, voiceReach = 15.0, pause = 1.15

    private let life: Household
    /// The animals that are drawn: those with a mesh, near enough.
    var visible: [Animal] = []
    private var companion: Animal?
    private(set) var calling: Animal?
    private var calledFor = 0.0, lock = 0.0, gestureTime = 0.0

    init(_ life: Household) { self.life = life }

    /// His hands are busy.
    public var isGesturing: Bool { gestureTime > 0 }
    public var isGuiding: Bool { companion != nil }
    /// He walks at the pace of the animal that he leads.
    public var walkSpeed: Double? { companion.map { $0.kind == .chicken ? 0.6 : 0.95 } }

    private func command(_ a: Animal, _ response: AnimalCue.Response, _ duration: Double) {
        var c = a.cue ?? AnimalCue()
        (c.hold, c.response, c.elapsed, c.duration, c.isAttentive, c.approaches) = (0, response, 0, duration, true, false)
        c.settled = max(c.settled, 8)
        (c.path, c.planIn, c.halted, c.offeredFrom) = ([], 0, 0, nil)
        a.cue = c
    }

    // MARK: The donkey that knows his whistle

    func canCall(_ a: Animal, from p: Vec2) -> Bool {
        if lock > 0 || companion != nil || calling != nil || isGesturing || a.kind != .donkey || !visible.contains(where: { $0 === a }) { return false }
        if let c = a.cue, c.isLeading || c.isBusy { return false }
        let d = distance(p, a.pos), y = life.physics.heightAt(p.x, p.z)
        return d >= 2.55 && d <= Self.voiceReach && y >= 0.25 && abs(a.y - y) < 2.5
    }

    /// It comes on the same ways as when he leads it.
    func call(_ a: Animal, from p: Vec2) -> Bool {
        guard canCall(a, from: p) else { return false }
        (calling, calledFor, lock) = (a, 0, Self.pause)
        command(a, .lead, 0.68)
        a.cue!.isLeading = true
        a.cue!.isAccompanied = true
        return true
    }

    func stopCall() {
        guard let a = calling else { return }
        (calling, calledFor) = (nil, 0)
        release(a)
        (a.cue!.elapsed, a.cue!.duration, a.cue!.response, a.cue!.hold) = (0, 0, .quiet, 2.8)
    }

    // MARK: Riding

    /// The donkeys that he could mount from where he stands.
    func riders(_ p: Vec2) -> [Animal] {
        if lock > 0 || isGesturing || calling != nil { return [] }
        return visible.filter { $0.kind == .donkey && (companion == nil || companion === $0) && $0.cue?.isBusy != true && isReachable($0, p) }
    }

    func riding(_ a: Animal, _ active: Bool) {
        stopCall()
        if a === companion { companion = nil }
        command(a, .quiet, 0)
        // It keeps its place in the herd after the ride, like one that he led.
        a.cue!.isAccompanied = true
        a.cue!.isLeading = false
        if !active { a.cue!.hold = 3.4; lock = max(lock, 0.45) }
    }

    // MARK: The button

    private func isReachable(_ a: Animal, _ p: Vec2) -> Bool {
        if distance(p, a.pos) > ActionTarget.reach(.act) + 0.67 * a.radius { return false }
        // Not through a stone wall, and not over a bench to a hen behind it.
        let physics = life.physics, y = physics.heightAt(p.x, p.z)
        return y >= 0 && a.y >= 0.25 && abs(a.y - y) <= ActionTarget.rise && physics.clearLine(p, a.pos)
            && physics.ray(Point3(p, y: y + 1.05), Point3(a.pos, y: a.y + a.halfHeight), radius: 0.018) == 1
    }

    public func targets(_ p: Vec2) -> [AnimalTarget] {
        if lock > 0 || calling != nil { return [] }
        var list: [AnimalTarget] = []
        for a in visible {
            let isBird = a.kind == .chicken
            if a === companion {
                // His voice reaches it behind him too.
                if distance(p, a.pos) <= Self.voiceReach {
                    list.append(AnimalTarget(action: .release(a.id), kind: .talk, label: isBird ? "Soltar galinha" : "Soltar jumento", anchor: p, height: life.physics.heightAt(p.x, p.z)))
                }
                continue
            }
            if a.cue?.isBusy == true || !isReachable(a, p) { continue }
            let near = min(0.95, 0.67 * a.radius / max(0.0001, distance(p, a.pos)))
            let anchor = Vec2(a.pos.x + (p.x - a.pos.x) * near, a.pos.z + (p.z - a.pos.z) * near)
            func add(_ action: AnimalAction, _ label: String) { list.append(AnimalTarget(action: action, label: label, anchor: anchor, height: a.y)) }
            if (a.cue?.sated ?? 0) <= 0 && (isBird ? life.bag.grain : life.bag.water) > 0 {
                add(isBird ? .grain(a.id) : .water(a.id), isBird ? "Oferecer grãos" : "Dar água ao jumento")
            }
            if (a.cue?.settled ?? 0) <= 0 { add(.calm(a.id), isBird ? "Acalmar galinha" : "Acalmar jumento") }
            if companion == nil { add(.lead(a.id), isBird ? "Chamar galinha" : "Conduzir jumento") }
        }
        return list
    }

    /// The button checked the label before; here only what is still true counts.
    func use(_ action: AnimalAction, _ p: Vec2) -> Bool {
        guard targets(p).contains(where: { $0.action == action }), let id = action.touched, let a = visible.first(where: { $0.id == id }) else { return false }
        let isBird = a.kind == .chicken
        switch action {
        case .grain, .water:
            guard isReachable(a, p) else { return false }
            if isBird { life.bag.grain -= 1 } else { life.bag.water -= 1 }
            life.persist()
            command(a, isBird ? .grain : .water, isBird ? 2.65 : 3.55)
            a.cue!.sated = Self.foodDelay
            // The food stays at the place of the offer even if he walks on, so the animal turns there first.
            a.cue!.offeredFrom = p
            a.cue!.elapsed = -abs(turnBetween(a.heading, atan2(p.x - a.pos.x, a.pos.z - p.z))) / 2.65
            life.say(isBird ? "A galinha está comendo os grãos." : "O jumento está bebendo água.", 2.7)
        case .calm:
            command(a, .calm, 2.1)
            if isBird { life.say(life.bag.grain > 0 ? "A galinha se acalmou." : "A galinha se acalmou. Procure grãos nos cestos.", 3.2) }
            else { life.say(life.bag.water > 0 ? "O jumento se acalmou." : "O jumento se acalmou. Pegue água no jarro.", 3.2) }
        case .lead:
            companion = a
            command(a, .lead, 0.8)
            a.cue!.isLeading = true
            a.cue!.isAccompanied = true
            life.say(isBird ? "A galinha vai seguir você. Caminhe devagar." : "O jumento vai seguir você. Use as ruas largas.", 3.4)
        case .release:
            release(a)
            life.say(isBird ? "A galinha ficou por aqui." : "O jumento ficou por aqui.", 2.5)
        default: return false
        }
        lock = Self.pause
        if case .release = action { gestureTime = 0.48 } else { gestureTime = 1.35 - a.cue!.elapsed }
        return true
    }

    private func release(_ a: Animal) {
        companion = nil
        command(a, .release, 1.15)
        a.cue!.isLeading = false
        // From now on it lives around this dry place.
        a.home = a.pos
    }

    // MARK: Time

    func tick(_ delta: Double, _ p: Vec2) {
        guard delta > 0, delta.isFinite, p.x.isFinite, p.z.isFinite else { return }
        let dt = min(0.1, delta)
        lock = max(0, lock - dt)
        gestureTime = max(0, gestureTime - dt)
        func isVisible(_ a: Animal) -> Bool { visible.contains { $0 === a } }
        if let a = companion, !isVisible(a) { release(a) }
        if let a = calling {
            let d = distance(a.pos, p)
            calledFor += dt
            if !isVisible(a) || d > Self.voiceReach + 3 || (a.cue?.halted ?? 0) > 6 || calledFor > 24 {
                stopCall()
                life.say("O jumento ficou esperando. Tente chegar mais perto pela rua.", 3.1)
            } else if d <= 1.73 && isReachable(a, p) {
                stopCall()
                lock = 0
                life.say("O jumento reconheceu o assobio.", 2.5)
            }
        }
        for a in visible {
            let d = distance(a.pos, p)
            if a.cue == nil && d > 3.8 { continue }
            var c = a.cue ?? AnimalCue()
            c.elapsed = min(c.duration, c.elapsed + dt)
            (c.sated, c.settled, c.hold) = (max(0, c.sated - dt), max(0, c.settled - dt), max(0, c.hold - dt))
            if !c.isBusy { (c.response, c.offeredFrom) = (.quiet, nil) }
            a.cue = c
            if c.isLeading && a !== calling && (d > Self.voiceReach || c.halted > 7) {
                release(a)
                life.say(a.kind == .donkey ? "O jumento ficou esperando. Volte pela rua." : "A galinha ficou para trás.", 3)
                c = a.cue!
            }
            let isLured = a.kind == .chicken && life.bag.grain > 0 && c.sated <= 0
            c.isAttentive = c.isLeading || c.isBusy || d < (isLured ? 3.6 : a.radius + 1.81) && life.physics.clearLine(a.pos, p)
            c.approaches = isLured && c.isAttentive && !c.isLeading && !c.isBusy
            a.cue = c.isAttentive || c.isAccompanied || c.sated != 0 || c.settled != 0 || d <= 4 ? c : nil
        }
    }
}

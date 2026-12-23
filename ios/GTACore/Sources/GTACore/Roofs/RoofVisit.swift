// Ladders and terraces as he meets them: port of src/roof-visit.ts and of its part of src/main.ts.
import Foundation

/// The knock of a sandal on the wood, once for each foot that takes the weight.
struct RungSound {
    private var left = false, right = false

    /// Right 1, left −1, and 0 in all other frames.
    mutating func update(_ p: RoofPose?) -> Double {
        func stands(_ foot: RoofPose.Contact?) -> Bool { foot.map { $0.rung > 0.98 && $0.hold > 0.7 } ?? false }
        let l = stands(p?.leftFoot), r = stands(p?.rightFoot), side = r && !right ? 1.0 : l && !left ? -1 : 0
        left = l; right = r
        return side
    }
}

/// Joins the ascent and the crossing with the hero. In each frame: `prepare`, then `drive` instead of his own movement while it
/// returns true, `follow` for the camera, `settle`, and then the buttons.
public final class RoofVisit {
    public enum Action: Equatable, Sendable { case up(Int), down(Int), turn, cross(Int), stop }

    public let ladders: [RoofLadder]
    public let ascent: RoofAscent
    public let crossing: RoofRun
    /// The ladder of the terrace under his feet. In the air it is still the one that he left.
    public private(set) var terrace: RoofLadder?
    /// The hand and foot on the wood in this frame, for `TownMix.Movement.rung`.
    public private(set) var rung = 0.0

    private enum Turn { case ladder(RoofPose), lane }
    private let physics: VillagePhysics, hero: Walker, motion: Traversal
    private var knocks = RungSound(), turning: Turn?

    /// `busy`: at street level, a person, a tree or anything else that `physics` does not know stands there.
    public init(_ physics: VillagePhysics, _ hero: Walker, _ motion: Traversal, busy: @escaping (Vec2) -> Bool) {
        self.physics = physics; self.hero = hero; self.motion = motion
        ladders = RoofLadder.all(in: physics)
        let free: (Point3) -> Bool = { p in physics.isAboveStreet(Vec2(p.x, p.z), p.y) || !busy(Vec2(p.x, p.z)) }
        ascent = RoofAscent(ladders, physics, clear: free)
        crossing = RoofRun(ladders) { !physics.cameraSolid($0.x, $0.y + 0.9, $0.z, radius: 0.28) && free($0) }
    }

    /// `drive` has him now.
    public var isActive: Bool { ascent.isActive || crossing.isActive }

    /// The people, the doors and the shops of the street are not for him now.
    public var isAbove: Bool { ascent.isActive || physics.isAboveStreet(hero.pos, motion.y) }

    /// Before the movement. `manual`: the stick or a jump. `free`: nothing in his hands and no conversation.
    public func prepare(manual: Bool, free: Bool) { if manual || !free { crossing.cancel() } }

    /// Moves him for one frame and returns true, or returns false when he moves himself. `pilot` is his ordinary controller.
    public func drive(_ dt: Double, _ pilot: RoofRun.Pilot) -> Bool {
        if let pose = ascent.update(dt) {
            hero.pos = Vec2(pose.at.x, pose.at.z)
            hero.heading = pose.heading
            motion.reset(hero.pos, floor: pose.at.y, free: false)
            turning = .ladder(pose)
        } else if crossing.isActive {
            crossing.update(dt, hero, motion, pilot)
            turning = .lane
        }
        return turning != nil
    }

    /// The camera turns to the wall or to the other terrace once the player has left it alone for `idle` seconds.
    public func follow(yaw: inout Double, pitch: inout Double, idle: Double, _ dt: Double) {
        let aim: (yaw: Double, pitch: Double, wait: Double, rate: Double, limit: Double)
        switch turning {
        case .ladder(let p): aim = (atan2(p.dx, -p.dz), 0.275 - 0.157 * p.blend, 0.56, 3.25, 2.16)
        case .lane: aim = (hero.heading, 0.34, 0.42, 3.8, 2.45)
        case nil: return
        }
        guard dt > 0, idle >= aim.wait else { return }
        let k = 1 - exp(-aim.rate * dt), delta = aim.yaw - yaw
        yaw += clamp(k * atan2(sin(delta), cos(delta)), -aim.limit * dt, aim.limit * dt)
        pitch += (aim.pitch - pitch) * k
    }

    /// After every movement, also his own, and after `follow`.
    public func settle() {
        turning = nil
        rung = knocks.update(ascent.pose)
        if ascent.isActive || !isAbove { terrace = nil } else if !motion.airborne { terrace = motion.standing ? terraceHere() : nil }
    }

    private func terraceHere() -> RoofLadder? {
        guard let home = physics.home(at: hero.pos) else { return nil }
        return ladders.first { $0.home == home.id && abs(motion.y - $0.end.y) < 0.28 }
    }

    private var feet: Point3 { Point3(hero.pos, y: motion.y) }

    /// The only buttons while he is above the street or on the way; nil in the street. `free` as in `prepare`.
    func targets(free: Bool, wrap: (Action) -> GameSimulation.Action) -> [ActionTarget]? {
        guard isAbove || crossing.isActive else { return nil }
        guard free else { return [] }
        func here(_ a: Action, _ label: String) -> ActionTarget { ActionTarget(action: wrap(a), kind: .act, label: label, anchor: hero.pos, height: motion.y) }
        if crossing.isActive { return [here(.stop, motion.airborne ? "Assumir controle" : "Parar corrida")] }
        if ascent.isActive { return [here(.turn, ascent.isApproaching ? "Interromper" : ascent.isGoingUp ? "Voltar ao chão" : "Voltar ao alto")] }
        guard motion.standing, let terrace else { return [] }
        return [stairs(ascent.near(feet, id: terrace.id), wrap), crossing.available(hero.pos, motion).map { here(.cross($0.id), "Cruzar o vão") }].compactMap { $0 }
    }

    /// In the street, the ladder beside him. It comes before every other button.
    func ladder(wrap: (Action) -> GameSimulation.Action) -> ActionTarget? {
        guard motion.standing, !motion.wet, let choice = ascent.near(feet), choice.up else { return nil }
        return stairs(choice, wrap)
    }

    private func stairs(_ c: RoofAscent.Choice?, _ wrap: (Action) -> GameSimulation.Action) -> ActionTarget? {
        c.map {
            let l = $0.ladder, a = $0.up ? l.start : l.end
            return ActionTarget(action: wrap($0.up ? .up(l.id) : .down(l.id)), kind: .act, label: $0.up ? "Subir ao terraço" : "Descer a escada",
                                anchor: Vec2(a.x, a.z), height: a.y)
        }
    }

    /// False when the way has been closed since the button was painted.
    @discardableResult
    public func use(_ action: Action) -> Bool {
        switch action {
        case .stop: crossing.cancel()
        case .cross(let id): return crossing.begin(hero.pos, motion, id: id)
        case .turn: return ascent.reverse()
        case .up(let id), .down(let id):
            guard ascent.start(feet, heading: hero.heading, id: id) else { return false }
            motion.reset(hero.pos, floor: motion.y, free: false)
        }
        return true
    }

    /// The three lines of the interface up there.
    public var info: (title: String, objective: String, detail: String)? {
        let town = "TERRAÇOS DE CAFARNAUM"
        if let to = crossing.destination {
            let back = crossing.phase == .retreat
            return (town, back ? "Recuando da borda" : "Rumo à casa \(to.home + 1)",
                    back ? "Espere a passagem ficar livre antes de tentar outra vez." : "Mova-se ou pule para assumir o controle.")
        }
        if ascent.isActive {
            if ascent.isWaiting { return ("ESCADA DE MADEIRA", "Aguarde a passagem", "Você pode esperar ou voltar pela escada.") }
            return ("ESCADA DE MADEIRA", ascent.isGoingUp ? "Subindo ao terraço" : "Voltando à rua",
                    "A subida e a descida são automáticas. Use a ação para voltar.")
        }
        guard let terrace else { return nil }
        return (town, physics.doors[terrace.home]?.home.name ?? "Casa \(terrace.home + 1)", crossing.available(hero.pos, motion) != nil
            ? "Para saltar até a casa em frente, corra e pule da beirada ou escolha Cruzar o vão."
            : "Aproxime-se do alto da escada para descer. Você também pode pular da borda.")
    }

    /// For a cut or a return to a safe place.
    public func reset() {
        crossing.cancel()
        ascent.reset()
        knocks = RungSound(); terrace = nil; turning = nil; rung = 0
    }
}

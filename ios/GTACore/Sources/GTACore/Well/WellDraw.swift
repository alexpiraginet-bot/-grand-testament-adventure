// Port of src/well-draw.ts: walking to the kerb, drawing the water and letting go of the rope.
import Foundation

/// One draw of water. He walks to the kerb by himself, one press adds strength to the pull, and moving, jumping or `drop` frees
/// him at once. Dropping the pail never undoes a filling nor gives a second one.
public final class WellDraw {
    /// What the game answers.
    public struct World {
        /// He can walk from one point to the other beside this well.
        public var clear: (Station, Vec2, Vec2) -> Bool
        /// The flask takes the water. False when the well can no longer be used.
        public var fill: (Station) -> Bool
        public var notice: (_ message: String, _ seconds: Double) -> Void
        /// Called in every frame of a draw, so that the neighbour who led him here waits.
        public var hold: (_ id: Int) -> Void
        public init(clear: @escaping (Station, Vec2, Vec2) -> Bool, fill: @escaping (Station) -> Bool,
                    notice: @escaping (String, Double) -> Void, hold: @escaping (Int) -> Void) {
            self.clear = clear; self.fill = fill; self.notice = notice; self.hold = hold
        }
    }
    public enum Action: String, Sendable { case pull = "rope:pull", drop = "rope:drop" }
    /// The well in motion. `side` is 1 when he stands in front of it and -1 behind.
    public struct Rig { public let station: Station; public let side: Double; public fileprivate(set) var frame: WinchFrame }
    public enum Phase: String, Sendable { case idle, walking, turning, arrived, blocked, dip, lift, tilt, pour, lower, release }

    private struct Timed { var rig: Rig; var left: Double }
    private static let endBoost = 2.59
    private let world: World
    private var plan: WellPlan?
    private var cooling: Rig?
    private var jumping, retreat: Timed?
    private var stride: Vec2?
    private var grip = Vec2(0, 0)
    private var arm: (rig: Rig, scale: Double)?
    private var paid = false, back = 0.0, roll = 0.0

    /// The well that has to be drawn in motion, also while the pail is still falling.
    public private(set) var rig: Rig?
    /// He pulls with more strength.
    public private(set) var boosted = false
    /// Fillings, whole draws and draws that he broke off.
    public private(set) var refills = 0, finished = 0, cancelled = 0

    public init(_ world: World) { self.world = world }

    /// From the press until the last movement of the rope.
    public var isActive: Bool { plan != nil }
    public var isBusy: Bool { plan != nil || arm != nil || cooling != nil }
    /// Where his hands are, and how much they still follow the well.
    public var hands: (rig: Rig, weight: Double)? { arm.map { ($0.rig, $0.scale) } }
    /// The arms still make room for the knee after he let go. `walking` when he left on foot.
    public var guarding: (rig: Rig, walking: Bool)? { (jumping ?? retreat).map { ($0.rig, isWalkingAway) } }
    private var isWalkingAway: Bool { retreat != nil && (jumping == nil || arm != nil) }
    public var station: Station? { plan?.station }
    public var side: Double { plan?.side ?? rig?.side ?? 1 }

    public var phase: Phase {
        guard let plan else { return cooling != nil || arm != nil ? .release : .idle }
        guard let t = arm?.rig.frame.t else { return Phase(rawValue: plan.phase.rawValue)! }
        return t < 1 ? .dip : t < Winch.lift ? .lift : t < Winch.startFlow ? .tilt : t < Winch.filled ? .pour : .lower
    }
    public var objective: String {
        guard let arm else { return "Chegue à borda" }
        return paid ? "Cantil cheio" : arm.rig.frame.t < Winch.lift ? "Puxe o balde" : "Encha o cantil"
    }
    private var canBoost: Bool { arm.map { !boosted && $0.rig.frame.t < Self.endBoost } ?? false }

    /// The only actions while he is at the rope.
    public var actions: [(action: Action, label: String)] {
        guard isActive else { return [] }
        return (canBoost ? [(.pull, "Puxar com força")] : []) + [(.drop, paid ? "Soltar a corda" : "Cancelar")]
    }

    @discardableResult
    public func begin(_ hero: Vec2, _ well: Station) -> Bool {
        if isBusy || well.kind != .well { return false }
        guard let next = WellPlan(from: hero, to: well, clear: { self.world.clear(well, $0, $1) }) else { block(); return false }
        boosted = false; paid = false; roll = 0
        retreat = nil; jumping = nil; stride = nil
        plan = next
        world.notice("", 0)
        world.hold(well.id)
        return true
    }

    @discardableResult
    public func use(_ action: Action) -> Bool {
        guard isActive else { return false }
        if action == .drop { drop(); return true }
        guard canBoost else { return false }
        boosted = true
        return true
    }

    private func block() { world.notice("Falta espaço na borda. Dê a volta ou espere a passagem liberar.", 3.2) }

    private func drop() {
        cancelled += 1
        stride = nil
        if jumping == nil, let rig, arm != nil { retreat = Timed(rig: rig, left: 0.50) }
        cooling = rig
        plan = nil
        back = 0
        roll = (arm?.rig.frame.t ?? 0) > 0.1 ? 0.48 : 0
        if !paid { world.notice("Você interrompeu a coleta.", 1.5) }
    }

    /// Another place, or an interruption of the game.
    public func reset() {
        stride = nil; retreat = nil; jumping = nil; cooling = nil; arm = nil; rig = nil; plan = nil
        boosted = false; paid = false; back = 0; roll = 0
    }

    /// First in each frame. `manual` is true when he moves the stick or jumps.
    public func prepare(_ dt: Double, allowed: Bool, manual: Bool, jump: Bool = false) {
        guard dt > 0 else { return }
        jumping?.left -= dt
        if let j = jumping, j.left <= 0 { jumping = nil }
        retreat?.left -= dt
        if let r = retreat, r.left <= 0 { retreat = nil }
        if jump, let rig { jumping = Timed(rig: rig, left: 1.25) }
        if plan != nil && (!allowed || manual) { drop() }
        if cooling != nil || arm != nil && plan == nil {
            back += dt
            if arm != nil {
                if back >= 0.24 { arm = nil } else { arm!.scale = 1 - ease(back / 0.24) }
            }
        }
    }

    /// While active, this replaces the stick.
    public func advance(_ hero: Walker, y: Double, _ dt: Double) -> Drive {
        guard plan != nil, dt > 0 else { return Drive() }
        let w = plan!.station, goal = plan!.goal
        world.hold(w.id)
        let clear: WellPlan.Clear = { self.world.clear(w, $0, $1) }
        guard var now = arm else {
            if let drive = plan!.step(hero, dt, clear: clear) { return drive }
            if plan!.phase != .arrived { drop(); block(); return Drive() }
            grip = hero.pos
            let first = Rig(station: w, side: plan!.side, frame: Winch.frame(0, floor: y - w.y))
            rig = first
            arm = (first, 1)
            return Drive()
        }
        let floor = now.rig.frame.floor
        if distance(hero.pos, goal) > 0.085 || abs(y - w.y - floor) > 0.08 || !clear(hero.pos, hero.pos) {
            drop(); block()
            return Drive()
        }
        grip = hero.pos
        let t = min(Winch.duration, Self.clock(now.rig.frame.t, dt, boosted))
        now.rig.frame = Winch.frame(t, floor: floor)
        arm = now
        rig = now.rig
        if !paid && t >= Winch.filled {
            if !world.fill(w) { drop(); return Drive() }
            paid = true
            refills += 1
        }
        if t >= Winch.duration { finished += 1; reset() }
        return Drive()
    }

    /// Strength saves time only between the first pull and the end of the second, whatever the frame rate.
    private static func clock(_ t: Double, _ dt: Double, _ boost: Bool) -> Double {
        if !boost || t >= endBoost || t + dt <= 1 { return t + dt }
        let from = max(t, 1), left = dt - (from - t), cost = (endBoost - from) / 1.15
        return left <= cost ? from + 1.15 * left : endBoost + left - cost
    }

    /// After the ordinary controller moved him: the shoulders turn only when the raised handle is clear.
    public func releaseTurn(_ hero: Walker, before: Double, _ dt: Double) {
        guard roll > 0, dt > 0 else { return }
        let d = hero.heading - before, elapsed = 0.48 - roll
        let cap: Double
        if jumping != nil || retreat != nil {
            cap = dt * (0.10 + 10.45 * ease((elapsed - 0.135) / 0.235))
        } else {
            cap = dt * (0.35 + 2.2 * (1 - (arm?.scale ?? 0)) + 8 * ease(elapsed / 0.38))
        }
        hero.heading = before + clamp(atan2(sin(d), cos(d)), -cap, cap)
        roll = max(0, roll - dt)
    }

    /// Last in each frame: the flask makes room for the knee that really rose or stepped.
    public func afterMove(y: Double, _ p: Vec2) {
        guard let from = cooling else { return }
        let station = from.station
        if retreat != nil && jumping == nil {
            let dx = p.x - grip.x, dz = p.z - grip.z, c = from.side * cos(station.rot), s = from.side * sin(station.rot)
            stride = Vec2(dx * c - dz * s, dz * c + dx * s)
        }
        let lift = jumping != nil ? max(0, y - station.y - from.frame.floor) : 0
        if let next = Winch.release(from.frame, back, lift: lift, walk: stride) {
            rig = Rig(station: station, side: from.side, frame: next)
        } else {
            cooling = nil
            rig = nil
        }
    }
}

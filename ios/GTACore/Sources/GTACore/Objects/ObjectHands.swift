// Port of src/physics/handling.ts and of the reach rules of src/interactions.ts: take, carry, set down and throw.
import Foundation

/// What the action button would do now, with the words of the original.
public struct ObjectPrompt: Equatable, Sendable {
    public enum Action: Equatable, Sendable { case take(Int), place, toss }
    public let action: Action
    public let label: String
    public let anchor: Vec2
}

public final class ObjectHands {
    public static let reach = 1.5
    /// Holding the button this long while carrying turns setting down into a throw.
    public static let throwHold = 0.38
    /// Shown once after taking something.
    public static let hint = "Toque para pousar. Segure e solte para arremessar."
    private static let liftTime = 0.335, lowerTime = 0.28
    private static let cone = 100 * Double.pi / 180

    private struct Load {
        let item: LooseObject
        var start: (position: Point3, rotation: Rotation3)
        var elapsed = 0.0
        var lower: Point3?
    }

    private unowned let all: ObjectPhysics
    private var load: Load?
    private var heldFor: Double?
    private var followThrough = 0.0
    /// Height of boards that `ObjectLand` does not know, nil where there are none. The piers of the layout to begin with.
    public var deck: (_ x: Double, _ z: Double) -> Double? = { _, _ in nil }
    /// Somebody stands or lies there, so that he sets nothing down on them.
    public var isTaken: (_ at: Vec2, _ radius: Double) -> Bool = { _, _ in false }
    /// True for a throw, false when it was set down.
    public var onRelease: ((_ thrown: Bool) -> Void)?

    init(_ all: ObjectPhysics) { self.all = all }

    public var carrying: Bool { load != nil }
    /// Index of the thing in his hands.
    public var carried: Int? { load?.item.index }
    /// It has reached his chest and may be set down or thrown.
    public var ready: Bool { load.map { $0.elapsed >= Self.liftTime && $0.lower == nil } ?? false }
    /// From 0 to 1 while the arms follow a throw, for the animation.
    public var followThroughPhase: Double? { followThrough > 0 ? 1 - followThrough / 0.21 : nil }

    func forget() { load = nil; heldFor = nil; followThrough = 0 }

    private static func forward(_ hero: Walker, _ d: Double, _ y: Double) -> Point3 {
        Point3(x: hero.pos.x + sin(hero.heading) * d, y: y, z: hero.pos.z - cos(hero.heading) * d)
    }

    // MARK: Prompt

    /// Every use of the button, the likeliest first.
    public func prompts(_ hero: Walker, feet y: Double) -> [ObjectPrompt] {
        if load != nil {
            guard ready else { return [] }
            let label = heldFor.map { $0 < Self.throwHold ? "Segure para lançar" : "Solte para lançar" } ?? "Pousar"
            let place = ObjectPrompt(action: .place, label: label, anchor: hero.pos)
            return heldFor == nil ? [place, ObjectPrompt(action: .toss, label: "Arremessar", anchor: hero.pos)] : [place]
        }
        if followThrough > 0 || (deck(hero.pos.x, hero.pos.z) ?? all.land.ground(hero.pos.x, hero.pos.z)) < -0.52 { return [] }
        var found: [(prompt: ObjectPrompt, off: Double, distance: Double, index: Int)] = []
        for o in all.current where o.kind.carriable {
            let at = o.ground, d = distance(at, hero.pos), rise = o.position.y - y
            if d > Self.reach || rise > 1.52 || rise < -0.47 { continue }
            if !o.settled {
                let v = all.world.state(o.body!).velocity
                if (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot() > 1.5 { continue }
            }
            // The eyes need to reach the near side of it, not its middle.
            let share = min(1, (o.half.x + 0.04) / max(0.001, d))
            let sight = Vec2(x: mix(at.x, hero.pos.x, share), z: mix(at.z, hero.pos.z, share))
            if !all.land.clearLine(hero.pos, sight) { continue }
            let turn = atan2(at.x - hero.pos.x, -(at.z - hero.pos.z)) - hero.heading
            let off = d > 1e-6 ? abs(atan2(sin(turn), cos(turn))) : 0
            if off > Self.cone { continue }
            found.append((ObjectPrompt(action: .take(o.index), label: "Pegar " + o.kind.goods.name, anchor: at), off, d, o.index))
        }
        return found.sorted { ($0.off, $0.distance, $0.index) < ($1.off, $1.distance, $1.index) }.map(\.prompt)
    }

    // MARK: Button

    /// Take on the press. While carrying, a press only starts the hold; `button` decides when it ends.
    /// Without `down` the thing is set down at once.
    @discardableResult
    public func use(_ action: ObjectPrompt.Action, _ hero: Walker, feet y: Double, down: Bool = false) -> Bool {
        if case .take(let index) = action {
            guard load == nil, prompts(hero, feet: y).contains(where: { $0.action == action }) else { return false }
            let o = all.items[index]
            load = Load(item: o, start: (o.position, o.rotation))
            o.carried = true
            all.world.setEnabled(o.body!, false)
            all.moved(o)
            return true
        }
        guard ready, heldFor == nil else { return false }
        if action == .toss { release(hero, thrown: true); return true }
        if down { heldFor = 0; return true }
        lower(hero, y)
        return true
    }

    /// Every frame with the state of the button. A short press sets down, a long one throws on release.
    public func button(_ hero: Walker, feet y: Double, _ dt: Double, down: Bool) {
        guard let held = heldFor, ready else { return }
        if down { heldFor = held + dt; return }
        heldFor = nil
        if held >= Self.throwHold { release(hero, thrown: true) } else { lower(hero, y) }
    }

    /// The finger left the screen without an answer, or the game paused.
    public func cancelPress() { heldFor = nil }

    // MARK: Motion

    private func lower(_ hero: Walker, _ y: Double) {
        guard var l = load else { return }
        let r = l.item.half.x
        func spot(_ turn: Double) -> Point3 {
            var goal = Self.forward(Walker(pos: hero.pos, heading: hero.heading + turn), 0.57 + r, y)
            let floor = max(deck(goal.x, goal.z) ?? -.infinity, all.land.supportAt(goal.x, goal.z, feetY: y + 1.08, grounded: false))
            // Over a high edge it goes as low as the hands and falls from there.
            goal.y = max(y - 0.14, min(y + 1.08, floor)) + l.item.half.y + 0.048
            return all.land.clip(l.item.position, goal, l.item)
        }
        // Before him. Where a wall or somebody is there, to one of his sides: neither against his own body nor on their feet.
        l.lower = [0, 0.5, -0.5, 1, -1, 1.5, -1.5].lazy.map(spot).first {
            let at = Vec2($0.x, $0.z)
            return distance(at, hero.pos) > bodyRadius + r + 0.06 && !self.isTaken(at, r + 0.1)
        } ?? spot(0)
        l.start = (l.item.position, l.item.rotation)
        l.elapsed = 0
        load = l
    }

    private func release(_ hero: Walker, thrown: Bool) {
        guard let o = load?.item, let body = o.body else { return }
        let stone = o.kind == .stone, mass = o.kind.goods.mass
        let speed = thrown ? (stone ? 11.8 : 6.4 - 0.43 * mass) : 0
        let lift = thrown ? (stone ? 0.98 : 2.85 - 0.16 * mass) : 0
        if thrown { followThrough = 0.21 }
        o.carried = false
        all.world.setEnabled(body, true)
        all.world.teleport(body, to: o.position, o.rotation)
        if o.kind != .stone {
            o.clearingHero = true
            all.world.ignoreHero(body, true)
        }
        all.activate(o)
        let s = sin(hero.heading), c = cos(hero.heading)
        let roll = thrown ? (stone ? 0.4 : 2.72) : 0
        all.world.setVelocity(body, Point3(x: s * speed, y: lift, z: -c * speed),
                              Point3(x: -c * roll, y: thrown ? (stone ? 21 : 1.04) : 0, z: -s * roll))
        load = nil
        heldFor = nil
        all.moved(o)
        onRelease?(thrown)
    }

    /// Once a frame after the hero is posed. `hand` is the point between his palms; without it a point in front of the
    /// chest. A swimmer or climber lets go (`wet`).
    public func follow(_ dt: Double, _ hero: Walker, feet y: Double, hand: Point3? = nil, wet: Bool = false) {
        guard dt > 0 else { return }
        followThrough = max(0, followThrough - dt)
        guard var l = load else { return }
        if wet { release(hero, thrown: false); return }
        l.elapsed += dt
        let o = l.item
        let t = ease(l.elapsed / (l.lower == nil ? Self.liftTime : Self.lowerTime))
        let target = l.lower ?? hand ?? Self.forward(hero, 0.43, y + 1.045)
        let a = l.start.position
        let goal = Point3(x: mix(a.x, target.x, t), y: mix(a.y, target.y, t) + 0.082 * sin(t * .pi), z: mix(a.z, target.z, t))
        o.position = l.lower == nil && t >= 1 ? all.land.clip(Point3(hero.pos, y: y + 1.12), goal, o) : goal
        o.rotation = l.start.rotation.blended(to: Rotation3(yaw: -hero.heading), t)
        all.mark(o)
        load = l
        if l.lower != nil && t >= 1 { release(hero, thrown: false) }
    }
}

// Port of src/domestic-pose.ts and src/domestic-pose-mill.ts: one hand at the things of a house. He turns the mill by its
// lever, reaches into the grain or the water, lights a lamp, bakes, opens a door, bends to a mat.
import Foundation

/// What his hands do in a house. Made by `Household.task`.
public struct HomeTask {
    let house: Int
    /// Nil for a door.
    let fixture: Fixture.Kind?
    /// Middle of the thing, on the floor of the house.
    let place: Point3
    /// Where the thing looks, and the leaf of the door, which moves.
    let turn: Double, leaf: Obstacle?

    fileprivate var seconds: Double {
        switch fixture {
        case .mill: return HouseholdJob.Kind.mill.seconds
        case .oven: return 1.48
        case .grain: return 1.12
        case .lamp: return 0.95
        case .water: return 1.17
        case .mat: return 0.96
        case nil: return 0.72
        }
    }
    fileprivate var lean: Double {
        switch fixture {
        case .water: return 0.53
        case .grain: return 0.66
        case .lamp: return 0.38
        case .oven: return 0.25
        case .mill: return 0.216
        case .mat: return 0.15
        case nil: return 0.092
        }
    }
}

extension Household {
    /// What to give to `HeroBody.begin` when an action in a house worked. `fixture` is nil for the door.
    public func task(_ fixture: Fixture.Kind?, _ house: Int, from hero: Vec2) -> HomeTask? {
        guard let door = physics.doors[house] else { return nil }
        let plan = door.home.plan
        guard let fixture else {
            return HomeTask(house: house, fixture: nil, place: Point3(x: door.leaf.x, y: plan.y, z: door.leaf.z), turn: door.leaf.rot, leaf: door.leaf)
        }
        guard let f = door.home.fixtures.first(where: { $0.kind == fixture }), physics.home(at: hero)?.id == house else { return nil }
        if fixture == .mill && (job?.kind != .mill || job?.house != house) { return nil }
        let p = buildingPoint(plan, f.x, f.z)
        guard physics.clearLine(hero, p) else { return nil }
        return HomeTask(house: house, fixture: fixture, place: Point3(p, y: plan.y), turn: plan.rot + atan2(-f.x, -f.z), leaf: nil)
    }
}

final class DomesticPose {
    private struct Arm {
        let side: Double
        let shoulder, arm, fore, hand: Joint, fingers: [[Joint]], thumb: Joint?
        /// How a hand closes on the lever. The two hands of the figure are not mirror images.
        let fit: Fit
    }
    private struct Fit {
        /// Palm in the frame of the wrist.
        let palm: Triple
        let pitch, slant: Double, thumb: (Double, Double), fingers: [[Double]]
        static let right = Fit(palm: Triple(0.003, 0.1232, 0.0467), pitch: 0.3955, slant: 0.1945, thumb: (0.401, -0.653),
                               fingers: [[1.068, 0.272], [0.576, 0.263], [0.212, 0.229], [0.709, 1.154]])
        static let left = Fit(palm: Triple(0.003, 0.1251, -0.0458), pitch: 0.3782, slant: 0.2115, thumb: (0.505, -0.627),
                              fingers: [[0.89, 0.404], [0.512, 0.28], [0.861, 1.012], [0.611, 0.87]])
    }
    private struct Activity {
        let task: HomeTask, origin: Triple, arm: Int, isGripping: Bool
        let heading, distance: Double
        var elapsed: Double
        var place: Triple { Triple(task.place) }
    }

    private let root: Joint
    private let trunk: [Joint], arms: [Arm]
    /// Turns from the layers below, and the last ones of this layer, from which it lets go.
    private var below, last: KeptTurns
    private var active: Activity?
    private var release: (elapsed: Double, weight: Double, lever: Triple?)?
    private var weight = 0.0, isApplied = false
    /// Direction of the lever of the mill while he holds it, upwards. It turns around the pin in the stone.
    private(set) var lever: (house: Int, axis: Triple)?

    init?(_ rig: Rig) {
        rig.root.refresh()
        var trunk: [Joint] = []
        for name in ["Spine", "Spine1", "Spine2", "Neck", "Head"] {
            guard let joint = trunk.isEmpty ? rig[name] : rig[name, under: trunk.last] else { return nil }
            trunk.append(joint)
        }
        var arms: [Arm] = []
        for (name, side, fit) in [("Left", -1.0, Fit.left), ("Right", 1.0, Fit.right)] {
            guard let shoulder = rig[name + "Shoulder", under: trunk[2]], let arm = rig[name + "Arm", under: shoulder],
                  let fore = rig[name + "ForeArm", under: arm], let hand = rig[name + "Hand", under: fore],
                  (0.21...0.34).contains(arm.world.position.distance(to: fore.world.position)),
                  (0.19...0.31).contains(fore.world.position.distance(to: hand.world.position)) else { return nil }
            let fingers = ["Index", "Middle", "Ring", "Pinky"].map { finger -> [Joint] in
                var links: [Joint] = []
                for i in 1...3 {
                    guard let next = rig["\(name)Hand\(finger)\(i)", under: links.last ?? hand] else { break }
                    links.append(next)
                }
                return links
            }
            arms.append(Arm(side: side, shoulder: shoulder, arm: arm, fore: fore, hand: hand, fingers: fingers,
                            thumb: rig[name + "HandThumb1", under: hand], fit: fit))
        }
        root = rig.root
        self.trunk = trunk
        self.arms = arms
        let all = trunk + arms.flatMap { a in [a.shoulder, a.arm, a.fore, a.hand] + a.fingers.flatMap { $0 } + (a.thumb.map { [$0] } ?? []) }
        below = KeptTurns(all)
        last = KeptTurns(all)
    }

    func restore() {
        guard isApplied else { return }
        below.giveBack()
        isApplied = false
    }

    private static func angle(_ v: Triple) -> Double { atan2(v.x, -v.z) }
    private static func wrap(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
    private var heading: Double { Self.angle(root.liveTurn.turning(.ahead)) }

    /// Only for something that he can see and reach without a step.
    func begin(_ task: HomeTask) {
        let origin = root.livePosition, facing = heading
        var way = Triple(task.place) - origin
        way.y = 0
        let distance = way.length, turn = Self.wrap(Self.angle(way) - facing)
        guard (0.14...1.9).contains(distance), abs(turn) <= 1.42 else { return }
        // Pressed again: he need not lift his hand from the start.
        let again = release == nil && active?.task.house == task.house && active?.task.fixture == task.fixture
        active = Activity(task: task, origin: origin, arm: turn < -0.19 ? 0 : 1,
                          isGripping: task.fixture == .mill && (0.645...1.215).contains(distance) && abs(turn) < 0.72,
                          heading: facing, distance: distance, elapsed: again ? min(0.32, active!.elapsed) : 0)
        release = nil
    }

    private func stop() {
        active = nil
        release = nil
        weight = 0
        lever = nil
    }

    func update(_ dt: Double, speed: Double, job: HouseholdJob?, isBusy: Bool) {
        restore()
        guard let a = active else { return }
        if isBusy { return stop() }
        let step = clamp(dt, 0, 0.12), milling = job.flatMap { $0.kind == .mill ? $0 : nil }
        let moved = root.livePosition.distance(to: a.origin), turned = abs(Self.wrap(heading - a.heading))
        if moved > 1 || release == nil && turned > 1.2 { return stop() }
        let isMill = a.task.fixture == .mill
        if release == nil, speed > 0.06 || moved > 0.05 || turned > 0.06 || isMill && milling?.house != a.task.house {
            if weight == 0 { return stop() }
            release = (0, weight, lever?.axis)
        }
        if let r = release {
            release!.elapsed = r.elapsed + step
            if r.elapsed + step >= 0.17 { return stop() }
        }
        let progress: Double
        if isMill, let milling {
            progress = clamp(1 - milling.remaining / milling.kind.seconds)
        } else {
            active!.elapsed += step
            progress = clamp(active!.elapsed / a.task.seconds)
        }
        if progress >= 1 { return stop() }
        below.keep()
        if let r = release {
            let t = smoothstep(r.elapsed, 0, 0.17)
            last.pull(1 - t)
            if let axis = r.lever { lever = (a.task.house, axis.mixed(with: Self.resting(a.task.turn), t).unit) }
            weight = r.weight * (1 - t)
        } else {
            weight = smoothstep(progress, 0, isMill ? 0.175 : 0.335) * (1 - smoothstep(progress, isMill ? 0.825 : 0.616, 1))
            lever = nil
            animate(a, progress)
            below.pull(1 - weight)
            last.keep()
        }
        isApplied = true
        root.refresh()
    }

    /// A free lever leans a little into the yard.
    private static func resting(_ rot: Double) -> Triple { Triple(0.17 * sin(rot), (1 - 0.17 * 0.17).squareRoot(), 0.17 * cos(rot)) }

    /// Where his hand holds the lever, its direction, and how far away the turning stone has carried it (0…1).
    private func hold(_ a: Activity, _ progress: Double, _ ahead: Triple, _ right: Triple) -> (target: Triple, axis: Triple, far: Double) {
        let radius = 0.214, angle = Hearths.millAngle(a.task.turn, progress)
        let pin = a.place + Triple(radius * cos(angle), 0.445, -radius * sin(angle)), offset = pin - a.place
        // The stick keeps its length and leans in the pin, so its upper end goes around less than the stone.
        let x = 0.157 * arms[a.arm].side + 0.56 * offset.dot(right), z = 0.48 + 0.195 * (a.distance - 0.66) + 0.51 * offset.dot(ahead)
        // Close to it he holds lower.
        let height = 0.704 + 0.258 * clamp((a.distance - 0.67) / 0.535)
        var axis = a.origin - pin
        axis.y = 0
        axis = axis + right * x + ahead * z
        axis = axis.unit * (min(axis.length, height * 0.843) / height)
        axis.y = (1 - axis.dot(axis)).squareRoot()
        lever = (a.task.house, Self.resting(a.task.turn).mixed(with: axis, weight).unit)
        return (pin + axis * height, axis, clamp(0.5 + 0.5 * offset.dot(ahead) / radius))
    }

    /// Where the open hand goes. Never into a flame, and along with the leaf of a door on the side where he stood.
    private func touch(_ a: Activity, _ ahead: Triple, _ right: Triple, _ progress: Double) -> Triple {
        let p = a.place, lift = sin(.pi * progress)
        switch a.task.fixture {
        case .oven: return p - ahead * 0.285 + Triple(0, 1.22 - 0.07 * lift, 0)
        case .lamp: return p - ahead * 0.218 + right * (0.094 * arms[a.arm].side) + Triple(0, 0.88, 0)
        case .water: return p - ahead * 0.105 + Triple(0, 0.95 - 0.112 * lift, 0)
        case .grain: return p - ahead * 0.14 + Triple(0, 0.835 - 0.159 * lift, 0)
        case .mill: return p - ahead * 0.17 + Triple(0, 1.045, 0)
        case .mat: return p
        case nil:
            guard let leaf = a.task.leaf else { return p }
            let isOutside = (a.origin.x - p.x) * sin(a.task.turn) + (a.origin.z - p.z) * cos(a.task.turn) > 0
            let hand = buildingPoint(leaf, leaf.hx * 0.66, isOutside ? 0.19 : -0.15)
            return Triple(hand.x, p.y + 1.05, hand.z)
        }
    }

    private func rotate(_ j: Joint, _ axis: Triple, _ angle: Double) { j.face(Rotation3(axis: axis, angle) * j.liveTurn) }

    private func animate(_ a: Activity, _ progress: Double) {
        var ahead = a.place - a.origin
        ahead.y = 0
        ahead = ahead.unit
        let right = ahead.cross(.up), turn = Self.wrap(Self.angle(ahead) - a.heading)
        let grip = a.isGripping ? hold(a, progress, ahead, right) : nil
        let arm = arms[a.arm], other = arms[1 - a.arm], kind = a.task.fixture
        let target = grip?.target ?? touch(a, ahead, right, progress)
        let lean = grip.map { 0.147 + clamp(a.distance - 0.66, 0, 0.56) * 0.48 + $0.far * 0.5 } ?? a.task.lean
        let seen = kind == .mill ? a.place.y + 0.69 : target.y
        let gaze = clamp(atan2(a.origin.y + 1.53 - seen, a.distance), 0.13, 0.875)
        rotate(trunk[0], .up, -turn * 0.53)
        rotate(trunk[0], right, -lean * 0.59)
        rotate(trunk[1], right, -lean * 0.25)
        rotate(trunk[2], right, -lean * 0.16)
        rotate(trunk[3], .up, -turn * 0.29)
        rotate(trunk[3], right, (lean - gaze) * 0.6)
        rotate(trunk[4], right, (lean - gaze) * 0.4)
        // The free arm hangs down while the back bends.
        rotate(other.arm, right, lean * 0.78)
        if kind == .mat || abs(turn) > 1.06 { return rotate(arm.arm, right, lean * 0.78) }
        rotate(arm.shoulder, .up, arm.side * (grip.map { 0.24 + 0.31 * $0.far } ?? 0.17))
        let axis = grip?.axis ?? .up, y = ahead.across(axis).unit, z = axis.cross(y)
        let slant = grip != nil ? arm.fit.slant : kind == nil ? 0.14 : kind == .oven ? 0.165 : 0.55
        var wrist = Rotation3(right: axis, up: y, back: z) * .aroundZ(slant)
        if grip != nil { wrist = wrist * Rotation3(yaw: arm.fit.pitch) }
        let palm = grip != nil ? arm.fit.palm : Triple(0, 0.158, 0.023 * arm.side)
        reach(arm, target - wrist.turning(palm), ahead, right)
        guard grip != nil else {
            // A handle that passes by slips away before the wrist bends too far.
            let hand = wrist.turning(.up), fore = (arm.hand.livePosition - arm.fore.livePosition).unit, bend = acos(clamp(hand.dot(fore), -1, 1))
            if bend > 0.84 { wrist = Rotation3().slerp(to: Rotation3(from: hand, to: fore), 1 - 0.84 / bend) * wrist }
            return arm.hand.face(wrist)
        }
        arm.hand.face(wrist)
        for (finger, turns) in zip(arm.fingers, arm.fit.fingers) {
            for (i, joint) in finger.enumerated() { rotate(joint, axis, arm.side * (i < turns.count ? turns[i] : 0.23)) }
        }
        if let thumb = arm.thumb {
            rotate(thumb, axis, arm.fit.thumb.0 * arm.side)
            rotate(thumb, z, arm.fit.thumb.1)
        }
    }

    /// Brings the wrist to a point, or as near as the arm can. The elbow stays a little bent and outside.
    private func reach(_ a: Arm, _ wrist: Triple, _ ahead: Triple, _ right: Triple) {
        let start = a.arm.livePosition, elbow = a.fore.livePosition
        let u = elbow.distance(to: start), v = elbow.distance(to: a.hand.livePosition), way = wrist - start
        let length = clamp(way.length, abs(u - v) + 0.04, u + v - 0.004), axis = way.dot(way) < 1e-8 ? ahead : way.unit
        let pole = right * (0.49 * a.side) + .up * -0.82 + ahead * -0.79
        aim(a.arm, a.fore, bentJoint(start, along: axis, length, u, v, pole: pole))
        aim(a.fore, a.hand, start + axis * length)
    }
    private func aim(_ j: Joint, _ child: Joint, _ end: Triple) {
        let start = j.livePosition
        j.face(Rotation3(from: (child.livePosition - start).unit, to: (end - start).unit) * j.liveTurn)
    }
}

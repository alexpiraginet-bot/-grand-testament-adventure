// The body of the hero: the walk clip of src/animated-actor.ts and every layer that src/main.ts puts on top of it, in the
// same order in every frame. Takes what the other systems decided and gives the matrices of the skin and the places of
// hands and feet.
import Foundation

public struct HeroPoseState {
    /// Point between his feet as the physics has it, in the air too; heading 0 is north, clockwise.
    public var position = Point3(x: 0, y: 0, z: 0), heading = 0.0
    /// Over an edge or on a ladder: the legs do not walk.
    public var isClimbing = false
    /// More than 1 in fast-forward, so that he takes the real number of steps.
    public var strideRate = 1.0
    /// Open hand towards the listener.
    public var isInviting = false
    public var boarding: BoardingSteps?

    /// What both hands hold and its radius, when it is a loose object.
    public var held: WorkKind?, heldRadius: Double?
    /// Net or oars.
    public var gesture: HandGesture?
    /// 0…1 while the arms follow something he threw.
    public var release: Double?

    /// Speed over ground, water, air, edges, bench, ladder. `oars` is taken from `gesture`.
    public var motion = HeroMotion()
    /// A word with somebody in the street, and whether his hands are taken for anything else.
    public var courtesy: Courtesy?, handsAreTaken = false
    /// Seconds since the throw of a skipping stone began.
    public var skipping: Double?
    /// The work in a house, and whether something keeps him from it.
    public var job: HouseholdJob?, isBusy = false

    /// On the donkey, or on the way to or from its back. The body goes there; `position` stays what the physics has.
    public var rider: RiderState?
    /// The rope and the flask at a well, and its kerb for a moment after he left.
    public var well: WellHold?, kerb: WellGuard?
    /// His hand on the neck of an animal.
    public var petting: PettingHand?
    /// A table or a seat of the Temple that he turns over.
    public var heave: Heave?
    /// On the bed of his house.
    public var lying: Lying?
    /// How far he has sat down on the ground, 0…1.
    public var grounded = 0.0
    /// His hand on somebody, or a gesture of his arms.
    public var care: CareHold?
    /// How loud he is just now, 0…1, and the place in the world he looks at.
    public var speech = 0.0, gaze: Point3?
    /// 0…1: how far he lies on his back, with his feet where he stands, and whether his eyes are closed.
    public var repose = 0.0, isAsleep = false
    /// How far what he lies on leans towards his head, in radians: a boat on the waves.
    public var slope = 0.0
    /// The air around him, metres a second, for his clothes.
    public var wind = Point3(x: 0, y: 0, z: 0)
    public init() {}
}

/// Places in the world after the last pose. Pairs are left, then right.
public struct HeroPoints {
    public var ankles: [Point3] = [], balls: [Point3] = [], wrists: [Point3] = [], knuckles: [Point3] = []
    public var head = Point3(x: 0, y: 0, z: 0), neck = Point3(x: 0, y: 0, z: 0), hips = Point3(x: 0, y: 0, z: 0)
    /// Middle between the hands while they hold, throw or cast. What he carries hangs from here.
    public var grip: Point3?
    /// Where each hand closes on its oar.
    public var oars: [Point3]?
    /// The stone in his right hand before it flies.
    public var stone: Point3?
}

public final class HeroBody {
    let rig: Rig
    private let clip: WalkClip, model: SkinnedModel?
    private let standingOffset: Double
    private let ground: (Double, Double) -> Double
    private var lap = Point3(x: 0, y: 0, z: 0)
    /// Nil keeps the figure of the web version, which has no mass.
    private let balance: Balance?
    var showsWeight = true
    private let posture: HeroPosture?, hands: HandworkPose?
    let feet: FootPlacement?
    /// Nil walks with the clip of the web version.
    let gait: RecordedGait?
    /// How he waits. Nil for Jesus, who stands upright.
    let resting: RestingPose?
    private let stoop: StoopPose?
    /// Where his body points and how fast that turns, clockwise. The heading of the simulation turns as fast as a thumb does, and no trunk on two feet can.
    private(set) var facing = 0.0
    private var heading: Double?, turning = 0.0
    /// How fast the simulation turned him in the picture before, and for how long he has known that he has to turn on his place.
    private var veer = 0.0, waits = 0.0
    private let motion: MotionPose?, skip: SkippingPose?, polite: PolitePose?, home: DomesticPose?
    private let saddle: RidingPose?, well: WellPose?, petting: PettingPose?, care: CarePose?, heave: HeavePose?, sleep: SleepPose?, seat: GroundSeatPose?
    /// Only the bodies of the character workshop have joints in their clothes and in their face.
    private let cloth: ClothChains?
    let face: Face?
    private let named: (ankles: [Joint], balls: [Joint], wrists: [Joint], knuckles: [Joint], head: Joint, neck: Joint, hips: Joint)

    /// Time in the walk clip and how much he walks, for the sound of his steps, his wake and his prints.
    public private(set) var walkTime = 0.0, walkWeight = 0.0
    private var load = 0.0, isGoing = false, going = 0.0
    public private(set) var points = HeroPoints()

    /// `ground` is the height under a foot; not a number where there is none. Nil for a skeleton without the joints of a person.
    /// With `walks` he goes as people were recorded, in his own `manner`.
    /// `rest` is his face while nothing moves it; without one Jesus has his own and anybody else the one of his file.
    public convenience init?(_ model: SkinnedModel, bearing: Bearing = .recorded, hasWeight: Bool = false, walks: WalkLibrary? = nil, manner: Manner = .common, rest: Face.Rest? = nil, ground: @escaping (_ x: Double, _ z: Double) -> Double) {
        let rig = model.makeRig()
        self.init(rig, model.clip, model: model, soles: model.soles(rig), standingOffset: Double(model.standingOffset), bearing: bearing, hasWeight: hasWeight, walks: walks, manner: manner, rest: rest, ground: ground)
    }

    init?(_ rig: Rig, _ clip: WalkClip, model: SkinnedModel? = nil, soles: [SoleVertex], standingOffset: Double,
          bearing: Bearing = .recorded, hasWeight: Bool = false, walks: WalkLibrary? = nil, manner: Manner = .common, rest: Face.Rest? = nil, ground: @escaping (Double, Double) -> Double) {
        func pair(_ name: String) -> [Joint] { ["Left", "Right"].compactMap { rig[$0 + name] } }
        guard let head = rig["Head"], let neck = rig["Neck"], let hips = rig["Hips"] else { return nil }
        named = (pair("Foot"), pair("ToeBase"), pair("Hand"), pair("HandMiddle1"), head, neck, hips)
        guard [named.ankles, named.balls, named.wrists, named.knuckles].allSatisfy({ $0.count == 2 }) else { return nil }
        self.rig = rig
        self.clip = clip
        self.model = model
        self.standingOffset = standingOffset
        self.ground = ground
        // The asset faces south and the game north.
        rig.visual.turn = Rotation3(yaw: .pi)
        rig.visual.position.y = standingOffset
        clip.pose(rig, time: 0, walk: 0)
        rig.root.refresh()
        // Every layer measures the standing figure once.
        balance = hasWeight ? Balance(bearing, walksCalmly: walks != nil) : nil
        posture = HeroPosture(rig, bearing)
        motion = MotionPose(rig)
        motion?.wearsMantle = bearing == .command && walks != nil
        feet = FootPlacement(rig, soles: soles, bearing: bearing, ground: ground)
        hands = HandworkPose(rig)
        polite = PolitePose(rig)
        home = DomesticPose(rig)
        skip = SkippingPose(rig)
        saddle = RidingPose(rig)
        well = WellPose(rig)
        petting = PettingPose(rig)
        care = CarePose(rig)
        heave = HeavePose(rig)
        sleep = SleepPose(rig)
        seat = GroundSeatPose(rig)
        // The recorded walk starts from how he stands in the end, with his posture.
        if let walks, let posture {
            var made: RecordedGait?
            var waits: RestingPose?
            posture.apply(0, 0, walking: 0, isInviting: false, balance: nil, handsAreFree: false) {
                made = RecordedGait(rig, walks, manner, bearing)
                if let model, bearing == .recorded { rig.root.refresh(); waits = RestingPose(rig, skin: model.trunk(rig), manner) }
            }
            posture.restore()
            rig.root.refresh()
            (gait, resting, stoop) = (made, waits, StoopPose(rig))
            motion?.stepsDown = made != nil
        } else { (gait, resting, stoop) = (nil, nil, nil) }
        let bind = model?.makeRig()
        cloth = bind.flatMap { ClothChains(rig, bind: $0) }
        let own = rest ?? (bearing == .command ? .calm : .sculpted), share = model?.neckAtEyes
        face = bind.flatMap { Face(rig, bind: $0, rest: share == nil ? own.painted : own, neck: share ?? 0) }
        mark()
    }

    /// Something in a house that he has just done, for his hands to follow.
    public func begin(_ task: HomeTask) { home?.begin(task) }
    /// The lever of the mill while he holds it: a direction from the pin in the stone.
    public var millLever: (house: Int, axis: Point3)? { home?.lever.map { ($0.house, Point3($0.axis)) } }

    /// Where a flat stone lies in his hand `t` seconds after the throw began, with his body as it was last posed. The stone
    /// leaves the hand between two frames.
    public func stoneHand(at t: Double) -> Point3? {
        defer { skip?.restore() }
        return skip?.apply(t)
    }

    /// The matrices for the vertex shader. They place the skin around the point between his feet, looking north:
    /// draw them with `translation(position) * rotationY(-heading)` and nothing else.
    public func pose(_ dt: Double, _ s: HeroPoseState) -> [Mat4] {
        update(dt, s)
        let joints = model?.jointMatrices(of: rig, seenFrom: Placement(position: Triple(s.position), turn: Rotation3(yaw: -s.heading))) ?? []
        return s.repose > 0 ? joints.map { Self.lying(s.repose, slope: s.slope) * $0 } : joints
    }

    /// The whole figure goes back over its heels until it lies on a bed, the shoulder blades and not the spine on it.
    private static func lying(_ k: Double, slope: Double) -> Mat4 {
        let k = clamp(k), bed = 0.115
        return Mat4(translation: Float3(0, Float(bed * smoothstep(k, 0.4, 1)), 0), rotation: Rotation3.aroundX(k * (1.5 + slope)).float4, scale: Float3(1, 1, 1))
    }

    func stand(_ s: HeroPoseState) {
        rig.root.position = Triple(s.position)
        rig.root.turn = Rotation3(yaw: -(gait == nil ? s.heading : facing))
    }

    /// Something else than the ground moves him.
    private static func isCarried(_ s: HeroPoseState) -> Bool {
        let m = s.motion
        return s.isClimbing || s.boarding != nil || s.rider != nil || m.climb > 0 || m.vault != nil || m.roof != nil || m.oars != nil
    }
    /// The recorded run has taken over for the landing. After a leap over a wall nothing did, and there the pose of the flight fades first.
    private var isLanding = false
    /// Off the ground. Whoever comes down at a run has a foot that carries him from the moment it touches, although the pose of the flight still fades.
    private func flies(_ m: HeroMotion) -> Bool { m.air > 0.3 && !(isLanding && m.impact != nil) }
    /// Seconds until whoever leaps at a run touches the ground, when that is soon. The foot that comes down first is on its way by then.
    private static func comesDown(_ m: HeroMotion) -> Double? {
        guard m.air > 0.3, m.impact == nil, m.speed > 1, m.depth < 0.3 else { return nil }
        let time = m.timeToGround(m.vy)
        return time < 0.148 ? time : nil
    }
    private func isMoved(_ s: HeroPoseState) -> Bool { Self.isCarried(s) || s.motion.swim > 0.3 || flies(s.motion) || (s.motion.seat?.weight ?? 0) > 0.05 || s.grounded > 0.05 }

    /// His body turns after his eyes, within about half a second, so that his feet can come round one after the other. Hands at work and
    /// whatever carries him need it to be where the simulation has it.
    private func turn(_ dt: Double, _ s: HeroPoseState) {
        defer { heading = s.heading }
        guard gait != nil, showsWeight, let before = heading, abs(turnBetween(before, s.heading)) < 0.35 else { (facing, turning) = (s.heading, 0); return }
        guard dt > 0 else { return }
        let isBusy = isMoved(s) || s.gesture != nil || s.care != nil || s.well != nil || s.petting != nil || s.heave != nil || s.lying != nil || s.skipping != nil || s.job != nil
        if comesRound(dt, s, by: turnBetween(before, s.heading) / dt, isBusy) { return }
        // Hands that begin their work while he still turns bring him round quicker, but not from one picture to the next.
        firm = isBusy ? firm + (40 - firm) * (1 - exp(-9 * dt)) : mix(Self.calmTurn, 26, smoothstep(s.motion.speed, 2.2, 3.6))
        let own = firm, n = max(1, Int((dt * 120).rounded(.up))), h = dt / Double(n)
        for _ in 0..<n {
            turning += (own * own * turnBetween(facing, s.heading) - 2 * own * turning) * h
            facing += turning * h
        }
    }
    /// Radians a second of the spring that turns him when he walks or stands.
    private static let calmTurn = 12.0
    private var firm = HeroBody.calmTurn

    /// Whoever stands and turns to somebody does it as it was recorded. The simulation brings his heading there quicker, and he comes after it.
    private func comesRound(_ dt: Double, _ s: HeroPoseState, by now: Double, _ isBusy: Bool) -> Bool {
        defer { veer = now }
        guard let gait, !isBusy, s.motion.speed <= 0.06, (s.motion.aim ?? 0) < 0.06, !isGoing, !gait.walk.isSettling else { waits = 0; gait?.stopTurning(); return false }
        // A heading that comes to rest softly tells by how much slower it gets where that will be.
        let k = abs(veer) > 0.02 ? now / veer : 1, soon = k > 0 && k < 0.99 ? now * dt * k / (1 - k) : 0, left = -clamp(turnBetween(facing, s.heading) + soon, -.pi, .pi)
        if !gait.walk.isTurning {
            guard abs(left) > 0.42, feet?.stepping == nil else { waits = 0; return false }
            // He looks before he moves, for as long as nobody can tell how far it goes.
            waits += dt
            if waits < 0.15, soon == 0, abs(now) > 0.02 || waits < 0.03 { turning *= exp(-20 * dt); facing += turning * dt; return true }
            guard gait.turnRound(left, shows: going) else { return false }
            waits = 0
        }
        guard let step = gait.round(dt, left: left) else { return false }
        facing -= step
        turning = -step / dt
        return true
    }

    func update(_ dt: Double, _ s: HeroPoseState) {
        // From the last layer to the first, each gives back what it found. The rider and the heave also moved the root.
        sleep?.restore()
        heave?.restore()
        care?.restore()
        seat?.restore()
        well?.restore()
        petting?.restore()
        saddle?.restore()
        turn(dt, s)
        stand(s)
        skip?.restore()
        polite?.restore()
        motion?.restore()
        home?.restore()
        if dt > 0 { walk(dt * s.strideRate, s) }
        hands?.apply(s.held, dt, gesture: s.gesture, release: s.release, radius: s.heldRadius)
        points.grip = hands?.middle
        home?.update(dt, speed: s.motion.speed, job: s.job, isBusy: s.isBusy)
        points.oars = s.gesture?.oars == nil ? nil : zip(named.wrists, named.knuckles).map {
            var p = $0.livePosition.mixed(with: $1.livePosition, 0.81)
            p.y -= 0.031
            return Point3(p)
        }
        var state = s.motion
        state.oars = s.gesture?.oars
        motion?.apply(dt, state)
        polite?.apply(s.courtesy, isLoaded: s.motion.isLoaded || s.handsAreTaken)
        points.stone = s.skipping.flatMap { skip?.apply($0) }
        saddle?.apply(dt, s.rider)
        well?.apply(s.well)
        well?.brace(s.kerb)
        petting?.apply(s.petting)
        seat?.apply(s.grounded)
        care?.apply(s.care)
        heave?.apply(s.heave)
        sleep?.apply(dt, s.lying)
        // The clothes follow what the body did, the eyes where the head came to.
        if s.grounded > 0, lap != s.position || cloth?.seated == 0 { lie(at: s.position) }
        cloth?.seated = s.grounded
        cloth?.update(dt, wind: s.wind)
        if let face {
            rig.root.refresh()
            face.update(dt, speech: s.speech, closed: s.isAsleep ? 1 : s.lying?.sleep ?? 0, gaze: s.gaze)
        }
        mark()
    }

    /// How the ground lies on which he sits, so far as his robe reaches.
    private func lie(at p: Point3) {
        lap = p
        func high(_ x: Double, _ z: Double) -> Double { let y = ground(p.x + x, p.z + z); return y.isFinite && abs(y - p.y) < 0.3 ? y : p.y }
        let far = 0.45, a = high(far, 0), b = high(-far, 0), c = high(0, far), d = high(0, -far)
        cloth?.ground = (Triple(p.x, max(high(0, 0), (a + b + c + d) / 4), p.z), (a - b) / (2 * far), (c - d) / (2 * far))
    }

    /// Clip, posture and feet: `update` of src/animated-actor.ts.
    private func walk(_ dt: Double, _ s: HeroPoseState) {
        // A recorded walk has its whole speed again with the first foot that comes down. One that grew with the end of the jump would look like a start.
        let m = s.motion, soon = Self.comesDown(m), isUp = flies(m), up = gait == nil ? m.air : isUp && soon == nil ? 1 : 0, speed = s.isClimbing ? 0 : m.speed / s.strideRate * (1 - m.swim) * (1 - up)
        let isCarried = Self.isCarried(s), isMoved = isMoved(s)
        // Whoever has just come to a stand still has a last step to do.
        // And whoever turns back does not stop in between, though for a moment he gets nowhere.
        let turns = gait?.walk.isTurning == true, settles = !isMoved && (turns || gait?.walk.isSettling == true || isGoing && (m.aim ?? 0) > 0.3)
        // A runner who jumps goes on running.
        if m.air <= 0.3 { isLanding = false }
        let leaps = gait != nil && isUp && m.speed > 1 && m.vault == nil
        if !leaps { walkWeight.approach(speed > 0.06 || settles ? 1 : 0, 12, dt) }
        load.approach(m.isLoaded ? 1 : 0, 10, dt)
        rig.visual.position.y = standingOffset * (1 - walkWeight)
        if let balance, showsWeight {
            let weight = isCarried ? 0 : (1 - m.swim) * (1 - m.air) * (1 - (m.seat?.weight ?? 0)) * (1 - s.grounded)
            balance.update(dt / s.strideRate, Triple(s.position), heading: facing, towards: m.goal ?? s.heading, speed: m.speed, weight: weight)
            let lean = balance.lean
            rig.visual.turn = lean * Rotation3(yaw: .pi)
            let base = lean.turning(Triple(balance.shift + (gait == nil ? 0 : feet?.sidestep ?? 0), rig.visual.position.y, 0))
            rig.visual.position = base
        }
        if let gait, let posture, let feet {
            let rest = -turnBetween(facing, m.goal ?? s.heading)
            if speed > 0.06, !isGoing, let soon, let motion {
                gait.comeDown(left: motion.landsWithLeft, in: soon + dt, speed: speed)
                feet.leaveGround()
                isLanding = true
            } else if speed > 0.06, !isGoing, !settles { gait.begin(left: feet.stepping?.isLeft ?? feet.leadsWithLeft, done: feet.stepping?.done ?? 0, speed: speed, aim: m.aim, rest: rest, shows: going) }
            isGoing = speed > 0.06 || isGoing && settles && (m.aim ?? 0) > 0.3
            // Trunk and arms start and come to rest more slowly than the feet.
            going = clamp(going + (isGoing ? dt / 0.36 : turns ? dt / 0.24 : settles || leaps ? 0 : -dt / 0.62))
            let share = ease(going)
            gait.advance(dt, speed: speed, turning: clamp(-turning, -4, 4), grade: feet.grade, load: load, aim: m.aim, rest: rest, depth: m.depth, hurry: feet.hurry, isGoing: isGoing)
            walkTime = gait.clock
            hands?.restore()
            resting?.restore()
            stoop?.restore()
            gait.restore()
            posture.restore()
            feet.restore()
            clip.pose(rig, time: 0, walk: 0)
            posture.apply(speed, dt, walking: share, isInviting: s.isInviting, balance: showsWeight ? balance : nil,
                          handsAreFree: !s.handsAreTaken && s.held == nil && s.skipping == nil) { gait.apply(share) }
            stoop?.apply(dt, to: isCarried ? 0 : m.stoop, isUp: m.looksUp || isGoing)
            feet.isOverStone = m.vault != nil && motion?.stepsDown == true
            feet.apply(speed, dt, weight: walkWeight, clock: walkTime, load: load, boarding: s.boarding, gait: gait, isCarried: isMoved, settles: settles, rest: rest, wanted: m.aim ?? speed)
            if let resting {
                let isTaken = s.handsAreTaken || s.isBusy || s.held != nil || s.gesture != nil || s.care != nil || s.courtesy != nil || s.skipping != nil || s.lying != nil || s.heave != nil || s.grounded > 0
                resting.apply(dt / s.strideRate, allowed: !isTaken && !isCarried && !isGoing && !turns && stoop?.bend ?? 0 < 0.05 && m.swim < 0.05 && m.air < 0.05 && (m.seat?.weight ?? 0) < 0.01 && s.repose == 0, free: 1 - share)
            }
            return
        }
        let rate = feet?.rate(speed, load: load) ?? clamp(speed / 2.5, 0.55, 2.1)
        walkTime = (walkTime + dt * rate).truncatingRemainder(dividingBy: clip.duration)
        hands?.restore()
        posture?.restore()
        feet?.restore()
        clip.pose(rig, time: walkTime, walk: walkWeight)
        posture?.apply(speed, dt, idle: 1 - walkWeight, isInviting: s.isInviting, clock: walkTime, load: load,
                       balance: showsWeight ? balance : nil, handsAreFree: !s.handsAreTaken && s.held == nil && s.skipping == nil)
        feet?.apply(speed, dt, weight: walkWeight, clock: walkTime, load: load, boarding: s.boarding)
    }

    /// His sandals on the ground. Empty when his feet do not go as a person was recorded.
    var soles: [Sole] { feet?.soles ?? [] }

    private func mark() {
        rig.root.refresh()
        func at(_ j: Joint) -> Point3 { Point3(j.world.position) }
        points.ankles = named.ankles.map(at)
        points.balls = named.balls.map(at)
        points.wrists = named.wrists.map(at)
        points.knuckles = named.knuckles.map(at)
        points.head = at(named.head)
        points.neck = at(named.neck)
        points.hips = at(named.hips)
    }
}

extension SkinnedModel {
    /// The vertices that a foot or its toes move, bound to the joints of `rig`.
    func soles(_ rig: Rig) -> [SoleVertex] {
        let feet = Set(joints.indices.filter { rig.joints[joints[$0]].name.hasSuffix("Foot") || rig.joints[joints[$0]].name.hasSuffix("ToeBase") })
        return vertices.compactMap { v in
            let weights = [v.weights.x, v.weights.y, v.weights.z, v.weights.w].map(Double.init), sum = weights.reduce(0, +)
            let used = (0..<4).filter { weights[$0] > 0 }
            guard sum > 0, used.contains(where: { feet.contains(Int(v.joints[$0])) }) else { return nil }
            return SoleVertex(parts: used.map { k in
                let j = Int(v.joints[k]), p = inverseBind[j].point(Float3(v.px, v.py, v.pz))
                return (rig.joints[joints[j]], weights[k] / sum, Triple(Double(p.x), Double(p.y), Double(p.z)))
            })
        }
    }
}

// Somebody who belongs to a scene: a figure of the streets with a name, orders and poses of his own. The scene says where he goes,
// what his body does and whom he looks at, and he does it at a human pace: he rises before he walks, turns before he speaks and
// never jumps from one pose to another.
import Foundation

/// The body that somebody of a scene wears.
public struct StageLook: Sendable {
    /// Keys of `PersonCatalog.people` in order of preference. An app without the later figures takes the first that it has.
    public var figures: [String]
    /// Cloth dye 0...7, or −1 for the colours that the figure was made with.
    public var palette: Int
    /// Metres. nil is the height of the figure.
    public var height: Double?
    public var build: Double
    public init(_ figures: String..., palette: Int = -1, height: Double? = nil, build: Double = 1) {
        (self.figures, self.palette, self.height, self.build) = (figures, palette, height, build)
    }

    private static let men = ["cordoeiro", "viajante", "pescador", "estivador", "escriba", "oleiro", "pastor", "mercador", "mestre"]
    private static let women = ["tecela", "moca", "padeira", "hortela", "forneira", "tintureira", "feirante"]
    /// People of a crowd, all a little different. The same number is always the same person.
    public static func man(_ n: Int) -> StageLook { some(men, n) }
    public static func woman(_ n: Int) -> StageLook { some(women, n) }
    public static func old(_ n: Int, woman: Bool = false) -> StageLook {
        var look = StageLook(woman ? "matriarca" : "anciao", woman ? "feirante" : "oleiro", palette: n % 8)
        look.height = (woman ? 1.53 : 1.63) + 0.05 * fraction(n)
        return look
    }
    private static func some(_ list: [String], _ n: Int) -> StageLook {
        var look = StageLook(palette: (n * 5 + 3) % 8, build: 0.96 + 0.09 * fraction(n * 7 + 1))
        look.figures = [list[n % list.count], list[(n * 2 + 1) % 3], list[0]]
        return look
    }
    private static func fraction(_ n: Int) -> Double { let v = sin(Double(n) * 12.9898) * 43758.5453; return v - floor(v) }
}

/// Whom or what somebody looks at, or turns to.
public enum StageAim: Equatable {
    case nobody, hero, person(StagedPerson), place(Point3)
    public static func == (a: StageAim, b: StageAim) -> Bool {
        switch (a, b) {
        case (.nobody, .nobody), (.hero, .hero): return true
        case (.person(let p), .person(let q)): return p === q
        case (.place(let p), .place(let q)): return p == q
        default: return false
        }
    }
}

public final class StagedPerson {
    public let name: String
    /// For the painter. Below −1000, so that it is never that of somebody of the streets, of the boats or of the quays.
    public let id: Int
    /// Somebody who is given other clothes changes the palette.
    public internal(set) var look: StageLook
    public let figure: String
    public let isMale: Bool
    public let height: Double

    public internal(set) var pos: Vec2
    /// He was put on something: a bed while he lies on it, or a roof.
    private var perch: Double?
    public internal(set) var y: Double
    /// 0 is north, clockwise, as everywhere. Somebody who lies has his feet there.
    public internal(set) var heading: Double
    public private(set) var speed = 0.0

    /// Set by the scene at any time.
    public var watches = StageAim.nobody
    /// Turns to it whenever he stands or sits still.
    public var faces = StageAim.nobody
    /// 0...1: how much he shakes.
    public var tremble = 0.0
    /// How he holds himself when he is on his feet: `.stooped` for the weak, the old and the sick.
    public var upright = Posture.standing
    /// A basket in both hands. Only the ten figures of the web version have hands fitted to it.
    public var cargo: Cargo?
    /// Works with his hands in front of him.
    public var isBusy = false
    /// The street people walk around him, and the hero cannot walk through him.
    public var isSolid = true
    /// A staff from the hand of `.staff` to the ground.
    public var hasStaff = false
    /// How much room the people of the streets leave around him, in metres. nil is that of anybody.
    public var berth: Double?
    /// He lies on something that leans: how much lower his right side and his feet are, for each metre.
    var slant = (side: 0.0, end: 0.0)
    /// What suffering has left on him: a cold shade, dust, torn cloth, sores.
    public var marks = BodyMarks()
    /// The group that he belongs to moves him.
    weak var gathering: Gathering?
    /// Whom he holds in his arms: these two do not make room for each other.
    weak var friend: StagedPerson?
    /// Two hands go around his head: he lets him come that near.
    var isHeldClose = false
    /// Jesus comes to lay his hand on him: he waits for it, and does not make room for him as for one who passes by.
    var awaitsHand = false

    public private(set) var posture: Posture
    public private(set) var bearings: Bearings
    /// The way to the place where he was sent.
    public private(set) var goal: Vec2?
    public private(set) var pace = 1.15
    /// He waits on his way for somebody.
    var isHalted = false
    /// Seconds for which the hero may pass him, after he pressed against him.
    var yielding = 0.0
    /// He is on his way out of the world.
    var leavesAtGoal = false
    /// It is late, and he goes to a door. Whoever talks to him keeps him for a moment.
    var goesHome = false
    /// How often he looked for another way from the same place.
    private var tries = 0, triedAt = Vec2(0, 0)
    /// How long he has been on the move since he was there.
    private var astir = 0.0, stirredAt = Vec2(0, 0)
    /// He stands in a bench or against a board, from where no step leads on: he climbs out of it first.
    private var climbsOut = false
    /// He cannot reach the place where he was sent.
    public private(set) var isStuck = false

    let actor: PersonActor
    var fade = 1.0, isLeaving = false
    /// Drawn in this frame.
    public internal(set) var isVisible = false
    var nextSight = 0.0, inSight = true

    private(set) var path: [Vec2] = []
    private var next = 0, search: FootpathSearch?, arriveWithin = 0.14, arrivalFacing: Double?
    private var velocity = Vec2(0, 0), stride = 0.0, time: Double, slow = 0.0, talking = 0.0
    private var from: StagePose, to: StagePose, share = 1.0, takes = 0.4
    private var queue: [(Posture, Double)] = []
    /// What the body does now, before the hands go anywhere.
    private(set) var pose: StagePose
    private var gaze = 0.0, nod = 0.0
    private var reach: [(isLeft: Bool, at: Point3, weight: Double, isHeld: Bool, pole: SIMD3<Double>, palm: SIMD3<Double>?, fingers: SIMD3<Double>)] = []
    /// Somebody else moves him: a litter, a boat or the arms of a friend.
    var isCarried = false

    init(name: String, id: Int, look: StageLook, figure: PersonFigure, at pos: Vec2, y: Double, heading: Double, posture: Posture, bearings: Bearings) {
        (self.name, self.id, self.look, self.pos, self.y, self.heading, self.posture, self.bearings) = (name, id, look, pos, y, heading, posture, bearings)
        self.figure = figure.spec.id
        isMale = figure.spec.rig.male
        height = look.height ?? figure.spec.rig.height
        actor = PersonActor(figure)
        time = Double(abs(id) % 97) * 0.37
        var p = posture.pose(height: height)
        bearings.dress(&p)
        (from, to, pose) = (p, p, p)
    }

    // MARK: Orders

    /// Changes what legs and back do, and the arms when they are given. He passes through what lies between.
    public func take(_ posture: Posture, _ bearings: Bearings? = nil) {
        if let bearings { self.bearings = bearings }
        if posture == self.posture && queue.isEmpty { turnTo(posture, 0.65); return }
        queue = Posture.way(from: self.posture, to: posture)
        self.posture = posture
        nextKey()
    }
    public func hold(_ bearings: Bearings) {
        if bearings == self.bearings { return }
        self.bearings = bearings
        if bearings != .embrace, friend != nil { friend = nil; letGo() }
        // The key that is under way keeps its time.
        if queue.isEmpty { turnTo(posture, 0.65) } else { from = pose; to = dressed(queue[0].0) }
    }
    /// He is in his pose already, for a scene that begins or comes back.
    public func settle() {
        queue = []
        (from, to, pose, share) = (dressed(posture), dressed(posture), dressed(posture), 1)
    }
    /// No change of the posture is under way.
    public var isSettled: Bool { share >= 1 && queue.isEmpty }
    /// On his feet, with nothing left to do before he can walk.
    public var isUp: Bool { !posture.isLow && isSettled }

    private func dressed(_ p: Posture) -> StagePose {
        var pose = p.pose(height: height)
        bearings.dress(&pose)
        return pose
    }
    private func turnTo(_ p: Posture, _ seconds: Double) { (from, to, share, takes) = (pose, dressed(p), 0, seconds) }
    private func nextKey() { if let k = queue.first { turnTo(k.0, k.1) } }

    /// Walks there along the streets and through the doors. `within` is how near is near enough.
    public func go(to p: Vec2, pace: Double = 1.15, within: Double = 0.14, facing: Double? = nil) {
        arrivalFacing = facing
        self.pace = pace
        arriveWithin = within
        if let goal, distance(goal, p) < 0.05 { return }
        if distance(pos, p) <= within { stop(); if let facing { faces = .nobody; turnGoal = facing }; return }
        goal = p
        isStuck = false
        (path, next, search) = ([], 0, nil)
        (out, hasLeft) = (nil, false)
        turnGoal = nil
        if posture.isLow { take(upright) }
    }
    public func stop() {
        goesHome = goesHome && distance(pos, goal ?? pos) <= arriveWithin + 0.6
        goal = nil
        out = nil
        (path, next, search) = ([], 0, nil)
        slow = 0
        (astir, stirredAt) = (0, pos)
    }
    /// He is on his way, or still has to rise for it.
    public var isGoing: Bool { goal != nil }

    /// A place in the open from which a long way can be found, and whether he already went to one.
    private var out: Vec2?, hasLeft = false
    private var turnGoal: Double?
    /// Turns on the spot.
    public func turn(to heading: Double) { (faces, turnGoal) = (.nobody, heading) }

    /// The trembling goes away.
    public func calm() { isCalming = true }
    private var isCalming = false
    private var later: [(left: Double, act: () -> Void)] = []
    /// Something that he does after some seconds. A scene that begins again forgets it.
    public func after(_ seconds: Double, _ act: @escaping () -> Void) { later.append((seconds, act)) }

    /// His mouth and head move as if he spoke.
    public func speak(_ seconds: Double) { talking = max(talking, seconds) }

    /// A hand goes to a place of the world and stays there until it is called again or `letGo`. `palm` is where the palm looks.
    public func reach(_ isLeft: Bool, to at: Point3, fingers: SIMD3<Double> = SIMD3(0, 0, 1), palm: SIMD3<Double>? = nil, elbow: SIMD3<Double> = SIMD3(0, -1, 0)) {
        if let i = reach.firstIndex(where: { $0.isLeft == isLeft }) { reach[i] = (isLeft, at, reach[i].weight, true, elbow, palm, fingers) } else { reach.append((isLeft, at, 0, true, elbow, palm, fingers)) }
    }
    public func letGo() { for i in reach.indices { reach[i].isHeld = false } }

    /// Where a part of him is now, for the hand of who cares for him.
    public enum Part: Sendable { case head, brow, shoulder, eyes, ear, mouth, leftHand, rightHand, chest }
    public func point(_ part: Part) -> Point3 {
        func p(_ j: Int, _ up: Double = 0, _ ahead: Double = 0) -> Point3 { actor.level < 0 ? Point3(pos, y: y + height * 0.8) : actor.part(j, up: up, ahead: ahead) }
        switch part {
        case .head: return p(5, 0.125, -0.012)
        case .brow, .eyes: return p(5, 0.07, 0.062)
        case .ear: return p(5, 0.045, -0.048)
        case .mouth: return p(5, 0.012, 0.066)
        case .shoulder: return p(24, 0.03, 0)
        case .chest: return p(3, 0, 0.07)
        case .leftHand: return p(15)
        case .rightHand: return p(27)
        }
    }

    /// On his back, at a part of his height.
    func back(left: Bool, up: Double) -> Point3 {
        let r = Vec2(cos(heading), sin(heading)), f = Vec2(sin(heading), -cos(heading)), k = left ? -0.09 : 0.09
        return Point3(x: pos.x + r.x * k - f.x * 0.11, y: y + height * up, z: pos.z + r.z * k - f.z * 0.11)
    }

    /// On a roof, and not in the streets.
    private(set) var isAloft = false
    /// `y` puts him on something that is higher than the ground.
    func rests(on y: Double, over floor: Double) { (perch, isAloft) = (y > floor + 0.03 ? y : nil, y > floor + 1.2) }

    // MARK: Every frame

    /// `others` are places that nobody may enter: the hero and the people around.
    func step(_ dt: Double, _ ground: StageGround, hero: Vec2, others: [Companion], mayThink: Bool) -> Bool {
        time += dt
        talking = max(0, talking - dt)
        yielding = max(0, yielding - dt)
        if isCalming { tremble.approach(0, 1.7, dt); if tremble < 0.01 { (tremble, isCalming) = (0, false) } }
        if !later.isEmpty {
            for i in later.indices { later[i].left -= dt }
            let due = later.filter { $0.left <= 0 }
            later.removeAll { $0.left <= 0 }
            for d in due { d.act() }
        }
        fade = isLeaving ? max(0, fade - dt / 0.7) : min(1, fade + dt / 0.7)
        if share < 1 {
            share = min(1, share + dt / takes)
            pose = from.mixed(with: to, share * share * (3 - 2 * share))
            if share >= 1, !queue.isEmpty { queue.removeFirst(); nextKey() }
        }
        for i in reach.indices { reach[i].weight.approach(reach[i].isHeld ? 1 : 0, 5, dt) }
        reach.removeAll { !$0.isHeld && $0.weight < 0.01 }
        var thought = false
        if !isCarried { thought = walk(dt, ground, others: others, mayThink: mayThink) }
        return thought
    }

    private func walk(_ dt: Double, _ ground: StageGround, others: [Companion], mayThink: Bool) -> Bool {
        var thought = false, want = Vec2(0, 0)
        if let goal, isUp, !isHalted {
            if path.isEmpty {
                // Over a roof he goes straight. The streets below are not his way.
                if isAloft || ground.mesh.canWalk(pos, goal) { path = [pos, goal]; next = 1 }
                else if mayThink {
                    thought = true
                    let s = search ?? FootpathSearch(ground.mesh, from: ground.standing(near: pos), to: out ?? goal)
                    search = s
                    for _ in 0..<10 where s.result == nil { s.advance() }
                    if let found = s.result {
                        search = nil
                        if found.points.count > 1 { climbsOut = tries > 0 && !isAloft && !ground.isFree(pos); path = found.points; next = climbsOut ? 0 : 1 } else if !hasLeft, distance(pos, goal) > 12 {
                            // The wide steps of a long search do not fit between things that stand close together: first he gets out of there.
                            (out, hasLeft) = (ground.open(from: pos, toward: goal), true)
                            if out == nil { isStuck = true; stop() }
                        } else { isStuck = true; stop() }
                    }
                }
            }
            if climbsOut, path.isEmpty || distance(pos, path[0]) < 0.08 { climbsOut = false }
            if next < path.count {
                // A corner is rounded early only where nothing stands between him and the point behind it.
                while next < path.count - 1, distance(pos, path[next]) < 0.42, isAloft || distance(pos, path[next]) < 0.1 || ground.mesh.canWalk(pos, path[next + 1]) { next += 1 }
                let end = path[path.count - 1], left = distance(pos, end), aim = path[next], d = max(1e-6, distance(pos, aim))
                if out != nil, left < 0.7 {
                    (out, path, next, search) = (nil, [], 0, nil)
                } else if left <= arriveWithin {
                    stop()
                    if let arrivalFacing { (faces, turnGoal) = (.nobody, arrivalFacing) }
                } else {
                    let v = min(pace, max(0.25, (left - arriveWithin * 0.5) * 2.4))
                    want = Vec2((aim.x - pos.x) / d * v, (aim.z - pos.z) / d * v)
                }
            }
        }
        // They make room for each other before they touch.
        var push = Vec2(0, 0)
        // Whoever is shut in among them goes through sideways.
        let squeeze = tries < 2 ? 1 : 0.55
        for o in others where !posture.isLow {
            let dx = pos.x - o.pos.x, dz = pos.z - o.pos.z, d = hypot(dx, dz), room = (o.radius + 0.36) * squeeze
            if d < room && d > 1e-6 {
                let k = (room - d) / room * 1.6
                push = Vec2(push.x + dx / d * k, push.z + dz / d * k)
                // Around him, not against him.
                if want.x * dx + want.z * dz < 0 {
                    let side = want.x * dz - want.z * dx > 0 ? 1.0 : -1.0, w = hypot(want.x, want.z)
                    push = Vec2(push.x + dz / d * side * w * 0.8, push.z - dx / d * side * w * 0.8)
                }
            }
        }
        let isMoving = want.x != 0 || want.z != 0
        want = Vec2(want.x + push.x, want.z + push.z)
        let size = hypot(want.x, want.z), top = max(pace, 0.7)
        if size > top { want = Vec2(want.x / size * top, want.z / size * top) }
        if !isMoving && size < 0.12 { want = Vec2(0, 0) }
        let k = 1 - exp(-7 * dt)
        velocity = Vec2(velocity.x + (want.x - velocity.x) * k, velocity.z + (want.z - velocity.z) * k)
        if posture.isLow || (!isMoving && hypot(velocity.x, velocity.z) < 0.04) { velocity = Vec2(0, 0) }
        var moved = 0.0
        if velocity.x != 0 || velocity.z != 0 {
            let p = climbsOut ? Vec2(pos.x + velocity.x * dt, pos.z + velocity.z * dt) : ground.move(pos, velocity.x * dt, velocity.z * dt, y)
            moved = distance(p, pos)
            pos = p
        }
        let floor = ground.floor(pos.x, pos.z)
        if perch != nil, isMoving, isAloft ? ground.support(pos.x, pos.z, y) < floor + 0.3 : !posture.isLow { perch = nil }
        let under = perch.map { isAloft && !posture.isLow ? ground.support(pos.x, pos.z, y) : $0 } ?? floor
        y += (under - y) * (1 - exp(-14 * dt))
        let now = dt > 0 ? moved / dt : 0
        speed += (now - speed) * (1 - exp(-10 * dt))
        if speed < 0.02 { speed = 0 }
        stride += moved * 2 * .pi / (1.03 * height / 1.73 * (1 + 0.6 * PersonActor.haste(speed)))
        // Something stands in his way: he looks for another way after a while.
        if isMoving && now < 0.18 * hypot(want.x, want.z) { slow += dt } else { slow = max(0, slow - dt * 2) }
        // Or they push him to and fro, and he gets nowhere with all his steps.
        if isMoving { astir += dt }
        if astir > 3.2 {
            if distance(pos, stirredAt) < 0.45 { slow = .infinity } else { tries = max(0, tries - 1) }
            (astir, stirredAt) = (0, pos)
        }
        if slow > 1.6 {
            slow = 0
            (path, next, search) = ([], 0, nil)
            tries = distance(pos, triedAt) < 0.5 ? tries + 1 : 1
            triedAt = pos
            // Every way ends at the same thing: whoever was leaving is gone. The others try as long as they are wanted there.
            if tries > 6, leavesAtGoal || goesHome { tries = 0; isStuck = true; stop() }
        }
        face(dt, now)
        return thought
    }

    private func face(_ dt: Double, _ now: Double) {
        if speed > 0.25 && now > 0.1 {
            heading += turnBetween(heading, atan2(velocity.x, -velocity.z)) * (1 - exp(-7 * dt))
            return
        }
        guard goal == nil || isHalted, let want = turnGoal ?? facing, posture != .lying, posture != .propped else { return }
        let left = turnBetween(heading, want)
        if abs(left) < 0.02 { turnGoal = nil; return }
        let rate = posture.isLow ? 0.9 : 2.6, step = min(abs(left), rate * dt * min(1, abs(left) * 2.5 + 0.15))
        heading += left > 0 ? step : -step
        // His feet follow with small steps.
        if !posture.isLow && abs(left) > 0.12 { stride += step * 1.9; speed = max(speed, min(0.26, abs(left) * 0.4)) }
    }

    private(set) var facing: Double?
    /// Where the scene wants him to look, once its places are known.
    func aim(_ dt: Double, hero: Point3) {
        func point(_ a: StageAim, eyes: Bool) -> Point3? {
            switch a {
            case .nobody: return nil
            case .hero: return Point3(x: hero.x, y: hero.y + (eyes ? 1.68 : 0), z: hero.z)
            case .person(let p): return p.point(.eyes)
            case .place(let p): return p
            }
        }
        facing = point(isHalted ? .hero : faces, eyes: false).flatMap { distance(Vec2($0.x, $0.z), pos) > 0.3 ? GTACore.heading(from: pos, to: Vec2($0.x, $0.z)) : nil }
        var side = 0.0, down = 0.0
        if let p = point(watches, eyes: true) {
            let d = max(0.35, distance(Vec2(p.x, p.z), pos)), eyes = self.point(.eyes)
            side = clamp(turnBetween(heading, GTACore.heading(from: pos, to: Vec2(p.x, p.z))), -1.15, 1.15)
            down = clamp(atan2(eyes.y - p.y, d), -0.75, 0.6)
            if posture == .lying { (side, down) = (side * 0.5, -0.12) }
            // Somebody behind him: the head goes back to the front.
            if abs(turnBetween(heading, GTACore.heading(from: pos, to: Vec2(p.x, p.z)))) > 2.1 { side = 0 }
        }
        gaze.approach(side, 4.5, dt)
        nod.approach(down, 4, dt)
    }

    /// His hands lie on the back of the one whom he holds.
    private func holdFriend() {
        guard let friend, friend.actor.level >= 0 else { return }
        let r = SIMD3(cos(heading), 0, sin(heading)), f = SIMD3(sin(heading), 0, -cos(heading))
        for i in reach.indices {
            let isLeft = reach[i].isLeft
            reach[i].at = friend.back(left: !isLeft, up: isLeft ? 0.79 : 0.7)
            reach[i].fingers = r * (isLeft ? 1 : -1) + SIMD3(0, 0.25, 0)
            reach[i].palm = f * -1
        }
    }

    /// The manner that a scene asks for, over what `manner` finds.
    public var asked: Manner?

    /// The body in this frame.
    func animate(_ dt: Double, distance: Double, isNear: Bool, portrait: Bool) {
        holdFriend()
        var body = StageBody(pose: pose, tremble: tremble)
        // Who looks up lifts the back a little, too.
        body.pose.neck += nod * 0.8 - (nod < 0 && bearings != .rest ? pose.neck * 0.5 * min(1, -nod * 2) : 0)
        for r in reach {
            let spot = StagePose.Spot(.world, SIMD3(r.at.x, r.at.y, r.at.z), fingers: r.fingers, palm: r.palm, pole: r.pole, weight: r.weight * r.weight * (3 - 2 * r.weight))
            func add(_ arm: inout StagePose.Arm) {
                for i in arm.spots.indices { arm.spots[i].weight *= 1 - spot.weight }
                arm.spots.append(spot)
            }
            if r.isLeft { add(&body.pose.leftArm) } else { add(&body.pose.rightArm) }
        }
        var f = FigureState(at: Point3(pos, y: y), height: height, build: look.build, heading: heading, speed: isCarried ? speed : speed, stride: stride, time: time, look: gaze)
        f.isNear = isNear
        f.slant = slant
        f.gesture = cargo != nil ? .carry : isBusy && speed < 0.2 ? .work : talking > 0 ? .greet : .idle
        f.load = cargo != nil
        f.manner = manner
        actor.act(f, body, dt: dt, distance: distance, portrait: portrait)
    }

    /// How he walks: as the scene says, or as his body and what ails him make him walk. Whoever is healed goes on in his own manner.
    public var manner: Manner {
        if let asked { return asked }
        switch bearings {
        case .staff, .staffBeside: return posture == .bent ? .bent : .staff
        case .crutch: return .lame
        case .grope: return .groping
        case .pain, .clutchHead: return .dragging
        case .sickArm, .wrapped, .coverMouth: return posture == .stooped ? .bowed : .quiet
        default: break
        }
        if posture == .bent { return .bent }
        let isOld = figure == "anciao" || figure == "matriarca"
        if posture == .stooped { return isOld ? .old : .bowed }
        if isOld { return .old }
        let list: [Manner] = isMale ? [.common, .broad, .hurried, .heavy, .common, .quiet] : [.common, .quiet, .hurried, .common, .cheerful, .heavy]
        return list[abs(id &* 7) % list.count]
    }

    /// Moved by something else, with the steps of `speed` when he walks along with it.
    func carry(to p: Vec2, y: Double, heading: Double, speed: Double = 0, _ dt: Double) {
        (pos, self.y, self.heading, self.speed) = (p, y, heading, speed)
        stride += speed * dt * 2 * .pi / (1.03 * height / 1.73)
    }

    /// Puts him somewhere at once. Only for a scene that begins or comes back.
    public func place(at p: Vec2, y: Double? = nil, heading: Double? = nil) {
        stop()
        pos = p
        if let y { self.y = y }
        (perch, isAloft) = (nil, false)
        if let heading { self.heading = heading }
        velocity = Vec2(0, 0)
        speed = 0
        turnGoal = nil
    }

    var drawn: DrawnPerson {
        var basket: DrawnBasket?
        if let cargo, let frame = actor.basket { basket = DrawnBasket(kind: cargo, level: actor.level < 3 ? 1 : 2, transform: actor.root * frame) }
        var p = DrawnPerson(id: id, figure: figure, palette: look.palette, position: Point3(pos, y: y), heading: heading, level: actor.level, root: actor.root, basket: basket)
        p.fade = Float(fade)
        p.marks = marks
        return p
    }
}

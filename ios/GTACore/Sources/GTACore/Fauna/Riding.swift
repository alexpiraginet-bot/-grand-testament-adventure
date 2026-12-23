// How the donkey obeys its rider, and how he gets to the saddle and back to the street: port of src/riding.ts.
import Foundation

/// The way between the street and the saddle, on one side of the donkey.
struct RideTransfer {
    let isMounting: Bool
    /// 1 on its right side, -1 on its left.
    let side: Double
    /// He faces the donkey.
    let heading: Double
    /// Where he stands beside it.
    let at: Point3
    /// The rider before he mounts, the saddle before he gets off.
    let from: Point3
    /// Footholds in order: from him to `at`, or from `at` one step away.
    var path: [Point3]
    let mount: MountPose
}

struct Riding {
    enum Refusal { case tooFar, unsafeBody, unsafeApproach, noExit }
    private enum Block { case terrain, body, exit }
    /// A stretch backwards that belongs to one press of the stick in this direction.
    private struct Retreat { let bearing: Double; var remaining: Double }

    static let top = 4.0
    private static let reverse = 0.85, accel = 3.2, brake = 4.8, turn = 2.7, fastTurn = 1.3, yawAccel = 9.0, dead = 0.08
    private static let reverseEnter = 23 * Double.pi / 180, reverseLeave = 40 * Double.pi / 180
    private static let longestWalk = 2.9, exitGap = 0.18

    let world: RidingWorld
    private(set) var mount: MountPose?
    private var velocity = 0.0, yaw = 0.0, isReversing = false, obstruction: Block?
    private var contactBearing: Double?, backingOut, turnAssist: Retreat?

    init(_ world: RidingWorld) { self.world = world }

    private var isStopped: Bool { velocity == 0 && yaw == 0 }
    var canStop: Bool { mount != nil && isStopped }
    var isBlocked: Bool { obstruction != nil }
    var goesBack: Bool { velocity < 0 }

    // MARK: Beside the donkey

    private func foothold(_ s: MountPose, _ side: Double, _ forward: Double, extra: Double = 0) -> Point3? {
        let right = side * (s.radius + RidingWorld.riderRadius + Self.exitGap + extra), c = cos(s.heading), n = sin(s.heading)
        return world.support(s.pos.x + c * right + n * forward, s.pos.z + n * right - c * forward, RidingWorld.riderRadius)
    }

    /// Right and back of the donkey.
    private func local(_ s: MountPose, _ p: Point3) -> Vec2 {
        let c = cos(s.heading), n = sin(s.heading), x = p.x - s.pos.x, z = p.z - s.pos.z
        return Vec2(x * c + z * n, z * c - x * n)
    }

    /// He must not walk through its back to the other side. Whoever already touches it may only step away.
    private func isBeside(_ s: MountPose, _ rider: Point3, _ side: Double, _ forward: Double) -> Bool {
        let p = local(s, rider), x = p.x * side, z = -p.z, radius = s.radius + RidingWorld.riderRadius
        if x < 0 { return false }
        if x >= radius { return true }
        let dx = radius + Self.exitGap - x, dz = forward - z, excess = z - clamp(z, -s.arm, s.arm)
        let t = clamp(-(x * dx + excess * dz) / (dx * dx + dz * dz))
        return hypot(x + t * dx, max(0, abs(z + t * dz) - s.arm)) >= min(radius, hypot(x, excess)) - 1e-7
    }

    private static let bends: [(angle: Double, extra: Double)] = [(.pi / 4, 0.10), (.pi / 5, 0), (.pi / 4, 0), (.pi / 5, 0.10), (.pi / 3, 0.10), (.pi / 4, 0.18)]

    /// Around the nose or the tail when the square way is taken. Each stretch clears the animal and the street.
    private func roundEnd(_ s: MountPose, _ rider: Point3, _ p: Point3, _ side: Double, _ z: Double, _ lock: RideTransfer?) -> [Point3]? {
        guard abs(z) > s.arm else { return nil }
        let body = AnimalBody(donkey: s.scale, at: s.pos, heading: s.heading, world.ground.incline(s.pos, heading: s.heading, radius: AnimalKind.donkey.radius * s.scale))
        let c = cos(s.heading), n = sin(s.heading)
        for bend in Self.bends {
            let r = s.radius + RidingWorld.riderRadius + bend.extra, x = side * r * sin(bend.angle), f = (z < 0 ? -1 : 1) * (s.arm + r * cos(bend.angle))
            let bx = s.pos.x + c * x + n * f, bz = s.pos.z + n * x - c * f
            let back = hypot(rider.x - bx, rider.z - bz), next = hypot(p.x - bx, p.z - bz)
            if back < 0.07 || next < 0.07 { continue }
            let trim = min(0.22, 0.35 * back, 0.35 * next)
            func foot(_ q: Point3, _ k: Double) -> Point3? { world.support(bx + (q.x - bx) * k, bz + (q.z - bz) * k, RidingWorld.riderRadius) }
            // Two smaller turns are better than one; a single corner may fit where they do not.
            for isRound in [true, false] {
                if let lock, lock.path.count != (isRound ? 3 : 2) { continue }
                let stops = isRound ? [foot(rider, trim / back), foot(p, trim / next), p] : [foot(p, 0), p]
                var from = rider, total = 0.0, path: [Point3] = []
                for stop in stops {
                    guard let q = stop, lock == nil || distance(q, lock!.path[path.count]) < 0.001 else { break }
                    total += distance(from, q)
                    if total > Self.longestWalk || body.sweep(from.flat, q.flat, radius: RidingWorld.riderRadius) < 0.025 || !world.isFree(from, q, beside: s.id) { break }
                    path.append(q)
                    from = q
                }
                if path.count == stops.count { return path }
            }
        }
        return nil
    }

    private func walk(_ s: MountPose, _ rider: Point3, to p: Point3, _ side: Double, _ forward: Double, _ lock: RideTransfer?, curved: Bool) -> [Point3]? {
        if !curved, lock == nil || lock!.path.count == 1, distance(rider, p) <= Self.longestWalk, isBeside(s, rider, side, forward), world.isFree(rider, p, beside: s.id) { return [p] }
        let place = local(s, rider), x = side * place.x, z = -place.z
        if curved { return roundEnd(s, rider, p, side, z, lock) }
        // Out to the flank first, then along its back: a short cut would cross its head.
        if x < -1e-6 && abs(z) < s.arm + s.radius + RidingWorld.riderRadius { return nil }
        guard let via = foothold(s, side, z), distance(rider, via) + distance(via, p) <= Self.longestWalk,
              world.isFree(rider, via, beside: s.id), world.isFree(via, p, beside: s.id) else { return nil }
        return [via, p]
    }

    /// A free place beside it. With a `rider` he comes to mount; `lock` allows only the same way again.
    private func transfer(_ s: MountPose, rider: Point3? = nil, side only: Double? = nil, lock: RideTransfer? = nil, walksOff: Bool = false) -> RideTransfer? {
        let place = rider.map { local(s, $0) }, curves = rider != nil && (lock == nil || lock!.path.count > 1)
        let isAhead = curves && place!.z < 0, sides = place != nil && place!.x < 0 ? [-1.0, 1] : [1.0, -1]
        for pass in (lock?.path.count ?? 0 > 2 && rider != nil ? 1 : 0)...(curves ? 1 : 0) {
            for sign in sides where only == nil || only == sign {
                for forward in pass == 0 ? [0, -0.22, 0.22] : isAhead ? [0.22, 0, -0.22] : [-0.22, 0, 0.22] {
                    guard let p = foothold(s, sign, forward), abs(p.y - s.y) <= 0.35, lock == nil || distance(lock!.at, p) < 0.001 else { continue }
                    if !world.isFree(rider == nil ? s.foot : p, rider == nil ? p : s.foot, height: s.height, beside: s.id) { continue }
                    var path: [Point3] = []
                    if let rider {
                        guard let way = walk(s, rider, to: p, sign, forward, lock, curved: pass == 1) else { continue }
                        path = way
                    } else if walksOff, lock == nil || !lock!.path.isEmpty, let away = foothold(s, sign, forward, extra: 0.45), world.isFree(p, away, beside: s.id) {
                        path = [away]
                    }
                    if let lock, lock.path.count != path.count || zip(path, lock.path).contains(where: { distance($0, $1) >= 0.001 }) { continue }
                    return RideTransfer(isMounting: rider != nil, side: sign, heading: turnBetween(0, s.heading - sign * .pi / 2), at: p, from: rider ?? s.foot, path: path, mount: s)
                }
            }
        }
        return nil
    }

    // MARK: On and off

    func check(_ a: Animal, _ rider: Point3) -> Result<RideTransfer, Refusal> {
        let s = MountPose(a)
        if distance(s.pos, rider.flat) > 1.8 || abs(s.y - rider.y) > 0.35 { return .failure(.tooFar) }
        if world.footing(s) == nil || !world.isFree(s, s) { return .failure(.unsafeBody) }
        guard let spot = transfer(s, rider: rider) else { return .failure(.unsafeApproach) }
        return transfer(s) == nil ? .failure(.noExit) : .success(spot)
    }
    mutating func board(_ a: Animal, _ rider: Point3) -> Result<RideTransfer, Refusal> {
        let result = check(a, rider)
        if case .success(let spot) = result { mount = spot.mount }
        return result
    }
    func exit() -> RideTransfer? {
        guard let s = mount, isStopped, world.footing(s) != nil, world.isFree(s, s) else { return nil }
        return transfer(s, walksOff: true)
    }

    /// The very same foothold and way are checked again in every frame. Something new in the way never makes him change sides.
    func isValid(_ spot: RideTransfer) -> Bool {
        guard let s = mount, isStopped, world.footing(s) != nil, world.isFree(s, s) else { return false }
        return transfer(s, rider: spot.isMounting ? spot.from : nil, side: spot.side, lock: spot, walksOff: true) != nil
    }

    mutating func release() {
        (mount, velocity, yaw) = (nil, 0, 0)
        clearSteering()
    }
    private mutating func clearSteering() { (contactBearing, backingOut, turnAssist, isReversing, obstruction) = (nil, nil, nil, false, nil) }

    // MARK: The reins

    /// A small arc. The whole body is swept, also when it only turns.
    private func arc(_ s: inout MountPose, _ turn: Double, _ travel: Double, gap: Double? = nil) -> Block? {
        let a = s.heading + turn * 0.5
        var next = s
        next.pos = Vec2(s.pos.x + sin(a) * travel, s.pos.z - cos(a) * travel)
        next.y = world.height(next.pos.x, next.pos.z)
        next.heading = s.heading + turn
        if !world.climbs(s, to: next.y, travel: travel) || world.footing(next) == nil { return .terrain }
        // Two centimetres stay free to begin the next turn. Nearer already? A step away is always allowed.
        if travel >= 0, let gap, gap < 0.14, (world.barrier(next)?.gap ?? .infinity) < min(0.02, gap) - 1e-7 { return .body }
        if !world.isFree(s, next) {
            // Somebody may have stopped so close that he touches. The sweep is a hair wider than the body, so even a step away would count
            // as a blow, and the donkey would never leave. From a stand it may go wherever the body itself has room.
            if !isStopped || !world.isFree(next, next) || !world.isFree(s, next, skin: 0.02) { return .body }
        }
        // He can always get off. If a crowd already took both sides he may still back out.
        if transfer(next) == nil && (travel > 0 || transfer(s) != nil) { return .exit }
        s = next
        return nil
    }

    /// How far it has to step back before it can begin the turn in a narrow place.
    private func turnRoom(_ s: MountPose, _ delta: Double) -> Double {
        let turn = clamp(delta, -0.62, 0.62), way = s.way
        var prior = s, partial = 0.0, opening = 0.0
        for d in [0.22, 0.46, 0.78, 1.10, 1.42, 1.74] {
            var at = s
            at.pos = Vec2(s.pos.x - way.x * d, s.pos.z - way.z * d)
            (at.y, at.speed) = (world.height(at.pos.x, at.pos.z), 0)
            if world.footing(at) == nil || !world.isFree(prior, at) { break }
            prior = at
            func turns(_ angle: Double) -> MountPose? { var next = at; return arc(&next, angle, 0) == nil ? next : nil }
            if let next = turns(turn), (world.barrier(next)?.gap ?? 1) >= 0.035 { return d }
            if partial == 0, d >= 0.46, turns(turn * 0.45) != nil { partial = d }
            if opening == 0, d >= 0.46, turns(-turn) != nil { opening = d }
        }
        return partial != 0 ? partial : opening
    }

    /// Along a wall that he only grazes, never more sharply into it than he asks. A square impact has no better side.
    private func tangent(_ bearing: Double, _ wall: RidingWorld.Barrier) -> Double {
        let dx = sin(bearing), dz = -cos(bearing), into = -(dx * wall.x + dz * wall.z), along = dz * wall.x - dx * wall.z
        if into <= 0 || abs(along) <= 0.30 { return bearing }
        let k = clamp(0.07 - wall.gap, -min(0.12, into / abs(along)), 0.10), sign = along < 0 ? -1.0 : 1
        return atan2(-sign * wall.z + k * wall.x, -sign * wall.x - k * wall.z)
    }

    private mutating func step(_ s: inout MountPose, _ h: Double, _ input: Vec2, reverse: Bool?) {
        guard let grade = world.footing(s) else {
            (obstruction, yaw, velocity, s.speed) = (.terrain, 0, 0, 0)
            return
        }
        let m = hypot(input.x, input.z), isEngaged = m > Self.dead, power = isEngaged ? clamp((m - Self.dead) / (1 - Self.dead)) : reverse == true ? 1 : 0
        let bearing = isEngaged ? atan2(input.x, -input.z) : s.heading, steer = turnBetween(s.heading, bearing), wall = world.barrier(s)
        if !isEngaged || wall == nil { contactBearing = nil } else if contactBearing == nil && velocity > 0.10 { contactBearing = bearing }

        // One manoeuvre for each press of the stick; the last centimetres are covered while it brakes.
        if !isEngaged || turnAssist.map({ abs(turnBetween(bearing, $0.bearing)) > 0.46 }) == true { turnAssist = nil }
        let stop = pow(max(0, -velocity), 2) / (2 * Self.brake)
        if let assist = turnAssist, assist.remaining <= stop + 0.001 { turnAssist!.remaining = 0 }
        let turnsBack = turnAssist.map { $0.remaining > 0 } == true

        // Next to a wall a pull to the rear asks for no U-turn. It goes back straight for the first half metre.
        let behind = .pi - abs(steer)
        if !isEngaged || reverse == false || behind >= 1.44 { backingOut = nil }
        else if backingOut == nil && (wall != nil || obstruction != nil) { backingOut = Retreat(bearing: bearing, remaining: 0.56) }
        if let exit = backingOut, abs(turnBetween(bearing, exit.bearing)) > 0.46 { backingOut!.remaining = 0 }
        let leaves = backingOut != nil
        let isBacking = turnsBack || (reverse ?? (leaves || isEngaged && behind < (isReversing ? Self.reverseLeave : Self.reverseEnter)))
        isReversing = isBacking && velocity <= 0.4
        let isStraight = turnsBack || backingOut.map { $0.remaining > 0 } == true
        let desired = isStraight ? s.heading + .pi : isEngaged && wall != nil ? tangent(bearing, wall!) : bearing
        let delta = isEngaged ? turnBetween(s.heading, desired + (isBacking ? .pi : 0)) : 0
        let rate = Self.turn - (Self.turn - Self.fastTurn) * clamp(s.speed / Self.top)
        let goal = (delta < 0 ? -1 : 1) * min(rate, (2 * Self.yawAccel * abs(delta)).squareRoot()), change = h * Self.yawAccel
        var yaw = clamp(self.yaw + clamp(goal - self.yaw, -change, change), -rate, rate), turn = h * (self.yaw + yaw) / 2
        if isEngaged && turn * delta >= 0 && abs(turn) >= abs(delta) { (turn, yaw) = (delta, 0) }

        // Slower while it still looks elsewhere, in a curve, uphill, and with short steps downhill.
        let climb = isBacking ? -grade : grade, slope = clamp(1 - abs(climb) * (climb > 0 ? 1.22 : 0.82), 0.46, 1), error = abs(delta) * 1.32
        let curve = error >= .pi / 2 ? 0 : min(cos(error), 1 - 0.50 * abs(yaw) / rate)
        let limit = isBacking ? -Self.reverse : Self.top, throttle = turnsBack || leaves ? clamp(power / 0.4) : power
        let requested: Double = limit * throttle * curve * slope, target = requested * velocity < 0 ? 0 : requested
        let accel = abs(target) < s.speed ? Self.brake : isBacking ? 1.65 : Self.accel
        let dv = clamp(target - velocity, -accel * h, accel * h), faster = velocity + dv, travel = faster * h - 0.5 * dv * abs(dv) / accel
        obstruction = nil
        if abs(travel) + abs(turn) > 1e-12 {
            let blocked = arc(&s, turn, travel, gap: wall?.gap)
            if turnsBack { turnAssist!.remaining = blocked != nil ? 0 : turnAssist!.remaining + travel }
            if leaves && travel < 0 { backingOut!.remaining = max(0, backingOut!.remaining + travel) }
            if let blocked {
                // It can still turn on the spot, or creep straight on. Never sideways.
                let pivots = abs(turn) > 1e-8 && abs(travel) > 1e-8 && arc(&s, turn, 0, gap: wall?.gap) == nil, creep = clamp(travel, -0.65 * h, 0.65 * h)
                let creeps = !pivots && abs(turn) > 1e-8 && abs(creep) > 1e-8 && (abs(delta) < 0.7 || isBacking && leaves) && arc(&s, 0, creep, gap: wall?.gap) == nil
                (obstruction, self.yaw, velocity) = (blocked, pivots ? yaw : 0, creeps ? creep / h : 0)
                s.speed = abs(velocity)
                // A new direction may need room for the turn. Holding on while the wall bends must not ask for it.
                if turnAssist == nil, wall != nil, isStopped, !isBacking, abs(steer) > 0.55, contactBearing.map({ abs(turnBetween($0, bearing)) > 0.5 }) != false {
                    turnAssist = Retreat(bearing: bearing, remaining: turnRoom(s, steer))
                }
                return
            }
        }
        (velocity, self.yaw, s.speed) = (faster, yaw, abs(faster))
    }

    /// `input` is a direction in the world with the length of the push. It backs up by itself for a pull behind the saddle, unless
    /// `reverse` is false: then it turns around.
    mutating func update(_ dt: Double, _ input: Vec2, reverse: Bool? = nil) {
        guard var s = mount, dt > 0, dt <= 0.25 else { return }
        if isStopped && reverse != true && hypot(input.x, input.z) <= Self.dead { clearSteering(); return }
        let steps = Int((dt / min(1.0 / 60, 0.12 / (Self.top + Self.turn * s.arm))).rounded(.up))
        for _ in 0..<steps {
            step(&s, dt / Double(steps), input, reverse: reverse)
            if obstruction != nil && isStopped { break }
        }
        mount = s
    }
}
extension Riding.Refusal: Error {}

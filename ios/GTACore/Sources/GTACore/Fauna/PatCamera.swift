// The camera of an encounter with a donkey: it shows the hand on the neck, or both while the animal comes to his whistle.
// Port of src/pat-camera.ts.
import Foundation

public struct PatCamera {
    /// 1 when nothing stands between two points, given the room that the eye needs.
    typealias Ray = (Double3, Double3, Double) -> Double
    /// Which way the camera looks at the pair when he whistles.
    private enum Shot: Int { case shoulder, side, short, high }
    private static let shoulderFirst: [Shot] = [.shoulder, .side, .short, .high], wallFirst: [Shot] = [.side, .shoulder, .short, .high]
    private static let laneFirst: [Shot] = [.high, .side, .short, .shoulder]
    // The head leans to its left, so each hand has clear angles of its own.
    private static let rightViews = [0.08, 0.43, 0.7, -0.28, 1.14, -0.72, 2.86, -2.75, 2.44], leftViews = [0.93, 0.64, 1.16, 0.4, 0.08, -0.31, 2.86, -2.75, 2.44]

    private let ray: Ray, floor: (Double, Double) -> Double, inside: (Double, Double) -> Bool, trees: (Double, Double, Double) -> Bool
    private var prior = Double3(), pivot = Double3(), look = Double3(), goal = Double3(), focus = Double3(), target = Double3(), step = Double3()
    private var face = Double3(), person = Double3(), back = Double3(), right = Double3(), up = Double3()
    public private(set) var isActive = false
    private var isFramed = false, isCalling = false, inRoom = false
    private var side = 0.0, angle = 0.0, initial = 0.0, shot = Shot.shoulder, radial = 0.0, angular = 0.0, rise = 0.0, preferred = 0.0, hold = 0.0, relief = 0.0
    private var aperture = 0.34, vertical = 0.6

    init(ray: @escaping Ray, floor: @escaping (Double, Double) -> Double, inside: @escaping (Double, Double) -> Bool, trees: @escaping (Double, Double, Double) -> Bool) {
        (self.ray, self.floor, self.inside, self.trees) = (ray, floor, inside, trees)
    }

    /// For the village: walls and piers, the ground, the houses and the trunks.
    public init(_ physics: VillagePhysics, ground: AnimalGround) {
        self.init(ray: { physics.cameraRay($0.point, $1.point, radius: $2) }, floor: { max(physics.heightAt($0, $1), 0) + 0.4 },
                  inside: { physics.home(at: Vec2($0, $1)) != nil }, trees: ground.isTree)
    }

    /// Ends without a movement, as at any other cut.
    public mutating func reset() {
        (isActive, isFramed, isCalling) = (false, false, false)
        (side, angle, initial, radial, angular, rise, preferred, hold, relief, shot) = (0, 0, 0, 0, 0, 0, 0, 0, 0, .shoulder)
    }

    private func isClear(_ a: Double3, _ b: Double3, _ r: Double) -> Bool {
        if ray(a, b, r) < 1 { return false }
        let x = b.x - a.x, z = b.z - a.z, d = hypot(x, z), parts = max(1, ceil(d / 8))
        for j in 0..<Int(parts) {
            let t = (Double(j) + 0.5) / parts
            if !trees(a.x + x * t, a.z + z * t, d * 0.5 / parts + r) { continue }
            let n = max(1, ceil(d / (0.28 * parts))), pad = hypot(r, d / (2 * n * parts))
            for i in 0...Int(n) {
                let f = (Double(j) + Double(i) / n) / parts
                if trees(a.x + x * f, a.z + z * f, pad) { return false }
            }
        }
        return true
    }
    private func isSafe(_ head: Double3, _ p: Double3, returning: Bool = false) -> Bool {
        let d = (head - p).length
        if d * d < (returning ? 0.65 : 0.81) || (!inRoom || !returning) && inside(p.x, p.z) || p.y < floor(p.x, p.z) { return false }
        if !isClear(head, p, 0.18) && (!returning || !isClear(head, p, 0.016) || !isClear(p, p, 0.16)) { return false }
        for i in 1..<4 {
            let q = head.mixed(p, Double(i) * 0.25)
            if q.y < floor(q.x, q.z) - 0.2 { return false }
        }
        return true
    }
    /// Low branches need more room than the trunk.
    private func isUnderTree(_ p: Double3, _ extra: Double = 0) -> Bool {
        trees(p.x, p.z, 0.27 + (0.76 + extra) * smoothstep(p.y - floor(p.x, p.z), 0.83, 2.03))
    }

    /// How far the eye must be for `p` to fit, with its own width and height.
    private func reach(_ p: Double3, _ w: Double, _ h: Double) -> Double {
        let d = p - goal
        return d.dot(back) + max((abs(d.dot(right)) + w) / (aperture * 0.83), (abs(d.dot(up)) + h) / (vertical * 0.72))
    }

    private mutating func compose(_ head: Double3, _ eye: Double3, _ a: Animal, _ flank: Double, isApproaching: Bool, _ palm: Double3?, _ dt: Double) -> Bool {
        let s = a.scale, body = a.frame
        face = body.point(Double3(flank < 0 ? -0.18 : 0.015, 1.085, -0.655))
        let nose = body.point(Double3(flank < 0 ? -0.25 : -0.07, 0.85, -0.78))
        var touch = body.point(Double3(flank < 0 ? -0.06 : 0.12, 1.01, -0.455))
        person = head - Double3(cos(a.heading), 0, sin(a.heading)) * (flank * 0.045)
        goal = person.mixed(face, 0.52)
        goal.y -= 0.09
        if !isApproaching, let palm, (palm - touch).length < 0.3 { goal += (palm - touch) * 0.08; touch = palm }
        let far = isApproaching ? smoothstep(hypot(head.x - face.x, head.z - face.z), 0.76, 2.48) : 0
        goal = goal.mixed(head, 0.34 * far)
        if !isFramed || isCalling || side != flank {
            side = flank
            let start = flank * turnBetween(a.heading, atan2(eye.x - goal.x, goal.z - eye.z)), ideal = flank < 0 ? 0.785 : 0.20, limit = flank < 0 ? 0.048 : 0.17
            initial = ideal + clamp(turnBetween(ideal, start), -limit, limit)
            angle = initial
            preferred = abs(turnBetween(initial, start)) < 0.25 ? min(2.08, (eye - goal).length) : 0
            hold = 0
        }
        hold = max(0, hold - dt)
        let views = flank < 0 ? Self.leftViews : Self.rightViews
        for i in 0..<(views.count + 2) {
            let az = i == 0 && hold > 0 ? angle : i < 2 ? initial : views[i - 2]
            if i == 1 && (hold == 0 || angle == initial) { continue }
            let yaw = a.heading + flank * az, pitch = abs(az) > 1 ? 0.42 : flank < 0 ? 0.076 : 0.20
            back = Double3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
            right = Double3(-cos(yaw), 0, -sin(yaw))
            up = back.cross(right)
            let length = max(preferred, aperture < 0.52 ? 1.68 : 1.49, max(reach(person, 0.18, 0.205), reach(face, 0.135 * s, 0.25 * s)),
                             max(reach(nose, 0.075 * s, 0.12 * s), reach(touch, 0.12, 0.10)))
            let p = goal + back * min(5.2, length + far * 0.66)
            if !isSafe(head, p) || isUnderTree(p) || !isClear(face, p, 0.105) || !isClear(touch, p, 0.05) { continue }
            target = p
            if az != angle { hold = 0.46 }
            angle = az
            return true
        }
        return false
    }

    /// The camera faces the animal that returns: over the near shoulder in the open, along the free side beside a wall.
    private mutating func recall(_ head: Double3, _ eye: Double3, _ a: Animal) -> Bool {
        let x = a.pos.x - head.x, z = a.pos.z - head.z, gap = hypot(x, z)
        if gap < 0.8 { return false }
        back = Double3(x / gap, 0, z / gap)
        right = Double3(back.z, 0, -back.x)
        let span = gap - 0.34 * a.scale
        face = Double3(a.pos.x, a.y + 1.015 * a.scale, a.pos.z) + back * (span - gap)
        person = head - Double3(0, 0.28, 0)
        if !isCalling {
            side = (eye - head).dot(right) < -0.25 ? -1 : 1
            (angle, initial, hold, shot) = (0, 0, 0, .shoulder)
        }
        let near = 1 - smoothstep(span, 1.24, 4.1), distant = smoothstep(span, 1.9, 3.86)
        for k in shot == .side ? Self.wallFirst : shot == .high && span > 3.1 ? Self.laneFirst : Self.shoulderFirst {
            if k == .side && span > aperture * 16.85 { continue }
            let deep = k == .shoulder ? 3.35 - 2.31 * near : k == .short ? 1.78 : 0.094, width: Double, lift: Double
            switch k {
            case .shoulder, .short:
                width = min(1.89, 0.94 * aperture * deep * (1 + deep / span)) * (1 - near) + 2.31 * near
                lift = k == .shoulder ? 1.04 : 1.73
            case .side:
                width = clamp((span * 0.5 + 0.09) / (aperture * 0.81), 2.87, 8.28)
                lift = 0.58 + width * 0.093 + 0.82 * distant
            case .high: (width, lift) = (0.51, clamp(span * 0.64 / vertical, 2.37, 9.65))
            }
            for sign in [side, -side] {
                let p = head + right * (width * sign) + back * (k == .side ? span * (0.47 - 0.15 * distant) : -deep) + Double3(0, lift, 0)
                if !isSafe(head, p) || isUnderTree(p) || !isClear(face, p, 0.085) { continue }
                (target, side, shot) = (p, sign, k)
                return true
            }
        }
        return false
    }

    /// Limits the turn of the picture and pulls the look over his head while the camera draws near.
    private mutating func aim(_ head: Double3, _ eye: Double3, _ dt: Double) {
        let far = hypot(step.x - head.x, step.z - head.z), jump = (step - eye).length
        let close = isCalling ? 0 : (1 - smoothstep(far, 0.49, 1.38)) * (isFramed ? 1 : smoothstep(jump * jump, 0.02, 0.52))
        let to = focus.mixed(head, close) - step, now = look - prior
        let depth = hypot(to.x, to.z), yaw = atan2(now.x, now.z), pitch = atan2(now.y, hypot(now.x, now.z))
        let pan = depth < 0.0001 ? 0 : turnBetween(yaw, atan2(to.x, to.z)), tip = atan2(to.y, max(depth, close * 0.34 * abs(to.y))) - pitch
        let k = min(1, 2.67 * dt / max(0.0001, hypot(pan, tip))), next = pitch + tip * k, d = cos(next)
        look = Double3(d * sin(yaw + pan * k), sin(next), d * cos(yaw + pan * k)) * to.length + step
    }

    /// Changes the usual pose of the camera while something is to be shown, and leads it back afterwards. `seconds` is that of
    /// `DonkeyBond`, `palm` that of `AnimalFigures`. The animal is nil when there is nothing (more) to show.
    @discardableResult
    mutating func update(head: Double3, _ pose: inout CameraPose, _ dt: Double, aspect: Double, _ animal: Animal?, flank: Double, seconds t: Double, palm: Double3?) -> Bool {
        var eye = Double3(pose.eye.x, pose.eye.y, pose.eye.z), sight = Double3(pose.target.x, pose.target.y, pose.target.z)
        defer { (pose.eye, pose.target) = (eye.point, sight.point) }
        let isCall = t == -2, isWanted = animal.map { t < 3.6 && hypot($0.pos.x - head.x, $0.pos.z - head.z) < (isCall ? 18 : 3.4) } ?? false
        if !isActive && !isWanted { return false }
        if isActive && (pivot - head).length > 3 { reset() }
        if dt <= 0 {
            if isActive { (eye, sight) = (prior, look) }
            return isActive
        }
        vertical = tan(pose.fov * .pi / 360)
        aperture = max(0.13, vertical * aspect)
        if isWanted, let animal {
            isFramed = isCall ? recall(head, isActive ? prior : eye, animal) : compose(head, isActive ? prior : eye, animal, flank, isApproaching: t < 0, palm, dt)
        } else { isFramed = false }
        isCalling = isFramed && isCall
        if !isFramed {
            if !isActive { reset(); return false }
            (target, goal) = (eye, sight)
        }
        if !isActive { (look, focus, prior, pivot) = (sight, sight, eye, head) }

        // Around the player, never through the body along a straight line.
        let dx = prior.x - pivot.x, dz = prior.z - pivot.z, tx = target.x - head.x, tz = target.z - head.z
        let radius = hypot(dx, dz), yaw = atan2(dx, dz), desired = hypot(tx, tz), progress = desired > 0.2 ? clamp(radius / desired) : 1
        let shoulder = isFramed || progress == 1 ? 0 : ((sight.x - head.x) * tz - (sight.z - head.z) * tx) / desired
        let lead = atan2(clamp(shoulder * 2, -0.61, 0.61) * (1 - progress), max(0.92, radius))
        let turn = turnBetween(yaw, atan2(tx, tz) + lead), sweep = abs(turn)
        inRoom = inside(prior.x, prior.z) || !isFramed && inside(target.x, target.z)
        relief = max(0, relief - dt)
        // Looks ahead on the arc while there is room to pull in.
        let span = max(radius, min(3.1, desired))
        var isBranch = false
        if sweep > 0.19 && span > 1 {
            let ahead = yaw + clamp(turn, -0.39, 0.39), p = Double3(head.x + sin(ahead) * span, max(prior.y, head.y + 0.55), head.z + cos(ahead) * span)
            let isBlocked = !isClear(head, p, 0.23)
            isBranch = isUnderTree(p, 1.02) || isUnderTree(p.mixed(head, 0.24), 0.95)
            if isBranch || isBlocked && (sweep > 0.56 || !isClear(prior, target, 0.17)) { relief = 0.36 }
        }
        let cap = relief > 0 ? min(0.64, desired) : isFramed ? desired : desired - max(0, desired - 2.82) * smoothstep(sweep, 0.34, 1)
        let lift = max(smoothstep(sweep, 0.26, 1.35), smoothstep(relief, 0.02, 0.33)), inset = 1 - smoothstep(min(radius, cap), 0.38, 1.48), height = target.y - head.y
        let raised: Double = min(0, height) * (1 - lift) + 0.54 * lift + 1.05 * inset * (isFramed ? 1 : smoothstep(sweep + relief, 0.04, 0.21))
        let top = max(height * (inRoom && !isFramed ? progress : 1), raised)
        let rate = (1 - exp(-6 * dt)) / dt, follow = 1 - exp(-18 * dt), limit = isBranch ? 1.92 - 1.82 * smoothstep(radius, 1.31, 2.4) : 1.92
        angular += (clamp(turn * rate, -limit, limit) - angular) * follow
        radial += (clamp((cap - radius) * rate, -4.3, isCalling && shot == .side ? 7.25 : 4.3) - radial) * follow
        rise += (clamp((top - (prior.y - pivot.y)) * rate, -2.45, 2.45) - rise) * follow
        func held(_ p: Double3) -> Double3 { let way = p - prior, l = way.length; return l > 7.3 * dt ? prior + way * (7.3 * dt / l) : p }
        let spin = yaw + angular * dt, far = max(0, radius + radial * dt)
        step = held(Double3(head.x + sin(spin) * far, head.y + prior.y - pivot.y + rise * dt, head.z + cos(spin) * far))
        if !isSafe(head, step, returning: !isFramed) || !isClear(prior, step, 0.13) {
            relief = 0.4
            radial = min(0, radial)
            if let p = escape(head, yaw, radius, dx, dz, dt, held) { step = p } else {
                if !isActive { reset(); return false }
                step = prior
            }
        }
        if isCalling {
            let d = (step - person).length, pair = d / (d + (step - face).length), span = (person - face).length
            // It turns to the other end of the lane only as that comes into view.
            let lead = shot == .side ? smoothstep(span, 2.4, 4.32) : 0, width = shot == .side ? (0.73 + 0.145 * lead) * d * aperture / span : 1
            goal = person.mixed(face, min(pair + 0.042 * lead, width))
            goal.y -= shot == .high ? 0.04 : 0.11
        }
        focus += head - pivot
        let way = (goal - focus) * (1 - exp(-6 * dt)), l = way.length
        focus += l > 2.65 * dt ? way * (2.65 * dt / l) : way
        aim(head, eye, dt)
        if !isFramed && (step - eye).length < 0.02 && (look - sight).length < 0.01 && isClear(prior, eye, 0.03) { reset(); return false }
        (isActive, prior, pivot, eye, sight) = (true, step, head, step, look)
        return true
    }

    /// The way of the camera is closed: less and less turn on the shorter arm, then steps to the sides.
    private func escape(_ head: Double3, _ yaw: Double, _ radius: Double, _ dx: Double, _ dz: Double, _ dt: Double, _ held: (Double3) -> Double3) -> Double3? {
        let reach = max(0.16, radius - dt * 4.6), top = max(head.y + 1.24, prior.y)
        for i in 0..<10 {
            let turned = yaw + (i < 3 ? angular * dt * (1 - Double(i) * 0.5) : 0)
            var p = Double3(head.x + sin(turned) * reach, i == 3 ? prior.y : min(top, prior.y + dt * 2.05), head.z + cos(turned) * reach)
            if i >= 4 { p = prior.mixed(head, min(0.52, dt * 4.6 / max(0.3, radius))) }
            if i == 5 || i == 6 {
                let offset = (i == 5 ? -1 : 1) * dt * 5.4 / max(0.7, radius)
                p.x += dz * offset
                p.z -= dx * offset
            }
            if i == 7 { p = Double3(prior.x, min(head.y + 2.15, prior.y + dt * 2.45), prior.z) }
            if i == 8 { p.x = prior.x }
            if i == 9 { p.z = prior.z }
            p = held(p)
            if (p - prior).length < 1e-5 || !isSafe(head, p, returning: i >= 3) || !isClear(prior, p, 0.05) { continue }
            return p
        }
        return nil
    }
}

extension Animal {
    /// The animal in the world: it looks to -z in its own frame.
    var frame: Frame3 {
        Frame3(at: Double3(pos.x, y, pos.z), turn: Rotation3(yaw: -heading) * .aroundX(incline.pitch) * .aroundZ(incline.roll), size: scale)
    }
}

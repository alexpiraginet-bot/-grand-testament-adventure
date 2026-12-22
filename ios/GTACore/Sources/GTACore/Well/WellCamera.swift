// Port of src/well-camera.ts: the shot of the well, from the walk to the kerb until the ordinary camera has its place again.
import Foundation

private func + (a: Point3, b: Point3) -> Point3 { Point3(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z) }
private func - (a: Point3, b: Point3) -> Point3 { Point3(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z) }
private func * (a: Point3, k: Double) -> Point3 { Point3(x: a.x * k, y: a.y * k, z: a.z * k) }
extension Point3 {
    fileprivate var square: Double { x * x + y * y + z * z }
    fileprivate var length: Double { square.squareRoot() }
    fileprivate func apart(_ b: Point3) -> Double { (self - b).square }
    fileprivate func to(_ b: Point3, _ t: Double) -> Point3 { self + (b - self) * t }
    fileprivate func sized(_ l: Double) -> Point3 { self * (l / (length == 0 ? 1 : length)) }
    fileprivate func limited(_ l: Double) -> Point3 { length > l ? sized(l) : self }
    fileprivate func angle(_ b: Point3) -> Double {
        let size = (square * b.square).squareRoot()
        return size == 0 ? .pi / 2 : acos(clamp((x * b.x + y * b.y + z * b.z) / size, -1, 1))
    }
}

/// It goes last: after the follow camera with its walls and trees, and it changes what they gave. While he works it keeps one shot
/// that shows the stream between the pail and the flask. It moves around him and never through him, a wall or a branch.
public final class WellCamera {
    public struct World {
        /// Free share of the way of a ball between two points.
        public var ray: (Point3, Point3, _ radius: Double) -> Double
        /// Lowest place for the eye.
        public var floor: (_ x: Double, _ z: Double) -> Double
        /// Inside a house.
        public var inside: (_ x: Double, _ z: Double) -> Bool
        /// Something of the vegetation is this close.
        public var trees: (_ x: Double, _ z: Double, _ reach: Double) -> Bool
        public init(ray: @escaping (Point3, Point3, Double) -> Double, floor: @escaping (Double, Double) -> Double,
                    inside: @escaping (Double, Double) -> Bool, trees: @escaping (Double, Double, Double) -> Bool = { _, _, _ in false }) {
            self.ray = ray; self.floor = floor; self.inside = inside; self.trees = trees
        }
    }
    /// The neighbour who led him here must not stand in the picture.
    public struct Bystander { public var at: Point3; public var height: Double; public init(at: Point3, height: Double) { self.at = at; self.height = height } }

    private static let maxSpeed = 5.35
    /// Angle and distance while he pulls, then while he pours.
    private static let views: [(Double, Double, Double, Double)] = [
        (0.09, 2.12, -0.243, 1.33), (0.07, 1.77, -0.22, 1.31), (0.36, 2.06, -0.08, 1.31), (0.25, 1.73, -0.29, 1.26),
        (0.38, 1.85, 0.16, 1.36), (-0.11, 1.67, -0.19, 1.25), (0.52, 1.81, 0.25, 1.37), (0.8, 1.72, 0.45, 1.41),
    ]
    /// The ways back to the follow camera when it is behind a corner.
    private enum Route { case none, short, extending, lintel }
    private struct Shot { var view: Int; var flank: Double; var well: Int; var edge: Double; var aperture: Double }

    private let world: World
    /// It has the picture; and it shows the work at the well rather than going to it or away.
    public private(set) var isActive = false, isFramed = false
    private var shot: Shot?
    private var limited = false, room = false, departed = false, route = Route.none
    private var radial = 0.0, angular = 0.0, rise = 0.0, relief = 0.0, elapsed = 0.0
    private var prior = Point3(x: 0, y: 0, z: 0), pivot = Point3(x: 0, y: 0, z: 0), look = Point3(x: 0, y: 0, z: 0), focus = Point3(x: 0, y: 0, z: 0)
    private var goal = Point3(x: 0, y: 0, z: 0), target = Point3(x: 0, y: 0, z: 0), next = Point3(x: 0, y: 0, z: 0), carried = Point3(x: 0, y: 0, z: 0)
    private var anchor = Point3(x: 0, y: 0, z: 0), work = Point3(x: 0, y: 0, z: 0), face = Point3(x: 0, y: 0, z: 0)
    private var axisX = Point3(x: 1, y: 0, z: 0), axisZ = Point3(x: 0, y: 0, z: 1)

    public init(_ world: World) { self.world = world }

    /// For a cut: another place, a room, a menu.
    public func reset() {
        isActive = false; isFramed = false; limited = false; room = false; departed = false
        radial = 0; angular = 0; rise = 0; relief = 0; elapsed = 0
        route = .none
        shot = nil
    }

    // MARK: What is in the way

    private func step(_ a: Double, _ b: Double, _ x: Double) -> Double { Winch.rise(a, b, x) }
    private func wrap(_ a: Double) -> Double { atan2(sin(a), cos(a)) }

    private func clear(_ a: Point3, _ b: Point3, _ r: Double) -> Bool {
        if world.ray(a, b, r) < 1 { return false }
        let x = b.x - a.x, z = b.z - a.z, d = hypot(x, z), parts = max(1, Int((d / 8).rounded(.up)))
        for j in 0..<parts {
            let t = (Double(j) + 0.5) / Double(parts)
            if !world.trees(a.x + x * t, a.z + z * t, d * 0.5 / Double(parts) + r) { continue }
            let n = max(1, Int((d / (0.28 * Double(parts))).rounded(.up))), pad = hypot(r, d / Double(2 * n * parts))
            for i in 0...n {
                let f = (Double(j) + Double(i) / Double(n)) / Double(parts)
                if world.trees(a.x + x * f, a.z + z * f, pad) { return false }
            }
        }
        return true
    }

    private func safe(_ head: Point3, _ p: Point3, returning: Bool = false, close: Bool = false) -> Bool {
        let reach = close ? 0.19 : returning ? 0.65 : 0.81
        if head.apart(p) < reach || (!room || !returning) && world.inside(p.x, p.z) || p.y < world.floor(p.x, p.z) { return false }
        if !clear(head, p, 0.18) && (!returning || !clear(head, p, 0.016) || !clear(p, p, close ? 0.085 : 0.16)) { return false }
        for f in [0.25, 0.5, 0.75] {
            let q = head.to(p, f)
            if q.y < world.floor(q.x, q.z) - 0.2 { return false }
        }
        return true
    }

    /// Low branches need more room the higher the eye is.
    private func canopy(_ p: Point3, _ extra: Double = 0) -> Bool {
        world.trees(p.x, p.z, 0.27 + (0.76 + extra) * step(0.83, 2.03, p.y - world.floor(p.x, p.z)))
    }

    private func person(_ a: Point3, _ b: Point3, _ g: Bystander?, _ pad: Double) -> Bool {
        guard let g else { return false }
        let x = b.x - a.x, z = b.z - a.z, k = clamp(((g.at.x - a.x) * x + (g.at.z - a.z) * z) / max(0.0001, x * x + z * z))
        let dx = a.x + x * k - g.at.x, dz = a.z + z * k - g.at.z
        return a.y + (b.y - a.y) * k < g.at.y + g.height + 0.11 && dx * dx + dz * dz < pad * pad
    }

    // MARK: The shot at the well

    /// The eye of a view; `q` goes from the pull to the pour. It also sets the goal of the eye and what has to stay visible.
    private func pose(_ s: Station, _ h: Double, _ aperture: Double, _ q: Double, _ i: Int, _ flank: Double) -> Point3 {
        let (open, wide, left, near) = Self.views[i], closing = flank < 0 ? left : -0.165, angle = open + (closing - open) * q
        let a = max(wide, min(wide + (wide > 1.93 ? 0.18 : 0.045), 0.693 / aperture)), b = max(near, min(near + 0.12, 0.418 / aperture))
        let pitch = flank < 0 ? 0.513 - 0.276 * q : 0.513, length = a + (b - a) * q, d = length * cos(pitch)
        let foot = Point3(x: s.x, y: s.y, z: s.z)
        goal = foot + axisX * (0.015 - 0.011 * q) + axisZ * (0.616 + 0.132 * q)
        goal.y += 1.178 + 0.43 * h + q * (0.064 - 0.19 * h)
        work = foot + axisZ * (0.075 + q * 0.65)
        work.y += 1.047
        face = anchor + axisZ * (-0.18 - 0.1 * q)
        var eye = goal + axisX * (flank * d * cos(angle)) + axisZ * (d * sin(angle))
        eye.y += length * sin(pitch)
        return eye
    }

    /// The whole way from the pull to the pour has to be free before he starts, first on the side where the camera is.
    private func plan(_ s: Station, _ h: Double, _ aperture: Double, _ eye: Point3, _ edge: Double, _ guide: Bystander?) -> Shot? {
        let away = eye - anchor, preferred = away.x * axisX.x + away.z * axisX.z > 0.86 * away.length ? 1.0 : -1.0
        for k in 0..<Self.views.count * 2 {
            let i = k / 8 * 4 + k % 4, flank = k % 8 < 4 ? preferred : -preferred
            var last: Point3?
            let free = (0...4).allSatisfy { j in
                let p = pose(s, h, aperture, Double(j) * 0.25, i, flank)
                defer { last = p }
                return safe(anchor, p) && !canopy(p) && clear(work, p, 0.075) && clear(face, p, 0.087) &&
                    !person(work, p, guide, 0.30) && !person(face, p, guide, 0.31) && last.map { clear($0, p, 0.15) } ?? true
            }
            if free { return Shot(view: i, flank: flank, well: s.id, edge: edge, aperture: aperture) }
        }
        return nil
    }

    private func compose(_ head: Point3, _ eye: Point3, _ s: Station, _ edge: Double, _ f: WinchFrame?, _ guide: Bystander?, _ aperture: Double) -> Bool {
        let x = edge * cos(s.rot), z = edge * sin(s.rot)
        axisX = Point3(x: x, y: 0, z: -z)
        axisZ = Point3(x: z, y: 0, z: x)
        anchor = Point3(x: s.x, y: s.y + 1.55, z: s.z) + axisZ * 1.185
        let h = f?.floor ?? clamp(world.floor(anchor.x, anchor.z) - 0.4 - s.y, -0.32, 0), t = f?.t ?? 0
        anchor.y += h
        if shot.map({ $0.edge != edge || $0.well != s.id || abs($0.aperture - aperture) > 0.07 }) ?? true {
            // The previous shot stays known, so that a later frame can still compare with it.
            guard let found = plan(s, h, aperture, eye, edge, guide) else { return false }
            shot = found
        }
        // Still during both pulls. Then it follows the pail and rests just before the first drop.
        let push = step(1.82, Winch.startFlow - 0.18, t) * (1 - step(Winch.filled + 0.09, 6.03, t))
        var p = pose(s, h, aperture, push, shot!.view, shot!.flank)
        if !safe(head, p) {
            // Coming around the back of a post it stays on his side until the planned place can see him.
            if f != nil { return false }
            p = head + Point3(x: head.x - s.x, y: 0, z: head.z - s.z).sized(1.60)
            p.y += 0.68
            if !safe(head, p) {
                p = head.to(eye, min(1, 1.08 / max(0.01, (head - eye).length)))
                if !safe(head, p, returning: true) { return false }
            }
            goal = goal.to(head, 0.72)
        }
        target = p
        if f == nil { goal = goal.to(head, 0.61 * step(0.05, 2.86, head.apart(anchor))) }
        else { goal = goal + axisZ * (0.10 * (step(5.39, 6.32, t) + 1 - step(0, 0.64, t))) }
        goal = goal + axisZ * (0.047 * (1 - step(0.215, 0.32, aperture)))
        return true
    }

    // MARK: The way to it and back

    /// Yaw and pitch of the picture turn slowly, also when the eye passes above him.
    private func aim(_ head: Point3, _ eye: Point3, _ dt: Double) {
        let reach = hypot(next.x - head.x, next.z - head.z)
        let close = (1 - step(0.34, 1.03, reach)) * (isFramed ? 1 : step(0.02, 0.52, next.apart(eye)))
        let to = focus.to(head, close) - next, from = look - prior, depth = hypot(to.x, to.z)
        let yaw = atan2(from.x, from.z), pitch = atan2(from.y, hypot(from.x, from.z))
        let pan = depth < 0.0001 ? 0 : wrap(atan2(to.x, to.z) - yaw), tip = atan2(to.y, max(depth, close * 0.34 * abs(to.y))) - pitch
        let k = min(1, 2.67 * dt / max(0.0001, hypot(pan, tip))), p = pitch + tip * k, d = cos(p)
        look = Point3(x: d * sin(yaw + pan * k), y: sin(p), z: d * cos(yaw + pan * k)) * to.length + next
    }

    /// Under a beam or beside a post: first in line with the clear view, close to his head, and then out again.
    private func bridge(_ head: Point3) -> Bool {
        let dx = target.x - head.x, dz = target.z - head.z, h = hypot(dx, dz), size = (head - target).length
        if size < 1.05 || h < 0.21 { return false }
        for i in 0..<9 {
            let offset = (i % 2 == 1 ? -1.0 : 1) * Double((i + 1) / 2) * 0.14 / h
            var p = head.to(target, 0.92 / size)
            p.x += offset * dz
            p.z -= offset * dx
            if clear(p, target, 0.16) && safe(head, p, returning: true) && clear(head, p.to(target, 0.5), 0.025) { target = p; return true }
        }
        return false
    }

    private func orbit(_ head: Point3, _ eye: Point3, _ aim: Point3, _ dt: Double, _ guide: Bystander?, _ travel: Double, _ handoff: Double) {
        let dx = prior.x - pivot.x, dz = prior.z - pivot.z
        if isFramed || route == .lintel && travel >= 0.015 { route = .none }
        else if route == .none, limited || !clear(prior, target, 0.13) || !clear(head, prior.to(target, 0.5), 0.055) { route = .short }
        if route == .short {
            if !bridge(head) { route = .none }
            else if target.apart(carried) < 0.0016 + travel * travel * 0.35 { target = eye; route = .extending }
        }
        let tx = target.x - head.x, tz = target.z - head.z, radius = hypot(dx, dz), yaw = atan2(dx, dz), desired = hypot(tx, tz)
        // The follow camera sometimes looks past a corner from one shoulder. That small offset stays while the eye goes out.
        let progress = desired > 0.2 ? clamp(radius / desired) : 1, direct = !isFramed && clear(prior, target, 0.115)
        let straight = isFramed || direct || progress == 1 || clear(head, target, 0.025)
        let shoulder = straight ? 0 : ((aim.x - head.x) * tz - (aim.z - head.z) * tx) / desired
        let lead = atan2(clamp(shoulder * 2, -0.61, 0.61) * (1 - progress), max(0.92, radius))
        let turn = wrap(atan2(tx, tz) + lead - yaw), sweep = abs(turn)
        room = world.inside(prior.x, prior.z) || !isFramed && world.inside(target.x, target.z)
        relief = max(0, relief - dt)
        let span = max(radius, min(3.1, desired))
        var branch = false
        if sweep > 0.19 && span > 1 {
            // The arc ahead, while there is still time to come closer.
            let ahead = yaw + clamp(turn, -0.39, 0.39)
            let p = Point3(x: head.x + sin(ahead) * span, y: max(prior.y, head.y + 0.55), z: head.z + cos(ahead) * span)
            let blocked = !clear(head, p, 0.23)
            branch = (!direct || sweep > 0.71) && (canopy(p, 1.02) || canopy(p.to(head, 0.24), 0.95))
            if branch || blocked && (sweep > 0.56 || !clear(prior, target, 0.17)) { relief = 0.36 }
        }
        // It passes below a low awning instead of rising into it.
        let low = (relief > 0 || sweep > 0.21) && world.ray(prior, prior + Point3(x: 0, y: 0.31, z: 0), 0.17) < 1
        let awning = !isFramed && world.ray(target, target + Point3(x: 0, y: 0.42, z: 0), 0.16) < 1
        let under = low || awning && (sweep > 0.24 || !direct)
        let cap: Double
        if route == .short { cap = desired } else if under { cap = min(1.16, desired) } else if relief > 0 { cap = min(0.64, desired) }
        else { cap = isFramed ? desired : desired - max(0, desired - 2.82) * step(0.34, 1, sweep) }
        let lift = max(step(0.26, 1.35, sweep), step(0.02, 0.33, relief)), inset = 1 - step(0.38, 1.48, min(radius, cap)), above = target.y - head.y
        let top: Double
        if route == .short && sweep < 0.4 { top = above } else if under { top = min(0.19, prior.y - pivot.y) } else if awning { top = above * progress }
        else {
            let over = 0.54 * lift + 1.05 * inset * (isFramed ? 1 : step(0.04, 0.21, sweep + relief))
            top = max(above * (room && !isFramed ? progress : 1), min(0, above) * (1 - lift) + over)
        }
        let rate = (1 - exp(-6 * dt)) / dt, follow = 1 - exp(-18 * dt)
        let limit = branch ? 1.78 - 1.68 * step(1.31, 2.4, radius) : isFramed ? 1.78 : 2.32
        angular += (clamp(turn * rate, -limit, limit) - angular) * follow
        radial += (clamp((cap - radius) * rate, -4.3, 4.3) - radial) * follow
        rise += (clamp((top - (prior.y - pivot.y)) * rate, -2.45, 2.45) - rise) * follow
        let spin = yaw + angular * dt, out = max(0, radius + radial * dt)
        next = Point3(x: head.x + sin(spin) * out, y: head.y + prior.y - pivot.y + rise * dt, z: head.z + cos(spin) * out)
        if direct && (sweep < 0.65 + 0.37 * handoff || route == .extending && sweep < 0.99 || radius < 0.79) {
            relief = 0
            next = carried.to(target, 1 - (1 - handoff) * exp(-(route == .short ? 11 : 8) * dt))
        }
        if !isFramed, let guide, person(prior, next, guide, 0.64) { next.y = max(next.y, min(prior.y + dt * 3.8, guide.at.y + guide.height + 0.20)) }
        if !isFramed && next.apart(head) > 2.2 && travel > 0.02 && elapsed < 1.31 && canopy(next, 1.08) && next.apart(eye) > 0.10 {
            next = next.to(head, 0.29)
            next.y = min(next.y, head.y + 0.31)
        }
        next = carried + (next - carried).limited(Self.maxSpeed * dt)
    }

    /// The step of this frame, or the best one that no wall stops. False when the follow camera takes over at once.
    private func resolve(_ head: Point3, _ eye: Point3, _ dt: Double, _ travel: Double, _ handoff: Double) -> Bool {
        let reach = Self.maxSpeed * dt
        limited = !safe(head, next, returning: !isFramed) || !clear(prior, next, 0.13)
        if departed && limited && travel < 0.015 && elapsed > 0.3 {
            // He stopped with a shoulder against a post: around its near side, at the height of his head.
            let dx = eye.x - head.x, dz = eye.z - head.z, h = max(0.01, hypot(dx, dz))
            for i in 0..<5 {
                let r = (i % 2 == 1 ? 1.0 : -1) * (i < 2 ? 0.66 : i < 4 ? 0.35 : 0)
                let way = Point3(x: head.x + r * dz / h, y: head.y + (i < 4 ? 0.86 : 0.84), z: head.z - r * dx / h)
                if !safe(head, way, returning: true) || !clear(prior, way, 0.085) || !clear(way, eye, 0.16) { continue }
                var p = prior + (way - prior).limited(reach)
                if p.apart(head) < 0.68 { p = head + (p - head).sized(0.83) }
                if !safe(head, p, returning: true) || !clear(prior, p, 0.075) { continue }
                next = p; limited = false; route = .extending
                break
            }
        }
        if departed && (route == .lintel || limited) && travel < 0.015 && elapsed > 0.66 {
            // A beam between two good views: close to his head below it, and then out.
            var way = eye
            if !clear(prior, way, 0.065) {
                way = head.apart(eye) < 1 ? head + Point3(x: 0, y: 0.51, z: 0) : head + (way - head).sized(0.54)
                if !clear(prior, way, 0.07) { way = head + (prior - head).sized(0.49) }
            }
            var p = prior + (way - prior).limited(reach)
            if p.apart(head) < 0.2 { p = head + (p - head).sized(0.46) }
            if safe(head, p, returning: true, close: true) && clear(prior, p, 0.035) { next = p; limited = false; route = .lintel }
        }
        if limited && !isFramed && head.apart(prior) < 0.84 {
            let p = prior + Point3(x: 0, y: dt * 4.40, z: 0)
            if clear(prior, p, 0.09) && clear(head, p, 0.08) { next = p; limited = false }
        }
        if limited && !isFramed {
            // A runner catches up with an eye that a wall holds: it slides towards the follow camera.
            let size = prior.apart(head)
            for i in 0..<4 {
                var p = i < 2 ? prior : carried
                if i % 2 == 1 { p.y = max(p.y, head.y + 1.1) }
                p = prior + (p.to(eye, 1 - (1 - handoff) * exp(-9 * dt)) - prior).limited(reach + travel)
                let leaves = size < 0.65 && p.apart(head) > size && clear(head, p, 0.12)
                if !clear(prior, p, 0.08) || !safe(head, p, returning: true) && !leaves { continue }
                next = p; limited = false
                break
            }
        }
        guard limited else { return true }
        // Closer along the last clear line, with less and less turn, and always together with him.
        let dx = prior.x - pivot.x, dz = prior.z - pivot.z, radius = hypot(dx, dz), yaw = atan2(dx, dz)
        if route == .extending { route = .short }
        relief = 0.4
        radial = min(0, radial)
        let boom = max(0.16, radius - dt * 4.6), top = max(head.y + 1.24, prior.y)
        for i in 0..<12 {
            let turn = yaw + (i < 3 ? angular * dt * (1 - Double(i) * 0.5) : 0)
            var p = Point3(x: head.x + sin(turn) * boom, y: min(top, prior.y + dt * 2.05), z: head.z + cos(turn) * boom)
            if i == 3 { p.y = prior.y }
            if i >= 4 { p = prior.to(head, min(0.52, dt * 4.6 / max(0.3, radius))) }
            if i == 5 || i == 6 {
                let offset = (i == 5 ? -1 : 1) * dt * 5.4 / max(0.7, radius)
                p.x += dz * offset
                p.z -= dx * offset
            }
            if i == 7 { p = prior; p.y = min(head.y + 2.15, prior.y + dt * 2.45) }
            if i == 8 { p.x = prior.x }
            if i == 9 { p.z = prior.z }
            if i >= 10 {
                p = i == 10 ? prior.to(head, min(0.4, dt * 2.8 / max(0.3, radius))) : prior
                p.y -= dt * 3.41
            }
            let move = (p - prior).limited(reach + travel)
            p = prior + move
            if move.square < 1e-10 || !safe(head, p, returning: i >= 3) || !clear(prior, p, 0.05) { continue }
            next = p
            return true
        }
        if !isActive { reset(); return false }
        next = prior
        return true
    }

    /// Changes the eye and the target of the follow camera. False while it has nothing to do.
    /// - `well`: the well of the action, or nil. - `frame`: nil until he is at the kerb. - `aspect`: width over height.
    @discardableResult
    public func update(head: Point3, _ camera: inout CameraPose, _ dt: Double, aspect: Double, well: Station?, side: Double, frame: WinchFrame?,
                       guide: Bystander? = nil) -> Bool {
        let want = well.map { $0.kind == .well && distance(Vec2($0.x, $0.z), Vec2(head.x, head.z)) < 3.25 } ?? false
        if !isActive && !want { return false }
        if isActive && pivot.apart(head) > 9 { reset() }
        guard dt > 0 else {
            if isActive { (camera.eye, camera.target) = (prior, look) }
            return isActive
        }
        let eye = camera.eye, aim = camera.target
        isFramed = want && compose(head, isActive ? prior : eye, well!, side, frame, guide, max(0.165, aspect * tan(camera.fov * .pi / 360)))
        if !isFramed { (target, goal) = (eye, aim) }
        if !isFramed && !isActive && !want { reset(); return false }
        if !isActive { (look, focus, prior, pivot) = (aim, aim, eye, head) }
        carried = want ? prior : prior - pivot + head
        let travel = (carried - prior).length
        departed = !want && (departed || travel > 0.015)
        elapsed = want ? 0 : elapsed + dt
        let handoff = step(0.36, 0.96, elapsed)
        orbit(head, eye, aim, dt, guide, travel, handoff)
        guard resolve(head, eye, dt, travel, handoff) else { return false }
        focus = focus - pivot + head
        focus = focus + ((goal - focus) * (1 - (1 - handoff) * exp(-(isFramed ? 6 : 10) * dt))).limited(2.65 * dt)
        self.aim(head, eye, dt)
        // It ends when both cameras show the same picture, even if their targets are at different distances on one line.
        if !want && next.apart(eye) < 0.0004 + travel * travel * 0.03 && clear(prior, eye, 0.03) {
            let aligned = look.apart(aim) < 0.0001 + 0.02 * travel * travel || elapsed > 1.32 && (look - next).angle(aim - eye) < 0.018
            if aligned && (elapsed > 1.32 || (prior - eye).length <= reach(dt) + travel) { reset(); return false }
        }
        isActive = true
        (prior, pivot) = (next, head)
        (camera.eye, camera.target) = (next, look)
        return true
    }
    private func reach(_ dt: Double) -> Double { Self.maxSpeed * dt }
}

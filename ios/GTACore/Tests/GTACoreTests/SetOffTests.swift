import XCTest
@testable import GTACore

/// Setting off, stopping, going round a corner and turning on the spot: his body as the stick moves him, with the mass that he has in the game.
final class SetOffTests: XCTestCase {
    struct Picture {
        var t = 0.0, speed = 0.0, heading = 0.0, kind = MotionChoice.Kind.walk
        /// The hips against the point where he is, to his left and ahead, and their height.
        var aside = 0.0, ahead = 0.0, high = 0.0
        /// Degrees: how far the back leans ahead, and where hips, chest and head point against his heading, to the right.
        var lean = 0.0, hips = 0.0, chest = 0.0, head = 0.0
        /// Degrees that each upper arm is ahead of him.
        var arms = [0.0, 0.0], down = [true, true], slip = [0.0, 0.0]
        /// Where the ankles are from the point under him: to the left, ahead and up.
        var ankles = [Triple(), Triple()]
        /// Metres a second squared of the worst joint.
        var jerk = 0.0, who = ""
    }

    /// `stick` gives the direction, the speed that it asks for and whether he runs.
    static func film(_ body: HeroBody, seconds: Double, state s: inout HeroPoseState, knows: Bool = true, _ stick: (Double) -> (x: Double, z: Double, speed: Double)) -> [Picture] {
        let rig = body.rig, legs = body.feet!.legs, weight = Weight(), h = 1.0 / 60
        var out: [Picture] = [], vx = sin(s.heading) * s.motion.speed, vz = -cos(s.heading) * s.motion.speed, spin = 0.0
        var held = [(SoleVertex, Triple)?](repeating: nil, count: 2), last: [Triple]?, step: [Triple]?
        let watched = rig.joints.indices.filter { i in HeroWalkTests.watched.contains { rig.joints[i].name.hasSuffix($0) } }
        for i in 0..<Int(seconds * 60) {
            let k = stick(Double(i) * h), moving = k.speed > 0
            (vx, vz) = weight.step(vx, vz, to: k.x * k.speed, k.z * k.speed, heading: s.heading, runs: false, h)
            let speed = hypot(vx, vz), share = 0.7 * smoothstep(speed, 0.6, 3)
            let goal = moving ? atan2(mix(k.x, speed > 0 ? vx / speed : k.x, share), -mix(k.z, speed > 0 ? vz / speed : k.z, share)) : nil
            (s.heading, spin) = weight.turn(s.heading, spin, towards: goal, speed: speed, h)
            s.motion.speed = speed
            if knows { (s.motion.aim, s.motion.goal) = (moving ? k.speed : 0, goal) }
            s.position.x += vx * h
            s.position.z += vz * h
            body.update(h, s)
            rig.root.refresh()
            let place = Triple(s.position), away = Rotation3(yaw: -s.heading).inverse
            func local(_ j: Joint) -> Triple { away.turning(j.world.position - place) }
            func points(_ a: String, _ b: String) -> Double { let d = local(rig[b]!) - local(rig[a]!); return atan2(d.z, d.x) * 180 / .pi }
            var p = Picture(t: Double(i) * h, speed: speed, heading: s.heading, kind: body.gait!.walk.kind)
            let hips = local(rig["Hips"]!), neck = local(rig["Neck"]!)
            (p.aside, p.ahead, p.high) = (-hips.x, -hips.z, hips.y)
            p.lean = atan2(-(neck.z - hips.z), neck.y - hips.y) * 180 / .pi
            (p.hips, p.chest) = (points("LeftUpLeg", "RightUpLeg"), points("LeftArm", "RightArm"))
            let eyes = away * rig["Head"]!.world.turn * Self.straight(body).inverse, front = eyes.turning(.ahead)
            p.head = atan2(front.x, -front.z) * 180 / .pi
            for (n, side) in ["Left", "Right"].enumerated() {
                let a = local(rig[side + "ForeArm"]!) - local(rig[side + "Arm"]!)
                let ankle = local(rig[side + "Foot"]!)
                p.ankles[n] = Triple(-ankle.x, ankle.y, -ankle.z)
                p.arms[n] = atan2(-a.z, -a.y) * 180 / .pi
                let low = legs[n].fine.min { $0.place.y < $1.place.y }!
                p.down[n] = legs[n].isStance
                if p.down[n], let (v, was) = held[n], out.last?.down[n] == true { p.slip[n] = hypot(v.place.x - was.x, v.place.z - was.z) }
                held[n] = (low, low.place)
            }
            // In the world, where a turn of the whole body counts as well.
            let now = watched.map { rig.joints[$0].world.position }
            if let last {
                let steps = zip(now, last).map { ($0 - $1) * 60 }
                if let step { for (n, (a, b)) in zip(steps, step).enumerated() where (a - b).length * 60 > p.jerk { p.jerk = (a - b).length * 60; p.who = rig.joints[watched[n]].name } }
                step = steps
            }
            last = now
            out.append(p)
        }
        return out
    }
    /// The turn of the head in the world when he only stands and looks ahead.
    private static var rests: [ObjectIdentifier: Rotation3] = [:]
    private static func straight(_ body: HeroBody) -> Rotation3 { rests[ObjectIdentifier(body)] ?? Rotation3() }

    static func standing(_ man: (String, Manner, Bearing) = HeroWalkTests.men[0], seconds: Double = 1) throws -> (HeroBody, HeroPoseState) {
        let body = try HeroWalkTests.body(man.0, man.1, man.2), s = HeroPoseState()
        body.update(1 / 60, s)
        body.rig.root.refresh()
        rests[ObjectIdentifier(body)] = body.rig["Head"]!.world.turn
        for _ in 0..<Int(seconds * 60) { body.update(1 / 60, s) }
        return (body, s)
    }

    static func table(_ name: String, _ film: [Picture], every n: Int = 4) {
        for (i, p) in film.enumerated() where i % n == 0 {
            func f(_ v: Double, _ d: Int = 0) -> String { String(format: "%6.\(d)f", v) }
            let worst = film[i..<min(film.count, i + n)].max { $0.jerk < $1.jerk }!
            print("NUMEROS \(name)", String(format: "%.2f", p.t), "\(p.kind)".padding(toLength: 6, withPad: " ", startingAt: 0), f(p.speed, 2), "rumo", f(p.heading * 180 / .pi), "anca", f(p.aside * 100, 1), f(p.ahead * 100, 1), f(p.high * 100, 1),
                  "inclina", f(p.lean, 1), "gira", f(p.hips), f(p.chest), f(p.head), "bracos", f(p.arms[0]), f(p.arms[1]), p.down[0] ? "E" : ".", p.down[1] ? "D" : ".", "pes", p.ankles.map { f($0.x * 100) + f($0.z * 100) }.joined(), "tranco", f(worst.jerk), worst.who)
        }
    }

    func testShowsWhatHeDoes() throws {
        for knows in [false, true] {
            var (body, s) = try Self.standing()
            let name = knows ? "sabe" : "antes"
            Self.table(name + " parte", Self.film(body, seconds: 1.6, state: &s, knows: knows) { _ in (0, -1, 1.45) })
            Self.table(name + " para", Self.film(body, seconds: 1.6, state: &s, knows: knows) { _ in (0, -1, 0) })
            Self.table(name + " gira", Self.film(body, seconds: 1.6, state: &s, knows: knows) { _ in (1, 0, 1.45) })
            Self.table(name + " esquina", Self.film(body, seconds: 1.6, state: &s, knows: knows) { _ in (0, -1, 1.45) })
        }
    }
}
extension SetOffTests {
    func testShowsTheStop() throws {
        var (body, s) = try Self.standing()
        _ = Self.film(body, seconds: 1.6, state: &s) { _ in (0, -1, 1.45) }
        _ = Self.film(body, seconds: 1.6, state: &s) { _ in (0, -1, 0) }
        for (i, p) in Self.film(body, seconds: 0.5, state: &s, { _ in (1, 0, 1.45) }).enumerated() { print("NUMEROS g", i, String(format: "%.2f %4.0f", p.speed, p.heading * 57.3), p.kind, p.down, p.ankles.map { String(format: "%5.1f %5.1f %5.1f", $0.x * 100, $0.y * 100, $0.z * 100) }, String(format: "%.0f", p.jerk), p.who) }
        for i in 0..<60 {
            let p = Self.film(body, seconds: 1.01 / 60, state: &s) { _ in (1, 0, 0) }[0], w = body.gait!.walk
            print("NUMEROS q", i, String(format: "%.2f", p.speed), w.take, w.at, w.isMirrored, w.isSettling, String(format: "%.2f %.2f", w.rate, w.reach), w.feet.map { ($0.isDown ? "X" : "-") + String(format: "%.2f", $0.done) }, p.down, p.ankles.map { String(format: "%5.1f %5.1f %5.1f", $0.x * 100, $0.y * 100, $0.z * 100) })
        }
    }
}

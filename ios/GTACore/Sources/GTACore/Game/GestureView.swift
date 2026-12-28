// From where the player sees best what he does among people: him, those who stand before him, and nothing across the picture.
import Foundation

extension GameSimulation {
    struct Outlook { var yaw: Double, worth: Double }

    /// The best side for the camera. `asides`: how far it stands beside the line over his shoulder, to the left or to the right.
    func outlook(from at: Vec2, facing: Double, _ people: [Point3], asides: [Double]) -> Outlook {
        var best = Outlook(yaw: facing, worth: -.infinity)
        for aside in asides {
            for yaw in [facing - aside, facing + aside] {
                // Of two that are as good as each other the nearer one.
                let worth = prospect(from: at, yaw: yaw, people) - 0.07 * abs(turnBetween(self.yaw, yaw))
                if worth > best.worth { best = Outlook(yaw: yaw, worth: worth) }
            }
        }
        return best
    }

    /// What the picture is worth from that side: about 1 for an arm that is long enough, 1.6 more when everybody is seen, and less for
    /// what stands across it.
    func prospect(from at: Vec2, yaw: Double, _ people: [Point3]) -> Double {
        let physics = world.physics, isTall = pictured < 1, way = Vec2(sin(yaw), -cos(yaw)), range = 2.55 + min(0.75, 0.09 * Double(people.count)), half = tan((isTall ? 62 : 52) * .pi / 360) * pictured
        let head = Point3(at, y: motion.followY + 1.55 - gestures.cameraDrop), back = cos(Self.restingPitch) * range
        let end = Point3(x: head.x - way.x * back, y: head.y + sin(Self.restingPitch) * range, z: head.z - way.z * back)
        let free = physics.armRay(head, end, radius: 0.16), arm = free < 1 ? max(0.2, free * range - 0.055) : range, eye = head.toward(end, arm / range), foot = Vec2(eye.x, eye.z), reach = distance(foot, at)
        /// How far ahead of the eye something is, and how far to the right.
        func seen(_ x: Double, _ z: Double) -> (ahead: Double, across: Double) {
            let dx = x - eye.x, dz = z - eye.z
            return (dx * way.x + dz * way.z, -dx * way.z + dz * way.x)
        }
        var worth = 1.1 * smoothstep(arm, 0.9, 2.3)
        // Among the wares, or under the cloth of a stall.
        if gestures.isAtCounter(foot, 0.3) { worth -= 0.8 }
        if physics.cameraRay(eye, Point3(x: eye.x, y: eye.y + 1.5, z: eye.z), radius: 0.05) < 1 { worth -= 0.35 }
        func post(_ x: Double, _ z: Double) {
            let p = seen(x, z)
            guard p.ahead > 0.1, p.ahead < reach + 0.4, abs(p.across) < p.ahead * half + 0.12 else { return }
            worth -= 0.7 * (1 - smoothstep(p.ahead, 0.7, 2.6)) + (abs(p.across) < 0.3 ? 0.5 : 0)
        }
        for o in physics.poles(near: foot) where o.top > eye.y - 0.7 { post(o.x, o.z) }
        for p in world.dressing.posts where abs(p.x - at.x) < 4 && abs(p.z - at.z) < 4 { post(p.x, p.z) }
        // Whoever stands between, or fills a side of the picture.
        func stands(_ x: Double, _ z: Double) {
            let p = seen(x, z)
            if p.ahead > -0.1, p.ahead < reach - 0.25, abs(p.across) < 0.45 { worth -= 0.9 } else if p.ahead > -0.2, hypot(p.ahead, p.across) < 0.8 { worth -= 0.5 }
        }
        for p in people { stands(p.x, p.z) }
        for r in self.people?.crowd.near.prefix(16) ?? [] where r.speed < 0.1 && self.people?.crowd.guests.contains(r.id) != true { stands(r.pos.x, r.pos.z) }
        guard !people.isEmpty else { return worth }
        var count = 0
        for q in people {
            let p = seen(q.x, q.z)
            // Behind him nobody is seen either.
            if p.ahead > 0.8, abs(p.across) < p.ahead * half * 0.92, p.ahead < reach || abs(p.across) * reach / p.ahead > 0.24, physics.cameraRay(eye, q, radius: 0.05) > 0.96 { count += 1 }
        }
        return worth + 1.6 * Double(count) / Double(people.count)
    }
}

extension FreeGestures {
    static func eyes(_ list: [Vec2], y: Double) -> [Point3] { list.map { Point3($0, y: y + 1.45) } }

    /// Those who were expected are not always those who came. When they are not in the picture it goes round once more, unless the player
    /// has looked about himself.
    func reframe(_ why: StreetCircle.Why, asides: [Double]) {
        guard age > (views == 0 ? 7 : 16), views < 2, view == nil, game.lookIdle > age, let circle = game.people?.circle else { return }
        views += 1
        let there = circle.of(why).filter { $0.phase == .staying }.map { Point3($0.r.pos, y: $0.r.y + ($0.sits ? 0.8 : 1.45)) }
        guard !there.isEmpty else { return }
        let best = game.outlook(from: game.hero.pos, facing: game.hero.heading, there, asides: asides)
        if best.worth > game.prospect(from: game.hero.pos, yaw: game.yaw, there) + 0.3 { view = best.yaw }
    }
}

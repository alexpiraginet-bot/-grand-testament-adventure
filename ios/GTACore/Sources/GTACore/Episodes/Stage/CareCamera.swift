// The camera of an act of care. From behind his back nobody would see the hand that touches or raises somebody, so for that moment
// the picture shows both from the side. It is the camera of the player: as soon as he turns it, or the act is over, it goes back.
import Foundation

struct CareCamera {
    /// What it has to know of the world. `ray` is the free part of a way, as in VillagePhysics; `isHidden` says that somebody
    /// else stands between two points.
    struct World {
        var ray: (Point3, Point3, Double) -> Double
        var floor: (Double, Double) -> Double
        var isHidden: (Point3, Point3) -> Bool
        /// How much of the picture somebody takes who stands close before an eye that looks to a point, 0...1.
        var isCrowded: (Point3, Point3) -> Double = { _, _ in 0 }
        /// The eye would look out of a room into the court, past the posts and the curtain of the passage.
        var isNextDoor: (Point3) -> Bool = { _ in false }
    }
    /// Those who are in the picture: a point and the room around it.
    typealias Subject = (at: Point3, room: Double)

    /// 0 the usual picture, 1 the one of the hands.
    private(set) var share = 0.0
    private var turn: Double?, rise = 0.0, length = 0.0, focus = Point3(x: 0, y: 0, z: 0)
    /// Nothing better than the usual picture was found for this act, or not yet: people walk on, so it is asked again after a moment.
    private(set) var isRefused = false
    private var again = 0.0
    /// The player has turned it during this act. From then on it is his.
    private var isHis = false
    private static let widest = 1.42

    mutating func reset() { self = CareCamera() }

    /// `axis` is the heading from him to the other one, or his own when he is alone.
    mutating func update(_ pose: inout CameraPose, _ dt: Double, aspect: Double, isOn: Bool, isTurned: Bool, axis: Double, isAlone: Bool, _ subjects: [Subject], _ world: World) {
        guard isOn || share > 0 else { if turn != nil || isRefused { reset() }; return }
        if isRefused { again -= dt; if again <= 0 { isRefused = false } }
        if isOn, !subjects.isEmpty {
            let c = Self.middle(subjects)
            if turn == nil, !isRefused, !isTurned { choose(pose, aspect, axis, isAlone, c, subjects, world) } else {
                let k = 1 - exp(-2.6 * dt)
                focus = Self.mixed(focus, c, k)
                if let turn { length += (fit(turn, rise, pose.fov, aspect, subjects) - length) * k }
            }
        }
        if isOn, isTurned, share > 0 { isHis = true }
        let goes = isOn && !isHis && turn != nil
        share = clamp(share + (goes ? dt / 0.95 : -dt / (isHis ? 0.4 : 1.05)))
        guard share > 0, let turn else { return }

        // On an arc around what both pictures look at, never straight through the two.
        let w = smoothstep(share, 0, 1), from = pose.eye - pose.target, flat = hypot(from.x, from.z), far = max(0.001, from.size)
        let a = atan2(from.x, -from.z), t = Self.mixed(pose.target, focus, w)
        let yaw = a + turnBetween(a, turn) * w, up = mix(asin(clamp(from.y / far, -1, 1)), rise, w), long = mix(far, length, w)
        let way = Self.way(flat < 0.001 ? turn : yaw, up)
        var eye = t + way * long
        eye.y = max(eye.y, world.floor(eye.x, eye.z) + 0.4)
        let free = world.ray(t, eye, 0.14)
        if free < 1 { eye = t + (eye - t) * max(0.1, free - 0.04 / max(0.1, long)) }
        // In a small room the wall is nearer than the picture needs. Then the lens opens a little.
        let open = mix(1, clamp(length / max(0.3, (eye - t).size), 1, Self.widest), w)
        pose = CameraPose(eye: eye, target: t, fov: atan(tan(pose.fov * .pi / 360) * open) * 360 / .pi)
    }

    private static func mixed(_ a: Point3, _ b: Point3, _ k: Double) -> Point3 { Point3(x: mix(a.x, b.x, k), y: mix(a.y, b.y, k), z: mix(a.z, b.z, k)) }
    private static func way(_ yaw: Double, _ up: Double) -> Point3 { Point3(x: sin(yaw) * cos(up), y: sin(up), z: -cos(yaw) * cos(up)) }
    private static func middle(_ s: [Subject]) -> Point3 {
        func half(_ v: (Point3) -> Double) -> Double { (s.map { v($0.at) - $0.room }.min()! + s.map { v($0.at) + $0.room }.max()!) / 2 }
        return Point3(x: half(\.x), y: half(\.y), z: half(\.z))
    }

    /// How far the eye must be for all of them to fit. The banner above and the buttons below keep their part of the picture.
    private func fit(_ yaw: Double, _ up: Double, _ fov: Double, _ aspect: Double, _ subjects: [Subject]) -> Double {
        let back = Self.way(yaw, up), right = Point3(x: -cos(yaw), y: 0, z: -sin(yaw))
        let top = Point3(x: -sin(yaw) * sin(up), y: cos(up), z: cos(yaw) * sin(up))
        func dot(_ a: Point3, _ b: Point3) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
        let high = tan(fov * .pi / 360), wide = high * aspect, tall = aspect < 1 ? 0.6 : 0.78
        let need = subjects.map { s -> Double in
            let d = s.at - focus
            return dot(d, back) + max((abs(dot(d, right)) + s.room) / (wide * 0.88), (abs(dot(d, top)) + s.room) / (high * tall))
        }
        return clamp(need.max() ?? 2, 1.25, 4.2)
    }

    /// From the side if there is room, otherwise from wherever both can be seen. Two who stand apart are seen along the line
    /// between them, or they would be small and at the edges.
    private mutating func choose(_ pose: CameraPose, _ aspect: Double, _ axis: Double, _ isAlone: Bool, _ c: Point3, _ subjects: [Subject], _ world: World) {
        focus = c
        let usual = atan2(pose.eye.x - c.x, -(pose.eye.z - c.z))
        // Angles from the line between the two, and what each of them costs. Alone, his face is seen from one side of the front.
        let views: [(Double, Double)] = isAlone ? [(0.72, 0), (1.15, 0.06), (0.4, 0.15), (1.57, 0.25), (2.2, 0.7)]
            : [(1.35, 0), (1.05, 0.05), (1.65, 0.08), (0.75, 0.2), (2.0, 0.28), (0.45, 0.5), (2.4, 0.6)]
        var best = 2.6
        for (view, price) in views {
            for side in [1.0, -1.0] {
                for (up, high) in [(0.13, 0.0), (0.34, 0.1), (0.62, 0.3)] {
                    let yaw = axis + view * side, long = fit(yaw, up, pose.fov, aspect, subjects)
                    let eye = c + Self.way(yaw, up) * long
                    let free = world.ray(c, eye, 0.14) - 0.04 / long
                    guard free * long > 0.85, eye.y > world.floor(eye.x, eye.z) + 0.35 else { continue }
                    let there = c + Self.way(yaw, up) * (long * min(1, free))
                    let blind = subjects.filter { world.ray($0.at, there, 0.02) < 1 }.count, hidden = subjects.filter { world.isHidden(there, $0.at) }.count
                    let cost = price + high + 2.4 * max(0, 1 - free * Self.widest) + 0.5 * max(0, 1 - free) + 1.1 * Double(blind) + 0.7 * Double(hidden) + 1.6 * world.isCrowded(there, c) + (world.isNextDoor(there) ? 2.4 : 0) + 0.16 * abs(turnBetween(usual, yaw)) + 0.45 * max(0, long - 2.5)
                    if cost < best { (best, turn, rise, length) = (cost, yaw, up, long) }
                }
            }
        }
        isRefused = turn == nil
        again = 0.7
    }
}

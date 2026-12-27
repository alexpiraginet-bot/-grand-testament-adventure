// The first picture of the game: out of the clouds over the lake, down over the roofs, and to his shoulder.
import Foundation

struct SkyArrival {
    static let seconds = 11.6
    /// So long he is inside the cloud, and only sinks.
    static let hidden = 1.1
    /// Metres from the first picture to him.
    static let height = 380.0

    /// The way that was found free above the roofs and awnings: how steep it comes down, and from which side.
    struct Way: Equatable { var fall = 0.9, side = 0.5 }

    private(set) var time: Double?
    private var way: Way?, isShort = false
    var isActive: Bool { time != nil }
    /// 0 in the clouds, 1 behind him.
    var progress: Double { time.map { Self.course(($0 - Self.hidden) / (Self.seconds - Self.hidden)) } ?? 1 }
    /// The film ends inside a white cloud, and the game begins inside one: 1 there, and 0 when the last wisps are gone.
    var cloud: Double { time.map { 1 - smoothstep($0, 0.7, 2.7) } ?? 0 }

    mutating func start() { (time, way, isShort) = (0, nil, false) }
    mutating func stop() { time = nil }
    /// Whoever has seen it is there in a moment, but not with a jump.
    mutating func hurry() { isShort = true }

    mutating func update(_ dt: Double) {
        guard let t = time else { return }
        let next = t + dt * (isShort ? 8 : 1)
        time = next < Self.seconds ? next : nil
    }

    /// The share of the way at a share of the time: it sets off softly, and comes to rest in the second half.
    static func course(_ u: Double) -> Double {
        let rise = 0.14, rest = 0.5, whole = 1 - rise / 2 - rest / 2, u = clamp(u, 0, 1)
        // The way under a speed that grows evenly, stays and fades evenly.
        if u < rise { return u * u / (2 * rise) / whole }
        if u < 1 - rest { return (rise / 2 + u - rise) / whole }
        let left = 1 - u
        return 1 - left * left / (2 * rest) / whole
    }

    /// Where the eye is. The distance shrinks by the same share in every second: far above the town goes by calmly, and he does not rush at the picture.
    static func pose(_ own: CameraPose, _ share: Double, _ way: Way) -> CameraPose {
        let e = clamp(share, 0, 1), a = own.target, r = own.eye - a, near = max(0.3, r.size), low = asin(clamp(r.y / near, -1, 1)), turn = atan2(-r.x, r.z)
        let far = pow(height, 1 - e) * pow(near, e)
        // Flat over the lake at first, then from above over the roofs, and at last down to his shoulder.
        let above = mix(0.72, way.fall, smoothstep(e, 0.1, 0.6)), rise = mix(above, low, smoothstep(e, 0.7, 1))
        let angle = turn + way.side * pow(1 - e, 1.2) * smoothstep(1 - e, 0, 0.12)
        let eye = Point3(x: a.x - sin(angle) * cos(rise) * far, y: a.y + sin(rise) * far, z: a.z + cos(angle) * cos(rise) * far)
        // From the clouds he is too small to be looked for: the picture holds the town and the lake before it.
        let ahead = 0.62 * far * pow(1 - e, 0.7)
        let aim = Point3(x: a.x + sin(turn) * ahead, y: mix(a.y, 0, min(1, ahead / 60)), z: a.z - cos(turn) * ahead)
        return CameraPose(eye: eye, target: aim, fov: mix(own.fov - 4, own.fov, e))
    }

    /// The picture now. `ray` is how far one sees from the first point to the second, 1 being all the way.
    mutating func pose(_ own: CameraPose, ray: (Point3, Point3) -> Double) -> CameraPose {
        if way == nil {
            var best = (Way(), -1.0)
            for fall in [0.9, 1.05, 1.2, 1.35] { for side in [0.5, -0.5, 0.25, -0.25, 0] {
                let w = Way(fall: fall, side: side)
                // The last thirty metres, where there are roofs, trees and cloths.
                let free = (0..<14).reduce(0.0) { $0 + (ray(own.target, Self.pose(own, 0.52 + 0.037 * Double($1), w).eye) >= 0.999 ? 1 : 0) }
                if free > best.1 { best = (w, free) }
            } }
            way = best.0
        }
        return Self.pose(own, progress, way!)
    }
}

extension GameSimulation {
    /// The camera comes down from the sky. He waits for the player.
    public var isArriving: Bool { arrival.isActive }
    /// 0 in the clouds, 1 at his shoulder.
    public var arrived: Double { arrival.progress }
    public var cloud: Double { arrival.cloud }
    public func comeDown() { arrival.start() }
    public func hurryArrival() { arrival.hurry() }
}

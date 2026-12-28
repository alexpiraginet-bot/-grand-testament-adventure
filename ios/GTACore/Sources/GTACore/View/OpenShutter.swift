// What the eye of a film camera does while it moves: its shutter stays open for a moment, and what runs past it is drawn out a little. Only the
// movement of the camera counts. He and what goes with him stay as sharp as when they stand.
import Foundation

/// A box round somebody who keeps his place before the camera.
public struct SharpRoom: Sendable {
    /// Its middle, and half its size to the right, up and ahead.
    public var at, half: Point3
    /// Clockwise from north, as he looks.
    public var heading: Double
    public init(at: Point3, half: Point3, heading: Double) { (self.at, self.half, self.heading) = (at, half, heading) }

    /// Somebody on his feet.
    public static func of(_ p: Vec2, feet y: Double, heading: Double, width: Double = 0.62, height: Double = 1.95) -> SharpRoom {
        SharpRoom(at: Point3(x: p.x, y: y + height / 2 - 0.05, z: p.z), half: Point3(x: width, y: height / 2 + 0.05, z: width), heading: heading)
    }
}

/// The numbers of `Shutter` in Shaders.metal, frame after frame.
public struct OpenShutter: Sendable {
    /// Seconds that it is open: a quarter of a picture at 60 a second, whatever the pace of the phone. From farther off than so many metres
    /// it is open longer, up to twice as long, or a boat under sail would seem to lie still.
    public static let open = 1.0 / 240, near = 6.0
    /// Rooms at most, and four numbers side by side for the shader: the way into the picture before, the lake, the amounts, the least of it, the frame round the rooms, the
    /// rooms.
    public static let rooms = 6, count = 4 + 4 + 3 * rooms
    /// Of the height of the picture, for each sample: farther apart they would show as many pictures.
    static let spread = 0.0018
    /// So little of the height is nothing yet, a line or two of the screen: a walk leaves the picture as it is.
    static let quiet = 0.0008
    /// In the corners it is open twice as long as in the middle, at the middle of each side half as much more: he looks ahead, and speed is felt at the rim.
    static let rim = 0.5
    /// A camera that goes faster or turns further in one picture was cut: metres a second besides its way round what it looks at, radians, degrees of the view.
    static let fastest = 16.0, widest = 0.35, zoom = 4.0

    /// The numbers of a shutter that draws nothing out.
    public static let shut = Array(repeating: Float4(0, 0, 0, 0), count: count)

    private var last: (camera: CameraPose, aspect: Double)?
    public init() {}

    /// Forgets the picture before, as when nothing was drawn for a while.
    public mutating func forget() { last = nil }

    /// `step` is the time since the picture before. Nil where nothing is to be drawn out: a still camera, a cut, the first picture, and as long as `rooms` is nil.
    public mutating func follow(_ c: CameraPose, aspect: Double, step: Double, samples: Int, rooms: [SharpRoom]?, lake: Double?) -> [Float4]? {
        defer { last = (c, aspect) }
        guard samples > 1, step > 0, step < 0.1, let rooms, let was = last, was.aspect == aspect, was.camera != c else { return nil }
        // Measured from the eye of now and not from the point where the matrices start, which may have moved 256 m since the picture before.
        let eye = c.eye, gone = eye - was.camera.eye
        let ahead = Self.unit(c.target - eye), before = Self.unit(was.camera.target - was.camera.eye)
        let turn = acos(clamp(ahead.x * before.x + ahead.y * before.y + ahead.z * before.z, -1, 1))
        guard gone.size < Self.fastest * step + 1.2 * turn * (c.target - eye).size, turn < Self.widest, abs(c.fov - was.camera.fov) < Self.zoom else { return nil }

        let reach = tan(c.fov * .pi / 360), right = Self.unit(Point3(x: -ahead.z, y: 0, z: ahead.x))
        let across = right * (reach * aspect), above = Self.cross(right, ahead) * reach
        func four(_ p: Point3, _ w: Double) -> Float4 { Float4(Float(p.x), Float(p.y), Float(p.z), Float(w)) }
        /// From the place in the picture, times how far it is, and how far it is.
        let place = Mat4(four(across, 0), four(above, 0), four(ahead, 0), four(gone, 1))
        let old = Mat4.perspective(fovY: Float(was.camera.fov * .pi / 180), aspect: Float(aspect), near: 0.1) * Mat4.look(from: Float3(0, 0, 0), to: Float3(Float(before.x), Float(before.y), Float(before.z)))
        let m = old * place

        func row(_ way: Point3, _ zero: Double, _ by: Double) -> Float4 {
            func along(_ a: Point3) -> Double { (a.x * way.x + a.y * way.y + a.z * way.z) / by }
            return Float4(Float(along(across)), Float(along(above)), Float(along(ahead)), Float(zero / by))
        }
        let up = Point3(x: 0, y: 1, z: 0), longest = Self.spread * Double(samples), kept = rooms.prefix(Self.rooms)
        var sides: [Float4] = [], low = (x: 9.0, y: 9.0), high = (x: -9.0, y: -9.0)
        for r in kept {
            let s = sin(r.heading), k = cos(r.heading), axes = [Point3(x: k, y: 0, z: s), up, Point3(x: s, y: 0, z: -k)], sizes = [r.half.x, r.half.y, r.half.z], to = r.at - eye
            for (a, h) in zip(axes, sizes) { sides.append(row(a, -(to.x * a.x + to.y * a.y + to.z * a.z), h)) }
            for i in 0..<8 {
                var p = to
                for j in 0..<3 { p = p + axes[j] * (sizes[j] * ((i >> j) & 1 == 0 ? -1.4 : 1.4)) }
                func along(_ a: Point3) -> Double { p.x * a.x + p.y * a.y + p.z * a.z }
                let far = along(ahead)
                // Beside or behind the eye: it may be anywhere in the picture.
                guard far > 0.15 else { (low, high) = ((-9, -9), (9, 9)); continue }
                let x = along(right) / (reach * aspect * far), y = along(above) / (reach * reach * far)
                (low, high) = ((min(low.x, x), min(low.y, y)), (max(high.x, x), max(high.y, y)))
            }
        }
        sides += Array(repeating: Float4(0, 0, 0, 9), count: 3 * Self.rooms - sides.count)
        // No water: every place lies over it.
        let level = lake.map { row(up, eye.y - $0, 1) } ?? Float4(0, 0, 0, 1)
        let frame = Float4(Float((low.x + high.x) / 2), Float((low.y + high.y) / 2), Float((high.x - low.x) / 2 + 2 * longest / aspect), Float((high.y - low.y) / 2 + 2 * longest))
        // Outside a room the ground is drawn out little by little, or its edge would show. A boat is long, so there it goes faster.
        let fades: Float = kept.contains { $0.half.z > 3 } ? 1.4 : 2.2
        return [m.c0, m.c1, m.c2, m.c3, level, Float4(Float(min(1, Self.open * clamp((c.target - eye).size / Self.near, 1, 2) / step)), Float(longest), Float(samples), Float(kept.count)),
                Float4(Float(Self.quiet), Float(Self.rim), fades, 0), frame] + sides
    }

    private static func unit(_ p: Point3) -> Point3 { p * (1 / max(p.size, 1e-9)) }
    private static func cross(_ a: Point3, _ b: Point3) -> Point3 { Point3(x: a.y * b.z - a.z * b.y, y: a.z * b.x - a.x * b.z, z: a.x * b.y - a.y * b.x) }
}

extension GameSimulation {
    /// Who keeps his place before the camera while it goes along: he, the donkey or the boat under him, and those who follow him.
    /// Nil while it comes down from the sky, up to 160 m in a second: there everything runs past, and a picture drawn out from end to end is only a smear.
    public var goingAlong: [SharpRoom]? {
        if isArriving { return nil }
        var rooms = [SharpRoom.of(hero.pos, feet: motion.y, heading: hero.heading)]
        if let trip = animals?.trip, trip.isActive, let donkey = trip.animal {
            rooms.append(SharpRoom(at: Point3(donkey.pos, y: donkey.y + 1.15), half: Point3(x: 0.55, y: 1.25, z: 1.25 * donkey.scale), heading: donkey.heading))
        }
        if let ride, ride.isActive {
            let p = ride.helmPose, s = ride.helmScale, ahead = .pi / 2 - p.yaw
            rooms.append(SharpRoom(at: Point3(x: p.x, y: p.y + 0.3 * s, z: p.z), half: Point3(x: 1.25 * s, y: 1.0 * s, z: 4.3 * s), heading: ahead))
            // The yard, the sail and the ropes that hold them.
            rooms.append(SharpRoom(at: Point3(x: p.x, y: p.y + 3.4 * s, z: p.z), half: Point3(x: 2.5 * s, y: 2.2 * s, z: 3.4 * s), heading: ahead))
        }
        var others = (calling?.present ?? []).filter { $0.duty == .following }.map { (at: $0.pos, y: $0.y, heading: $0.heading) }
        // And those of the street who walk with him for a while.
        if let people, !people.crowd.guests.isEmpty { others += people.circle.followers.map { ($0.r.pos, $0.r.y, $0.r.heading) } }
        others = others.filter { distance($0.at, hero.pos) < 9 }.sorted { distance($0.at, hero.pos) < distance($1.at, hero.pos) }
        rooms += others.map { .of($0.at, feet: $0.y, heading: $0.heading, width: 0.5) }
        return Array(rooms.prefix(OpenShutter.rooms))
    }
}

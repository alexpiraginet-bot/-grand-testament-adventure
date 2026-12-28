// The state of one inhabitant (src/residents.ts, src/resident-actor.ts, src/street-contact.ts).
import Foundation

public enum Gesture: String, Sendable { case idle, greet, serve, carry, work, tend, pardon }
public enum Purpose: String, Sendable { case vendor, shopper, traveller, neighbour, conversation, shore, labour }

/// A shoulder contact or a request for passage, while it lasts.
public final class StreetReaction {
    public enum Motion: String, Sendable { case pending, step, wait, resume }
    public var elapsed = 0.0
    public let strength: Double
    public let spoken: Bool
    public let requested: Bool
    /// Unit direction the hero approached from, and their preferred exit: 1 is their right.
    public let dx, dz, side: Double
    /// 1 leans the shoulders to local +X.
    public let lean: Double
    public var motion: Motion

    init(strength: Double = 0, spoken: Bool = false, requested: Bool = false, dx: Double, dz: Double, side: Double,
         lean: Double = 1, motion: Motion = .pending) {
        self.strength = strength; self.spoken = spoken; self.requested = requested
        self.dx = dx; self.dz = dz; self.side = side; self.lean = lean; self.motion = motion
    }
}

/// What the ten wardrobes of the street plan say about their figure (src/data/resident-assets.json).
public struct Wardrobe: Equatable, Sendable {
    public let id: Int
    public let senior, female: Bool
    public static let all = [
        Wardrobe(id: 0, senior: false, female: false), Wardrobe(id: 1, senior: false, female: true),
        Wardrobe(id: 2, senior: true, female: false), Wardrobe(id: 3, senior: true, female: true),
        Wardrobe(id: 4, senior: false, female: false), Wardrobe(id: 5, senior: false, female: true),
        Wardrobe(id: 6, senior: false, female: false), Wardrobe(id: 7, senior: false, female: false),
        Wardrobe(id: 8, senior: false, female: true), Wardrobe(id: 9, senior: true, female: false),
    ]
}

public final class Resident {
    struct Detour { var at: Vec2; var backstep: Bool? }

    /// Position in `StreetCrowd.people`, the same in every session.
    public let id: Int
    /// Wardrobe and figure, 0...9. See `PersonCatalog.person(model:)`.
    public let model: Int
    /// Cloth dye, 0...7. See `clothLook`.
    public let palette: Int
    public let occupation: Int
    public let purpose: Purpose
    public let station: Station?
    /// The people of a conversation know each other by id.
    public internal(set) var partner: Int?
    public let watch: Vec2?
    /// Works on a pier and keeps to its deck.
    public let deck: Bool
    /// The stops of the walk, there and back. One stop means standing.
    public let route: [Vec2]
    /// A traveller of the region: the route is a closed loop between towns, walked in one direction.
    public let loop: Bool
    /// The other traveller of the pair, by id.
    public internal(set) var travellingWith: Int?

    public internal(set) var pos: Vec2
    public internal(set) var y: Double
    /// Radians, 0 is north (−z) and π/2 is east (+x), as the hero's.
    public internal(set) var heading: Double
    /// Body height in metres, and breadth relative to the figure.
    public let height, build: Double
    public internal(set) var stride: Double
    public internal(set) var speed = 0.0
    public internal(set) var look = 0.0
    public internal(set) var gesture = Gesture.idle
    public internal(set) var time = 0.0
    public let phase: Double
    public internal(set) var pace: Double
    public internal(set) var lod = 2
    /// Seconds of conversation left with the hero.
    public internal(set) var attention = 0.0
    public internal(set) var greeted = false
    /// Seconds that he stands still for what the hero does, whether he turns to him, and how far he inclines his head for it, 0...1.
    var heed = 0.0, heedsHim = true, reverence = 0.0
    /// His head is inclined that far now.
    public internal(set) var bow = 0.0
    public internal(set) var reaction: StreetReaction?
    /// 0 on his feet, 1 on the ground among those who listen to the hero.
    public internal(set) var seat = 0.0

    /// The bread in his right hand, 1 the whole piece. How far that hand goes to the place where he takes it, and to his mouth.
    public internal(set) var piece = 0.0
    var takes = 0.0, takesAt = Point3(x: 0, y: 0, z: 0), bites = 0.0

    /// Works bent over the ground.
    var isLow = false
    /// In the right hand for the whole day.
    public internal(set) var tool: Tool?
    var passing: StreetReaction?
    var next: Int
    var wait: Double
    var direction = 1
    var detour: Detour?
    var retry = 0.0
    var stuck = 0.0
    /// Radians a second that he turns at.
    var swing = 0.0

    init(id: Int, model: Int, palette: Int, occupation: Int, purpose: Purpose, station: Station?, watch: Vec2?, deck: Bool, route: [Vec2],
         pos: Vec2, y: Double, heading: Double, height: Double, build: Double, stride: Double, phase: Double, pace: Double, wait: Double, loop: Bool = false) {
        self.id = id; self.model = model; self.palette = palette; self.occupation = occupation
        self.purpose = purpose; self.station = station; self.watch = watch; self.deck = deck; self.route = route
        self.pos = pos; self.y = y; self.heading = heading; self.height = height; self.build = build
        self.stride = stride; self.phase = phase; self.pace = pace; self.wait = wait; self.loop = loop
        next = route.count > 1 ? 1 : 0
    }

    public var walks: Bool { route.count > 1 }
}

public enum Cargo: String, CaseIterable, Sendable { case bread, figs }

/// The basket a person carries for the whole errand (src/street-cargo.ts).
public func cargo(for r: Resident) -> Cargo? {
    if r.station != nil || r.partner != nil || r.deck || r.route.count < 2 { return nil }
    switch r.purpose {
    case .shopper: return r.occupation == 3 ? .bread : r.occupation == 0 ? .figs : nil
    case .traveller, .neighbour: return r.occupation == 1 ? .figs : r.occupation == 5 && r.id % 3 != 0 ? .bread : nil
    default: return nil
    }
}

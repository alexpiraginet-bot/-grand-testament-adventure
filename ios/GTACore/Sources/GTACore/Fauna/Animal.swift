// One animal of the yards: who it is, where it stands and what it was asked to do. Port of the types of
// src/fauna-simulation.ts and src/animal-care.ts.
import Foundation

/// The two species with an approved mesh. The sheep, goats and fish of the original's tables have none, so they never appear.
public enum AnimalKind: String, CaseIterable, Sendable {
    case chicken, donkey
    /// Metres of the mesh, before the size of the individual.
    var radius: Double { self == .chicken ? 0.28 : 0.91 }
    var halfHeight: Double { self == .chicken ? 0.23 : 0.70 }
    /// How far it strays from its place and how fast it walks there.
    var wander: Double { self == .chicken ? 2.8 : 3.5 }
    var pace: Double { self == .chicken ? 0.24 : 0.38 }
    public var name: String { self == .chicken ? "Galinha" : "Jumento" }
}

/// Slope of the ground under the body, forwards and to the right, in radians.
public struct Incline: Equatable, Sendable {
    public var pitch = 0.0, roll = 0.0
}

/// What an animal was offered or asked. It lives only while somebody is near.
public struct AnimalCue: Equatable, Sendable {
    public enum Response: String, Sendable { case quiet, grain, water, calm, lead, release }
    public internal(set) var response = Response.quiet
    /// Seconds since the offer; negative while the animal still turns towards it.
    public internal(set) var elapsed = 0.0
    var duration = 0.0, settled = 0.0, sated = 0.0
    /// Seconds that it keeps its flank still after a ride or a whistle.
    var hold = 0.0
    public internal(set) var isLeading = false
    /// It has walked with him, so it stays in the population away from its yard.
    var isAccompanied = false
    /// It looks at him, and it walks up to his grain.
    public internal(set) var isAttentive = false
    var approaches = false
    var path: [Vec2] = [], planIn = 0.0, halted = 0.0
    /// Where he stood when he offered food.
    var offeredFrom: Vec2?
    var isBusy: Bool { elapsed < duration }
}

/// A step out of somebody's way.
struct Dodge: Equatable {
    var goal: Vec2
    var until: Double
    /// The donkey for whose rider it makes room, and when to look for a better place.
    var donkey: String?, retry: Double?
}

public final class Animal {
    public let id: String
    public let kind: AnimalKind
    public let scale, radius, halfHeight: Double
    /// Feet on the ground. Heading 0 looks north.
    public internal(set) var pos: Vec2
    public internal(set) var y, heading: Double
    public internal(set) var isMoving = false, speed = 0.0, time = 0.0
    public internal(set) var cue: AnimalCue?
    public internal(set) var incline = Incline()
    var home: Vec2
    var sideStep: Dodge?
    let seed: Int
    private let birth: (pos: Vec2, y: Double, heading: Double)

    init(id: String, kind: AnimalKind, scale: Double, seed: Int, pos: Vec2, y: Double, heading: Double) {
        (self.id, self.kind, self.scale, self.seed) = (id, kind, scale, seed)
        (radius, halfHeight) = (kind.radius * scale, kind.halfHeight * scale)
        (self.pos, self.y, self.heading, home) = (pos, y, heading, pos)
        birth = (pos, y, heading)
    }

    var birthplace: Vec2 { birth.pos }
    /// The same individual, back in its yard.
    func reborn() -> Animal { Animal(id: id, kind: kind, scale: scale, seed: seed, pos: birth.pos, y: birth.y, heading: birth.heading) }

    func stop() { (isMoving, speed) = (false, 0) }
    /// Its own clock, different for each one.
    var clock: Double { time + Double(seed % 10000) / 137 }
}

/// The short way round.
func turnBetween(_ a: Double, _ b: Double) -> Double { atan2(sin(b - a), cos(b - a)) }
/// The same direction without the whole turns: a heading that was kept as a number may be of any size.
func withoutTurns(_ a: Double) -> Double { a.isFinite ? a.truncatingRemainder(dividingBy: 2 * .pi) : 0 }

// The animals of the village as the game sees them: the herd around the hero, the care for it and what stands in his way.
// It keeps the order of src/main.ts within a frame.
import Foundation

public final class AnimalLife {
    /// The hero as the animals meet him.
    public struct Visitor {
        public var pos: Vec2
        /// Soles of his feet, and the speed of his body.
        public var y, vx, vz: Double
        /// On his feet in the street: not in the water, on board or on a roof.
        public var isOnFoot: Bool
        /// In the village and not in the middle of a story line.
        public var isVisiting: Bool
        public init(pos: Vec2, y: Double, vx: Double = 0, vz: Double = 0, isOnFoot: Bool = true, isVisiting: Bool = true) {
            (self.pos, self.y, self.vx, self.vz, self.isOnFoot, self.isVisiting) = (pos, y, vx, vz, isOnFoot, isVisiting)
        }
    }
    private static let sight = 90.0

    public let ground: AnimalGround
    public let care: AnimalCare
    public let bond: DonkeyBond
    public let space: AnimalSpace
    public let figures: AnimalFigures
    /// The living ones, drawn or not. Everybody makes room for them.
    var animals: [Animal] { herd.animals }
    /// Those within sight. Only these are heard, stand in his way and can be cared for.
    public private(set) var visible: [Animal] = []

    private let herd: AnimalHerd, motion: AnimalMotion, isPerson: AnimalGround.Occupied
    private var shown: [Animal] = [], seen: Set<String> = [], met: Set<String> = []
    private var sound = AnimalSound()

    /// Without `models` there are no animals. `isPerson` answers for the people in the street, `isTaken` for what lies there now
    /// and is not in `ground`, and `isPier` for the planks.
    public convenience init(_ models: [AnimalModel], _ life: Household, ground: AnimalGround, routes: [Segment], buildings: [Building], start: Vec2,
                            isPerson: @escaping (Double, Double, Double) -> Bool, isTaken: @escaping (Double, Double, Double) -> Bool = { _, _, _ in false },
                            isPier: @escaping (Double, Double) -> Bool = { _, _ in false }) {
        self.init(kinds: Set(models.map(\.kind)), AnimalFigures(models), life, ground: ground, routes: routes, buildings: buildings, start: start,
                  isPerson: isPerson, isTaken: isTaken, isPier: isPier)
    }

    init(kinds: Set<AnimalKind>, _ figures: AnimalFigures, _ life: Household, ground: AnimalGround, routes: [Segment], buildings: [Building], start: Vec2,
         isPerson: @escaping AnimalGround.Occupied, isTaken: @escaping AnimalGround.Occupied, isPier: @escaping (Double, Double) -> Bool) {
        let physics = ground.physics, care = AnimalCare(life), motion = AnimalMotion(ground)
        let herd = AnimalHerd(ground, routes: routes, buildings: buildings, yards: AnimalHerd.yards(start: start), kinds: kinds)
        (self.ground, self.care, self.figures, self.herd, self.motion, self.isPerson) = (ground, care, figures, herd, motion, isPerson)
        space = AnimalSpace { p in physics.blocked(p.x, p.z) || ground.isTree(p.x, p.z, bodyRadius) || isTaken(p.x, p.z, bodyRadius) || isPerson(p.x, p.z, bodyRadius) }
        var hasMet: (Animal) -> Bool = { _ in false }
        bond = DonkeyBond(care, life, isReady: { hasMet($0) }, clear: { a, p, q in
            let n = max(1, Int((distance(p, q) / 0.085).rounded(.up)))
            var last = physics.heightAt(p.x, p.z)
            for i in 0...n {
                let u = Double(i), k = Double(n), x = p.x + (q.x - p.x) * u / k, z = p.z + (q.z - p.z) * u / k, y = physics.heightAt(x, z)
                if y < 0.25 || abs(y - last) > 0.032 || abs(y - a.y) > 0.42 || physics.terrain.slopeAt(x, z) > 0.26 { return false }
                if !physics.terrain.inside(x, z, margin: GameSimulation.margin) || physics.blocked(x, z) || ground.isTree(x, z, bodyRadius) || isTaken(x, z, bodyRadius) { return false }
                if physics.home(at: Vec2(x, z)) != nil || isPier(x, z) || isPerson(x, z, 0.306) { return false }
                last = y
            }
            return herd.animals.allSatisfy { $0 === a || squared($0.pos, a.pos) >= 20 || AnimalBody($0).isClear(p, q) }
        })
        hasMet = { [unowned self] in self.hasMet($0) }
    }

    /// He has been near enough for this donkey to be touched and saddled.
    func hasMet(_ a: Animal) -> Bool { met.contains(a.id) && visible.contains { $0 === a } }

    /// Somebody else must not walk into an animal, nor throw something at it.
    public func occupied(_ x: Double, _ z: Double, radius: Double) -> Bool {
        animals.contains { squared($0.pos, Vec2(x, z)) < (radius + $0.radius) * (radius + $0.radius) }
    }

    /// Bends a step of the walking hero around them. `feet` as in `AnimalSpace`; nil keeps the step.
    public func pass(_ p: Vec2, dx: Double, dz: Double, _ feet: AnimalSpace.Feet) -> Vec2? {
        bond.isActive ? nil : space.pass(p, dx: dx, dz: dz, feet)
    }

    /// At the end of the frame, when he has moved.
    public func update(_ delta: Double, _ hero: Visitor) {
        guard delta > 0, delta.isFinite else { return }
        if herd.update(hero.pos, occupied: isPerson) {
            shown = shown.filter { a in animals.contains { $0 === a } }
            shown += animals.filter { a in !shown.contains { $0 === a } }
            let ids = Set(shown.map(\.id))
            seen.formIntersection(ids)
            met.formIntersection(ids)
            figures.sync(shown)
            look()
        }
        care.tick(delta, hero.pos)
        let walker = hero.isOnFoot ? Passerby(pos: hero.pos, y: hero.y, vx: hero.vx, vz: hero.vz, reserved: bond.reserved, called: care.calling ?? bond.waiting) : nil
        motion.step(animals, around: hero.pos, hero: walker, delta, occupied: isPerson)
        seen = []
        for a in shown {
            let d = distance(a.pos, hero.pos)
            if d <= Self.sight { seen.insert(a.id) }
            if hero.isVisiting && a.kind == .donkey && d < 23 { met.insert(a.id) }
        }
        look()
        figures.update(min(delta, 0.1), self, near: hero.pos, isVisiting: hero.isVisiting, touch: bond.touch, riding: nil)
    }

    private func look() {
        visible = shown.filter { seen.contains($0.id) }
        care.visible = visible
        space.sync(visible)
    }

    /// What they let hear in this frame. The whistle and the hand on the coat are in `bond.cues`.
    public func sounds(_ dt: Double, _ mix: TownMix, random: () -> Double = { Double.random(in: 0..<1) }) -> [AnimalNoise] {
        sound.update(dt, mix, visible, mounted: nil, hooves: nil, random: random)
    }
}

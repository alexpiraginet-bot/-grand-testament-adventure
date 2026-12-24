// What a mission or somebody of the streets adds in code to what data can say.
import Foundation

/// Something that the button does for a scene.
public struct SceneOffer {
    public let id: String
    public let label: String
    public let at: Vec2, height: Double
    /// Metres from which it can be done.
    public let reach: Double
    /// A symbol of the system for the button.
    public let symbol: String
    /// He does it wherever he stands.
    public let isHere: Bool
    /// `at` and `height`: where it is, for the turn of his body and the line of sight.
    public init(_ id: String, _ label: String, at: Vec2, height: Double, reach: Double = 1.9, symbol: String = "hand.raised.fill") {
        (self.id, self.label, self.at, self.height, self.reach, self.symbol, isHere) = (id, label, at, height, reach, symbol, false)
    }
    /// For somebody of the stage.
    public init(_ id: String, _ label: String, _ who: StagedPerson, reach: Double = 1.9, symbol: String = "hand.raised.fill") {
        self.init(id, label, at: who.pos, height: who.y, reach: reach, symbol: symbol)
    }
    /// Wherever he is.
    public init(_ id: String, _ label: String, symbol: String) {
        (self.id, self.label, at, height, reach, self.symbol, isHere) = (id, label, Vec2(0, 0), 0, 0, symbol, true)
    }
}

/// What the player sees and hears for a moment with the eyes and the ears of somebody else.
public struct SceneSenses {
    /// The camera of that moment. nil keeps the one that follows him.
    public var eye: CameraPose?
    /// 0 is a clear picture. At 1 there is only light, and shapes that are taller than they are.
    public var haze = 0.0
    /// 0 is the world as it sounds. At 1 it is far away, as behind a wall.
    public var hush = 0.0
    public init(eye: CameraPose? = nil, haze: Double = 0, hush: Double = 0) { (self.eye, self.haze, self.hush) = (eye, haze, hush) }
}

/// The scene code of a mission. Write a subclass only for what its data cannot say, and name it in the list of its group.
/// Everything that it shows at the beginning of a step must follow from `play.state` alone, because a saved mission begins there again.
open class EpisodeScene {
    public unowned let game: GameSimulation
    public unowned let play: EpisodePlay
    public var stage: Stage { play.stage }
    public required init(_ game: GameSimulation, _ play: EpisodePlay) { (self.game, self.play) = (game, play) }

    /// The house in which a place of the script is.
    public func house(_ place: String) -> Dwelling? { play.place(place).flatMap { game.world.physics.home(at: $0) } }
    /// The door of the house at a place of the script. It swings while he watches, and never through him.
    public func door(_ place: String, open: Bool, isSudden: Bool = false) {
        guard let id = house(place)?.id, let door = game.world.physics.doors[id], door.open != open else { return }
        if isSudden { game.world.physics.set(id, open: open) } else { _ = game.world.physics.toggle(id, from: game.hero.pos) }
    }
    /// Hens or donkeys of those who are here, away from the houses. They stay, as all animals do.
    public func animals(_ kind: AnimalKind, _ place: String, radius: Double = 1.6, facing: Double = 0) {
        if let at = play.place(place) { game.animals?.settle(kind, at: at, radius: radius, facing: facing) }
    }
    /// Before a mission that sails with the skiff: somebody has brought it back to its ropes, if he left it far away. Not under his eyes.
    public func fetchSkiff() {
        guard let ride = game.ride, !ride.isActive, let far = ride.strayed else { return }
        if distance(far.at, game.hero.pos) > 90, distance(ride.spot, game.hero.pos) > 25 { ride.secure() }
    }
    public func lamp(_ place: String, isLit: Bool) { if let id = house(place)?.id { game.life.light(id, isLit) } }

    /// The step begins. Its marks are already set. `isSudden`: the mission opens here, so everybody is in his place at once.
    open func began(_ step: EpisodeStep, isSudden: Bool) {}
    /// Every frame of the mission.
    open func update(_ dt: Double, _ step: EpisodeStep) {}
    /// Decides when the step is done. nil leaves it to the kind of the step; `cena` needs an answer.
    open func isDone(_ step: EpisodeStep) -> Bool? { nil }
    /// More for the button, before what the step offers.
    open func offers(_ step: EpisodeStep) -> [SceneOffer] { [] }
    /// The button was pressed for one of them.
    open func took(_ offer: String, _ step: EpisodeStep) {}
    /// He chose this in a step of the kind `escolher`.
    open func chose(_ option: String, _ step: EpisodeStep) {}
    /// Somebody was healed, raised or found: the moment of the touch.
    open func touched(_ name: String, _ step: EpisodeStep) {}
    /// The time of a step with `limite` is over, and it begins again.
    open func failed(_ step: EpisodeStep) {}
    /// The step is done, before its last words.
    open func ended(_ step: EpisodeStep) {}
    /// Whoever leaves the step for the next: where he walks to, how far and what the panel says. nil keeps what the step says.
    open func goal(_ step: EpisodeStep) -> Vec2? { nil }
    open func hint(_ step: EpisodeStep) -> String? { nil }
    /// The hour of its night, when that is not the evening.
    var darkHour: Double? { nil }
    /// The eyes and ears of somebody else, for as long as the scene wants it.
    open var senses: SceneSenses { SceneSenses() }
    /// The mission is over, or he left it. Things of its own that are not people of the stage go away here.
    open func closed() {}
    /// The world after the mission, each time that he comes near again: an open door, a lamp. People are in `permanece`.
    open class func remains(_ game: GameSimulation) {}
    /// One of those who stay is there: right after the mission, when he comes back to the place, and every morning.
    class func welcome(_ who: StagedPerson) {}
}

/// People of the open world beside any mission, such as the sick whom he meets on his way. One of each class lives as long as the game.
open class StreetScene {
    public unowned let game: GameSimulation
    /// nil while the app has no bodies for people.
    public var stage: Stage? { game.stage }
    public required init(_ game: GameSimulation) { self.game = game }

    /// Every frame, also during a mission. `isFree`: no mission is open and nothing of the story is being said, so people may come.
    open func update(_ dt: Double, isFree: Bool) {}
    open func offers() -> [SceneOffer] { [] }
    open func took(_ offer: String) {}
    /// What the button says while his hands are at work for this scene. As long as the finger stays on it, `game.isHolding` is true.
    open var grip: SceneOffer? { nil }
    /// Those whom the picture shows while his hands are on the first of them, and afterwards as long as they are named here: until
    /// the change is over. The player gets his own picture back as soon as he turns it.
    open var beheld: [StagedPerson] { [] }
    /// Places for the map and the round radar.
    open var pins: [MapPin] { [] }
    /// The words of the moment: a verse, or the game. nil shows nothing.
    open var line: SpokenWords? { nil }
    /// What a neighbour of the streets answers to a greeting instead of his usual words. nil: he knows nothing.
    open func hearsay(_ r: Resident) -> String? { nil }
    /// What is remembered in the save. Begin the key with the name of the class.
    public func recall(_ key: String) -> String? { game.episodes?.record[key] }
    public func remember(_ key: String, _ value: String?) { game.episodes?.record[key] = value }
}

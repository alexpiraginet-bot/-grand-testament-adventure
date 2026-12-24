// Marcos 1:29-34, the scene code of mc-sogra: the door that opens for them, she who was ill and now goes round to serve, and the
// brothers who find each other again. Everything else is in ios/Dados/missoes/mc-sogra.json.
import Foundation

final class HouseOfSimon: EpisodeScene {
    /// Whom she serves, one after the other, and the oven between them.
    private static let round = ["simao", "joao", "andre", "tiago"]
    private var served = 0, pause = 2.5, isBack = true
    /// What his torment has left on the man whom the brother brings: a cold shade, dust, torn cloth.
    private static let bound = BodyMarks(gloom: 0.6, dirt: 0.5, torn: 0.55), freed = BodyMarks(dirt: 0.3, torn: 0.55)
    private var isFreed: Bool { play.state.done.contains("atormentado") }

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        // Shut until somebody of the house hears them. The later steps go in and out of it.
        if step.id != "caminho" { door("esteira", open: true, isSudden: isSudden) }
        if step.id == "noite" || step.id == "porta" { lamp("esteira", isLit: true) }
        // The two are together again after the mission has been taken up in the middle.
        if isSudden, isFreed { reunite() }
        if isSudden || step.id == "porta" { play["atormentado"]?.marks = isFreed ? Self.freed : Self.bound }
    }

    override func update(_ dt: Double, _ step: EpisodeStep) {
        if isFreed, let man = play["atormentado"] { man.marks = man.marks.mixed(with: Self.freed, 1 - exp(-dt * 0.8)) }
        guard step.id == "mesa", play.phase == .play, let her = play["sogra"], her.isUp, !her.isGoing else { return }
        pause -= dt
        guard pause <= 0 else { return }
        // To one of the guests with full hands, and back to the oven for more.
        if isBack, let guest = play.performer(Self.round[served % Self.round.count]) {
            let from = her.pos, d = max(0.01, distance(from, guest.pos)), k = max(0, 1 - 0.85 / d)
            her.watches = .nobody
            her.go(to: Vec2(mix(from.x, guest.pos.x, k), mix(from.z, guest.pos.z, k)), pace: 0.95, facing: heading(from: from, to: guest.pos))
            her.hold(.offer)
            (served, isBack, pause) = (served + 1, false, 1.7)
        } else if let oven = play.place("forno") {
            her.go(to: oven, pace: 0.95)
            her.hold(.rest)
            (isBack, pause) = (true, 1.3)
        }
    }

    /// He is at the door, and the town has come.
    override func isDone(_ step: EpisodeStep) -> Bool? {
        guard step.id == "porta", let town = play.group("cidade"), let at = play.place("praca"), let door = play.place("porta") else { return nil }
        let isHere = distance(game.hero.pos, door) <= step.raio ?? 2
        return isHere && (town.count(within: 6.5, of: at) * 3 >= town.members.count * 2 || play.clock > 50)
    }

    override func touched(_ name: String, _ step: EpisodeStep) {
        guard name == "atormentado", let brother = play["irmao"] else { return }
        brother.after(1.9) { [weak self] in self?.reunite() }
    }

    private func reunite() {
        guard let a = play["atormentado"], let b = play["irmao"] else { return }
        stage.embrace(a, b)
    }

    override class func remains(_ game: GameSimulation) {
        guard let home = game.world.physics.home(at: Vec2(-16.05, 246.15))?.id else { return }
        if game.world.physics.doors[home]?.open == false { _ = game.world.physics.toggle(home, from: game.hero.pos) }
        game.life.light(home, true)
    }
}

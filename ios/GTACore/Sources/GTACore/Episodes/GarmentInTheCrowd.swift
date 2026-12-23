// Marcos 5:24-34, the scene code of mc-manto: the four neighbours who walk with the crowd, the woman who comes from behind and
// takes the edge of his garment, and the friend who embraces her. Everything else is in ios/Dados/missoes/mc-manto.json.
import Foundation

final class GarmentInTheCrowd: EpisodeScene {
    /// They answer him in the square, and until then they are part of the crowd.
    private static let four = ["carregador", "padeira", "pescador", "tecela"]
    private var from: Vec2?, think = 0.0, held = 0.0, isLost = false, isDrawn = false, waited = 0.0

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        (from, held, isLost, isDrawn, waited) = (nil, 0, false, false, 0)
        if ["subida", "cesto", "toque"].contains(step.id), let crowd = play.group("multidao") {
            for p in Self.four.compactMap({ play[$0] }) { crowd.add(p) }
            crowd.follow()
        }
        if step.id == "cesto" { play.group("multidao")?.rest() }
    }

    override func update(_ dt: Double, _ step: EpisodeStep) {
        guard play.phase == .play, let her = play["mulher"] else { return }
        switch step.id {
        case "subida", "cesto": follow(her, dt, behind: 6.5)
        case "toque": reach(her, dt)
        default: break
        }
    }

    /// She keeps to the wall behind the last of them.
    private func follow(_ her: StagedPerson, _ dt: Double, behind d: Double) {
        think -= dt
        guard think <= 0 else { return }
        think = 0.6
        let hero = game.hero.pos, away = distance(her.pos, hero)
        if away > d + 1 { her.go(to: place(from: her.pos, to: hero, short: d), pace: away > 12 ? 2.4 : 1.5, within: 0.5) } else if away < d { her.stop() }
    }
    private func place(from a: Vec2, to b: Vec2, short: Double) -> Vec2 {
        let k = max(0, 1 - short / max(0.01, distance(a, b)))
        return stage.ground.standing(near: Vec2(mix(a.x, b.x, k), mix(a.z, b.z, k)))
    }

    /// Behind his back through the crowd, a hand on the edge of the cloth, and away again. Whoever runs leaves her behind, and she
    /// comes again as soon as he goes at the pace of the others.
    private func reach(_ her: StagedPerson, _ dt: Double) {
        let hero = game.hero, start = from ?? hero.pos
        from = start
        waited += dt
        let gap = distance(her.pos, hero.pos), back = Vec2(hero.pos.x - sin(hero.heading) * 0.74, hero.pos.z + cos(hero.heading) * 0.74)
        if held > 0 {
            held += dt
            // The lower edge of his robe, at the back of his knee.
            let side = 0.09, x = hero.pos.x - sin(hero.heading) * 0.17 + cos(hero.heading) * side, z = hero.pos.z + cos(hero.heading) * 0.17 + sin(hero.heading) * side
            her.reach(false, to: Point3(x: x, y: game.motion.y + 0.52, z: z), fingers: SIMD3(sin(hero.heading), -0.35, -cos(hero.heading)), palm: nil, elbow: SIMD3(0, -1, 0))
            if distance(her.pos, back) > 0.2 { her.go(to: back, pace: 1.7, within: 0.12) }
            if held > 2.6, !isDrawn {
                isDrawn = true
                her.letGo()
                her.hold(.wrapped)
                her.watches = .nobody
                if let away = play.place("beirada") { her.go(to: away, pace: 1.3) }
            }
            return
        }
        isLost = gap > 7
        // She waits for the moment when nobody looks at her: a few steps, or a while when he stands still.
        let isTime = distance(start, hero.pos) > 5 || waited > 9
        think -= dt
        if think <= 0 {
            think = 0.25
            let goal = isTime ? back : place(from: her.pos, to: hero.pos, short: 2.6)
            if distance(her.pos, goal) > 0.14 { her.go(to: goal, pace: gap > 5 ? 2.3 : 1.75, within: 0.12) }
        }
        if isTime, distance(her.pos, back) < 0.42, game.pace < 2.7 {
            held = 0.01
            her.watches = .nobody
            her.take(.stooped)
            play.say([.verse("Mark.5.28", part: nil)])
        }
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        guard step.id == "toque" else { return nil }
        return held > 3.4 && play.isQuiet
    }

    override func hint(_ step: EpisodeStep) -> String? {
        guard step.id == "toque" else { return nil }
        if held > 0 { return "Alguém segurou a sua roupa." }
        return isLost ? "Alguém ficou para trás na multidão. Espere um pouco." : nil
    }

    /// The way goes on for as long as she has not come near enough.
    override func goal(_ step: EpisodeStep) -> Vec2? {
        guard step.id == "toque", let square = play.place("largo"), let north = play.place("rua-norte") else { return nil }
        return distance(game.hero.pos, square) < 2.5 ? north : square
    }

    /// The neighbour takes her in her arms at the door.
    override func ended(_ step: EpisodeStep) {
        guard step.id == "casa", let her = play["mulher"], let friend = play["vizinha"] else { return }
        her.hold(.rest)
        stage.embrace(friend, her)
    }
}

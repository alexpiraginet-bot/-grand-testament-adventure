// What the interface says about what he is doing now, in the order of src/main.ts.
import Foundation

public struct Doing: Equatable, Sendable {
    public let activity, objective, detail: String
}

extension GameSimulation {
    /// The three lines that take the place of the mission while he is at the well, with an animal, led by somebody or above the street.
    public var doing: Doing? {
        let speaks = missions.phase == .line
        func say(_ i: (String, String, String)?) -> Doing? { i.map { Doing(activity: $0.0, objective: $0.1, detail: $0.2) } }
        if draw.isActive, !speaks { return Doing(activity: "Poço", objective: draw.objective, detail: "Mova o analógico para soltar.") }
        if let bond = animals?.bond, bond.isActive, !speaks {
            return Doing(activity: "Jumento", objective: bond.isApproaching ? "Chegue pela lateral" : "Carinho no pescoço",
                         detail: "Para parar, mova-se ou escolha Cancelar carinho.")
        }
        if let guide = say(visit?.info) { return guide }
        return speaks ? nil : say(animals?.trip.status) ?? say(roofs?.info)
    }

    /// What the panel says of the way: the errand or the free visit, otherwise the time after the missions. Nil during a mission.
    public var view: StoryView? {
        if let play = episodes?.play, play.phase != .done { return tell(play) }
        guard isVisiting else { return story?.view(hero.pos) }
        var v = StoryView()
        let task = errand, goal = market?.destination
        v.goal = task?.pin.at ?? goal.map { Vec2($0.approach.x, $0.approach.z) }
        v.distance = v.goal.map { at in cruise.isActive && walk.map { distance($0.to.at, at) < 0.01 } == true ? cruise.remaining : distance(at, hero.pos) }
        v.activity = task.map { "Rota · etapa \($0.leg) de \($0.total)" } ?? ""
        v.objective = task?.objective ?? (goal != nil ? "Entregue o jarro" : freeTitle)
        v.narrative = task?.story ?? (region == nil ? "Aproxime-se de uma banca para negociar." : "As bancas de Cafarnaum recebem viajantes de toda a região.")
        let climbs = motion.onStone && !motion.climbing
        v.guidance = climbs ? "Use Subir para apoiar as mãos na pedra e passar para o outro lado."
            : task?.detail ?? (goal != nil ? "Siga a marca de entrega no mapa." : region == nil ? "Visite uma casa ou converse com um morador." : "Abra Jornada no menu para começar uma rota.")
        v.route = path
        return v
    }

    /// The step of the mission that is open.
    private func tell(_ play: EpisodePlay) -> StoryView {
        var v = StoryView()
        v.activity = play.episode.title
        v.objective = play.step.objetivo
        v.guidance = play.phase == .play ? play.hint : ""
        v.goal = play.goal
        v.distance = v.goal.map { distance($0, hero.pos) }
        if let words = play.line { if let ref = words.ref { v.line = Fala(texto: words.text, ref: ref) } else { v.narrative = words.speaker.map { "\($0): \(words.text)" } ?? words.text } }
        v.route = play.owns(pin) ? path : []
        return v
    }

    /// Where a donkey waits for a rider.
    public var yardMarks: [LakeMark] {
        (animals?.trip.pins(hero.pos) ?? []).map { LakeMark(kind: .mount, pin: MapPin(at: $0.pos, label: $0.label), note: $0.note) }
    }
}

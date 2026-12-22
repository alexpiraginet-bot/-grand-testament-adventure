// The favour that a fisherman asks: port of src/lake-basket.ts. His reed basket fell in the lake; who wants to help brings it
// back. Only the stage is kept, and only his thanks complete it.
import Foundation

public enum CreelFavour {
    public enum Step: String, Sendable { case help, pick, give }
    public struct Goal: Equatable, Sendable {
        public let at: Vec2
        public let label, objective, guidance: String
        public var pin: MapPin { MapPin(at: at, label: label) }
    }
    struct Deck { var at: Vec2; var yaw, scale: Double }
    struct Context {
        /// Where he swims or wades, or the seat of the pilot.
        var pos: Vec2
        var aboard = false
        /// The boat he steers.
        var deck: Deck?
        /// The fisherman, only while he can be seen and hear.
        var owner: FishingCrew.Person?
        var basket: Vec2?
    }
    struct Offer: Equatable {
        let step: Step
        let label: String
        let anchor: Vec2
        let height: Double
    }
    struct Reply { let stage: WorldRecord.Stage; let line: SpokenLine; let seconds: Double }

    static let id = "cafarnaum-cesto-de-junco", owner = 5
    /// Boat 5 lies at anchor, and its stern moves only a few centimetres around this place.
    private static let stern = Vec2(-23.84, 357.17)

    static let lead = Goal(at: stern, label: "Pescador do cais", objective: "Encontre o pescador",
                           guidance: "Aproxime-se a nado ou de barco. Use Trocar ação para oferecer ajuda.")

    static func goal(_ stage: WorldRecord.Stage?, basket: Vec2) -> Goal? {
        switch stage {
        case .accepted: return Goal(at: basket, label: "Cesto de junco", objective: "Recolha o cesto",
                                    guidance: "Aproxime-se a nado ou encoste a lateral do barco no cesto.")
        case .returned: return Goal(at: stern, label: "Pescador", objective: "Devolva o cesto ao pescador",
                                    guidance: "Você está com o cesto. Volte à popa do barco de vela recolhida, perto da margem.")
        default: return nil
        }
    }
    static func isPin(_ p: MapPin) -> Bool { ["Pescador do cais", "Cesto de junco", "Pescador"].contains(p.label) }

    private static func reaches(_ c: Context, _ basket: Vec2) -> Bool {
        if distance(c.pos, basket) <= (c.aboard ? 2.65 : 1.55) { return true }
        guard c.aboard, let d = c.deck, d.scale > 0.6, d.scale < 1.5, distance(d.at, c.pos) <= 1.15 * d.scale else { return false }
        // Along either rail, widest amidships.
        let dx = basket.x - d.at.x, dz = basket.z - d.at.z, s = sin(d.yaw), k = cos(d.yaw)
        let along = abs(dx * k - dz * s), across = abs(dx * s + dz * k)
        return hypot(max(0, along - 2.5 * d.scale), across) <= 1.15 * d.scale + 1.35
    }

    static func offer(_ stage: WorldRecord.Stage?, _ context: Context?) -> Offer? {
        guard let c = context, stage != .completed else { return nil }
        if stage == .accepted {
            guard let b = c.basket, reaches(c, b) else { return nil }
            return Offer(step: .pick, label: "Recolher cesto", anchor: b, height: 0)
        }
        // From the water he comes to the rail to hand it over.
        guard let o = c.owner, o.boat == owner, distance(c.pos, o.at) <= (stage == nil || c.aboard ? 7.5 : 3) else { return nil }
        return stage == nil ? Offer(step: .help, label: "Ajudar o pescador", anchor: o.at, height: o.height)
            : Offer(step: .give, label: "Devolver cesto", anchor: o.at, height: o.height)
    }

    /// Checks again where everyone is, so that a late press does nothing.
    static func use(_ stage: WorldRecord.Stage?, _ step: Step, _ context: Context?) -> Reply? {
        guard offer(stage, context)?.step == step else { return nil }
        func said(_ who: String, _ text: String) -> SpokenLine { SpokenLine(speaker: who, text: text) }
        switch step {
        case .help: return Reply(stage: .accepted, line: said("Pescador", "Meu cesto de junco caiu na água. Está boiando ali ao sul, a uns trinta metros."), seconds: 4.6)
        case .pick: return Reply(stage: .returned, line: said("Você", "Peguei o cesto pela alça! Vou devolver ao pescador."), seconds: 3.5)
        case .give: return Reply(stage: .completed, line: said("Pescador", "É esse mesmo! Obrigado por trazer meu cesto de volta."), seconds: 3.7)
        }
    }

    /// `isShown` says that the button offers it now.
    static func hint(_ o: Offer, isShown: Bool) -> String {
        if !isShown { return "Toque em “Trocar ação” até aparecer “\(o.label)”." }
        let what = o.step == .help ? "buscar o cesto perdido" : o.step == .pick ? "segurar o cesto pela alça" : "entregar o cesto ao pescador"
        return "Toque em “\(o.label)” para \(what)."
    }
}

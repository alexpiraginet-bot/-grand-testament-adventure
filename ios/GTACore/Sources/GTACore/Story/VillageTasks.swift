// Six crafts of the village: port of src/oficios.ts. Only what really happened counts, never a mark on the map.
import Foundation

public final class VillageTasks {
    public enum Step: String, CaseIterable, Sendable {
        case milled, baked, fed, watered, accepted, delivered, bought, shared, picked, placed, caught, perfect, night, light
    }
    public struct Craft: Sendable { public let id, title, symbol, outcome: String; public let steps: [Step] }
    public static let crafts = [
        Craft(id: "bread", title: "Do grão ao pão", symbol: "flame.fill", outcome: "Você moeu os grãos e assou seu próprio pão.", steps: [.milled, .baked]),
        Craft(id: "yard", title: "Bichos do quintal", symbol: "leaf.fill", outcome: "A galinha recebeu grãos e o jumento bebeu água.", steps: [.fed, .watered]),
        Craft(id: "market", title: "Da olaria à feira", symbol: "basket.fill", outcome: "Você entregou o jarro, comprou figos e deu um presente.", steps: [.accepted, .delivered, .bought, .shared]),
        Craft(id: "table", title: "Mãos de artesão", symbol: "hammer.fill", outcome: "Você pegou uma peça e a acomodou na mesa.", steps: [.picked, .placed]),
        Craft(id: "lake", title: "Pesca no cais", symbol: "water.waves", outcome: "Você recolheu a rede no melhor momento.", steps: [.caught, .perfect]),
        Craft(id: "evening", title: "Luz na janela", symbol: "moon.stars.fill", outcome: "Você iluminou uma casa depois de anoitecer.", steps: [.night, .light]),
    ]
    /// Where the next step happens, so that the map can point to it.
    public enum Destination: String, Sendable {
        case grains, well, mill, oven, chicken, donkey, delivery, potter, fruit, bakery, worktable, pier, mat, lamp
        public var label: String {
            switch self {
            case .grains: return "Banca de grãos"
            case .well: return "Poço"
            case .mill: return "Moinho"
            case .oven: return "Forno"
            case .chicken: return "Galinha"
            case .donkey: return "Jumento"
            case .delivery: return "Entrega"
            case .potter: return "Olaria"
            case .fruit: return "Banca de frutas"
            case .bakery: return "Padaria"
            case .worktable: return "Mesa de artesanato"
            case .pier: return "Cais"
            case .mat: return "Esteira"
            case .lamp: return "Lamparina"
            }
        }
    }
    public struct Next: Equatable, Sendable { public let place: Destination?; public let tip: String }
    public struct Card: Equatable, Sendable { public let id, title, symbol, outcome: String; public let count, total: Int; public let next: Next? }

    private let life: Household
    var carrying: () -> Bool = { false }
    private var store: KeyValueStore?
    private var key: String?
    private(set) var done: Set<Step> = []
    private var job: HouseholdJob?
    private var deliveries = 0

    init(_ life: Household) { self.life = life }

    func bind(_ id: String, _ store: KeyValueStore?) {
        done = []
        (job, deliveries) = (life.job, life.trade.delivered)
        let key = "gta.oficios.r16." + id, text = store.flatMap { try? $0.getItem(key) }
        guard let kept = Self.read(text) else { (self.store, self.key) = (nil, nil); return }
        (done, self.store, self.key) = (kept, store, key)
        if text == nil {
            // An older village already shows some of them.
            if deliveries > 0 || life.trade.destination >= 0 { done.insert(.accepted) }
            if deliveries > 0 { done.insert(.delivered) }
            if life.period == .night { done.insert(.night) }
            if !done.isEmpty { save() }
        }
    }

    private struct Record: Codable { let v: Int; let done: [String] }
    static func read(_ text: String?) -> Set<Step>? {
        guard let text else { return [] }
        guard text.utf8.count <= 1024, let r = try? JSONDecoder().decode(Record.self, from: Data(text.utf8)), r.v == 1 else { return nil }
        let steps = r.done.compactMap(Step.init(rawValue:)), done = Set(steps)
        guard steps.count == r.done.count, done.count == steps.count else { return nil }
        // The animals can be cared for in any order; the other crafts cannot skip a step.
        for c in crafts where c.id != "yard" {
            let known = c.steps.map(done.contains)
            if zip(known, known.dropFirst()).contains(where: { !$0 && $1 }) { return nil }
        }
        return done
    }

    private func save() {
        guard let store, let key else { return }
        try? store.setItem(key, "{\"v\":1,\"done\":[" + Step.allCases.filter(done.contains).map { "\"\($0.rawValue)\"" }.joined(separator: ",") + "]}")
    }

    private func record(_ steps: Step...) {
        if steps.allSatisfy(done.contains) { return }
        let craft = Self.crafts.first { $0.steps.contains(where: steps.contains) }!
        done.formUnion(steps)
        save()
        if craft.steps.allSatisfy(done.contains) {
            let left = life.noticeLeft
            life.say((left > 0 ? life.notice + " " : "") + "Ofício concluído · " + craft.title, max(5, left + 1))
        }
    }

    /// Right after `Household.tick`.
    func tick() {
        let job = job
        if job == nil && life.job == nil { return }
        if let job, life.job == nil, life.finished == job.kind {
            if job.kind == .mill && life.bag.flour > 0 { record(.milled) }
            if job.kind == .oven && life.bag.bread > 0 && done.contains(.milled) { record(.baked) }
        }
        self.job = life.job
    }

    /// After something that worked.
    func action(_ id: String, service: String = "", coins: Int = 0) {
        let parts = id.split(separator: ":", omittingEmptySubsequences: false).map(String.init), kind = parts[0], code = parts.count > 1 ? parts[1] : ""
        if kind == "mill" || kind == "oven" { job = life.job; return }
        if kind == "station" {
            let delivered = life.trade.delivered > deliveries
            deliveries = life.trade.delivered
            if delivered { record(.accepted, .delivered); return }
            if service == "potter" && life.trade.destination >= 0 { record(.accepted) }
            if service == "fruit" && coins < 0 && life.trade.figs > 0 && done.contains(.delivered) { record(.bought) }
        }
        if kind == "gift" && done.contains(.bought) { record(.shared) }
        if kind == "animal" && code == "0grain" { record(.fed) }
        if kind == "animal" && code == "0water" { record(.watered) }
        if id == "harbor:net" && coins > 0 { if coins > 1 { record(.caught, .perfect) } else { record(.caught) } }
        if kind == "work", parts.count == 2 {
            if code.hasPrefix("take-"), Int(code.dropFirst(5)) != nil { record(.picked) }
            if code.hasPrefix("table-"), Int(code.dropFirst(6)) != nil { record(.picked, .placed) }
        }
        if life.period == .night {
            if kind == "mat" || service == "seat" { record(.night) }
            if kind == "lamp", let house = Int(code), life.lamps.contains(house) { record(.night, .light) }
        }
    }

    private func next(_ id: String) -> Next {
        let trade = life.trade, bag = life.bag, delivery = trade.destination >= 0, hands = carrying()
        func go(_ place: Destination?, _ tip: String) -> Next { Next(place: place, tip: tip) }
        let deliver = go(.delivery, "Leve o jarro até a banca indicada no mapa."), put = go(.worktable, "Apoie a peça em um lugar livre da mesa.")
        let grains = go(.grains, "Busque grãos na banca da feira."), fill = go(.well, "Encha o cantil no poço da vila.")
        switch id {
        case "bread":
            if let job = life.job { return go(nil, job.kind == .oven ? "Volte ao jogo e espere o pão assar." : "Volte ao jogo e espere o moinho parar.") }
            if bag.bread >= Satchel.limit { return go(.mat, "Coma um pão na esteira para abrir espaço.") }
            if !done.contains(.milled) && bag.flour >= Satchel.limit { return bag.water > 0 ? go(.oven, "Use parte da farinha antes de moer mais.") : fill }
            if !done.contains(.milled) || bag.flour == 0 { return bag.grain > 0 ? go(.mill, "Moa os grãos e guarde a farinha para o forno.") : grains }
            return bag.water > 0 ? go(.oven, "Use água e farinha para assar o pão.") : fill
        case "yard":
            if !done.contains(.fed) { return bag.grain > 0 ? go(.chicken, "Ofereça grãos a uma galinha do quintal.") : grains }
            return bag.water > 0 ? go(.donkey, "Dê água do cantil ao jumento.") : fill
        case "market":
            if delivery { return deliver }
            if done.contains(.bought) && trade.figs > 0 { return go(.bakery, "Ofereça os figos à padeira ou a outro morador.") }
            if done.contains(.delivered) && trade.coins > 0 { return go(.fruit, "Compre figos na feira para dar de presente.") }
            return hands ? put : go(.potter, "Aceite uma entrega para ganhar moedas.")
        case "table":
            if delivery { return deliver }
            return hands ? put : go(.worktable, "Pegue uma peça e coloque-a de volta na mesa.")
        case "lake":
            if delivery { return deliver }
            if hands { return put }
            return go(.pier, done.contains(.caught) ? "Para uma pesca farta, espere “Puxar agora!” na tela." : "Lance a rede e puxe quando a água se agitar.")
        default:
            if life.period != .night { return go(.mat, "Descanse na esteira até anoitecer.") }
            return go(.lamp, "Acenda a lamparina. Se já estiver acesa, apague e reacenda.")
        }
    }

    public var cards: [Card] {
        Self.crafts.map { c in
            let count = c.steps.filter(done.contains).count
            return Card(id: c.id, title: c.title, symbol: c.symbol, outcome: c.outcome, count: count, total: c.steps.count, next: count == c.steps.count ? nil : next(c.id))
        }
    }
}

// Buying, selling, deliveries, the wells and the benches: port of src/market-play.ts.
import Foundation

public final class MarketPlay {
    public let stations: [Station]
    let life: Household
    /// The well whose bucket is on its way up, and how far it is.
    public private(set) var bucket: Int?
    public private(set) var pull = 0.0
    private var sold: [Int: Double] = [:]
    /// The merchant is at home.
    var isClosed: (Station) -> Bool = { _ in false }
    /// A mission needs his hands. While one is lived the jar of an order stays with the potter.
    var needsHands: () -> Bool = { false }
    /// Every day the potter thinks of other customers.
    var day = 1
    private var time = 0.0

    init(_ stations: [Station], _ life: Household) {
        self.stations = stations
        self.life = life
        // An order for a table that this version does not have: nobody would ever take the jar from his hands.
        if !stations.indices.contains(life.trade.destination) { life.trade.destination = -1 }
    }

    /// Where the jar he took at the potter's has to go.
    public var destination: Station? { stations.indices.contains(life.trade.destination) ? stations[life.trade.destination] : nil }

    /// The jar goes back to the potter, who gives him the same order again when he asks.
    func giveBack() {
        guard life.trade.destination >= 0 else { return }
        life.trade.destination = -1
        life.persist()
        life.say("O jarro da encomenda voltou para a oficina e espera por você lá.", 5)
    }

    func tick(_ dt: Double) {
        time += dt
        guard bucket != nil else { return }
        pull += dt / 1.65
        if pull >= 1 { (bucket, pull) = (nil, 0) }
    }

    func label(_ s: Station) -> String {
        if isClosed(s) { return "Banca fechada" }
        if s === destination { return "Entregar jarro" }
        switch s.kind {
        case .potter: return destination == nil ? "Levar jarro" : "Ver entrega"
        case .bakery: return life.bag.bread > 0 ? "Vender pão · 1 moeda" : "Comprar pão · 1 moeda"
        case .fruit: return "Comprar figos · 1 moeda"
        case .fish: return "Vender grãos"
        case .grains: return "Pegar grãos"
        case .seat: return "Descansar"
        case .well: return "Tirar água"
        }
    }

    func targets(_ p: Vec2) -> [ActionTarget] {
        stations.compactMap { s in
            let away = distance(p, s.at)
            guard away * away <= 9.5, bucket != s.id else { return nil }
            let q = localPoint(s, p.x, p.z), b = s.colliders[0]
            let anchor = buildingPoint(s, clamp(q.x, -b.hx, b.hx), clamp(q.z, -b.hz, b.hz))
            // The line of sight ends just before the counter, and at the end of a well just outside its post.
            let dx = p.x - anchor.x, dz = p.z - anchor.z, d = hypot(dx, dz)
            var sight = d > 0.02 ? Vec2(anchor.x + 0.02 * dx / d, anchor.z + 0.02 * dz / d) : anchor
            if s.kind == .well && abs(q.x) > b.hx {
                let post = s.colliders[q.x < 0 ? 1 : 2]
                if abs(q.z) < post.hz + 0.036 {
                    sight = buildingPoint(s, localPoint(s, post.x, post.z).x + (q.x < 0 ? -1 : 1) * (post.hx + 0.023), q.z)
                }
            }
            return ActionTarget(action: .station(s.id), kind: .act, label: label(s), anchor: anchor, height: s.y, sight: sight)
        }
    }

    /// Figs for somebody in the street.
    func offer(_ name: String) -> SpokenLine? {
        guard life.trade.figs > 0 else { return nil }
        life.trade.figs -= 1
        life.persist()
        return SpokenLine(speaker: name, text: "Agradeço os figos. Que a paz esteja na sua casa.")
    }

    /// Water from a well that he drew himself, or from the bucket.
    func fill() {
        life.bag.water = Satchel.limit
        life.say("O cantil está cheio.")
    }

    @discardableResult
    func use(_ id: Int) -> Bool {
        guard stations.indices.contains(id) else { return false }
        let s = stations[id]
        func no(_ why: String) -> Bool { life.say(why); return false }
        if isClosed(s) { return no("A banca abre depois do amanhecer.") }
        if s === destination {
            life.trade.destination = -1
            life.trade.delivered += 1
            life.trade.coins += 2
            life.say("Jarro entregue. Você recebeu duas moedas.")
            life.persist()
            return true
        }
        switch s.kind {
        case .well:
            if bucket != nil { return false }
            (bucket, pull) = (s.id, 0)
            fill()
        case .seat:
            life.rest()
            return true
        case .grains:
            if life.bag.grain >= Satchel.limit { return no("O saco já está cheio.") }
            life.bag.grain = min(Satchel.limit, life.bag.grain + 2)
            life.say("Grãos para levar ao moinho ou à banca de peixes.")
        case .potter:
            if destination != nil { return no("Entregue o jarro na banca indicada no mapa.") }
            if needsHands() { return no("O jarro ocupa as duas mãos. Volte quando a missão terminar.") }
            func away(_ p: Station) -> Double { pow(s.x - p.x, 2) + pow(s.z - p.z, 2) }
            let choices = stations.filter { $0.merchant != nil && $0.kind != .potter && away($0) > 16 }.enumerated()
                .sorted { (away($0.element), $0.offset) < (away($1.element), $1.offset) }.map(\.element)
            if choices.isEmpty { return no("Todas as encomendas foram entregues.") }
            let goal = choices[(life.trade.delivered + day - 1) % min(3, choices.count)]
            life.trade.destination = goal.id
            life.say("Leve o jarro até \(goal.name.lowercased()). O mapa indica o destino.", 5)
        case .bakery:
            if (sold[s.id] ?? -10) + 1.5 > time { return false }
            if life.bag.bread > 0 {
                life.bag.bread -= 1
                life.trade.coins += 1
                life.say("Pão vendido por uma moeda.")
            } else if life.trade.coins > 0 {
                life.trade.coins -= 1
                life.bag.bread += 1
                life.say("Pão comprado. Leve-o à esteira para a refeição.")
            } else { return no("Traga pão do forno ou faça uma entrega para ganhar moedas.") }
            sold[s.id] = time
        case .fruit:
            if life.trade.coins == 0 { return no("Uma moeda pelos figos. Ganhe moedas com uma entrega.") }
            life.trade.coins -= 1
            life.trade.figs += 1
            life.say("Figos guardados. Você pode oferecê-los a um morador.")
        case .fish:
            if life.bag.grain < 2 { return no("Traga dois punhados de grãos para a troca.") }
            life.bag.grain -= 2
            life.trade.coins += 1
            life.say("Troca concluída. Você recebeu uma moeda.")
        }
        life.persist()
        return true
    }
}

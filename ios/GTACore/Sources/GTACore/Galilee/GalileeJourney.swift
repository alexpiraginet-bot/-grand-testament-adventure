// The trade round through the six towns: port of src/galilee-journey.ts. Six stages a round, each with one parcel to fetch and
// to deliver. The texts are a story of the game; no verse, encounter or progress of the episodes is read or changed here.
import Foundation

public struct JourneyView: Equatable {
    public enum Stage: String, Sendable { case collect, exchange, pickup, deliver }
    public let isActive, isStarted: Bool
    /// Stages done since the beginning, stage of this round from 1, stages a round, round from 1.
    public let completed, leg, total, cycle: Int
    public let title, story, objective, detail, from, to, goods: String
    public let reward, station: Int
    public let pin: MapPin
    public let stage: Stage
}

/// What the button offers at the counter of the current stage. `id` changes with every step, so an old press does nothing.
public struct JourneyOffer: Equatable, Sendable {
    public let id: String
    public let target: ActionTarget
}

public final class GalileeJourney {
    enum Goods: String { case bread, water, figs, grain }
    private struct Supply { let goods: Goods, name: String, origin, recipient: Service, price: Int, received: String }
    private static let supplies = [
        Supply(goods: .bread, name: "pão", origin: .bakery, recipient: .grains, price: 1, received: "Pão entregue"),
        Supply(goods: .water, name: "água", origin: .well, recipient: .potter, price: 0, received: "Água entregue"),
        Supply(goods: .figs, name: "figos", origin: .fruit, recipient: .fish, price: 1, received: "Figos entregues"),
        Supply(goods: .grain, name: "grãos", origin: .grains, recipient: .bakery, price: 0, received: "Grãos entregues"),
    ]
    private static let first: [(town: String, supply: Int, title: String, story: String)] = [
        ("chorazin", 0, "A primeira fornada", "Quem debulha o trigo em Corazim vai trabalhar até tarde. Na Rua do lago, o pão acaba de sair do forno."),
        ("bethsaida", 1, "Água para o barro", "Na oficina de Betsaida, a argila secou ao sol. A água do poço de Corazim vai amolecer o barro para a próxima leva de jarros."),
        ("gennesaret", 2, "A volta dos barcos", "Na margem de Genesaré, uma tripulação vai dividir os figos de Betsaida depois de puxar as redes."),
        ("magdala", 3, "O trigo do vale", "Em Magdala, já há lenha junto ao forno. Só falta chegar o trigo de Genesaré para começar a moagem."),
        ("tiberias", 0, "Do forno ao lago", "A feira de Tibérias espera o pão de Magdala. Siga pela margem ou embarque no porto para levar a fornada."),
        ("capernaum", 2, "De volta à mesa", "Na mesa de Cafarnaum onde a viagem começou, a próxima fornada vai levar figos de Tibérias."),
    ]
    private static let later: [Goods: [(title: String, story: String)]] = [
        .bread: [
            ("Pausa na debulha", "O trabalho em {to} vai até tarde. Quem debulha o trigo espera o pão de {from} para a pausa."),
            ("À sombra da banca", "Os carregadores de {to} já empilharam os sacos de grãos. Vão dividir à sombra o pão de {from}."),
            ("A mesa comprida", "A feira de {to} termina com uma ceia. A banca de grãos ficou de levar o pão de {from}."),
        ],
        .water: [
            ("A alça da ânfora", "Em {to}, a alça de uma ânfora rachou antes da queima. A oficina pediu água de {from} para amassar mais argila."),
            ("A marca no barro", "A oficina de {to} vai marcar os jarros da feira. Falta água do poço de {from} para umedecer o barro."),
            ("Jarros novos", "Os jarros de {to} estão quase prontos. Uma porção de água de {from} basta para alisar as bordas."),
        ],
        .figs: [
            ("Depois da salga", "Quem salga o pescado em {to} espera uma encomenda doce. Há figos frescos na feira de {from}."),
            ("O cesto emprestado", "A banca de pescados de {to} emprestou um cesto à feira de {from}. Ele volta cheio de figos."),
            ("Para a estrada", "Os viajantes vão buscar peixe em {to}. Pediram também figos de {from} para comer na volta."),
        ],
        .grain: [
            ("Peneira nova", "Na mesa do pão de {to}, vão experimentar uma peneira nova com o trigo de {from}."),
            ("O forno da rua", "Em {to}, várias casas dividem um forno. A banca do pão recebe os grãos de {from} para a próxima fornada."),
            ("A pedra do moinho", "Em {to}, a pedra do moinho foi trocada. A primeira farinha vai sair do trigo de {from}."),
        ],
    ]

    private struct Town { let name: String; let stalls: [Service: Station] }
    private struct Order { let title, story: String; let from, to: Town; let item: Supply; let recipient: Station; let reward: Int }
    private struct Progress: Equatable, Encodable {
        var v = 1, active = false, completed = 0, packed = false
        var advanced: Progress { Progress(active: active, completed: completed + (packed ? 1 : 0), packed: !packed) }
    }
    private struct Change: Encodable { let field: String, before, after: Int }
    private struct Record: Encodable { let v = 1, active: Bool, completed: Int, packed: Bool, pending: Change? }
    /// Nil stands for the coins.
    private typealias Field = Goods?
    private static let cap = 9_999_999

    private let towns: [Town]?
    private let life: Household
    private let market: MarketPlay
    private var progress: Progress?
    private var store: KeyValueStore?
    private var key = "", isInvalid = false
    private var current: Order?
    /// The route is kept on this phone.
    public private(set) var isKept = false

    /// `market` has the stalls of all the towns. Without a usable counter in each of them there is no journey.
    public init(_ market: MarketPlay) {
        (life, self.market) = (market.life, market)
        towns = Self.towns(market)
    }

    private static func isAccessible(_ life: Household, _ t: ActionTarget, _ sight: Vec2, _ p: Vec2) -> Bool {
        let physics = life.physics, height = physics.heightAt(p.x, p.z)
        return height.isFinite && height >= 0 && !physics.blocked(p.x, p.z) && distance(p, t.anchor) <= ActionTarget.reach(t.kind)
            && abs(height - t.height) <= ActionTarget.rise && physics.clearLine(p, sight)
    }

    private static func counter(_ market: MarketPlay, _ s: Station, _ p: Vec2) -> ActionTarget? { market.targets(p).first { $0.action == .station(s.id) } }

    private static func towns(_ market: MarketPlay) -> [Town]? {
        var found: [Town] = []
        for order in first {
            let site = GalileeSite.all.first { $0.id == order.town }, name = site?.name ?? "Cafarnaum", square = site?.square ?? marketSquare
            // The fishmonger in the street of Tibérias can be left on both sides; the one in its square is a trap for the guide.
            let nearby = market.stations.filter { s in
                distance(s.approach, square) < 80 && (site == nil || s.district == (order.town == "tiberias" && s.kind == .fish ? name : "Praça de " + name))
            }.map { ($0, distance($0.approach, square)) }.sorted { ($0.1, $0.0.id) < ($1.1, $1.0.id) }.map(\.0)
            var stalls: [Service: Station] = [:]
            for kind in [Service.bakery, .well, .grains, .fruit, .fish, .potter] {
                guard let match = nearby.first(where: { s in
                    s.kind == kind && counter(market, s, s.approach).map { isAccessible(market.life, $0, $0.anchor, s.approach) } == true
                }) else { return nil }
                stalls[kind] = match
            }
            found.append(Town(name: name, stalls: stalls))
        }
        return found
    }

    /// Every order of the five other towns comes once in 120 rounds. The last stop is always home, where the next round begins.
    private static func order(_ towns: [Town], _ completed: Int) -> Order {
        let n = first.count, leg = completed % n, round = completed / n, home = towns[n - 1]
        var rest = Array(towns.dropLast()), path = [home], rank = round % 120 * 31 % 120
        while !rest.isEmpty {
            let k = rank % rest.count
            rank /= rest.count
            path.append(rest.remove(at: k))
        }
        path.append(home)
        let from = path[leg], to = path[leg + 1], item = supplies[(first[leg].supply + round) % supplies.count]
        let recipient = to.stalls[round == 0 && leg == n - 1 ? .bakery : item.recipient]!
        // Paid by the straight line, so that neither the boat nor a detour costs anything.
        let reward = 2 + item.price + Int(distance(from.stalls[item.origin]!.approach, recipient.approach) / 5000)
        if round == 0 { return Order(title: first[leg].title, story: first[leg].story, from: from, to: to, item: item, recipient: recipient, reward: reward) }
        let options = later[item.goods]!, text = options[(leg + round / supplies.count) % options.count]
        let story = text.story.replacingOccurrences(of: "{from}", with: from.name).replacingOccurrences(of: "{to}", with: to.name)
        return Order(title: text.title, story: story, from: from, to: to, item: item, recipient: recipient, reward: reward)
    }

    private func amount(_ field: Field) -> Int {
        switch field {
        case nil: return life.trade.coins
        case .figs: return life.trade.figs
        case .bread: return life.bag.bread
        case .water: return life.bag.water
        case .grain: return life.bag.grain
        }
    }
    private func assign(_ field: Field, _ value: Int) {
        switch field {
        case nil: life.trade.coins = value
        case .figs: life.trade.figs = value
        case .bread: life.bag.bread = value
        case .water: life.bag.water = value
        case .grain: life.bag.grain = value
        }
    }

    private static func balance(_ order: Order, _ packed: Bool, _ field: Field, _ before: Int) -> Int? {
        if packed { return field == nil ? min(cap, before + order.reward) : nil }
        if field == nil { return order.item.price > 0 ? before - order.item.price : nil }
        if field != order.item.goods { return nil }
        if before > 0 { return before - 1 }
        // He fills the canteen or takes two handfuls: one portion travels in the parcel and the rest goes into the bag.
        return field == .water ? Satchel.limit - 1 : field == .grain ? 1 : nil
    }

    /// After `Household.bind` with the same save.
    public func bind(_ save: String, _ store: KeyValueStore?) {
        (progress, current, isInvalid) = (nil, nil, false)
        key = "gta.journey.r17." + save
        self.store = life.isKept && towns != nil ? store : nil
        isKept = self.store != nil
        guard let store = self.store, let towns else { return }
        do {
            guard let raw = try store.getItem(key) else { return }
            guard let (state, recovered) = restore(raw, towns) else { (isInvalid, isKept) = (true, false); return }
            progress = state
            if recovered { write(state) }
        } catch { (isInvalid, isKept) = (true, false) }
    }

    /// The village and the journey are two records. Before a parcel or a payment changes hands the journey notes the one
    /// balance that will change; if the app ends between both writes, the balance tells which side was kept.
    private func restore(_ raw: String, _ towns: [Town]) -> (Progress, Bool)? {
        guard raw.utf16.count <= 512, let value = try? JSONDecoder().decode(JSONValue.self, from: Data(raw.utf8)).object, value["v"]?.number == 1,
              let completed = value["completed"]?.integer(), completed < 9_007_199_254_740_991,
              case .bool(let active)? = value["active"], case .bool(let packed)? = value["packed"] else { return nil }
        let state = Progress(active: active, completed: completed, packed: packed)
        guard let pending = value["pending"] else { return (state, false) }
        guard active, let change = pending.object, let name = change["field"]?.string, let before = change["before"]?.integer(), let after = change["after"]?.integer() else { return nil }
        let field = Goods(rawValue: name)
        guard field != nil || name == "coins", before != after, max(before, after) <= (field == nil || field == .figs ? Self.cap : Satchel.limit),
              Self.balance(Self.order(towns, completed), packed, field, before) == after else { return nil }
        let now = amount(field)
        return now == before ? (state, true) : now == after ? (state.advanced, true) : nil
    }

    @discardableResult
    private func write(_ p: Progress, pending: Change? = nil) -> Bool {
        guard let store else { return true }
        do {
            let data = try JSONEncoder().encode(Record(active: p.active, completed: p.completed, packed: p.packed, pending: pending))
            try store.setItem(key, String(decoding: data, as: UTF8.self))
            isKept = true
            return true
        } catch {
            isKept = false
            life.say("Não foi possível salvar a rota. Verifique o espaço do aparelho.")
            return false
        }
    }

    private var order: Order? {
        guard let towns, !isInvalid else { return nil }
        if current == nil { current = Self.order(towns, progress?.completed ?? 0) }
        return current
    }

    private struct Step { let stage: JourneyView.Stage; let station: Station; let label, objective, detail: String }
    private func step(_ order: Order, _ packed: Bool) -> Step {
        let (item, from, to) = (order.item, order.from, order.to)
        if packed {
            return Step(stage: .deliver, station: order.recipient, label: "Entregar " + item.name, objective: "Leve \(item.name) a \(to.name)",
                        detail: "\(order.recipient.name) em \(to.name). A encomenda viaja separada das suas provisões.")
        }
        let have = amount(item.goods) > 0
        if item.price > 0 && !have && life.trade.coins == 0 {
            if life.bag.grain < 2 {
                return Step(stage: .collect, station: from.stalls[.grains]!, label: "Grãos para a troca", objective: "Pegue grãos em " + from.name,
                            detail: "Na banca de grãos, pegue dois punhados para trocar por uma moeda.")
            }
            return Step(stage: .exchange, station: from.stalls[.fish]!, label: "Trocar grãos por moeda", objective: "Troque grãos em " + from.name,
                        detail: "Na mesa de pescados, troque dois punhados de grãos por uma moeda para a compra.")
        }
        let station = from.stalls[item.origin]!, place = "\(station.name) em \(from.name). "
        if have {
            return Step(stage: .pickup, station: station, label: "Separar " + item.name, objective: "Separe \(item.name) em \(from.name)",
                        detail: place + "Use uma porção da sua bolsa para a encomenda.")
        }
        if item.price > 0 {
            return Step(stage: .pickup, station: station, label: "Levar \(item.name) · \(item.price) moeda", objective: "Compre \(item.name) em \(from.name)",
                        detail: place + "Compre para a viagem ou leve da sua bolsa.")
        }
        return Step(stage: .pickup, station: station, label: "Levar " + item.name, objective: (item.goods == .water ? "Tire água" : "Pegue grãos") + " em " + from.name,
                    detail: place + "Separe uma porção para a viagem e guarde o restante na bolsa.")
    }

    public var view: JourneyView? {
        guard let order else { return nil }
        let p = progress ?? Progress(), s = step(order, p.packed), n = Self.first.count
        return JourneyView(isActive: p.active, isStarted: progress != nil, completed: p.completed, leg: p.completed % n + 1, total: n, cycle: p.completed / n + 1,
                           title: order.title, story: order.story, objective: s.objective, detail: s.detail, from: order.from.name, to: order.to.name,
                           goods: order.item.name, reward: min(order.reward, Self.cap - life.trade.coins), station: s.station.id,
                           pin: MapPin(at: s.station.approach, label: "\(s.station.name) · \((p.packed ? order.to : order.from).name)"), stage: s.stage)
    }

    /// The place to mark on the map, or nil when the route could not be kept.
    @discardableResult
    public func start() -> MapPin? {
        guard order != nil else { return nil }
        if progress?.active != true {
            var next = progress ?? Progress()
            next.active = true
            guard write(next) else { return nil }
            progress = next
        }
        return view?.pin
    }

    @discardableResult
    public func pause() -> Bool {
        guard order != nil, var next = progress, next.active else { return false }
        next.active = false
        guard write(next) else { return false }
        progress = next
        return true
    }

    /// Beside the ordinary action of the same counter.
    public func offer(_ p: Vec2) -> JourneyOffer? {
        guard let progress, progress.active, let order, p.isFinite else { return nil }
        let s = step(order, progress.packed)
        guard distance(p, s.station.at) <= 3.1, let t = Self.counter(market, s.station, p) else { return nil }
        let stock = s.stage == .pickup && amount(order.item.goods) > 0 ? ":stock" : ""
        return JourneyOffer(id: "journey:\(s.station.id):\(progress.completed):\(s.stage.rawValue)\(stock)",
                            target: ActionTarget(action: t.action, kind: t.kind, label: s.label, anchor: t.anchor, height: t.height, sight: t.sight))
    }

    private func transfer(_ order: Order, _ field: Field) -> Bool {
        guard let state = progress else { return false }
        let next = state.advanced, before = amount(field)
        guard let after = Self.balance(order, state.packed, field, before), after >= 0 else { return false }
        if before != after && !write(state, pending: Change(field: field?.rawValue ?? "coins", before: before, after: after)) { return false }
        assign(field, after)
        life.persist()
        if store != nil && !life.isKept {
            assign(field, before)
            write(state)
            life.say("A bolsa não pôde ser salva. Tente a entrega outra vez.")
            return false
        }
        if !write(next) && before == after { return false }
        (progress, current) = (next, nil)
        return true
    }

    @discardableResult
    public func use(_ id: String, at p: Vec2) -> Bool {
        guard let offer = offer(p), offer.id == id, let order, let view, Self.isAccessible(life, offer.target, offer.target.sight ?? offer.target.anchor, p) else { return false }
        func next() -> String { self.view?.objective ?? "" }
        switch view.stage {
        case .collect, .exchange:
            // The two ordinary trades always bring the missing fare. They are not left to the market, which would hand over a jar that is due here.
            let grain = life.bag.grain, coins = life.trade.coins
            if view.stage == .collect { life.bag.grain += 2 } else { (life.bag.grain, life.trade.coins) = (grain - 2, coins + 1) }
            life.persist()
            if store != nil && !life.isKept {
                (life.bag.grain, life.trade.coins) = (grain, coins)
                life.say("Não foi possível salvar a troca. Tente outra vez.")
                return false
            }
            life.say(next() + ".")
        case .pickup:
            guard transfer(order, amount(order.item.goods) == 0 && order.item.price > 0 ? nil : order.item.goods) else { return false }
            life.say(next() + ". A encomenda está guardada.")
        case .deliver:
            guard transfer(order, nil) else { return false }
            let paid = view.reward > 0 ? " · +\(view.reward)" + (view.reward == 1 ? " moeda" : " moedas") : ""
            life.say("\(order.item.received) em \(view.to)\(paid).\(view.leg == view.total ? " Volta concluída!" : "") \(next()).", 5.6)
        }
        return true
    }
}

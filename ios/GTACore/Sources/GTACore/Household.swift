// Grain, water, flour, bread, lamps, rest and doors of the village: port of src/household.ts. Its record belongs to this
// phone and this save, apart from the progress in the episodes.
import Foundation

public enum SunPeriod: String, CaseIterable, Codable, Sendable {
    case morning, sunset, night
    public var label: String { ["Manhã", "Entardecer", "Noite"][Self.allCases.firstIndex(of: self)!] }
    var next: SunPeriod { Self.allCases[(Self.allCases.firstIndex(of: self)! + 1) % 3] }
}

public struct Satchel: Equatable, Codable, Sendable {
    public static let limit = 6
    public internal(set) var grain = 2, water = 1, flour = 0, bread = 0
    var isValid: Bool { [grain, water, flour, bread].allSatisfy { (0...Self.limit).contains($0) } }
}

public struct Trade: Equatable, Codable, Sendable {
    public internal(set) var coins = 1, delivered = 0, destination = -1, figs = 0
    var isValid: Bool { [coins, delivered, figs].allSatisfy { (0..<10_000_000).contains($0) } && (-1..<10_000_000).contains(destination) }
}

/// The mill or the oven of one house at work.
public struct HouseholdJob: Equatable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case mill, oven
        public var seconds: Double { self == .mill ? 1.9 : 3.8 }
        var fixture: Fixture.Kind { self == .mill ? .mill : .oven }
    }
    public let house: Int
    public let kind: Kind
    public internal(set) var remaining: Double
}

public final class Household {
    private struct Record: Codable {
        var v = 1
        var trade: Trade?
        var open, lamps: [Int]
        var bag: Satchel
        var period: SunPeriod
        var job: HouseholdJob?

        enum Key: String, CodingKey { case v, trade, open, lamps, bag, period, job }
        /// The web reader wants `job` present, as null when there is none.
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Key.self)
            try c.encode(v, forKey: .v)
            try c.encode(trade, forKey: .trade)
            try c.encode(open, forKey: .open)
            try c.encode(lamps, forKey: .lamps)
            try c.encode(bag, forKey: .bag)
            try c.encode(period, forKey: .period)
            try c.encode(job, forKey: .job)
        }
    }

    public let physics: VillagePhysics
    public internal(set) var trade = Trade()
    public private(set) var period = SunPeriod.morning
    public internal(set) var bag = Satchel()
    public private(set) var lamps: Set<Int> = []
    public private(set) var job: HouseholdJob?
    /// How high the flame of the lamp beside him stands: lower when the oil runs out and when he goes to sleep.
    var flame = 1.0
    public private(set) var notice = ""
    private(set) var noticeLeft = 0.0
    /// The work that ended in this frame.
    private(set) var finished: HouseholdJob.Kind?
    /// False when this village cannot be kept: no storage, or a record this version does not understand.
    public private(set) var isKept = false
    private var store: KeyValueStore?
    private var key = ""
    /// With the houses of the towns around the lake, which the village alone would refuse.
    private let isRegional: Bool
    private var knownOpen: [Int] = []

    public init(_ physics: VillagePhysics, isRegional: Bool = false) {
        self.physics = physics
        self.isRegional = isRegional
        reset()
    }

    private func reset() {
        (bag, trade, job, period) = (Satchel(), Trade(), nil, .morning)
        (notice, noticeLeft) = ("", 0)
        lamps = Set(physics.homes.map(\.id).filter { $0 % 3 == 1 })
        physics.restore()
    }

    public func bind(_ save: String, _ store: KeyValueStore?) {
        reset()
        self.store = store
        let village = "gta.village.r16." + save
        key = isRegional ? "gta.village.r17." + save : village
        isKept = store != nil
        do {
            // What he had in the village goes with him once.
            if let raw = try store?.getItem(key) ?? (isRegional ? store?.getItem(village) : nil) {
                if let r = read(raw) {
                    physics.restore(open: r.open)
                    (trade, bag, period, job, lamps) = (r.trade ?? Trade(), r.bag, r.period, r.job, Set(r.lamps))
                } else { isKept = false }
            }
        } catch { isKept = false }
        knownOpen = physics.openDoors
    }

    /// Partial records and those of a newer version are left alone.
    private func read(_ raw: String) -> Record? {
        guard raw.utf16.count <= 24000, let r = try? JSONDecoder().decode(Record.self, from: Data(raw.utf8)), r.v == 1,
              r.bag.isValid, r.trade?.isValid ?? true, max(r.open.count, r.lamps.count) <= physics.doors.count,
              (r.open + r.lamps).allSatisfy({ physics.doors[$0] != nil }) else { return nil }
        if let j = r.job {
            guard let home = physics.doors[j.house]?.home, home.fixtures.contains(where: { $0.kind == j.kind.fixture }),
                  j.remaining > 0, j.remaining <= j.kind.seconds else { return nil }
        }
        return r
    }

    public var text: String {
        let record = Record(trade: trade, open: physics.openDoors, lamps: lamps.sorted(), bag: bag, period: period, job: job)
        return (try? JSONEncoder().encode(record)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    public func persist() {
        guard isKept, let store else { return }
        do { try store.setItem(key, text) } catch { isKept = false }
    }

    public func say(_ text: String, _ seconds: Double = 3.8) { (notice, noticeLeft) = (text, seconds) }

    /// Another time of day with every lamp lit, for photographs of the world alone.
    public func show(_ now: SunPeriod) {
        period = now
        lamps = now == .morning ? [] : Set(physics.doors.values.filter { $0.home.fixtures.contains { $0.kind == .lamp } }.map(\.home.id))
    }

    /// The hour of the village has gone on by itself.
    func follow(_ now: SunPeriod) { period = now }

    /// Somebody of a scene lights or puts out the lamp of a house.
    func light(_ house: Int, _ isLit: Bool) { if isLit { lamps.insert(house) } else { lamps.remove(house) } }

    func rest() {
        period = period.next
        say(period.label + (isRegional ? " na Galileia" : " em Cafarnaum"))
        persist()
    }

    func tick(_ dt: Double, _ p: Vec2) {
        finished = nil
        guard dt > 0 else { return }
        noticeLeft = max(0, noticeLeft - dt)
        if noticeLeft == 0 { notice = "" }
        if physics.isMoving {
            physics.step(dt, player: p)
            if !physics.isMoving, physics.openDoors != knownOpen {
                knownOpen = physics.openDoors
                persist()
            }
        }
        guard var j = job else { return }
        j.remaining -= dt
        job = j
        if j.remaining > 0 { return }
        if j.kind == .oven {
            bag.bread = min(Satchel.limit, bag.bread + 1)
            say("Pão pronto. Leve-o até uma esteira para a refeição.")
        } else {
            bag.flour = min(Satchel.limit, bag.flour + 1)
            say("Farinha pronta. Com água e um forno, já dá para assar pão.")
        }
        job = nil
        finished = j.kind
        persist()
    }

    private func label(_ kind: Fixture.Kind, _ house: Int) -> String {
        switch kind {
        case .grain: return "Pegar grãos"
        case .water: return "Encher cantil"
        case .mill: return "Moer grãos"
        case .oven: return "Assar pão"
        case .lamp: return lamps.contains(house) ? "Apagar luz" : "Acender luz"
        case .mat: return physics.doors[house]?.home.isHis == true ? "Partir o pão" : period == .night ? "Amanhecer" : "Descansar"
        }
    }

    /// A house whose jar was broken has no water until another stands there.
    var hasWater: (Int) -> Bool = { _ in true }

    func targets(_ p: Vec2) -> [ActionTarget] {
        physics.homesNear(p).flatMap { h -> [ActionTarget] in
            let b = h.plan, local = localPoint(b, p.x, p.z)
            guard let door = physics.doors[h.id] else { return [] }
            var list: [ActionTarget] = []
            if !door.moving, abs(local.z - b.d / 2) < 2.2, abs(local.x - h.gate.x) < 2 {
                let depth = h.gate.z - 0.15
                // Between an open leaf and the side wall the leaf hides the doorway: reach its inner rail instead.
                let behind = door.open && local.z < depth && localPoint(door.leaf, p.x, p.z).z < 0
                let anchor = behind ? buildingPoint(door.leaf, door.leaf.hx * 0.66, -0.15)
                    : buildingPoint(b, h.gate.x + 0.07, depth + (local.z >= depth ? 0.092 : -0.092))
                list.append(ActionTarget(action: door.open ? .closeDoor(h.id) : .openDoor(h.id), kind: .act, label: door.open ? "Fechar porta" : "Abrir porta",
                                         anchor: anchor, height: min(b.y, physics.heightAt(p.x, p.z) + 0.41)))
            }
            if abs(local.x) > b.w / 2 || abs(local.z) > b.d / 2 { return list }
            for f in h.fixtures where f.kind != .water || hasWater(h.id) {
                var anchor = buildingPoint(b, f.x, f.z)
                let d = distance(anchor, p)
                if d > 1.5 + f.radius { continue }
                if f.radius > 0 && d > 0 {
                    anchor.x += (p.x - anchor.x) * f.radius / d
                    anchor.z += (p.z - anchor.z) * f.radius / d
                }
                list.append(ActionTarget(action: .fixture(f.kind, h.id), kind: .act, label: label(f.kind, h.id), anchor: anchor, height: b.y))
            }
            return list
        }
    }

    @discardableResult
    func toggleDoor(_ house: Int, _ p: Vec2) -> Bool {
        let answer = physics.toggle(house, from: p)
        if answer == .standClear { say("Dê um passo para o lado e deixe a porta girar.") }
        return answer == .swing
    }

    @discardableResult
    func use(_ kind: Fixture.Kind, _ house: Int) -> Bool {
        guard physics.doors[house]?.home.fixtures.contains(where: { $0.kind == kind }) == true else { return false }
        func no(_ why: String) -> Bool { say(why); return false }
        let limit = Satchel.limit
        switch kind {
        case .grain:
            if bag.grain >= limit { return no("O saco de grãos está cheio.") }
            bag.grain = min(limit, bag.grain + 3)
            say("Grãos guardados. Use o moinho ou alimente as galinhas.")
        case .water:
            if !hasWater(house) { return false }
            if bag.water >= limit { return no("O cantil está cheio.") }
            bag.water = limit
            say("Cantil cheio. Você pode dar água ao jumento.")
        case .mill, .oven:
            if job != nil { return no("Espere o preparo terminar.") }
            if kind == .mill {
                if bag.grain == 0 { return no("Recolha grãos em um cesto.") }
                if bag.flour >= limit { return no("O saco de farinha está cheio.") }
                bag.grain -= 1
            } else {
                if bag.flour == 0 || bag.water == 0 { return no("Para assar pão, use farinha do moinho e água do jarro.") }
                if bag.bread >= limit { return no("Leve o pão até uma esteira para a refeição.") }
                bag.flour -= 1
                bag.water -= 1
            }
            say("", 0)
            let work: HouseholdJob.Kind = kind == .mill ? .mill : .oven
            job = HouseholdJob(house: house, kind: work, remaining: work.seconds)
        case .lamp:
            let lit = lamps.remove(house) == nil
            if lit { lamps.insert(house) }
            say(lit ? "Lamparina acesa." : "Lamparina apagada.", 2)
        case .mat where physics.doors[house]?.home.isHis == true:
            // His own table is for the meal; he rests on the bed.
            if bag.bread == 0 { return no("A mesa está sem pão. Asse um no forno do pátio ou traga da banca do padeiro.") }
            bag.bread -= 1
            say("Você partiu o pão à mesa.")
        case .mat:
            period = period.next
            let meal = bag.bread > 0
            if meal { bag.bread -= 1 }
            say((meal ? "Refeição e descanso. " : "Depois do descanso. ") + period.label + ".")
        }
        persist()
        return true
    }
}

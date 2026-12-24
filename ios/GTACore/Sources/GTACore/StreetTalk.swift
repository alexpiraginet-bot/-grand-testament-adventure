// What people of the street say: port of the captions of src/local-talk.ts and of `converse` in src/market-play.ts.
// These are lines written for the game, never quotations, and the interface labels them that way.
import Foundation

public struct SpokenLine: Equatable, Sendable {
    public let speaker, text: String
}

public final class StreetTalk {
    private static func service(_ kind: Service) -> String {
        switch kind {
        case .grains: return "Leve os grãos ao moinho. Guarde um pouco para as galinhas."
        case .potter: return "Leve um jarro meu para outra banca e receba duas moedas."
        case .fruit: return "Com uma moeda você compra figos para a viagem."
        case .fish: return "Posso trocar dois punhados de grãos por uma moeda."
        case .bakery: return "Compro o pão do seu forno. Se precisar de um, eu vendo também."
        case .well: return "O poço tem água fresca."
        case .seat: return "Descanse à sombra."
        }
    }
    private static let gossip = [
        "O forno fica no pátio. Use farinha e água para fazer o pão.",
        "As galinhas se aproximam quando você traz grãos.",
        "Entre nas casas e procure os cestos. O moinho fica perto.",
        "Na olaria sempre há um jarro para levar a outra banca.",
        "Na rua do lago, os burros aceitam água do cantil.",
        "Ao cair da noite, procure uma lamparina nos quartos.",
        "Se seguir a trilha, você chega à margem do lago.",
        "Para ver a vila ao pôr do sol, descanse sobre uma esteira.",
    ]
    static func words(_ r: Resident) -> String { r.station.map { service($0.kind) } ?? gossip[(r.occupation + r.id) % gossip.count] }

    private var queue: [(line: SpokenLine, from: Double, until: Double)] = []
    private var met: [Int: Double] = [:]
    private var now = 0.0

    public var current: SpokenLine? { queue.first { now >= $0.from && now < $0.until }?.line }

    /// A line to be heard. Nobody in `who` is the hero.
    public struct Utterance: Equatable, Sendable {
        public let key: String
        public let who: Int?
        public let priority: Int
    }
    /// What starts to be said in this frame.
    public private(set) var spoken: [Utterance] = []
    private var fresh: [Utterance] = []
    private var answer: (at: Double, line: Utterance)?
    private static let keys = Dictionary(SoundTables.script.map { ($0.value, $0.key) }, uniquingKeysWith: { a, _ in a })

    /// How he turns to somebody after a brush, a question or a favour. `HeroBody` shows it.
    public private(set) var courtesy: Courtesy?
    private var partner: Resident?
    private static let courtesyTime = 2.05

    private func react(_ kind: Courtesy.Kind, to r: Resident, _ hero: Walker, strength: Double = 1) {
        partner = r
        courtesy = Courtesy(kind: kind, t: 0, turn: turnBetween(hero.heading, heading(from: hero.pos, to: r.pos)), strength: strength)
    }

    /// `isBlocked` when he is busy with something else: then he does not turn to anybody.
    private func turn(_ hero: Walker, _ dt: Double, isBlocked: Bool) {
        guard var c = courtesy, let r = partner else { return }
        c.t += dt
        if isBlocked || c.t >= Self.courtesyTime { (courtesy, partner) = (nil, nil); return }
        // Somebody who crosses behind him must not whip his head from one shoulder to the other.
        let now = turnBetween(hero.heading, heading(from: hero.pos, to: r.pos))
        if abs(now) < 2.22 || now * c.turn > 0 { c.turn += (now - c.turn) * (1 - exp(-9 * dt)) }
        courtesy = c
    }

    private func voice(_ key: String, _ r: Resident?, _ priority: Int = 2) -> Utterance {
        let role = r.map { Wardrobe.all[$0.model].female ? "woman" : "man" } ?? "hero"
        return Utterance(key: "\(role).\(key)", who: r?.id, priority: priority)
    }

    func tick(_ dt: Double, _ hero: Walker, isBlocked: Bool) {
        now += dt
        turn(hero, dt, isBlocked: isBlocked)
        queue.removeAll { now >= $0.until }
        spoken = fresh
        fresh.removeAll(keepingCapacity: true)
        if let a = answer, now >= a.at { spoken.append(a.line); answer = nil }
    }

    func greet(_ r: Resident, label: String) {
        let old = met[r.id], familiar = old.map { now - $0 > 8 } ?? false
        met[r.id] = now
        queue = [(SpokenLine(speaker: label, text: (old == nil ? "A paz esteja com você. " : familiar ? "Que bom ver você de novo! " : "") + Self.words(r)), now, now + 5.2)]
        answer = nil
        if old == nil || familiar { fresh.append(voice(familiar ? "recognise" : "greet", r)) }
    }

    /// Instead of his usual words he has something to tell.
    func tell(_ line: SpokenLine, _ r: Resident, _ seconds: Double) {
        let isNew = met[r.id] == nil
        met[r.id] = now
        queue = [(line, now, now + seconds)]
        answer = nil
        fresh.append(voice(isNew ? "greet" : "recognise", r))
    }

    /// The answer to a gift.
    func thank(_ line: SpokenLine, _ r: Resident, _ seconds: Double) {
        met[r.id] = now
        queue = [(line, now, now + seconds)]
        answer = nil
        fresh.append(voice("figs", r))
    }

    /// The hero speaks at the contact and the person answers a little later.
    func exchange(_ b: StreetBump, with r: Resident, _ hero: Walker) {
        if current == nil { react(b.strength > 0 ? .sorry : .excuse, to: r, hero, strength: b.strength > 0 ? 0.78 + 0.22 * b.strength : 1) }
        met[b.id] = now
        queue = [(SpokenLine(speaker: "Você", text: b.line), now, now + brushReply),
                 (SpokenLine(speaker: b.speaker, text: b.reply), now + brushReply, now + brushEnd)]
        if let key = Self.keys[b.line] { fresh.append(voice(key, nil, 1)) }
        answer = Self.keys[b.reply].map { (now + brushReply, voice($0, r, 1)) }
    }

    /// On the way to the well. False when there is something else to be heard now.
    func say(_ words: WellVisit.Words, _ r: Resident, _ hero: Walker) -> Bool {
        func line(_ key: String, _ who: Resident?) -> SpokenLine { SpokenLine(speaker: who.map(StreetCrowd.label) ?? "Você", text: SoundTables.script[key] ?? "") }
        func pair(_ first: String, _ second: String, _ kind: Courtesy.Kind, after: Double) {
            met[r.id] = now
            react(kind, to: r, hero)
            queue = [(line(first, nil), now, now + after), (line(second, r), now + after, now + after + 1.75)]
            fresh.append(voice(first, nil))
            answer = (now + after, voice(second, r))
        }
        switch words {
        case .ask: pair("well", "come", .ask, after: 1.13)
        case .thank: pair("thank", "goodbye", .thanks, after: 1.12)
        case .space, .wait, .here, .sorry:
            let isShort = words == .space || words == .wait
            if isShort && !queue.isEmpty { return false }
            queue = [(line(words.rawValue, r), now, now + (isShort ? 1.63 : 2.36))]
            answer = nil
            fresh.append(voice(words.rawValue, r))
        }
        return true
    }

    func clear() { queue = []; fresh = []; answer = nil; courtesy = nil; partner = nil }
}

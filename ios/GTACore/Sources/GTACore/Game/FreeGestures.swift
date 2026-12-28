// What he can do with his own body wherever he stands: pray, bless and sit down on the ground, and with those of the street teach, share
// his bread and walk (StreetGestures.swift). Nothing of it heals or gives what he does not have. The street sees it: people fall silent, turn to
// him, come to him, and remember it.
import Foundation

public enum FreeGesture: String, CaseIterable, Sendable {
    case pray = "orar", bless = "abencoar", sit = "sentar", teach = "ensinar", breakBread = "repartir", call = "chamar"

    /// Those that he can make, in the order of the fan.
    public static let known = allCases
    /// Those that the player finds. When he sits on the ground his robe has holes over the shins that are not drawn, so this one waits until the robe is closed there.
    public static let offered = known.filter { $0 != .sit }

    public var label: String {
        switch self {
        case .pray: return "Orar"
        case .bless: return "Abençoar"
        case .sit: return "Sentar-se"
        case .teach: return "Ensinar"
        case .breakBread: return "Repartir o pão"
        case .call: return "Chamar"
        }
    }
    /// The name as it stands on its button, broken between words and never inside one.
    public var lines: [String] { label.split(separator: " ", maxSplits: 1).map(String.init) }
    public var symbol: String {
        switch self {
        case .pray: return "hands.sparkles.fill"
        case .bless: return "hand.raised.fill"
        case .sit: return "chair.fill"
        case .teach: return "text.bubble.fill"
        case .breakBread: return "takeoutbag.and.cup.and.straw.fill"
        case .call: return "hand.wave.fill"
        }
    }
    /// Seconds until his arms are there, how long they stay and how long they take back. A prayer lasts until he does something else, a
    /// lesson until its last verse, and the bread until everybody has got some.
    var course: (into: Double, held: Double, out: Double) {
        switch self {
        case .pray: return (1.3, .infinity, 0.9)
        case .teach, .breakBread: return (0.85, .infinity, 0.9)
        case .call: return (0.7, 1.9, 0.8)
        default: return (0.75, 2.9, 0.9)
        }
    }
}

extension StreetActivity {
    /// So many people at most answer to a gesture of his.
    var witnesses: Int { switch self { case .light: 5; case .high: 7; case .ultra: 9; case .max: 12 } }
}

/// Whom he blessed and who saw him pray. The ids are those of the street, as long as the street is the same.
struct GestureMemory: Codable, Equatable {
    /// What else they had of him than a blessing.
    enum Deed: String, Codable { case lesson, bread, road }
    struct Friend: Codable, Equatable {
        let id: Int
        /// Blessed, or one of the deeds: they greet him first.
        var day: Int, isBlessed: Bool
        /// How often they have spoken of it, and the last day on which the greeting came from them.
        var said = 0, greeted = -1, deed: Deed?
    }
    static let key = "FreeGestures"
    /// The one who has not met him for longest is forgotten first.
    static let most = 48

    var v = 1, street = 0, prayers = 0, lessons: Int?
    private(set) var friends: [Friend] = []

    init(street: Int) { self.street = street }
    init?(_ text: String?, street: Int) {
        guard let text, let old = try? JSONDecoder().decode(GestureMemory.self, from: Data(text.utf8)), old.v == 1, old.street == street, old.prayers >= 0,
              old.friends.count <= Self.most, old.friends.allSatisfy({ (0..<street).contains($0.id) && $0.said >= 0 }) else { return nil }
        self = old
    }
    var text: String? { (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } }

    subscript(_ id: Int) -> Friend? { friends.first { $0.id == id } }
    mutating func keep(_ id: Int, day: Int, isBlessed: Bool, _ deed: Deed? = nil) {
        let old = self[id]
        // Whoever was blessed speaks of that, also after he saw him pray.
        if let old, old.isBlessed, !isBlessed { return }
        friends.removeAll { $0.id == id }
        let isSame = old?.isBlessed == isBlessed && old?.deed == deed
        friends.append(Friend(id: id, day: day, isBlessed: isBlessed, said: isSame ? old?.said ?? 0 : 0, greeted: isBlessed ? -1 : old?.greeted ?? -1, deed: deed))
        if friends.count > Self.most { friends.removeFirst(friends.count - Self.most) }
    }
    mutating func spoke(_ id: Int, day: Int, greets: Bool) {
        guard let i = friends.firstIndex(where: { $0.id == id }) else { return }
        friends[i].said += 1
        if greets { friends[i].greeted = day }
    }
}

public final class FreeGestures {
    /// What people answer to a blessing, and by what they know him afterwards. All of it was written for the game.
    enum Words {
        static let answers = ["Paz para você também, e para quem o espera em casa.", "Eu precisava disso hoje.", "Vou levar esta paz para dentro de casa.",
                              "Ninguém tinha feito isso por mim nesta rua.", "Amém. Que a paz volte para você."]
        static let today = ["Foi você quem me abençoou! Já contei aos vizinhos.", "Ainda penso na bênção que você me deu.", "A sua bênção me acompanhou pela rua toda."]
        static let later = ["Eu me lembro da sua bênção. Naquela noite dormi em paz.", "Desde a sua bênção, a minha casa anda mais calma.",
                            "Em casa perguntaram quem me abençoou. Eu falei de você."]
        static let prayer = ["Eu vi você orando. Baixei a voz sem perceber.", "Quando você orou, a rua inteira ficou quieta."]
    }
    /// How far away people notice it.
    static let hearing = 7.0, blessing = 4.4

    unowned let game: GameSimulation
    /// What his arms do now.
    public private(set) var act: FreeGesture?
    private(set) var age = 0.0, weight = 0.0
    var isLeaving = false
    private var turned = 0.0, next: FreeGesture?
    /// His hands have got something else to do, and are down at once.
    private var isNeeded = false
    /// 0 on his feet, 1 on the ground.
    private(set) var seat = 0.0
    /// Seconds from his feet to the ground, and back.
    static let down = 1.5, up = 1.2
    private var isDown = false, waits = 0.0
    /// Goes up slowly while he prays: the street sinks away and the camera comes near.
    private(set) var stillness = 0.0
    /// The words of the Gospel about his prayer, while they are shown.
    public var verse: Fala?
    var verseLeft = 0.0
    private var hasShown = false
    /// Who has noticed the gesture that he makes now, nearest first, and whether one of them has answered.
    private(set) var witnesses: [Int] = []
    var looked = 0.0, greetAt = 0.0
    private var hasAnswered = false
    lazy var memory = recalled()
    /// What goes on among those who have come to him.
    var lesson = Lesson(), loaf = Loaf(), called: Int?, words: [Word] = [], gaze: Point3?, away = 0.0
    /// Where the camera goes round to, so that they are in the picture.
    var view: Double?

    init(_ game: GameSimulation) {
        self.game = game
        witnesses.reserveCapacity(12)
    }

    // MARK: What he can do

    public var isSeated: Bool { isDown || seat > 0 }
    public var isActive: Bool { act != nil || isSeated }
    /// His feet stay where they are until he stands again.
    var holdsFeet: Bool { isDown || seat > 0.1 }
    /// It is going on, and asked for again it ends.
    public func isOn(_ g: FreeGesture) -> Bool { g == .sit ? isDown : act == g && !isLeaving }

    /// Why he cannot do it now, in the words of the interface. Nil when he can.
    public func refusal(_ g: FreeGesture) -> String? {
        if let why = hindrance { return why }
        if let why = gatheringRefusal(g) { return why }
        guard g == .sit, !isSeated else { return nil }
        if game.rest.isActive { return "Você já está sentado." }
        return ground
    }

    /// What has his body or his hands, whatever he wants to do.
    var hindrance: String? {
        let motion = game.motion
        if game.missions.phase == .intro || game.arrival.isActive { return "Espere a chegada." }
        if game.bed?.isActive == true { return "Levante-se da cama primeiro." }
        if game.ride?.isActive == true { return "No barco, as mãos ficam no remo." }
        if game.animals?.trip.isActive == true { return "Desça do jumento primeiro." }
        if motion.wet || motion.swimming || motion.onLake { return "Saia da água primeiro." }
        if motion.climbing || motion.inMotion || game.roofs?.isActive == true { return "Termine a subida primeiro." }
        if game.carrying || game.life.job != nil || game.fishing?.isActive == true || game.skipping.isBusy || game.draw?.isActive == true { return "Suas mãos estão ocupadas." }
        if let animals = game.animals, animals.care.isGesturing || animals.care.walkSpeed != nil || animals.bond.isActive { return "O animal precisa das suas mãos." }
        if game.care.led != nil { return "Você leva alguém pela mão." }
        if game.care.isActive || sceneHasHim { return "Agora esta cena precisa de você." }
        if !game.hasFreeHands { return "Alguém está falando com você." }
        return motion.airborne ? "Espere tocar o chão." : nil
    }

    /// The step of the mission needs his hands or shows a scene. On the way to somewhere he is free.
    var sceneHasHim: Bool {
        if game.episodes?.beheld.isEmpty == false { return true }
        guard let play = game.episodes?.play, play.phase != .done else { return game.rest.isOwn }
        guard play.phase == .play, !game.rest.isOwn else { return true }
        switch play.step.tipo {
        case .ir, .acompanhar, .procurar, .abrir, .levar, .navegar, .subir: return false
        default: return true
        }
    }

    /// Why nobody would sit down here. He needs room for his knees on firm, dry and even ground.
    private var ground: String? {
        let world = game.world, p = game.hero.pos, y = game.motion.y
        func floor(_ x: Double, _ z: Double) -> Double { max(world.physics.supportAt(x, z, feetY: y, grounded: true), world.deck(x, z) ?? -.infinity) }
        if game.motion.depth > 0 || y < 0.1 && world.deck(p.x, p.z) == nil && world.terrain.heightAt(p) < 0.1 { return "O chão aqui está molhado." }
        for k in 0..<8 {
            let a = Double(k) * .pi / 4, x = p.x + cos(a) * 0.42, z = p.z + sin(a) * 0.42
            if abs(floor(x, z) - y) > 0.085 { return "O chão aqui não é plano." }
            if world.physics.blocked(x, z, radius: 0.08) { return "Aqui não há espaço para se sentar." }
        }
        if game.people?.crowd.near.prefix(12).contains(where: { distance($0.pos, p) < 0.72 }) == true { return "Aqui não há espaço para se sentar." }
        return nil
    }

    // MARK: Beginning and end

    /// He has asked for it. Asked for again, it ends.
    func ask(_ g: FreeGesture) {
        guard FreeGesture.known.contains(g) else { return }
        if isOn(g), g == .sit || !isLeaving { if g == .sit { isDown = false } else { isLeaving = true }; return }
        if let why = refusal(g) { game.life.say(why, max(2.6, readingTime(why) * 0.8)); return }
        if game.cruise.isActive { game.cruise.cancel(); game.walk = nil }
        if g == .sit { (isDown, waits) = (true, 0); return }
        // His arms come down before they do something else.
        if weight > 0 { (next, isLeaving) = (g, true) } else { begin(g) }
    }

    private func begin(_ g: FreeGesture) {
        dismiss()
        (act, age, isLeaving, turned, next) = (g, 0, false, 0, nil)
        (hasAnswered, hasShown, looked, view) = (false, false, 0, nil)
        gather(g)
    }

    /// He walks on, or something else needs him.
    func stop() {
        if act != nil { isLeaving = true }
        (isDown, next) = (false, nil)
    }
    /// He is somewhere else now.
    func reset() {
        dismiss()
        (act, next, age, weight, isLeaving, seat, isDown, stillness) = (nil, nil, 0, 0, false, 0, false, 0)
        (verse, verseLeft, view) = (nil, 0, nil)
        scatter()
    }

    /// Those who stood still for him go on.
    private func dismiss() {
        if let crowd = game.people?.crowd { for id in witnesses { crowd.people[id].heed = min(crowd.people[id].heed, 0.9 + 0.35 * Double(id % 4)) } }
        if !witnesses.isEmpty { keep() }
        witnesses.removeAll(keepingCapacity: true)
    }

    // MARK: Every frame

    /// After his feet have moved and before the street does.
    func update(_ dt: Double) {
        isNeeded = isActive && hindrance != nil
        if isNeeded {
            // In the saddle or in the boat there is no ground to rise from.
            if game.ride?.isActive == true || game.animals?.trip.isActive == true || game.bed?.isActive == true || game.motion.wet { reset() } else { stop() }
        }
        // He is led on to the marked place.
        if game.cruise.isActive { stop() }
        settle(dt)
        gesture(dt)
        let prays = act == .pray && !isLeaving && weight > 0.35
        stillness = prays ? min(1, stillness + dt / 2.2) : max(0, stillness - dt / 1.3)
        if verseLeft > 0 {
            verseLeft -= dt
            // He may walk on: whoever has begun to read it finds the end.
            if verseLeft <= 0 || game.missions.phase == .line || game.episodes?.line != nil { (verse, verseLeft) = (nil, 0) }
        }
        meet(dt)
        accompany(dt)
    }

    private func settle(_ dt: Double) {
        if isDown {
            // His last step comes first.
            if seat == 0, game.pace > 0.08 || !game.motion.standing {
                waits += dt
                if waits > 1.6 { isDown = false }
                return
            }
            if seat == 0, let why = ground { isDown = false; game.life.say(why, 2.6); return }
            if seat == 0 { sound(.sit) }
            seat = min(1, seat + dt / Self.down)
        } else if seat > 0 {
            seat = max(0, seat - dt / Self.up)
        }
    }

    private func gesture(_ dt: Double) {
        guard let g = act else { return }
        let c = g.course
        if isLeaving {
            weight -= dt / (isNeeded ? 0.35 : next == nil ? c.out : 0.6)
            guard weight <= 0 else { return }
            dismiss()
            (act, weight, isLeaving) = (nil, 0, false)
            if let next { begin(next) }
            return
        }
        if !isSeated, age == 0, turned < 1.3, let yaw = facing(g) {
            // He never blesses anybody over his shoulder.
            let off = turnBetween(game.hero.heading, yaw)
            if abs(off) > 0.3, game.rest.isActive != true {
                turned += dt
                game.hero.heading += clamp(off * 5, -2.9, 2.9) * dt
                return
            }
        }
        if age == 0 { sound(g) }
        age += dt
        weight = min(1, weight + dt / c.into)
        if weight > 0.45, g == .pray || g == .bless { notice(g, dt) }
        goOn(g, dt)
        if g == .pray, !hasShown, age > 3.6 { hasShown = true; quote() }
        if age > c.into + c.held { isLeaving = true }
    }

    /// Where he turns before he begins. Nil: he stays as he stands.
    private func facing(_ g: FreeGesture) -> Double? {
        g == .bless ? nearest(Self.blessing).map { heading(from: game.hero.pos, to: $0.pos) } : gatheringHeading(g)
    }

    func sound(_ g: FreeGesture) { game.did(.init(id: "gesture:" + g.rawValue)) }

    // MARK: The street

    var day: Int { game.home.clock.day }
    private func recalled() -> GestureMemory {
        let n = game.people?.crowd.people.count ?? 0
        return GestureMemory(game.episodes?.record[GestureMemory.key], street: n) ?? GestureMemory(street: n)
    }
    func keep() { game.episodes?.record[GestureMemory.key] = memory.text }

    /// Somebody who can see him from the street on which he is.
    func sees(_ r: Resident, _ reach: Double) -> Bool {
        guard let crowd = game.people?.crowd, distance(r.pos, game.hero.pos) < reach, abs(r.y - game.motion.y) < 1.3, r !== crowd.guide.actor, !crowd.onTheWay.contains(r.id) else { return false }
        return game.world.physics.clearLine(r.pos, game.hero.pos)
    }
    private func nearest(_ reach: Double) -> Resident? { game.people?.crowd.near.prefix(24).first { sees($0, reach) } }

    /// Those around him, one after the other, as people do.
    private func notice(_ g: FreeGesture, _ dt: Double) {
        guard let crowd = game.people?.crowd else { return }
        looked -= dt
        if looked <= 0 {
            looked = 0.24
            let isPrayer = g == .pray, reach = isPrayer ? Self.hearing : Self.blessing
            for r in crowd.near.prefix(40) {
                if witnesses.contains(r.id) {
                    // Two who talk with each other wait until he has finished.
                    if isPrayer, r.partner != nil, r.heed < 1 { r.heed = 1.6 }
                    continue
                }
                guard witnesses.count < crowd.activity.witnesses, r.heed == 0, sees(r, reach) else { continue }
                r.heed = isPrayer ? 7 + 5 * r.phase.truncatingRemainder(dividingBy: 1) : max(1.5, 5.4 - age)
                r.heedsHim = !isPrayer || r.partner == nil
                r.reverence = isPrayer ? 0.75 : r.id % 5 < 3 ? 1 : 0.25
                witnesses.append(r.id)
                memory.keep(r.id, day: day, isBlessed: !isPrayer)
                break
            }
        }
        if g == .bless, !hasAnswered, age > 1.9 {
            hasAnswered = true
            if let id = witnesses.first {
                let r = crowd.people[id], text = Words.answers[(id + memory.friends.count) % Words.answers.count]
                r.attention = max(r.attention, 2.6)
                game.talk.tell(SpokenLine(speaker: StreetCrowd.label(r), text: text), r, readingTime(text))
            }
            greetAt = game.time + 45
            keep()
        }
    }

    /// What somebody who remembers him says when he speaks to him, instead of the usual words. Nil for all others, and every second time.
    func greeting(_ r: Resident, comesFromThem: Bool = false) -> String? {
        guard let f = memory[r.id], f.isBlessed || f.said == 0, comesFromThem || f.said % 2 == 0 else {
            if memory[r.id]?.isBlessed == true { memory.spoke(r.id, day: day, greets: false); keep() }
            return nil
        }
        let list = f.deed.map(Self.recalls) ?? (!f.isBlessed ? Words.prayer : f.day == day ? Words.today : Words.later)
        memory.spoke(r.id, day: day, greets: true)
        keep()
        return list[(r.id + f.said / 2) % list.count]
    }

    /// Whoever was blessed greets him first when they meet again, once on a day.
    private func meet(_ dt: Double) {
        guard act == nil, game.time > greetAt else { return }
        greetAt = game.time + 0.5
        guard game.isInStreet, game.talk.current == nil, game.episodes?.line == nil, game.episodes?.said == nil, hindrance == nil, let crowd = game.people?.crowd else { return }
        for r in crowd.near.prefix(12) {
            guard r.attention == 0, r.reaction == nil, !crowd.guests.contains(r.id), let f = memory[r.id], f.isBlessed, f.greeted != day, distance(r.pos, game.hero.pos) < 2.6, sees(r, 2.6), let text = greeting(r, comesFromThem: true) else { continue }
            _ = crowd.greet(r.id)
            game.talk.tell(SpokenLine(speaker: StreetCrowd.label(r), text: text), r, readingTime(text))
            greetAt = game.time + 20
            return
        }
    }

    // MARK: The words

    /// Where the Gospel of Mark tells that he prays, for one prayer after the other.
    static let passages = ["Mark.1.35", "Mark.6.46"]
    private func quote() {
        let key = Self.passages[memory.prayers % Self.passages.count]
        memory.prayers += 1
        keep()
        guard let text = game.episodes?.book.first(where: { $0.passage.versiculos[key] != nil })?.passage, let line = try? text.line(key) else { return }
        (verse, verseLeft) = (line, readingTime(line.texto) * 1.15)
    }

    // MARK: For the picture

    /// His arms, in the pose that the missions have for them too.
    func hold(_ hero: Walker, y: Double) -> CareHold? {
        guard let act, weight > 0 else { return nil }
        let f = Vec2(sin(hero.heading), -cos(hero.heading))
        switch act {
        case .pray: return CareHold(.pray, weight: weight, gaze: Point3(x: hero.pos.x + f.x * 6, y: y + 5.2, z: hero.pos.z + f.z * 6))
        case .bless:
            let to = witnesses.first.flatMap { id in game.people?.crowd.people[id] }
            return CareHold(.bless, weight: weight, gaze: to.map { Point3($0.pos, y: $0.y + $0.height * 0.92) } ?? Point3(x: hero.pos.x + f.x * 6, y: y + 1.5, z: hero.pos.z + f.z * 6))
        case .teach, .breakBread, .call: return gatheringHold(act, hero, y: y)
        default: return nil
        }
    }
    /// The camera comes down with him.
    var cameraDrop: Double { 0.74 * ease(seat) }
    var cameraTilt: Double { 0.12 * ease(seat) }
}

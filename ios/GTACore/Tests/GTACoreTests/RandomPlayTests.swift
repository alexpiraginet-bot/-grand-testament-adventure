// Players who do whatever they like, for as long as they like: a child with the phone, somebody who presses everything at once, somebody who
// puts it down in the middle of a sentence. The same seed is the same player. In the suite they play for a short time.
//   JOGO=<first seed>,<players>,<seconds of play each>      players in the open world, each in a game of his own
//   DESVIO=<first step of the book>,<every so many>,<seconds of nonsense>      nonsense in the middle of each step of the missions, and then on
//   PATIO=<first seed>,<players>,<seconds>      the court of the Temple
// Set SWIFT_DETERMINISTIC_HASHING=1, or two runs of a seed are not the same. DIZ=1 tells everything that he does while he does it, so that the
// last line before a crash says what it was.
import Foundation
import XCTest
@testable import GTACore

/// Says it at once, also when the next line of the program is its last.
private func tell(_ s: String) { FileHandle.standardError.write((s + "\n").data(using: .utf8)!) }

/// The work of this thread alone, so that other programs on the machine do not look like a slow game.
private func worked() -> Double {
    var t = timespec()
    clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t)
    return Double(t.tv_sec) + Double(t.tv_nsec) * 1e-9
}

/// The first number in there that is none, with the way to it. Classes are not entered: they lead everywhere.
private func sick(_ v: Any, _ path: String = "", _ depth: Int = 0) -> String? {
    switch v {
    case let d as Double: return d.isFinite ? nil : path
    case let f as Float: return f.isFinite ? nil : path
    case let f as Float4: return (0..<4).allSatisfy { f[$0].isFinite } ? nil : path
    case let m as Mat4: return sick(m.c0, path) ?? sick(m.c1, path) ?? sick(m.c2, path) ?? sick(m.c3, path)
    case is String, is Int, is Bool, is Int32, is UInt32, is UInt8: return nil
    default:
        let m = Mirror(reflecting: v)
        guard depth < 9, m.displayStyle != .class else { return nil }
        for (i, c) in m.children.enumerated() { if let bad = sick(c.value, path + "." + (c.label ?? "\(i)"), depth + 1) { return bad } }
        return nil
    }
}

final class FreePlayer {
    enum Mood: Int, CaseIterable { case wanders, rages, touches, seeks, travels, sails, forgets }

    private(set) var g: GameSimulation
    let memory: PhoneMemory, seed: Int
    /// Whether he opens the menu too. In the middle of a mission that is watched he only plays.
    var hasMenu = true
    /// From 1000 on they do not stay anywhere for long.
    private var isRestless: Bool { hasMenu && seed >= 1000 }
    private(set) var clock = 0.0, found: [String] = [], steps = 0, walked = 0.0, slowest = (time: 0.0, what: ""), reopened = 0
    private(set) var places: Set<String> = [], done: [String: Int] = [:]
    private var dice: PlayerDice, known: Set<String> = [], mood = Mood.wanders, tempo = 1.0 / 30, isUneven = false, isWide = false
    private var last: Vec2, looked = 0.0, panel = 0.0, flown = 0.0, sinking = false, isMoved = true
    private var tried: [(at: Vec2, time: Double)] = [], nextProbe = 15.0
    private let sound = Soundscape(rate: 48000, habitats: [])
    /// Length of a step, from the fastest screen to the slowest phone.
    static let tempos: [Double] = [0.0083, 0.0167, 0.0167, 0.0333, 0.0333, 0.0333, 0.05, 0.1, 0.25]
    /// OLHA=<from>,<to>: every step in these seconds of his play.
    private static let window: (Double, Double)? = {
        let list = (ProcessInfo.processInfo.environment["OLHA"] ?? "").split(separator: ",").compactMap { Double($0) }
        return list.count == 2 ? (list[0], list[1]) : nil
    }()
    private static let tells = ProcessInfo.processInfo.environment["DIZ"] != nil

    init(_ g: GameSimulation, memory: PhoneMemory, seed: Int) {
        (self.g, self.memory, self.seed, last) = (g, memory, seed, g.hero.pos)
        dice = PlayerDice(UInt64(seed) &* 7919 &+ 13)
        for _ in 0..<5 { _ = dice.next(in: 0...1) }
    }

    /// The world as the app opens it on a phone, from what the phone remembers.
    static func open(_ memory: PhoneMemory, book: [Episode], save: Save? = nil) throws -> GameSimulation {
        guard let file = SceneryTests.file else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let world = try Cafarnaum(meta: Repo.data("public/world/cafarnaum.json"), heights: Repo.data("public/world/cafarnaum-heights.json"),
                                  episode: Repo.data("src/data/mc-pescadores.json"), scenery: file.get(), region: Lake.wideFiles)
        var catalog = People.catalog
        catalog.walks = try Walks.library.get()
        let village = try StreetPlan(json: Repo.data("ios/Dados/ruas.json"), terrain: world.terrain, homes: world.homes, routes: world.routes)
        let plan = StreetPlan(world.galilee.map { StreetPlan(village, in: $0) } ?? village, in: world)
        let people = Townspeople(plan, catalog: catalog, physics: world.physics)
        people.crowd.favoursView = true
        people.portraits = Set(PersonCatalog.cast)
        let objects = ObjectPhysics(land: world.physics, layout: try ObjectLayout.everywhere(world), budget: .phone), decoder = JSONDecoder()
        let g = GameSimulation(world.built, save: save ?? LocalSaveStore(memory).load(now: 1), objects: objects, people: people, village: memory,
                               bible: try decoder.decode(BibleData.self, from: Repo.data("src/data/biblia-cronologica.json")),
                               lesson: try decoder.decode(TeachingData.self, from: Repo.data("src/data/mc-ensino.json")),
                               place: world.physics.halls.first.map { hall in plan.teaching?.inside(hall) } ?? plan.teaching, missions: book)
        g.episodes?.words = try? decoder.decode(Passage.self, from: Repo.data("ios/Dados/missoes/textos/ruas.json"))
        if let glb = try? Repo.data("ios/oficina-privada/molde/heroi.glb") { XCTAssertTrue(g.wear(try SkinnedModel(glb: glb), walks: try Walks.library.get())) }
        g.bring([(AnimalKind.chicken, "galinha"), (.donkey, "jumento")].compactMap { kind, name in
            (try? Repo.data("ios/PrivateAssets/\(name)-512.glb")).flatMap { try? AnimalModel(kind, glb: $0) }
        })
        g.gather(Dictionary(uniqueKeysWithValues: Disciple.Name.allCases.compactMap { n in (try? DiscipleTests.model(n.rawValue)).map { (n, $0) } }), walks: try Walks.library.get())
        return g
    }

    // MARK: What he sees

    private func say(_ s: @autoclosure () -> String) {
        if Self.tells { tell("DIZ \(seed) " + String(format: "%.2f (%.1f, %.1f) ", clock, g.hero.pos.x, g.hero.pos.z) + s()) }
    }
    private func count(_ s: String) { done[s, default: 0] += 1 }

    private var state: String {
        let m = g.motion
        var s = "\(mood) passo \((tempo * 10000).rounded() / 10000) fase \(g.missions.phase) "
        if let p = g.episodes?.play { s += "\(p.episode.id)/\(p.step.id) \(p.phase) " }
        if m.standing { s += "de pé " }
        if m.swimming { s += "nada " }
        if m.climbing { s += "sobe " }
        if m.airborne { s += "no ar " }
        if let r = g.ride, r.isActive { s += "barco(\(r.pilot.phase), \(r.others.active.map { "\($0.id)" } ?? "-")) " }
        if g.animals?.trip.isActive == true { s += "jumento " }
        if g.rest.isActive { s += "banco " }
        if let stage = g.bed?.stage { s += "cama(\(stage)) " }
        if g.care.isActive { s += "cuida(\(g.care.phase)) " }
        if g.roofs.isActive || g.isAboveStreet { s += "telhado " }
        if g.draw.isActive { s += "poço " }
        if g.fishing?.isActive == true { s += "rede " }
        if g.cruise.isActive { s += "levado " }
        if g.carrying { s += "carrega " }
        return s + "casa \(g.world.physics.home(at: g.hero.pos)?.id ?? -1) botão \(g.target?.label ?? "-") pulo \(g.jumpLabel ?? "-")"
    }

    private func note(_ kind: String, _ what: String) {
        let p = g.hero.pos
        let key = "\(kind) \(p.x.isFinite ? Int(p.x / 6) : 0) \(p.z.isFinite ? Int(p.z / 6) : 0) " + (kind == "NUMERO" ? what : "")
        guard known.insert(key).inserted else { return }
        let line = "\(kind) | semente \(seed) aos " + String(format: "%.2f s em (%.3f, %.3f) y %.3f rumo %.2f", clock, p.x, p.z, g.motion.y, g.yaw) + " | \(what) | \(state)"
        found.append(line)
        tell("ACHADO " + line)
    }

    /// Whatever the interface makes a whole number of. There a number that is none, or too large, closes the app.
    private func whole(_ d: Double?, _ what: String) { if let d, !(abs(d) < 1e9) { note("NUMERO", what + " \(d)") } }

    private func readPanel() {
        whole(g.distanceToGoal, "distância do objetivo")
        whole(g.goalBearing, "rumo do objetivo")
        whole(g.hero.heading, "rumo dele")
        if let v = g.view { whole(v.distance, "distância do painel"); whole(v.goal.map(g.bearing), "rumo do painel") }
        if let ride = g.ride, let h = ride.hint { whole(h.distance, "distância do barco"); whole(ride.goal.map(g.bearing), "rumo do barco"); _ = ride.route }
        if let l = g.lakeHint { whole(l.distance, "distância no lago"); whole(l.at.map(g.bearing), "rumo no lago") }
        if let p = g.pin { whole(distance(p.at, g.hero.pos), "distância da marca"); whole(g.bearing(p.at), "rumo da marca") }
        if let d = g.market?.destination { whole(distance(g.hero.pos, Vec2(d.x, d.z)), "entrega"); whole(g.bearing(Vec2(d.x, d.z)), "rumo da entrega") }
        if let j = g.life.job { whole((1 - j.remaining / j.kind.seconds) * 50, "trabalho") }
        if let p = g.episodes?.play { whole(p.progress, "andamento"); whole(p.timeLeft, "tempo que falta"); _ = (p.choices, p.hint, p.tally, p.zone, p.number) }
        if g.missions.phase == .play || g.missions.phase == .line {
            _ = Journey.route(g.world.routes, player: g.hero.pos, goal: g.world.goals[g.missions.mission].at)
            _ = (g.world.episode.missoes[g.missions.mission], g.disciples, Journey.hint(g.missions, distance: g.distanceToGoal))
        }
        _ = (g.doing, g.homeTale, g.spoken, g.episodes?.said, g.episodes?.streetPins, g.jumpLabel, g.hourLabel, g.home.clock.day)
        _ = (Geography(g.hero.pos).text, g.ending(temple: nil), g.action, g.bed?.veil)
    }

    /// What one picture is made of, asked as `GameModel.frame` and the painters do.
    private func readPicture(_ eye: CameraPose) {
        let flat = Vec2(eye.eye.x, eye.eye.z), boats = g.boats
        if boats.poses.count != Fleet.plans.count { note("BARCOS", "\(boats.poses.count) barcos") }
        func look(_ what: String, _ v: Any) { if let bad = sick(v) { note("NUMERO", what + bad) } }
        look("barcos", boats.poses)
        look("cordas", boats.ropes)
        look("anéis", g.contacts.rings)
        look("juntas", g.joints)
        look("dobras", g.folds)
        look("costa", g.shore)
        look("luz", g.light.under(g.climate.air))
        look("ar", g.climate.air)
        if let a = g.animals { look("bichos", a.figures.pictures) }
        if let c = g.calling { look("vocação", c.picture(eye: flat, fine: true, net: nil)) }
        if let s = g.stage { look("cena", s.picture) }
        look("carga", g.cargoBoats.map(\.pose))
        look("cuidado", g.care.glowAt)
        look("sentidos", g.senses)
        look("nuvem", g.cloud)
        if let sail = g.ride?.sail(g.hero, time: g.time, mobile: false) { look("vela", sail) }
        if let p = g.people { look("gente", Array(p.drawn.prefix(60))) }
        if let l = g.body?.millLever { look("alavanca", l) }
        look("pão", g.breadInHands)
        for r in g.people?.crowd.near ?? [] where !(r.pos.x + r.pos.z + r.y + r.heading).isFinite { note("NUMERO", "morador \(r.id)") }
        for o in g.objects?.current ?? [] where !(o.position.x + o.position.y + o.position.z).isFinite { note("NUMERO", "coisa \(o.index) \(o.kind)") }
        for d in g.calling?.present ?? [] where !(d.pos.x + d.pos.z + d.y + d.heading).isFinite { note("NUMERO", "discípulo \(d.name)") }
        for p in g.stage?.people ?? [] where !(p.pos.x + p.pos.z + p.y + p.heading).isFinite { note("NUMERO", "pessoa \(p.name)") }
        if let act = g.fishing, act.isActive {
            let t = g.time, land = g.world.terrain, chop = g.climate.air.chop
            look("rede", NetPicture(act, hero: g.hero.pos, time: t, fine: false) { lakeSurface($0, $1, time: t, depth: -land.heightAt($0, $1), chop: chop) })
        }
        _ = (g.world.physics.shelter(at: g.hero.pos), g.world.physics.isRoofed(g.hero.pos, feet: g.motion.y), g.draw.rig?.frame, g.neighbours?.crew, g.shownEye)
        for h in g.world.physics.homesNear(g.hero.pos) { _ = g.world.physics.doors[h.id]?.leaf }
    }

    /// One step of the game with everything that follows it, and what must hold after each.
    func step(_ dt: Double, _ i: GameInput) {
        let t0 = worked()
        let events = g.update(dt, i, now: 1000 * clock)
        let eye = g.camera(portrait: !isWide, aspect: isWide ? 2.17 : 0.46)
        sound.update(dt, g, events)
        let t = worked() - t0
        clock += dt
        steps += 1
        if let w = Self.window, clock >= w.0, clock <= w.1 {
            let m = g.motion, p = g.hero.pos
            tell(String(format: "OLHA %.3f (%.3f, %.3f) y %.3f vy %.3f v %.2f %.2f chão %.3f passo %.4f ", clock, p.x, p.z, m.y, m.vy, m.vx, m.vz, g.world.floor(p.x, p.z), dt) + "\(m.airborne ? "no ar" : "-") \(m.standing ? "de pé" : "-")\(i.jump ? " PULA" : "")\(i.action ? " APERTA" : "") " + state)
        }
        if t > slowest.time { slowest = (t, String(format: "aos %.1f s ", clock) + state) }
        if t > 0.6 { note("LENTO", String(format: "%.0f ms de trabalho num passo", t * 1000)) }
        let p = g.hero.pos, m = g.motion
        let own = [p.x, p.z, m.y, m.vx, m.vy, m.vz, g.hero.heading, g.yaw, g.pitch, eye.eye.x, eye.eye.y, eye.eye.z, eye.target.x, eye.target.y, eye.target.z, eye.fov]
        guard own.allSatisfy(\.isFinite), eye.fov > 1, eye.fov < 170 else { note("NUMERO", "ele ou a câmera: \(own)"); return }
        if (eye.eye - eye.target).size < 1e-6 { note("CAMERA", "o olho está no que olha") }
        let moved = distance(p, last)
        if moved > max(4, 26 * dt), !isMoved { note("SALTO", String(format: "%.1f m num passo", moved)) }
        walked += min(moved, 26 * dt)
        (last, isMoved) = (p, false)
        places.insert("\(Int(p.x / 60)) \(Int(p.z / 60))")
        // Over and under the ground.
        let floor = g.world.floor(p.x, p.z), isHeld = g.ride?.isActive == true || g.animals?.trip.isActive == true || m.climbing || g.isAboveStreet || g.roofs.isActive
        if !isHeld, !m.swimming, m.y < floor - 0.6 { note("SOB O CHAO", String(format: "pés em %.2f, chão em %.2f, terreno em %.2f", m.y, floor, g.world.terrain.heightAt(p))) }
        if m.swimming, m.y < -3.5 { note("FUNDO", String(format: "nada a %.2f", m.y)) }
        // Whoever jumps again as he lands is on the ground in between.
        flown = m.airborne && !isHeld && !(sinking && m.vy > 0) ? flown + dt : 0
        sinking = m.vy < 0
        if flown > 5 { note("NO AR", String(format: "há %.1f s, pés em %.2f, chão em %.2f", flown, m.y, floor)); flown = 0 }
        if !isHeld, m.y > max(floor, 0) + 6 { note("ALTO", String(format: "pés em %.2f, chão em %.2f", m.y, floor)) }
        looked -= dt
        if looked <= 0 { looked = 1.7; readPicture(eye) }
        panel -= dt
        if panel <= 0 { panel = 0.4; readPanel() }
        // Many ways tried in twenty seconds, and never half a metre away.
        if hypot(i.moveX, i.moveY) > 0.5 { tried.append((p, clock)) }
        tried.removeAll { clock - $0.time > 20 }
    }

    // MARK: Whether he can get away

    /// Twenty seconds in all directions, walking, then with the jump. After that with every button, and at last with the page of the menu that
    /// brings him back to firm ground. What it takes is written down.
    /// `patience` 1 is what is written here, less is for the calibration.
    func escape(patience: Double = 1) {
        let from = g.hero.pos, was = tempo
        func isAway() -> Bool { distance(g.hero.pos, from) > 0.5 }
        tempo = 1.0 / 30
        defer { tempo = was; tried = []; nextProbe = clock + 12 }
        for k in 0..<Int(16 * patience) {
            g.yaw += .pi * 0.61
            for f in 0..<38 where !isAway() {
                var i = GameInput()
                (i.moveY, i.run, i.jump) = (1, true, k >= 8 && f % 12 == 3)
                step(tempo, i)
            }
            if isAway() { return }
        }
        let held = state
        for k in 0..<Int(60 * patience) {
            g.yaw += .pi * 0.61
            for _ in 0..<(k % 4) { g.switchTarget() }
            for f in 0..<20 where !isAway() {
                var i = GameInput()
                (i.moveY, i.run, i.action, i.jump) = (k % 3 == 0 ? 0 : 1, true, f == 6, f == 14)
                if f == 0, let c = g.episodes?.play?.choices.first { g.choose(c.id) }
                step(tempo, i)
            }
            if isAway() { note("PRESO, sai com um botão", "20 s sem sair de 0,5 m, saiu com os botões após \(Int(Double(k) * 0.66)) s; era " + held); return }
        }
        isMoved = true
        let back = g.recover()
        step(tempo, GameInput())
        isMoved = true
        note(back && isAway() ? "PRESO, sai pelo menu" : "PRESO PARA SEMPRE", String(format: "60 s sem sair de 0,5 m desde (%.3f, %.3f); era ", from.x, from.z) + held)
        if !isAway(), let ground = g.stage?.ground { g.put(at: ground.standing(near: Vec2(from.x + 30, from.z + 20)), heading: 0); isMoved = true }
    }

    // MARK: What he does

    func play(_ seconds: Double) {
        let end = clock + seconds
        while clock < end { chapter(until: min(end, clock + (isRestless ? dice.next(in: 5...22) : dice.next(in: 15...70)))) }
    }

    private func pick<T>(_ list: [T]) -> T? { list.isEmpty ? nil : list[min(list.count - 1, Int(dice.next(in: 0...1) * Double(list.count)))] }
    private func chance(_ p: Double) -> Bool { dice.next(in: 0...1) < p }

    /// Places where a player may stand: towns, piers, both ends of the land, the shore, houses, ladders to the roofs, boats, starts of missions.
    private func somewhere() -> (Vec2, String) {
        let w = g.world
        func around(_ p: Vec2, _ r: Double) -> Vec2 { Vec2(p.x + dice.next(in: -r...r), p.z + dice.next(in: -r...r)) }
        switch Int(dice.next(in: 0...12.99)) {
        case 0, 1: if let t = pick(GalileeSite.everywhere) { return (around(t.square, 90), t.name) }
        case 2: if let port = pick(w.ports) { return (port.point(dice.next(in: -4...port.length), dice.next(in: -0.7...0.7)), "cais de " + port.site.id) }
        case 3: if let pier = pick(w.quay?.piers ?? []) { return (Vec2(pier.x + dice.next(in: -pier.half...pier.half), pier.z + dice.next(in: -1...1) * pier.length / 2), "cais da vila") }
        case 4:
            let a = dice.next(in: 0...6.28), r = pick([GalileeField.size / 2 - 3, GalileeField.size / 2 + 40, 18_000, 40_000])!
            return (Vec2(r * sin(a), r * cos(a)), "borda \(r)")
        case 5: if let m = pick(g.lakeMarks) { return (around(m.pin.at, 3), m.pin.label) }
        case 6, 7: if let h = pick(w.homes + (w.galilee?.homes ?? [])) { return (around(Vec2(h.plan.x, h.plan.z), 5), h.name) }
        case 8: if let l = pick(g.roofs.ladders) { return (around(Vec2(l.start.x, l.start.z), 1), "escada") }
        case 9: if let e = pick(g.episodes?.book ?? []) { return (around(e.script.inicio.at, 6), e.id) }
        case 10: if let s = pick(g.market?.stations ?? []) { return (around(s.approach, 1), s.name) }
        case 11: if let b = g.bed { return (around(b.edge, 1), "cama") }
        default: break
        }
        return (Vec2(dice.next(in: -260...260), dice.next(in: -260...380)), "vila")
    }

    private func arrive() {
        let (p, name) = somewhere()
        guard let ground = g.stage?.ground else { return }
        let at = g.canStand(p) ? p : ground.standing(near: p)
        if g.episodes?.play != nil, chance(0.5) { g.leaveEpisode() }
        if g.ride?.isActive == true { g.ride?.secure() }
        if let port = g.world.ports.first(where: { distance($0.site.at, at) < 60 }), chance(0.6) { _ = g.ride?.restore(at: port.site.id); say("barco em \(port.site.id)") }
        g.put(at: at, heading: dice.next(in: -7...7))
        isMoved = true
        tried = []
        say("lugar \(name)")
        count("lugares")
    }

    private func menu() {
        let k = Int(dice.next(in: 0...27.99))
        isMoved = true
        say("menu \(k)")
        count("menus")
        // The page of the menu itself.
        _ = (g.view, g.tasks.cards, g.readingStep, g.favour, g.lakeMarks, g.yardMarks, g.regionMarks, g.homeMarks, g.missionMarks, g.missionCards(temple: nil), g.errands)
        let book = g.episodes?.book ?? []
        switch k {
        case 0, 1, 2: if let e = pick(book) { say("missão \(e.id)"); g.playEpisode(e.id, resumes: chance(0.6)) }
        case 3, 4, 5: if let e = pick(book) { let n = 1 + Int(dice.next(in: 0...0.999) * Double(e.script.passos.count)); say("ensaia \(e.id) \(n)"); g.rehearse(e.id, step: n) }
        case 6: g.leaveEpisode()
        case 7: g.episodes?.closeEnd()
        case 8: g.returnToMissions(now: 1000 * clock); if g.missions.phase == .intro { g.begin() }
        case 9: g.visit(resume: chance(0.7), now: 1000 * clock)
        case 10: g.recover()
        case 11: if chance(0.3) { g.restart(now: 1000 * clock); if chance(0.5) { g.comeDown() } }
        case 12: g.startErrands()
        case 13: g.pauseErrands()
        case 14, 15, 16:
            let marks = g.lakeMarks + g.yardMarks + g.regionMarks + g.homeMarks + g.missionMarks
            let near = Vec2(g.hero.pos.x + dice.next(in: -200...200), g.hero.pos.z + dice.next(in: -200...200))
            g.pin = chance(0.6) ? pick(marks)?.pin : VillageMap.pick(near, g, pointsPerMetre: pick([0.02, 0.5, 4])!)
            for _ in 0..<200 where g.isFindingPath { g.lookForPath() }
            let isLed = g.followPath()
            say("marca \(g.pin?.label ?? "-") leva \(isLed)")
        case 17: g.explore()
        case 18: g.climate.held = pick(Weather.allCases)
        case 19: if let w = pick(Weather.allCases) { g.climate.jump(to: w) }
        case 20: g.climate.held = nil
        case 21, 22: g.home.set(dice.next(in: 0...24)); say("hora \(g.home.clock.hour)")
        case 23: g.home.isFixed.toggle()
        case 24: g.sensitivity = dice.next(in: 20...300)
        case 25, 26:
            guard let a = pick(Ailment.allCases), let ground = g.stage?.ground else { break }
            say("cura \(a)")
            if let s = g.rehearseHealing(a.rawValue) { g.stand(at: ground.standing(near: Vec2((s.at.x + s.lane.x) / 2, (s.at.z + s.lane.z) / 2)), heading: 0) }
        default: isWide.toggle()
        }
    }

    /// He closes the app wherever he is, and opens it again.
    func reopen(_ book: [Episode]) throws {
        let store = LocalSaveStore(memory)
        if g.isVisiting { g.episodes?.play?.keep(); g.keepPlace(); _ = store.write(g.save) } else { _ = store.write(g.checkpoint(now: 1000 * clock)) }
        say("fecha e abre")
        let sensitivity = g.sensitivity
        g = try Self.open(memory, book: book)
        reopened += 1
        (g.sensitivity, isMoved, last, tried) = (sensitivity, true, g.hero.pos, [])
        // Seen before the first step, then behind the first page, then again in the game.
        readPicture(g.camera(portrait: true, aspect: 0.46))
        readPanel()
        g.isWaiting = true
        for _ in 0..<20 { step(1.0 / 60, GameInput()) }
        g.isWaiting = false
        if chance(0.5) { g.visit(resume: g.canResumeVisit, now: 1000 * clock) } else if g.isFinished { g.explore() } else { g.begin() }
        isMoved = true
        step(1.0 / 60, GameInput())
        isMoved = true
    }

    /// Things near him that one can go to.
    private func goals() -> [Vec2] {
        let p = g.hero.pos
        // What the mission asks for comes first in every second choice.
        if let at = g.episodes?.play?.goal, distance(at, p) < 90, chance(0.5) { return [at] }
        var all: [Vec2] = (g.people?.crowd.near.prefix(12) ?? []).map(\.pos)
        all += (g.animals?.visible ?? []).map(\.pos)
        all += (g.objects?.current ?? []).map { Vec2($0.position.x, $0.position.z) }
        all += (g.stage?.people ?? []).map(\.pos)
        for h in g.world.physics.homesNear(p) {
            all += h.fixtures.map { buildingPoint(h.plan, $0.x, $0.z) }
            all.append(buildingPoint(h.plan, h.gate.x, h.plan.d / 2 + 0.6))
        }
        all += (g.market?.stations ?? []).map(\.approach)
        all += g.roofs.ladders.map { Vec2($0.start.x, $0.start.z) }
        all += g.lakeMarks.map(\.pin.at)
        if let b = g.bed { all.append(b.edge) }
        return all.filter { distance($0, p) < 45 }
    }

    private func chapter(until end: Double) {
        mood = pick(Mood.allCases)!
        tempo = pick(Self.tempos)!
        isUneven = chance(0.2)
        if hasMenu, chance(isRestless ? 0.85 : 0.45) { arrive() }
        if hasMenu, chance(isRestless ? 0.6 : 0.35) { menu() }
        if chance(0.12) { isWide.toggle() }
        say("capítulo \(state)")
        count("\(mood)")
        let rate: Double
        switch mood {
        case .wanders: rate = 0.25
        case .rages: rate = 3
        case .touches: rate = 1.4
        case .seeks: rate = 1
        case .travels: rate = 0.05
        case .sails: rate = 0.8
        case .forgets: rate = 0.02
        }
        var stick = Vec2(0, 0), left = 0.0, turn = 0.0, held = 0.0, way: [Vec2] = [], next = 0
        while clock < end {
            let dt: Double = isUneven ? pick(Self.tempos)! : tempo
            var i = GameInput()
            left -= dt
            held -= dt
            if left <= 0 {
                switch mood {
                case .rages:
                    let a = dice.next(in: 0...6.29)
                    (stick, left, turn) = (Vec2(sin(a), cos(a)), dice.next(in: 0.03...0.6), dice.next(in: -3...3))
                case .forgets:
                    // He lays it down for a while, his thumb perhaps on the stick.
                    left = dice.next(in: 6...40)
                    stick = chance(0.7) ? Vec2(0, 0) : Vec2(dice.next(in: -0.7...0.7), dice.next(in: -0.7...0.7))
                case .seeks:
                    left = dice.next(in: 6...16)
                    if let at = pick(goals()), let mesh = g.stage?.ground.mesh { (way, next) = (FootpathSearch(mesh, from: g.hero.pos, to: at).finish().points, 1) }
                    if way.count < 2 { way = [g.hero.pos, Vec2(g.hero.pos.x + dice.next(in: -9...9), g.hero.pos.z + dice.next(in: -9...9))] }
                    stick = Vec2(0, 1)
                case .sails:
                    left = dice.next(in: 1...9)
                    stick = Vec2(dice.next(in: -1...1) * (chance(0.5) ? 0.3 : 1), chance(0.8) ? 1 : dice.next(in: -1...1))
                case .travels:
                    left = dice.next(in: 4...20)
                    stick = Vec2(0, 0)
                    if !g.cruise.isActive {
                        g.pin = pick(g.regionMarks + g.homeMarks + g.missionMarks + g.yardMarks)?.pin
                        g.lookForPath()
                        for _ in 0..<300 where g.isFindingPath { g.lookForPath() }
                        if !g.followPath() { stick = Vec2(0, 1); turn = dice.next(in: -3...3) }
                        if chance(0.8) { g.togglePace() }
                    }
                default:
                    left = dice.next(in: 0.5...6)
                    let a = chance(0.7) ? dice.next(in: -0.4...0.4) : dice.next(in: -3.2...3.2)
                    stick = chance(0.1) ? Vec2(0, 0) : Vec2(sin(a), cos(a))
                    if chance(0.6) { turn = dice.next(in: -3.1...3.1) }
                }
            }
            if mood == .seeks, way.count > 1 {
                while next < way.count - 1, distance(g.hero.pos, way[next]) < 0.5 { next += 1 }
                g.yaw = heading(from: g.hero.pos, to: way[min(next, way.count - 1)])
                if distance(g.hero.pos, way.last!) < 0.75 { stick = Vec2(0, 0); left = min(left, 3) } else { stick = Vec2(0, 1) }
            }
            if turn != 0 {
                let part = mood == .rages ? turn : max(-3 * dt, min(3 * dt, turn))
                turn -= part
                i.lookX = part / (1.6 * g.sensitivity / 100 * 0.0042)
                if chance(0.3) { i.lookY = dice.next(in: -400...400) * dt }
                if abs(turn) < 0.01 { turn = 0 }
            }
            (i.moveX, i.moveY, i.run) = (stick.x, stick.z, mood == .rages ? chance(0.7) : hypot(stick.x, stick.z) > 0.95)
            if chance(rate * dt) { i.jump = true }
            if chance(rate * dt) { g.switchTarget() }
            if chance(rate * dt * 1.5), g.target != nil || mood == .rages {
                i.action = true
                held = chance(0.5) ? dice.next(in: 0...2.5) : 0
                if let t = g.target { say("aperta \(t.label)"); count(String("\(t.action)".prefix { $0 != "(" && $0 != "\"" })) }
            }
            i.actionHeld = held > 0
            if chance(rate * dt * 0.4), let c = pick(g.episodes?.play?.choices ?? []) { say("escolhe \(c.id)"); g.choose(c.id) }
            if hasMenu, chance(0.012 * dt) { menu() }
            // The menu, a call or another app: the world stood still, and then one step as long as the app allows.
            if chance(0.02 * dt) { _ = g.checkpoint(now: 1000 * clock); g.objects?.hands.cancelPress(); step(0.1, GameInput()) }
            step(dt, i)
            // In twenty seconds nowhere, although he wanted to: now he wants nothing else.
            if clock > nextProbe, mood != .forgets, mood != .travels, let first = tried.first, clock - first.time > 18.5, let end = tried.last, clock - end.time < 1,
               !tried.contains(where: { distance($0.at, first.at) > 0.5 }) { say("não sai daqui"); escape(); count("sondas") }
            // Now and then, wherever he is.
            if chance(0.025 * dt) { escape(); count("sondas") }
        }
    }
}

final class RandomPlayTests: XCTestCase {
    private func words(_ name: String) -> [Double]? {
        let list = (ProcessInfo.processInfo.environment[name] ?? "").split(separator: ",").compactMap { Double($0) }
        return list.count == 3 ? list : nil
    }

    /// Nothing that a player can do closes the game, shows a number that is none, puts him under the ground or holds him for good.
    func testPlayersWhoDoWhateverTheyLike() throws {
        let hunt = words("JOGO"), first = Int(hunt?[0] ?? 3), players = Int(hunt?[1] ?? 1), seconds = hunt?[2] ?? 25
        var all: [String] = []
        let book = try MissionPlayer.book()
        for seed in first..<(first + players) {
            let memory = PhoneMemory(), began = Date()
            let g = try FreePlayer.open(memory, book: book)
            let opened = Date().timeIntervalSince(began)
            if seed % 3 == 0 { g.begin() } else { g.visit(resume: false, now: 1) }
            let p = FreePlayer(g, memory: memory, seed: seed)
            var left = seconds
            while left > 0 {
                p.play(min(left, 420))
                left -= 420
                if left > 0 { try p.reopen(book) }
            }
            try p.reopen(book)
            all += p.found
            print("JOGOU \(seed)", String(format: "%.0f s de jogo em %.0f s, abrir %.1f s, %d passos, andou %.0f m, %d quadras, passo mais lento %.0f ms", p.clock, Date().timeIntervalSince(began), opened, p.steps, p.walked, p.places.count,
                                          p.slowest.time * 1000), "(\(p.slowest.what)) reabriu \(p.reopened)", p.done.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        }
        if hunt == nil { XCTAssertEqual(all.filter { !$0.hasPrefix("LENTO") }, []) }
    }

    /// The probes that find nothing in the players above do find something where there is something.
    func testTheProbesNotice() throws {
        let memory = PhoneMemory(), g = try FreePlayer.open(memory, book: MissionPlayer.book()), p = FreePlayer(g, memory: memory, seed: 1)
        g.visit(resume: false, now: 1)
        p.play(2)
        XCTAssertEqual(p.found, [])
        // A world that stands still holds him.
        g.isWaiting = true
        p.escape(patience: 0.1)
        g.isWaiting = false
        for _ in 0..<2 { p.step(1.0 / 60, GameInput()) }
        XCTAssertTrue(p.found.contains { $0.hasPrefix("PRESO") }, "\(p.found)")
        g.hero.pos = Vec2(g.hero.pos.x + 40, g.hero.pos.z)
        p.step(1.0 / 60, GameInput())
        XCTAssertTrue(p.found.contains { $0.hasPrefix("SALTO") }, "\(p.found)")
        XCTAssertEqual(sick([Mat4(Float4(1, 0, 0, 0), Float4(0, .nan, 0, 0), Float4(0, 0, 1, 0), Float4(0, 0, 0, 1))]), ".0")
    }

    /// What seed 1012 found (JOGO=1012,1,600): climbing at the pier of Tiberias he came out inside a wall, because only the first pier asked whether
    /// there is room for him above, and never left it, not even with the page of the menu that takes him back to firm ground.
    func testWhoeverClimbsOntoAPierCanLeaveIt() throws {
        let memory = PhoneMemory(), g = try FreePlayer.open(memory, book: MissionPlayer.book())
        g.visit(resume: false, now: 1)
        func run(_ s: Double, _ yaw: Double, jumps: Bool = false) { g.yaw = yaw; for f in 0..<Int(s * 30) { var i = GameInput(); (i.moveY, i.run, i.jump) = (1, true, jumps && f % 14 == 4); g.update(1.0 / 30, i, now: 1) } }
        /// How far he comes from there, in sixteen directions, with the jump.
        func reach() -> Double {
            let from = g.hero.pos
            var most = 0.0
            for k in 0..<16 { run(1, Double(k) * .pi / 8, jumps: k % 2 == 1); most = max(most, distance(from, g.hero.pos)); if most > 0.5 { return most } }
            return most
        }
        // Set down where he came out, he cannot walk away. The menu frees him, although nothing of his way there is remembered.
        let top = Vec2(-2536.730, 11753.598)
        g.put(at: top, heading: 0)
        run(0.2, 0)
        XCTAssertFalse(g.canStand(top))
        XCTAssertTrue(g.recover(), g.life.notice)
        XCTAssertTrue(g.canStand(g.hero.pos))
        XCTAssertGreaterThan(reach(), 0.5)
        // Along both sides of the piers nobody comes out where he cannot stand.
        var held: [String] = [], climbs = 0, n = 0
        for port in g.world.ports where Hunt.isWhole || port.site.id.hasSuffix("tiberias") {
            for side in [-1.0, 1] {
                for u in stride(from: 0.5, through: port.length + 0.5, by: 0.25) {
                    n += 1
                    let water = port.point(u, side * 1.9), pier = port.point(u, 0)
                    guard Hunt.takes(n, of: 9), g.world.floor(water.x, water.z) < -0.6, g.canStand(water) else { continue }
                    g.put(at: water, heading: 0)
                    run(0.4, heading(from: water, to: pier))
                    run(2.2, heading(from: water, to: pier), jumps: true)
                    guard g.motion.standing, g.motion.y > 0.2 else { continue }
                    climbs += 1
                    let at = g.hero.pos, y = g.motion.y
                    guard reach() < 0.5 else { continue }
                    held.append(String(format: "%@ u %.2f lado %.0f em (%.3f, %.3f) y %.2f, o menu devolve ", port.site.id, u, side, at.x, at.z, y) + "\(g.recover())")
                }
            }
        }
        tell("CAIS \(climbs) subidas, \(held.count) presas")
        XCTAssertGreaterThan(climbs, 5)
        XCTAssertEqual(held, [])
    }

    /// He plays nonsense in the middle of a step, with everything but the menu. Then somebody who only reads the button goes on, if need be after
    /// leaving the mission and coming back to it, and the step ends.
    func testAMissionGoesOnAfterAnyNonsense() throws {
        let hunt = words("DESVIO"), first = Int(hunt?[0] ?? 7), every = Int(hunt?[1] ?? 1000), seconds = hunt?[2] ?? 8
        let book = try MissionPlayer.book(), all = book.flatMap { e in e.script.passos.indices.map { (e.id, $0) } }
        var stuck: [String] = [], tried = 0, hard = 0
        var p = try MissionPlayer(all[0].0, region: true, isAlone: true)
        for (n, k) in stride(from: first, to: all.count, by: every).enumerated() {
            let (id, i) = all[k]
            if n % 12 == 11 { p = try MissionPlayer(id, region: true, isAlone: true) }
            tell("DESVIO \(k) \(id) \(i + 1)")
            guard p.g.rehearse(id, step: i + 1) else { stuck.append("\(id) \(i + 1) não abre"); continue }
            let step = p.play.step.id, f = FreePlayer(p.g, memory: p.memory, seed: 5000 + k)
            f.hasMenu = false
            f.play(seconds)
            stuck += f.found.filter { !$0.hasPrefix("LENTO") }
            tried += 1
            guard p.isStill(step) else { continue }
            // In that time he may have run three hundred metres away.
            if p.fumble(seconds: 420) || p.obey(seconds: 60) { continue }
            let first = p.whyOpen()
            // The way out that every player has: he leaves the mission and comes back.
            hard += 1
            p.g.leaveEpisode()
            p.run(2)
            XCTAssertTrue(p.g.playEpisode(id, resumes: true))
            if p.fumble(seconds: 200) || p.obey(seconds: 60) { tell("DURO \(k) \(id)/\(step): só depois de sair da missão e voltar; antes: \(first)"); continue }
            let second = p.whyOpen()
            // The other one: he closes the game and opens it again.
            _ = p.g.checkpoint(now: 2)
            let q = try MissionPlayer(id, memory: p.memory, resumes: true, region: true, isAlone: true)
            let opened = !q.isStill(step) || q.fumble(seconds: 200) || q.obey(seconds: 60)
            // The same step in a game that nobody touched, to know whether it was the nonsense.
            let alone = try MissionPlayer(id, step: i + 1, region: true, isAlone: true).fumble(seconds: 200)
            stuck.append("SEM FIM \(k) \(id)/\(step), jogo reaberto \(opened ? "termina" : "TAMBÉM NÃO: \(q.whyOpen())"), jogo limpo \(alone ? "termina" : "não termina") | na hora: \(first) | depois de sair e voltar: \(second)")
            tell("ACHADO " + stuck.last!)
            p = try MissionPlayer(id, region: true, isAlone: true)
        }
        print("DESVIOS \(tried) passos de missão, \(hard) só depois de sair e voltar,", stuck.count, "achados")
        if hunt == nil { XCTAssertEqual(stuck, []) }
    }

    /// The court of the Temple is a game of its own.
    func testWhoeverRunsWildInTheTemple() throws {
        let hunt = words("PATIO"), first = Int(hunt?[0] ?? 1), players = Int(hunt?[1] ?? 1), seconds = hunt?[2] ?? 90
        let data = try JSONDecoder().decode(TempleData.self, from: Repo.data("src/data/templo.json"))
        var all: [String] = [], over = 0
        for seed in first..<(first + players) {
            let g = TempleSimulation(data, save: Save(now: 0, id: "teste"))
            if let glb = try? Repo.data("ios/oficina-privada/molde/heroi.glb") { _ = g.wear(try SkinnedModel(glb: glb), walks: try Walks.library.get()) }
            let sound = Soundscape(rate: 48000, habitats: [])
            var dice = PlayerDice(UInt64(seed) &* 104_729 &+ 5), clock = 0.0, left = 0.0, turn = 0.0, stick = Vec2(0, 0), dt = 1.0 / 60, looked = 0.0, known: Set<String> = []
            var tried: [(at: Vec2, time: Double)] = []
            for _ in 0..<5 { _ = dice.next(in: 0...1) }
            func chance(_ p: Double) -> Bool { dice.next(in: 0...1) < p }
            func note(_ kind: String, _ what: String) {
                guard known.insert(kind + what.prefix(24)).inserted else { return }
                all.append("\(kind) | semente \(seed) aos " + String(format: "%.2f s em (%.2f, %.2f)", clock, g.hero.pos.x, g.hero.pos.z) + " | \(what) | missão \(g.state.mission) \(g.state.phase) botão \(g.actionLabel ?? "-")")
                tell("ACHADO PATIO " + all.last!)
            }
            func move(_ i: GameInput) {
                g.update(dt, i, now: 1000 * clock)
                sound.play(g.cues)
                let eye = g.camera(aspect: seed % 2 == 0 ? 0.46 : 2.17), p = g.hero.pos
                clock += dt
                if ![p.x, p.z, g.yaw, g.pitch, g.facing, g.hero.heading, eye.eye.x, eye.eye.y, eye.eye.z, eye.target.x, eye.target.y, eye.target.z, eye.fov].allSatisfy(\.isFinite) { note("NUMERO", "ele ou a câmera") }
                if let guide = g.guide, !(abs(guide.bearing) < 1e9) { note("NUMERO", "guia") }
                if !g.court.canStand(p) { note("DENTRO", "onde ninguém pode estar") }
                looked -= dt
                if looked <= 0 {
                    looked = 1.5
                    if let bad = sick(g.joints) { note("NUMERO", "juntas" + bad) }
                    if let bad = sick(Mirror(reflecting: g.people).children.map(\.value)) { note("NUMERO", "pessoas" + bad) }
                    _ = (g.counter, g.actionLabel, g.showsHero(aspect: 0.46), g.isSpeaking, g.mission)
                }
            }
            g.begin()
            while clock < seconds, !g.isOver {
                left -= dt
                if left <= 0 {
                    (left, turn) = (dice.next(in: 0.05...3), chance(0.5) ? dice.next(in: -3...3) : 0)
                    let a = chance(0.6) ? dice.next(in: -0.5...0.5) : dice.next(in: -3.2...3.2)
                    stick = chance(0.1) ? Vec2(0, 0) : Vec2(sin(a), cos(a))
                    if chance(0.1) { dt = FreePlayer.tempos[Int(dice.next(in: 0...8.99))] }
                    if chance(0.3) { g.faceGuide() }
                }
                var i = GameInput()
                (i.moveX, i.moveY, i.run) = (stick.x, stick.z, chance(0.8))
                i.lookX = turn * dt * 100
                i.action = chance(2 * dt)
                i.jump = chance(dt)
                i.actionHeld = chance(0.5)
                if chance(0.02 * dt) { g.askToLeave() }
                if g.journey != nil, chance(0.7 * dt) { g.stay() }
                move(i)
                if g.journey != nil { tried = [] }
                tried.append((g.hero.pos, clock))
                tried.removeAll { clock - $0.time > 25 }
                if g.state.phase == .play, let from = tried.first, clock - from.time > 24, !tried.contains(where: { distance($0.at, from.at) > 0.5 }) { note("PRESO", "25 s sem sair de 0,5 m"); tried = [] }
            }
            if g.isOver { over += 1 }
            print("PATIO \(seed)", String(format: "%.0f s", clock), "missão \(g.state.mission)", g.isOver ? "até o fim" : "aberta")
        }
        print("PATIO \(over) de \(players) até o fim")
        if hunt == nil { XCTAssertEqual(all, []) }
    }
}

private extension MissionPlayer {
    /// He does what the words on the screen say: he goes near, stands still, and waits.
    func obey(seconds: Double) -> Bool {
        let id = stepID, end = g.time + seconds
        var turn = 0
        while isStill(id), g.time < end {
            turn += 1
            if let at = play.goal { go(to: at, within: turn % 2 == 0 ? 7 : 1, seconds: 12) { !self.isStill(id) } }
            run(5) { !self.isStill(id) }
        }
        return !isStill(id)
    }

    /// Why the step does not end: where he is, where it goes on, whether there is a way, and what lies there.
    func whyOpen() -> String {
        guard let p = g.episodes?.play, let ground = g.stage?.ground else { return "sem missão" }
        func short(_ v: Vec2) -> String { String(format: "(%.2f, %.2f)", v.x, v.z) }
        let me = g.hero.pos
        var s = "ele \(short(me)) y \(String(format: "%.2f", g.motion.y)) livre \(ground.isFree(me)) casa \(g.world.physics.home(at: me)?.id ?? -1)"
        s += " mão \(g.objects?.hands.carried.map { "\(g.objects![$0].kind) \($0)" } ?? "-") botão \(g.target?.label ?? "-") dica “\(p.hint)”"
        s += " leva \(g.carrying) entrega \(g.market?.destination.map { "\($0.name) a \(Int(distance(me, $0.approach))) m" } ?? "-") bancada \(g.handwork?.inHands.map { "\($0)" } ?? "-") aviso “\(g.life.notice)”"
        if let at = p.goal {
            let way = FootpathSearch(ground.mesh, from: ground.standing(near: me), to: at).finish().points
            s += " meta \(short(at)) a \(String(format: "%.1f", distance(at, me))) m, livre \(ground.isFree(at)), casa \(g.world.physics.home(at: at)?.id ?? -1), caminho \(way.count) pontos até \(way.last.map { String(format: "%.2f m dela", distance($0, at)) } ?? "-")"
            let near = (g.objects?.current ?? []).filter { distance(Vec2($0.position.x, $0.position.z), at) < 1.2 }.prefix(5)
            s += " coisas " + near.map { "\($0.kind) \($0.index) y \(String(format: "%.2f", $0.position.y - g.world.floor($0.position.x, $0.position.z)))\($0.isBroken ? " quebrado" : "")" }.joined(separator: ", ")
        } else { s += " sem meta" }
        s += " gente " + (g.stage?.people ?? []).filter { distance($0.pos, me) < 3 && !$0.isLeaving }.prefix(8).map { "\($0.name) a \(String(format: "%.1f", distance($0.pos, me)))" }.joined(separator: ", ")
        // Whether he can move at all from where he is, in twelve directions, with the jump.
        let far = (0..<12).map { k -> Double in
            let from = g.hero.pos
            var most = 0.0
            g.yaw = Double(k) * .pi / 6
            for f in 0..<45 { var i = GameInput(); (i.moveY, i.run, i.jump) = (1, true, f % 15 == 6); g.update(1.0 / 30, i, now: 1); most = max(most, distance(from, g.hero.pos)) }
            return (most * 10).rounded() / 10
        }
        s += " nada \(g.motion.swimming) pulo \(g.jumpLabel ?? "-") anda \(far)"
        return s + " portas " + g.world.physics.homesNear(me).map { "\($0.id) \(g.world.physics.doors[$0.id].map { "\($0.leaf)" } ?? "-")" }.prefix(3).joined(separator: ", ")
    }
}

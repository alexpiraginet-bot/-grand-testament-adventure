// What goes on around and after the missions: the region and its places, the way back, the teaching and the reading.
import Foundation

public final class Story {
    public enum Event: Equatable, Sendable { case line(Fala), done, found(Place), begin }

    public private(set) var roam = FreeRoam()
    public private(set) var region: Region
    public private(set) var teaching: Teaching
    public let reading: BibleReading
    public let home: String?
    let place: TeachingPlace?, lesson: TeachingData?
    private let epilogue: Fala?, lines: [Fala], back: Vec2
    /// How long the verse about the next place stays on screen.
    private var announceLeft = 0.0
    /// The place just found, for six seconds.
    public private(set) var found: Place?
    private var foundLeft = 0.0

    private let store: KeyValueStore?
    private let id: String

    init(_ world: Cafarnaum, bible: BibleData, lesson: TeachingData?, place: TeachingPlace?, save id: String, store: KeyValueStore?, margin: Double) {
        let ep = world.episode
        region = Region(world.terrain, ep, margin: margin)
        region.restore(store.flatMap { try? $0.getItem(Region.key) })
        home = region.places.first { $0.origin == .source }?.name
        let lines = lesson?.lines ?? []
        let staged = place != nil && !lines.isEmpty
        (self.place, self.lesson, self.lines) = (staged ? place : nil, staged ? lesson : nil, lines)
        reading = BibleReading(ep, goals: world.goals, home: home, data: bible, teaching: staged ? lesson : nil)
        epilogue = FreeRoam.epilogue(ep)
        back = WorldMeta.point(world.terrain.meta.points.start)
        (self.id, self.store) = (id, store)
        teaching = Teaching(saved: nil)
        teaching = Teaching(saved: record()?.encounters[Self.lessonID]?.stage)
    }

    /// The clauses are on screen: the button waits.
    var isSpeaking: Bool { roam.phase == .line || teaching.phase == .line || announceLeft > 0 }
    var offersTeaching: Bool { roam.phase == .free && teaching.phase == .ready }
    /// The line of Scripture on screen now.
    public var line: Fala? { roam.line ?? teaching.line }

    /// After the last mission: the way back first.
    func explore() { roam.start(epilogue) }
    func openRegion() { roam.open() }
    /// The episode starts again; places and teaching stay as facts.
    func restart() { roam = FreeRoam(); announceLeft = 0; teaching = Teaching(saved: teaching.stage) }

    func step(_ pos: Vec2, teach: Bool, dt: Double, now: Double) -> [Event] {
        var events: [Event] = []
        foundLeft = max(0, foundLeft - dt)
        if foundLeft == 0 && found != nil { found = nil }
        for e in roam.step(epilogue, home: back, pos: pos, dt: dt) {
            if case .line(let f) = e { events.append(.line(f)) } else { events.append(.done) }
        }
        if roam.phase == .free, let place {
            announceLeft = max(0, announceLeft - dt)
            for e in teaching.open() + teaching.step(place.at, lines, pos: pos, action: teach, dt: dt) {
                switch e {
                case .begin: events.append(.begin); keep(now)
                case .line(let f): events.append(.line(f))
                case .done:
                    events.append(.done)
                    announceLeft = readingTime(lesson?.depois.texto ?? "")
                    keep(now)
                case .arrived, .left, .interrupted: break
                }
            }
        }
        let fresh = region.discover(pos)
        if let last = fresh.last {
            (found, foundLeft) = (last, 6)
            try? store?.setItem(Region.key, region.record)
            events += fresh.map(Event.found)
        }
        return events
    }

    // MARK: What was lived, in the format of src/world-state.ts

    private static let lessonID = "ensino-cafarnaum"
    private struct Encounter: Codable { let stage: String; let at: Double }
    private struct Record: Codable { let v: Int; let saveId, contentRevision: String; var encounters: [String: Encounter] }
    private var key: String { "gta:world-state:v1:" + id }

    private func record() -> Record? {
        guard let text = store.flatMap({ try? $0.getItem(key) }), text.utf8.count <= 65536,
              let r = try? JSONDecoder().decode(Record.self, from: Data(text.utf8)), r.v == 1, r.saveId == id else { return nil }
        return r
    }

    private func keep(_ now: Double) {
        guard let store, let stage = teaching.stage else { return }
        // A record that this version cannot read is not replaced.
        if (try? store.getItem(key)) != nil && record() == nil { return }
        var r = record() ?? Record(v: 1, saveId: id, contentRevision: "cafarnaum-r15", encounters: [:])
        let was = r.encounters[Self.lessonID]?.stage
        if was == stage || was == "completed" { return }
        r.encounters[Self.lessonID] = Encounter(stage: stage, at: now)
        guard let data = try? JSONEncoder().encode(r) else { return }
        try? store.setItem(key, String(decoding: data, as: UTF8.self))
    }

    // MARK: The interface

    /// Nil while the missions are being played.
    public func view(_ pos: Vec2) -> StoryView? {
        guard roam.phase != .off else { return nil }
        let next = roam.phase == .free ? region.nearestUnfound(pos) : nil
        let count = "Lugares encontrados: \(region.found.count) de \(region.places.count)."
        let all = "Todos os \(region.places.count) lugares desta região foram encontrados."
        let nearest = next.map { "\(count) O mais próximo por encontrar fica a \(Region.wind($0.place.at.x - pos.x, $0.place.at.z - pos.z))." } ?? all
        if roam.phase == .free, let place, let lesson, var v = teaching.view(place, lesson, pos),
           teaching.phase == .line || teaching.phase == .ready || announceLeft > 0 || (v.distance ?? .infinity) < 185 {
            if announceLeft <= 0 { v.announce = nil }
            if teaching.phase == .walk, (v.distance ?? 0) > 30 { v.guidance = nearest }
            return v
        }
        var v = StoryView()
        if roam.phase == .free {
            v.objective = next == nil ? "Explore a região" : "Encontre os lugares da região"
            v.goal = next?.place.at
            v.distance = next?.distance
            v.narrative = "O episódio termina aqui. A região continua aberta para caminhar."
            v.guidance = nearest
        } else {
            v.objective = "Volte a \(home ?? "onde a caminhada começou")"
            v.goal = back
            v.distance = distance(pos, back)
            v.line = roam.line
            v.narrative = "Os que foram chamados agora caminham com ele. A trilha sobe de volta à vila."
            v.guidance = "Suba pela trilha até as casas."
        }
        return v
    }
}

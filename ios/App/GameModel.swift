import GTACore
import Metal
import Observation
import UIKit

/// What the interface shows. It is only replaced when something in it changes.
struct HUDState: Equatable {
    var objective = "", counter = "", narrative = "", hint = "", notice = ""
    var distance: Int?
    /// Direction of the goal from straight ahead, in steps of 5 degrees.
    var bearing = 0
    var line: Fala?
    /// What somebody said in the street, never a quotation.
    var talk: SpokenLine?
    var action: String?
    /// The same button could do something else here.
    var hasChoice = false
    /// House, time of day and coins, then what is in the bag. Empty when none of it matters.
    var house = "", bag = ""
    var work = "", workDone = 0.0
    /// Metres and direction to the stall that waits for the jar.
    var delivery: Int?
    var deliveryBearing = 0
    var actionSymbol = "hand.tap.fill"
    var jump = "Pular"
    var finished = false
}

struct StickView: Equatable {
    var origin: CGPoint
    var knob: CGSize
}

/// Launch arguments used by the workflow and for measuring. None of them changes what is saved in a normal launch.
struct Diagnostics {
    private static let arguments = ProcessInfo.processInfo.arguments
    /// The world alone, labelled on screen, for machines that do not have the private mesh.
    static let withoutHero = arguments.contains("-diagnostico-sem-heroi")
    /// Starts at once and saves nothing, so a test never touches the player's journey.
    static let isActive = withoutHero
    /// Walks the mission route by itself, only together with the argument above.
    static let walksRoute = withoutHero && arguments.contains("-diagnostico-rota")
    /// `-diagnostico-em x,z,rumo` starts the world alone at a place, to compare the same picture between versions.
    static let place: (pos: Vec2, heading: Double)? = arguments.firstIndex(of: "-diagnostico-em").flatMap {
        let n = arguments.indices.contains($0 + 1) ? arguments[$0 + 1].split(separator: ",").compactMap { Double($0) } : []
        return withoutHero && n.count == 3 ? (Vec2(n[0], n[1]), n[2]) : nil
    }
    /// `-diagnostico-hora sunset` starts the world alone at that time of day, with the lamps of the houses lit.
    static let period: SunPeriod? = withoutHero ? arguments.firstIndex(of: "-diagnostico-hora")
        .flatMap { arguments.indices.contains($0 + 1) ? SunPeriod(rawValue: arguments[$0 + 1]) : nil } : nil
    static let measures = arguments.contains("-medir")
    /// `-qualidade 0…3` forces a level.
    static let tier: QualityTier? = arguments.firstIndex(of: "-qualidade")
        .flatMap { arguments.indices.contains($0 + 1) ? Int(arguments[$0 + 1]) : nil }
        .flatMap(QualityTier.init(rawValue:))
}

private final class DefaultsStore: KeyValueStore {
    func getItem(_ key: String) -> String? { UserDefaults.standard.string(forKey: key) }
    func setItem(_ key: String, _ value: String) { UserDefaults.standard.set(value, forKey: key) }
    func removeItem(_ key: String) { UserDefaults.standard.removeObject(forKey: key) }
}

@MainActor @Observable
final class GameModel {
    enum Stage: Equatable { case loading, start, playing, failed(String) }

    private(set) var stage = Stage.loading
    private(set) var hud = HUDState()
    private(set) var stick: StickView?
    /// Centre of the resting stick, from the bottom left corner of the safe area.
    var stickRest = CGPoint(x: 88, y: 700)
    private(set) var measure = ""
    private(set) var savingWorks = true
    private(set) var resumable = false
    var endDismissed = false
    private(set) var assets: SceneAssets?

    @ObservationIgnored private var game: GameSimulation?
    @ObservationIgnored private var input = GameInput()
    @ObservationIgnored private let store = LocalSaveStore(Diagnostics.isActive ? nil : DefaultsStore())
    @ObservationIgnored private var sinceSave = 0.0
    @ObservationIgnored private var narrativeLeft = 0.0
    @ObservationIgnored private var narratedMission = -1

    private struct Loaded: @unchecked Sendable { let game: GameSimulation; let assets: SceneAssets; let writable: Bool }
    private static var now: Double { (Date().timeIntervalSince1970 * 1000).rounded() }

    var episodeTitle: String { game?.world.episode.titulo ?? "" }
    var episodeReference: String { game?.world.episode.ref_pt ?? "" }

    func load() async {
        stage = .loading
        var save = store.load(now: Self.now)
        if let place = Diagnostics.place {
            save.current = SavedPlace(episode: "mc-pescadores", mission: 0, pos: place.pos, heading: place.heading)
        }
        let writable = Diagnostics.isActive ? false : store.ensureProfile(save)
        do {
            let loaded = try await Task.detached(priority: .userInitiated) { [save] in
                guard let device = MTLCreateSystemDefaultDevice() else { throw LoadError("Este aparelho não oferece Metal.") }
                let hero = Diagnostics.withoutHero ? nil : try Resource.hero()
                let scenery = try Resource.scenery()
                let world = try Cafarnaum(meta: Resource.data("cafarnaum.json"), heights: Resource.data("cafarnaum-heights.json"),
                                          episode: Resource.data("mc-pescadores.json"), scenery: scenery)
                let settings = QualitySettings(Diagnostics.tier ?? QualityTier(appleFamily: Self.family(of: device)))
                let catalog = try PersonCatalog(json: Resource.data("portraits.json"))
                let objects = ObjectPhysics(land: world.physics, layout: try ObjectLayout.cafarnaum(), budget: .phone)
                let assets = try SceneAssets(device: device, settings: settings, world: world, scenery: scenery, objects: objects, catalog: catalog, hero: hero)
                let streets = try StreetPlan(json: Resource.data("ruas.json"), terrain: world.terrain, homes: world.homes, routes: world.routes)
                let people = Townspeople(streets, catalog: catalog, physics: world.physics, activity: settings.tier >= .ultra ? .high : .light)
                people.portraits = assets.people.portraits
                let village: KeyValueStore? = writable ? DefaultsStore() : nil
                let game = GameSimulation(world, save: save, objects: objects, people: people, village: village)
                if let period = Diagnostics.period { game.life.show(period) }
                return Loaded(game: game, assets: assets, writable: writable)
            }.value
            game = loaded.game
            assets = loaded.assets
            savingWorks = loaded.writable
            resumable = loaded.game.missions.phase != .intro || save.current != nil
            stage = .start
            if Diagnostics.isActive { begin() }
        } catch {
            stage = .failed(error.localizedDescription)
        }
    }

    private nonisolated static func family(of device: MTLDevice) -> Int {
        // Raw values, so the newest family also works with an older SDK.
        for n in stride(from: 10, through: 6, by: -1) {
            if let f = MTLGPUFamily(rawValue: 1000 + n), device.supportsFamily(f) { return n }
        }
        return 5
    }

    // MARK: Play

    func begin() {
        game?.begin()
        stage = .playing
    }

    func startOver() {
        game?.restart(now: Self.now)
        narratedMission = -1
        endDismissed = false
        stage = .playing
        writeSave()
    }

    /// The renderer asks for one frame at a time, on the main thread.
    func frame(_ dt: Double, portrait: Bool) -> FrameState? {
        guard let game, let objects = game.objects, let people = game.people else { return nil }
        if stage == .playing || game.missions.phase == .intro {
            if Diagnostics.walksRoute { followRoute(game) }
            let events = game.update(dt, stage == .playing ? input : GameInput(), now: Self.now)
            input.lookX = 0
            input.lookY = 0
            input.jump = false
            input.action = false
            sinceSave += dt
            if events.contains(where: { if case .missionDone = $0 { return true } else { return false } }) || sinceSave > 10 { writeSave() }
            refresh(game, dt)
        }
        let doors = game.world.homes.compactMap { h -> Obstacle? in
            distance(Vec2(h.plan.x, h.plan.z), game.hero.pos) < 70 ? game.world.physics.doors[h.id]?.leaf : nil
        }
        return FrameState(camera: game.camera(portrait: portrait), time: game.time,
                          hero: (Point3(x: game.hero.pos.x, y: game.motion.y, z: game.hero.pos.z), game.hero.heading, game.walkTime, game.walkWeight),
                          doors: doors, rings: game.contacts.rings, objects: objects, people: people,
                          light: game.light, life: game.life)
    }

    private func followRoute(_ game: GameSimulation) {
        guard game.missions.phase == .play else { return }
        let goal = game.world.goals[game.missions.mission].at
        let route = Journey.route(game.world.routes, player: game.hero.pos, goal: goal)
        let next = route.first { distance($0, game.hero.pos) > 2 } ?? goal
        let turn = heading(from: game.hero.pos, to: next) - game.yaw
        game.yaw += atan2(sin(turn), cos(turn)) * 0.08
        input.moveY = 1
    }

    private func refresh(_ game: GameSimulation, _ dt: Double) {
        let s = game.missions, episode = game.world.episode, away = game.distanceToGoal
        var h = HUDState()
        let playing = s.phase == .play || s.phase == .line
        if playing {
            if s.mission != narratedMission { narratedMission = s.mission; narrativeLeft = readingTime(Journey.narrative(s.mission)) }
            narrativeLeft = max(0, narrativeLeft - dt)
            h.objective = episode.missoes[s.mission].objetivo
            h.distance = away.map { Int($0.rounded()) }
            h.bearing = Int(((game.goalBearing ?? 0) * 180 / .pi / 5).rounded()) * 5
            h.hint = Journey.hint(s, distance: away)
            if narrativeLeft > 0 && s.line == nil { h.narrative = Journey.narrative(s.mission) }
        }
        h.counter = "\(episode.contador.rotulo) \(s.filled)/\(episode.counterTotal)"
        h.notice = game.notice.isEmpty ? Journey.sceneNotice(s, distance: away) : game.notice
        h.line = s.line
        h.finished = s.phase == .done
        h.talk = game.talk.current
        h.action = game.target?.label
        h.hasChoice = game.hasChoice
        showHousehold(game, &h)
        h.actionSymbol = switch game.action {
        case .call, .passage: "hand.wave.fill"
        case .openDoor, .closeDoor: "door.left.hand.open"
        case .talk: "bubble.left.fill"
        case .gift: "gift.fill"
        case .fillAtShore: "drop.fill"
        case .fixture(let kind, _):
            switch kind {
            case .water: "drop.fill"
            case .oven, .lamp: "flame.fill"
            case .mat: "moon.fill"
            case .grain, .mill: "hand.tap.fill"
            }
        case .station: "basket.fill"
        case .object, nil: "hand.tap.fill"
        }
        switch game.motion.button {
        case .jump: h.jump = "Pular"
        case .swim: h.jump = "Nadar"
        case .climb: h.jump = "Subir"
        }
        if h != hud { hud = h }
    }

    /// As src/village-hud.ts: in a house, at work, at something of the village or with a jar to deliver.
    private func showHousehold(_ game: GameSimulation, _ h: inout HUDState) {
        let life = game.life, home = game.world.physics.home(at: game.hero.pos)
        let near = switch game.action {
        case .fixture, .station, .gift, .fillAtShore: true
        default: false
        }
        if let goal = game.market?.destination {
            let to = Vec2(goal.x, goal.z), turn = heading(from: game.hero.pos, to: to) - game.yaw
            h.delivery = Int(distance(game.hero.pos, to).rounded())
            h.deliveryBearing = Int((atan2(sin(turn), cos(turn)) * 180 / .pi / 5).rounded()) * 5
        }
        guard home != nil || life.job != nil || near || h.delivery != nil else { return }
        let coins = life.trade.coins, place = home.map { "Casa \($0.id + 1)" } ?? "Cafarnaum"
        h.house = "\(place) · \(life.period.label) · \(coins) \(coins == 1 ? "moeda" : "moedas")"
        h.bag = "Grãos \(life.bag.grain)   Água \(life.bag.water)   Farinha \(life.bag.flour)   Pão \(life.bag.bread)"
        if life.trade.figs > 0 { h.bag += "   Figos \(life.trade.figs)" }
        if let job = life.job {
            h.work = job.kind == .mill ? "Moendo os grãos" : "Assando o pão"
            h.workDone = ((1 - job.remaining / job.kind.seconds) * 50).rounded() / 50
        }
    }

    // MARK: Saving

    func leaving() {
        release()
        input.actionHeld = false
        game?.objects?.hands.cancelPress()
        writeSave()
    }

    private func writeSave() {
        sinceSave = 0
        guard let game, savingWorks, stage == .playing else { return }
        if !store.write(game.checkpoint(now: Self.now)) { savingWorks = false }
    }

    // MARK: Touch

    func jump() { input.jump = true }
    func act() { input.action = true }
    func switchAction() { game?.switchTarget() }
    /// The finger is on the action button. Holding it throws what he carries.
    func holdAction(_ down: Bool) { input.actionHeld = down }

    func moveStick(origin: ScreenPoint, touch: ScreenPoint) {
        let s = Joystick.vector(origin: origin, touch: touch)
        input.moveX = s.x
        input.moveY = s.y
        input.run = s.run
        stick = StickView(origin: CGPoint(x: origin.x, y: origin.y), knob: CGSize(width: s.knob.x, height: s.knob.y))
    }

    func release() {
        input.moveX = 0
        input.moveY = 0
        input.run = false
        if stick != nil { stick = nil }
    }

    func look(_ dx: Double, _ dy: Double) {
        guard stage == .playing else { return }
        input.lookX += dx
        input.lookY += dy
    }

    func measured(gpu: Double, fps: Double, size: (width: Int, height: Int), tier: QualityTier) {
        measure = String(format: "%.0f FPS · GPU %.1f ms · %d×%d · %@", fps, gpu, size.width, size.height, String(describing: tier))
    }
}

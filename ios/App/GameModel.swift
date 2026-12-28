import GTACore
import MetalKit
import Observation
import UIKit

/// What the interface shows. It is only replaced when something in it changes.
struct HUDState: Equatable {
    var objective = "", counter = "", narrative = "", hint = "", notice = ""
    var distance: Int?
    /// Direction of the goal from straight ahead, in steps of 5 degrees.
    var bearing = 0
    var line: Fala?
    /// A place of the region that he has just reached.
    var found = ""
    /// Metres and direction to the place he marked on the map.
    var mark = "", markDistance = 0, markBearing = 0
    /// What somebody said in the street, never a quotation.
    var talk: SpokenLine?
    /// The boat and how fast it goes, over the title.
    var activity = ""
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
    /// The walk by itself: it goes on, it can be made faster and it is fast now.
    var walking = false, canHaste = false, isHasty = false
    /// The panel of the mission: its number, how many there are, how much of them is done and who goes with him.
    var step = 0, steps = 0, progress = 0.0, isDone = false, disciples: [Bool] = []
    var place = "", coordinates = "", reference = ""
    /// The title of the passage is on the screen.
    var isOpening = false
    /// He sleeps: how dark it is between the room and the sky, the hour that goes by and the day it belongs to.
    var isAsleep = false, veil = 0.0, night = "", day = ""
    /// The passage that he lives now.
    var title = ""
    struct Choice: Equatable, Identifiable { let id, label: String }
    var choices: [Choice] = []
    /// The button of the gestures is there. What stands in its fan is known while that is open.
    var canGesture = false
    struct Gesture: Equatable, Identifiable {
        let id: FreeGesture
        /// Why he cannot do it now, or nothing.
        let refusal: String, isOn: Bool
    }
    var gestures: [Gesture] = []
    var ending: EpisodeEnding?
}

/// What the pages of the menu show, read once when it opens and after each change.
struct Journal: Equatable {
    struct Item: Equatable, Identifiable { let id, name: String; let count: Int }
    var objective = "", guidance = "", period = ""
    var places = 0, delivered = 0
    var bag: [Item] = []
    /// The errands between the towns. Nil outside free exploration.
    var errand: JourneyView?
    var isVisiting = false
}

/// The way on foot to the marked place, as the map tells it.
struct WayState: Equatable {
    var isPending = false, canFollow = false
    var metres: Double?
    var points: [Vec2] = []
    var block: String?

    init() {}
    init(_ game: GameSimulation) {
        (isPending, canFollow, metres, block) = (game.isFindingPath, game.canFollow, game.pathLength, game.walkBlock)
        points = game.pin == nil ? [] : game.wholePath
    }
}

/// Launch arguments used by the workflow and for measuring. None of them changes what is saved in a normal launch.
/// The build of the store hears none of them, nor does the one for TestFlight.
struct Diagnostics {
    #if LOJA
    private static let arguments: [String] = []
    #else
    private static let arguments = ProcessInfo.processInfo.arguments
    #endif
    /// The world alone, labelled on screen, for machines that do not have the private mesh.
    static let withoutHero = arguments.contains("-diagnostico-sem-heroi")
    /// Starts at once and saves nothing, so a test never touches the player's journey.
    static let isActive = withoutHero
    /// `-diagnostico-espera` stays on the first page, with the world behind it as it is for a saved game.
    static let waits = withoutHero && arguments.contains("-diagnostico-espera")
    /// Walks the mission route by itself, only together with the argument above.
    static let walksRoute = withoutHero && arguments.contains("-diagnostico-rota")
    /// `-diagnostico-visita` opens the free exploration of the region instead of the mission.
    static let visits = withoutHero && arguments.contains("-diagnostico-visita")
    /// `-diagnostico-em x,z,rumo` starts the world alone at a place, to compare the same picture between versions.
    static let place: (pos: Vec2, heading: Double)? = arguments.firstIndex(of: "-diagnostico-em").flatMap {
        let n = arguments.indices.contains($0 + 1) ? arguments[$0 + 1].split(separator: ",").compactMap { Double($0) } : []
        return withoutHero && n.count == 3 ? (Vec2(n[0], n[1]), n[2]) : nil
    }
    /// `-diagnostico-missao 1` starts there with this step of the episode, those before it done.
    static let mission = withoutHero ? arguments.firstIndex(of: "-diagnostico-missao").flatMap { arguments.indices.contains($0 + 1) ? Int(arguments[$0 + 1]) : nil } ?? 0 : 0
    /// `-diagnostico-hora sunset` starts the world alone at that time of day, with the lamps of the houses lit.
    static let period: SunPeriod? = withoutHero ? arguments.firstIndex(of: "-diagnostico-hora")
        .flatMap { arguments.indices.contains($0 + 1) ? SunPeriod(rawValue: arguments[$0 + 1]) : nil } : nil
    /// `-diagnostico-hora 13.5` starts at that hour and lets the day go on. Without a number the light stands still, for pictures that can be compared.
    static let hour: Double? = withoutHero ? arguments.firstIndex(of: "-diagnostico-hora")
        .flatMap { arguments.indices.contains($0 + 1) ? Double(arguments[$0 + 1]) : nil } : nil
    /// `-diagnostico-tempo squall` keeps this weather: fair, windy, overcast, rain or squall.
    static let weather: Weather? = withoutHero ? arguments.firstIndex(of: "-diagnostico-tempo")
        .flatMap { arguments.indices.contains($0 + 1) ? Weather(rawValue: arguments[$0 + 1]) : nil } : nil
    /// `-diagnostico-menu Mapa` opens a page of the menu.
    static let page: MenuPage? = withoutHero ? arguments.firstIndex(of: "-diagnostico-menu")
        .flatMap { arguments.indices.contains($0 + 1) ? MenuPage(rawValue: arguments[$0 + 1]) : nil } : nil
    /// `-diagnostico-usar "Pegar jarro|Arremessar"` presses the button for these labels, one after the other. `Pousar+` holds it, which throws;
    /// `Impor as mãos+7` holds it for seven seconds.
    static let uses: [String] = withoutHero ? arguments.firstIndex(of: "-diagnostico-usar")
        .flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1].split(separator: "|").map(String.init) : nil } ?? [] : []
    /// `-diagnostico-templo` opens the court of the Temple at once, at the place of `-diagnostico-em` when there is one.
    static let entersTemple = withoutHero && arguments.contains("-diagnostico-templo")
    /// The film and the way down from the clouds. The world alone has them with `-diagnostico-abertura`; `-diagnostico-sem-abertura` begins at once.
    static let opens = !arguments.contains("-diagnostico-sem-abertura") && (!withoutHero || arguments.contains("-diagnostico-abertura"))
    /// `-diagnostico-passos-antigos` lets the people walk by the formulas of the web version, to compare.
    static let oldSteps = arguments.contains("-diagnostico-passos-antigos")
    /// `-diagnostico-episodio mc-sogra:3` opens this mission at its third step.
    static let episode: (id: String, step: Int)? = withoutHero ? arguments.firstIndex(of: "-diagnostico-episodio").flatMap {
        let bits = arguments.indices.contains($0 + 1) ? arguments[$0 + 1].split(separator: ":").map(String.init) : []
        return bits.isEmpty ? nil : (bits[0], bits.count > 1 ? Int(bits[1]) ?? 1 : 1)
    } : nil
    /// `-diagnostico-cura blind,2.5` puts him at that distance from somebody with this trouble, face to face. `porta` with the hour
    /// `sunset` brings the town to the door of Simon.
    static let healing: (ailment: String, far: Double)? = withoutHero ? arguments.firstIndex(of: "-diagnostico-cura").flatMap {
        let bits = arguments.indices.contains($0 + 1) ? arguments[$0 + 1].split(separator: ",").map(String.init) : []
        return bits.isEmpty ? nil : (bits[0], bits.count > 1 ? Double(bits[1]) ?? 2 : 2)
    } : nil
    static let measures = arguments.contains("-medir")
    /// The line of measures is for testing. The build of the App Store has neither the switch nor the line, also where TestFlight left it on.
    #if LOJA && !TESTE
    static let offersMeasures = false
    #else
    static let offersMeasures = true
    #endif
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

/// Choices of the menu. A diagnostic launch reads the defaults and changes nothing.
private enum Preferences {
    private static let store: UserDefaults? = Diagnostics.isActive ? nil : .standard
    static var sound: Bool {
        get { store?.object(forKey: "gta:ios:som") as? Bool ?? true }
        set { store?.set(newValue, forKey: "gta:ios:som") }
    }
    static var sensitivity: Double {
        get { clamp(store?.object(forKey: "gta:ios:camera") as? Double ?? 100, 40, 200) }
        set { store?.set(newValue, forKey: "gta:ios:camera") }
    }
    static var weather: String {
        get { store?.string(forKey: "gta:ios:tempo") ?? "" }
        set { store?.set(newValue, forKey: "gta:ios:tempo") }
    }
    static var dayPasses: Bool {
        get { store?.object(forKey: "gta:ios:dia") as? Bool ?? (!Diagnostics.isActive || Diagnostics.hour != nil) }
        set { store?.set(newValue, forKey: "gta:ios:dia") }
    }
    static var measures: Bool {
        get { Diagnostics.offersMeasures && store?.bool(forKey: "gta:ios:medidas") ?? false }
        set { store?.set(newValue, forKey: "gta:ios:medidas") }
    }
    static var drawsOut: Bool {
        get { store?.object(forKey: "gta:ios:desfoque") as? Bool ?? true }
        set { store?.set(newValue, forKey: "gta:ios:desfoque") }
    }
    static var quality: Int {
        get { store?.object(forKey: "gta:ios:qualidade") as? Int ?? -1 }
        set { store?.set(newValue, forKey: "gta:ios:qualidade") }
    }
}

@MainActor @Observable
final class GameModel: Thumbs {
    enum Stage: Equatable { case loading, start, playing, failed(String) }

    private(set) var stage = Stage.loading
    private(set) var hud = HUDState()
    var stick: StickView?
    var stickRest = CGPoint(x: 88, y: 700)
    private(set) var measure = ""
    /// The last write went well.
    private(set) var savingWorks = true
    /// No newer version and no other profile owns the save, so that it may be written.
    private var maySave = true
    private(set) var resumable = false
    /// The episode was lived to the end: he comes back to walk in the region.
    private(set) var finishedBefore = false
    /// The region around the lake is open, and a visit to it can go on where it ended.
    private(set) var hasRegion = false
    private(set) var canResumeVisit = false
    var endDismissed = false
    /// The phase of the Temple, while he is there. Galilee waits.
    private(set) var temple: TempleModel?
    /// He has lived the passage of the Temple to the end.
    private(set) var isTempleDone = false
    private(set) var templePassage: TempleData?
    /// The page of the missions, as it was when the menu opened.
    private(set) var missions: [MissionCard] = []
    private(set) var runningMission: MissionCard?
    private(set) var assets: SceneAssets?

    /// The fan of the gestures is open.
    private var fan = GestureFan()
    var isChoosingGesture: Bool { fan.isOpen }

    // The menu
    private(set) var menuOpen = false
    var page = MenuPage.journey
    private(set) var sheet: MapSheet?
    private(set) var radar = RadarState()
    private(set) var pin: MapPin?
    /// About the way on foot to the marked place, and whether he can be led there now.
    private(set) var way = WayState()
    private(set) var journal = Journal()
    private(set) var crafts: [VillageTasks.Card] = []
    private(set) var foundPlaces: [Place] = []
    /// The lost basket of the fisherman: who asks, where it floats, or who waits for it.
    private(set) var favour: CreelFavour.Goal?
    /// Boats, boarding places and fishermen, as they were when the menu opened.
    private(set) var lakeMarks: [LakeMark] = []
    private(set) var readingStep = 0
    private(set) var bibleNotice = ""
    private(set) var joltNotice = ""
    var reading: BibleReading? { game?.story?.reading }
    /// The film before a new story, while it is on the screen.
    private(set) var prologue: ProloguePlayer?
    /// The camera comes down from the clouds. Nothing of the game is over the picture yet.
    private(set) var isArriving = false
    @ObservationIgnored private lazy var story = (try? Resource.data("abertura.json")).flatMap { try? Prologue(data: $0) }
    /// Whoever listens or looks round without touching keeps the screen lit. Behind the menu the phone may go to sleep.
    var staysAwake: Bool { temple != nil || stage == .loading || (stage == .playing && !menuOpen) }
    /// The line of measures at the foot of the screen, for whoever tests on a phone.
    var showsMeasures = Preferences.measures { didSet { Preferences.measures = showsMeasures } }
    static var tellsMeasures: Bool { Diagnostics.measures || Preferences.measures }
    /// Seconds from the opening until the start card.
    @ObservationIgnored private var opening = 0.0
    /// Since when something else covers the screen: a call, the control centre, another app.
    @ObservationIgnored private var away: Date?
    var soundOn = Preferences.sound { didSet { Preferences.sound = soundOn; sound?.scene.muted = !soundOn } }
    var sensitivity = Preferences.sensitivity { didSet { Preferences.sensitivity = sensitivity; game?.sensitivity = sensitivity } }
    /// -1 lets the device decide.
    /// The weather that the player chose, or none: then it turns by itself.
    var weather = Preferences.weather { didSet { Preferences.weather = weather; game?.climate.held = Weather(rawValue: weather) } }
    /// Off, only a rest leads from the morning to the sunset and the night.
    var dayPasses = Preferences.dayPasses { didSet { Preferences.dayPasses = dayPasses; game?.home.isFixed = !dayPasses } }
    /// What runs past the camera is drawn out, unless the phone itself asks for less movement.
    var drawsOut = Preferences.drawsOut { didSet { Preferences.drawsOut = drawsOut; screen?.drawsOut = drawsOut } }
    var quality = Preferences.quality {
        didSet {
            Preferences.quality = quality
            guard let assets else { return }
            let tier = QualityTier(rawValue: quality) ?? QualityTier(appleFamily: Self.family(of: assets.device))
            chosen = tier
            screen?.choose(tier)
        }
    }
    /// What he chose since the game opened, also for a picture that is made anew, as after the Temple.
    @ObservationIgnored private var chosen: QualityTier?
    /// Where Galilee is drawn. The view owns it.
    @ObservationIgnored private weak var screen: Screen?

    /// The camera of a film instead of the one that follows him.
    @ObservationIgnored var film: ((GameSimulation) -> CameraPose?)?
    @ObservationIgnored private(set) var game: GameSimulation?
    @ObservationIgnored private var sound: SoundOutput?
    @ObservationIgnored var input = GameInput()
    @ObservationIgnored private var seeking: Task<Void, Never>?
    /// How many of `Diagnostics.uses` are done.
    @ObservationIgnored private var used = 0
    /// When a long press of `Diagnostics.uses` ends.
    @ObservationIgnored private var release: Double?
    @ObservationIgnored private let store = LocalSaveStore(Diagnostics.isActive ? nil : DefaultsStore())
    @ObservationIgnored private var sinceSave = 0.0
    @ObservationIgnored private var narrativeLeft = 0.0
    @ObservationIgnored private var narratedMission = -1
    @ObservationIgnored private var narratedView = ""
    @ObservationIgnored private var panel = MissionPanel()
    /// The end of this mission is in the save.
    @ObservationIgnored private var written: EpisodeEnding?

    private struct Loaded: @unchecked Sendable {
        let game: GameSimulation
        let assets: SceneAssets
        let writable: Bool
        let habitats: [NatureEmitter]
        let bibleNotice, joltNotice: String
        let templePassage: TempleData
        let papers: MapPapers
    }
    private static var now: Double { (Date().timeIntervalSince1970 * 1000).rounded() }

    var episodeTitle: String { game?.world.episode.titulo ?? "" }
    var episodeReference: String { game?.world.episode.ref_pt ?? "" }

    func load() async {
        stage = .loading
        let start = Date()
        var save = store.load(now: Self.now)
        if let place = Diagnostics.place, !Diagnostics.entersTemple {
            save.current = SavedPlace(episode: "mc-pescadores", mission: Diagnostics.mission, pos: place.pos, heading: place.heading)
            save.episodes["mc-pescadores"] = EpisodeProgress(missionsDone: Diagnostics.mission)
        }
        let writable = Diagnostics.isActive ? false : store.ensureProfile(save)
        let chosen = Diagnostics.tier ?? QualityTier(rawValue: quality)
        do {
            let loaded = try await Task.detached(priority: .userInitiated) { [save, chosen] in
                guard let device = MTLCreateSystemDefaultDevice() else { throw LoadError("Este aparelho não oferece Metal.") }
                let hero = Diagnostics.withoutHero ? nil : try Resource.hero(chosen ?? QualityTier(appleFamily: Self.family(of: device)))
                let scenery = try Resource.scenery(), around = Resource.region()
                let world = try Cafarnaum(meta: Resource.data("cafarnaum.json"), heights: Resource.data("cafarnaum-heights.json"),
                                          episode: Resource.data("mc-pescadores.json"), scenery: scenery, region: around?.files)
                let settings = QualitySettings(chosen ?? QualityTier(appleFamily: Self.family(of: device)))
                var catalog = try PersonCatalog(json: Resource.data("portraits.json"), later: Resource.laterPeople())
                if !Diagnostics.oldSteps { catalog.walks = try WalkLibrary(Resource.data("andares.json"), motions: Resource.data("movimento.bin")) }
                let objects = ObjectPhysics(land: world.physics, layout: try ObjectLayout.everywhere(world), budget: .phone)
                let village = try StreetPlan(json: Resource.data("ruas.json"), terrain: world.terrain, homes: world.homes, routes: world.routes)
                let streets = StreetPlan(world.galilee.map { StreetPlan(village, in: $0) } ?? village, in: world)
                let assets = try SceneAssets(device: device, settings: settings, world: world, scenery: scenery, objects: objects, catalog: catalog, wells: streets.market,
                                             hero: hero, friends: Diagnostics.withoutHero ? [:] : Resource.friends(settings.tier), animals: Resource.animals(settings.tier), region: around?.towns)
                let people = Townspeople(streets, catalog: catalog, physics: world.physics, activity: [.essencial: .light, .alto: .high, .ultra: .ultra, .maximo: .max][settings.tier] ?? .light)
                people.crowd.favoursView = true
                people.portraits = assets.people.portraits
                let memory: KeyValueStore? = writable ? DefaultsStore() : nil
                let decoder = JSONDecoder()
                let game = try GameSimulation(world.built, save: save, objects: objects, people: people, village: memory,
                                              bible: decoder.decode(BibleData.self, from: Resource.data("biblia-cronologica.json")),
                                              lesson: decoder.decode(TeachingData.self, from: Resource.data("mc-ensino.json")), place: world.physics.halls.first.map { hall in streets.teaching?.inside(hall) } ?? streets.teaching,
                                              isDetailed: settings.tier == .maximo, missions: Resource.missions())
                game.episodes?.words = Resource.streetWords()
                if let model = assets.hero?.model, !game.wear(model, walks: assets.walks) { throw LoadError("O esqueleto do herói não é o que o jogo conhece.") }
                game.bring(assets.animals.models)
                game.gather(assets.friends.mapValues(\.model), walks: assets.walks)
                if let period = Diagnostics.period { game.life.show(period) }
                if let hour = Diagnostics.hour { game.home.set(hour) }
                if let weather = Diagnostics.weather { game.climate.jump(to: weather); game.climate.held = weather }
                struct Notices: Decodable { let blivre: String }
                return try Loaded(game: game, assets: assets, writable: writable, habitats: scenery.habitats,
                                  bibleNotice: decoder.decode(Notices.self, from: Resource.data("attribution.json")).blivre,
                                  joltNotice: String(decoding: Resource.data("LICENSE-Jolt.txt"), as: UTF8.self),
                                  templePassage: decoder.decode(TempleData.self, from: Resource.data("templo.json")), papers: MapPapers(world))
            }.value
            game = loaded.game
            assets = loaded.assets
            (maySave, savingWorks) = (loaded.writable, loaded.writable)
            (bibleNotice, joltNotice, templePassage) = (loaded.bibleNotice, loaded.joltNotice, loaded.templePassage)
            finishedBefore = loaded.game.isFinished
            resumable = loaded.game.missions.phase != .intro || save.current != nil || finishedBefore
            hasRegion = loaded.game.world.galilee != nil
            canResumeVisit = loaded.game.canResumeVisit
            isTempleDone = loaded.game.save.progress(Self.templeEpisode).completions > 0
            loaded.game.sensitivity = sensitivity
            loaded.game.home.isFixed = !dayPasses
            if Diagnostics.weather == nil, let weather = Weather(rawValue: weather) { loaded.game.climate.held = weather }
            sheet = MapSheet(loaded.game, loaded.papers)
            let speaker = SoundOutput(habitats: loaded.habitats)
            speaker.scene.muted = !soundOn
            // Where the grass stands high, the steps sound like grass.
            speaker.scene.meadow = loaded.assets.meadow
            sound = speaker
            opening = Date().timeIntervalSince(start)
            stage = .start
            if Diagnostics.entersTemple { enterTemple() } else if Diagnostics.isActive && !Diagnostics.waits { if Diagnostics.visits || Diagnostics.episode != nil { visit(resume: false) } else { begin() } }
            if let e = Diagnostics.episode { loaded.game.rehearse(e.id, step: e.step, moves: Diagnostics.place == nil) }
            if let wish = Diagnostics.healing, let place = loaded.game.rehearseHealing(wish.ailment) {
                // On the side of the street, as near to that distance as the ground allows.
                let way = heading(from: place.at, to: place.lane)
                for turn in [0, 0.5, -0.5, 1, -1, 1.5, -1.5] {
                    let at = Vec2(place.at.x + sin(way + turn) * wish.far, place.at.z - cos(way + turn) * wish.far)
                    loaded.game.stand(at: at, heading: heading(from: at, to: place.at))
                    if distance(loaded.game.hero.pos, at) < 0.01 { break }
                }
            }
            if let page = Diagnostics.page { openMenu(page) }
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
        guard let game else { return }
        let isNew = !game.isFinished && !resumable
        if game.isFinished { endDismissed = true; game.explore() } else { game.begin(); panel.open() }
        stage = .playing
        if isNew { tell() } else { sound?.start() }
    }

    /// Free exploration of the village and of the towns around the lake. The mission stays as it was saved.
    func visit(resume: Bool) {
        guard let game else { return }
        game.visit(resume: resume, now: Self.now)
        if let place = Diagnostics.place { game.stand(at: place.pos, heading: place.heading) }
        endDismissed = true
        stage = .playing
        sound?.start()
    }

    /// After the last mission he goes on in the region.
    func explore() {
        endDismissed = true
        game?.explore()
    }

    // MARK: The missions

    /// From the first page: the open world, with the list of the missions over it.
    func chooseMission() {
        visit(resume: canResumeVisit)
        openMenu(.missions)
    }

    func showMissions() {
        game?.episodes?.closeEnd()
        openMenu(.missions)
    }

    func play(_ m: MissionCard, resumes: Bool) {
        guard let game else { return }
        switch m.kind {
        case .temple:
            enterTemple()
            return
        case .first:
            if resumes { game.returnToMissions(now: Self.now); if game.missions.phase == .intro { game.begin() }; panel.open() } else { startOver() }
        case .episode:
            guard game.playEpisode(m.id, resumes: resumes) else { return }
        }
        endDismissed = true
        if m.kind == .first { endDismissed = false }
        closeMenu()
        writeSave()
    }

    func playNext() {
        if let next = game?.ending(temple: templePassage)?.next { play(next, resumes: next.isOpen) }
    }
    func closeEnding() { game?.episodes?.closeEnd() }
    /// It stays open where he left it.
    func leaveMission() {
        game?.leaveEpisode()
        closeMenu()
    }
    func choose(_ id: String) { game?.choose(id) }

    func startOver() {
        game?.restart(now: Self.now)
        panel.open()
        narratedMission = -1
        endDismissed = false
        stage = .playing
        tell()
        writeSave()
    }

    // MARK: The opening

    /// A new story begins with the film, and then the camera comes down to him from its last cloud.
    private func tell() {
        // What the panel said of the story before, such as its end page, must not lie over the new one.
        hud = HUDState()
        guard Diagnostics.opens else { sound?.start(); return }
        // The eye is in the clouds before the film ends, so that the town is there when they open.
        if !Phone.isStill { game?.comeDown(); isArriving = game?.isArriving ?? false }
        guard let story, let film = ProloguePlayer(story, isRepeat: false, isMuted: !soundOn, done: { [weak self] in self?.leave($0) }) else { sound?.start(); return }
        sound?.stop()
        prologue = film
    }

    /// From the settings, as often as somebody wants.
    func watchOpening() {
        guard prologue == nil, let story, let film = ProloguePlayer(story, isRepeat: true, isMuted: !soundOn, done: { [weak self] in self?.leave($0) }) else { return }
        letGo()
        closeMenu()
        sound?.stop()
        prologue = film
    }
    /// A page or a card lies over the play.
    var isCovered: Bool { menuOpen || prologue != nil || hud.ending != nil || (hud.finished && !endDismissed) }
    var hasOpening: Bool { story.map { FileManager.default.fileExists(atPath: Bundle.main.bundleURL.appendingPathComponent($0.film.url).path) } ?? false }

    private func leave(_ film: ProloguePlayer) {
        sound?.start()
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            film.close()
            if self?.prologue === film { self?.prologue = nil }
        }
    }

    func hurryArrival() { game?.hurryArrival() }

    /// The renderer asks for one frame at a time, on the main thread.
    func frame(_ dt: Double, aspect: Double) -> FrameState? {
        // The menu covers the screen: nothing is drawn behind it.
        // Nor behind the film, until its last clouds.
        if let prologue, !prologue.isLeaving, !prologue.isNearEnd { return nil }
        guard !menuOpen, away == nil, let game, let objects = game.objects, let people = game.people else { return nil }
        // Behind the first page the village lives too, also that of a saved game, but its mission waits.
        game.isWaiting = stage != .playing
        if stage == .playing || game.missions.phase == .intro {
            if Diagnostics.walksRoute { followRoute(game) }
            if used < Diagnostics.uses.count, release == nil, game.time > 1 + Double(used) * 0.8 { pressWanted(game) }
            if let end = release, game.time > end { input.actionHeld = false; release = nil }
            // Once on the open water, he rows straight ahead for the photograph.
            if !Diagnostics.uses.isEmpty, game.ride?.pilot.phase == .free { input.moveY = 1 }
            // The story waits for the film.
            let events = prologue.map { !$0.isLeaving } ?? false ? [] : game.update(dt, stage == .playing ? input : GameInput(), now: Self.now)
            if isArriving != game.isArriving { isArriving = game.isArriving }
            input.lookX = 0
            input.lookY = 0
            input.jump = false
            input.action = false
            input.gesture = nil
            if stage == .playing, let sound, sound.isRunning { sound.scene.update(dt, game, events) }
            sinceSave += dt
            if events.contains(where: { if case .missionDone = $0 { return true } else { return false } }) || sinceSave > 10 { writeSave() }
            let ending = game.ending(temple: templePassage)
            if ending != written { written = ending; if ending != nil { keepLived(game) } }
            if !isArriving, prologue == nil { refresh(game, dt) }
        } else { game.update(dt, GameInput(), now: Self.now) }
        let village = game.world.homes, here = game.hero.pos
        var doors = village.compactMap { h -> Obstacle? in
            distance(Vec2(h.plan.x, h.plan.z), here) < 70 ? game.world.physics.doors[h.id]?.leaf : nil
        }
        // In the towns the outline of a house has its door until he is near.
        for h in game.world.physics.homesNear(here) where h.id >= village.count {
            if let leaf = game.world.physics.doors[h.id]?.leaf { doors.append(leaf) }
        }
        let fine = (assets?.settings.tier ?? .essencial) == .maximo
        let own = game.camera(portrait: aspect < 1, aspect: aspect)
        let grace: (at: Point3, strength: Double)? = game.care.isActive ? (game.care.glowAt, game.care.glow) : nil
        return FrameState(camera: film?(game) ?? own, time: game.time,
                          hero: .init(position: Point3(x: game.hero.pos.x, y: game.motion.y, z: game.hero.pos.z), heading: game.hero.heading, walkTime: game.walkTime,
                                      walkWeight: game.walkWeight, joints: game.joints, folds: game.folds, seen: game.heroSeen, seated: game.heroSeated),
                          doors: doors, rings: game.contacts.rings, objects: objects, people: people,
                          light: game.light.under(game.climate.air), air: game.climate.air, roof: game.world.physics.shelter(at: game.hero.pos), isCovered: game.world.physics.isRoofed(game.hero.pos, feet: game.motion.y), life: game.life, work: game.handwork, net: net(of: game), boats: game.boats, shore: game.shore, crew: game.neighbours?.crew,
                          animals: game.animals?.figures.pictures ?? [], friends: game.calling?.present ?? [],
                          calling: game.shownEye.flatMap { eye in game.calling?.picture(eye: eye, fine: (assets?.settings.tier ?? .essencial) >= .alto, net: assets?.soft.net) }, stage: game.stage?.picture ?? StagePicture(), bread: game.breadInHands,
                          grace: grace, prints: game.prints, dust: game.dust.picture(time: game.time, wind: game.climate.air.wind), haze: game.senses.haze, cloud: game.cloud, along: game.goingAlong, winch: game.draw.rig, lever: game.body?.millLever,
                          region: game.region, cargo: game.cargoBoats, ride: game.ride, sail: game.ride?.sail(game.hero, time: game.time, mobile: !fine))
    }

    private func net(of game: GameSimulation) -> NetPicture? {
        guard let act = game.fishing, act.isActive else { return nil }
        let terrain = game.world.terrain, t = game.time
        return NetPicture(act, hero: game.hero.pos, time: t, fine: (assets?.settings.tier ?? .essencial) >= .ultra) { [chop = game.climate.air.chop] in lakeSurface($0, $1, time: t, depth: -terrain.heightAt($0, $1), chop: chop) }
    }

    /// Chooses the next wanted label among what is within reach, then presses.
    private func pressWanted(_ game: GameSimulation) {
        guard let label = game.target?.label else { return }
        let wanted = Diagnostics.uses[used].split(separator: "+", omittingEmptySubsequences: false)
        if label == wanted[0] {
            input.action = true
            if wanted.count > 1 { input.actionHeld = true; release = game.time + (Double(wanted[1]) ?? 0.5) }
            used += 1
        } else if game.hasChoice { game.switchTarget() }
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
            if !hud.isOpening { narrativeLeft = max(0, narrativeLeft - dt) }
            h.objective = episode.missoes[s.mission].objetivo
            h.distance = away.map { Int($0.rounded()) }
            h.bearing = degrees(game.goalBearing ?? 0)
            h.hint = Journey.hint(s, distance: away)
            if narrativeLeft > 0 && s.line == nil { h.narrative = Journey.narrative(s.mission) }
        }
        var goal = playing ? game.world.goals[s.mission].at : nil, route = [Vec2]()
        if playing, let goal { route = Journey.route(game.world.routes, player: game.hero.pos, goal: goal) }
        if let v = game.view {
            h.objective = v.objective
            h.activity = v.activity
            h.hint = PlayerText.settled(v.guidance)
            h.distance = v.distance.map { Int($0.rounded()) }
            if let at = v.goal { h.bearing = degrees(game.bearing(at)) }
            h.line = v.line ?? v.announce
            if v.objective != narratedView { narratedView = v.objective; narrativeLeft = readingTime(v.narrative) } else { narrativeLeft = max(0, narrativeLeft - dt) }
            // The words of a mission come one after the other, each for as long as it takes to read them.
            if game.episodes?.isRunning == true { h.narrative = v.narrative }
            else if narrativeLeft > 0 && h.line == nil { h.narrative = PlayerText.settled(v.narrative) }
            (goal, route) = (v.goal, v.route)
        }
        if game.episodes?.isRunning != true, let words = game.episodes?.line {
            if let ref = words.ref { h.line = Fala(texto: words.text, ref: ref) } else { h.narrative = words.speaker.map { "\($0): \(words.text)" } ?? words.text }
        }
        if let ride = game.ride, let hint = ride.hint {
            // On the lake the boat says where he is and how to go on; the way back is on the map.
            (h.objective, h.hint, h.narrative) = (hint.title, hint.message, "")
            h.distance = hint.distance.map { Int($0.rounded()) }
            h.activity = hint.activity ?? ""
            (goal, route) = (ride.goal, ride.route)
            h.bearing = ride.goal.map { degrees(game.bearing($0)) } ?? 0
        }
        if let lake = game.lakeHint {
            (h.objective, h.hint, h.narrative, h.activity) = (lake.title, lake.message, "", "")
            h.distance = lake.distance.map { Int($0.rounded()) }
            h.bearing = lake.at.map { degrees(game.bearing($0)) } ?? 0
        }
        if let now = game.doing {
            (h.activity, h.objective, h.hint, h.narrative) = (now.activity, now.objective, now.detail, "")
            h.distance = nil
            (goal, route) = (nil, [])
        }
        if let tale = game.homeTale, h.line == nil { h.narrative = tale }
        if let bed = game.bed, bed.isAsleep {
            (h.isAsleep, h.veil, h.night, h.day) = (true, (bed.veil * 40).rounded() / 40, game.home.clock.label, "\(game.home.clock.day)º dia em Cafarnaum")
        }
        h.found = game.story?.found?.name ?? ""
        if let p = game.pin, game.episodes?.play?.owns(p) != true {
            h.mark = p.label
            h.markDistance = Int(distance(p.at, game.hero.pos).rounded())
            h.markBearing = degrees(game.bearing(p.at))
        }
        if pin != game.pin { pin = game.pin }
        h.walking = game.cruise.isActive
        h.canHaste = game.cruise.isEligible
        h.isHasty = game.cruise.isAccelerated
        showRadar(game, goal, route)
        h.counter = game.isVisiting ? "" : "\(episode.contador.rotulo) \(s.filled)/\(episode.counterTotal)"
        h.notice = !game.notice.isEmpty ? game.notice : game.isVisiting ? "" : PlayerText.settled(Journey.sceneNotice(s, distance: away, castComplete: game.calling?.friends.count == 4))
        if h.line == nil { h.line = game.gestures.verse }
        if let line = s.line { h.line = line }
        h.finished = !game.isVisiting && s.phase == .done && game.story?.roam.phase == .off
        h.talk = game.episodes?.said ?? game.spoken
        h.ending = game.ending(temple: templePassage)
        h.choices = (game.episodes?.play?.choices ?? []).map { HUDState.Choice(id: $0.id, label: $0.label) }
        h.action = game.target?.label
        h.hasChoice = game.hasChoice
        showHousehold(game, &h)
        h.actionSymbol = switch game.action {
        case .call, .passage, .greetSailor: "hand.wave.fill"
        case .creel(.pick): "basket.fill"
        case .creel: "bubble.left.fill"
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
        case .station, .journey: "basket.fill"
        case .hoist: "arrow.up.arrow.down"
        case .teach: "text.bubble.fill"
        case .gesture(.next): "forward.fill"
        case .gesture(.finish): "stop.fill"
        case .gesture(.farewell): "hand.wave.fill"
        case .net: "fish.fill"
        case .skipStone: "circle.dotted"
        case .standUp, .bed(.leave): "figure.stand"
        case .bed(.sit): "chair.fill"
        case .bed(.lie): "bed.double.fill"
        case .work(let action):
            switch action {
            case .take, .sweep: "hand.tap.fill"
            case .table, .down: "arrow.down.to.line"
            case .loose: "hand.raised.fill"
            case .toss: "arrow.up.forward"
            case .wait, .space: "exclamationmark"
            }
        case .loan: "sailboat.fill"
        case .ride(.home), .ride(.abort): "arrow.uturn.backward"
        case .ride(.hold): "pause.fill"
        case .ride(.assist): "forward.fill"
        case .ride(.off): "figure.pool.swim"
        case .ride(.deck): "figure.walk"
        case .ride: "sailboat.fill"
        case .well(.ask), .well(.thanks): "bubble.left.fill"
        case .well(.stop), .rope(.drop), .roof(.stop), .animal(.stop), .animal(.cancelMount): "xmark"
        case .well: "figure.walk"
        case .rope: "arrow.up"
        case .roof(.up): "arrow.up.to.line"
        case .roof(.down): "arrow.down.to.line"
        case .roof(.turn): "arrow.uturn.backward"
        case .roof(.cross): "arrow.right"
        case .animal(.grain): "leaf.fill"
        case .animal(.water): "drop.fill"
        case .animal(.call): "speaker.wave.2.fill"
        case .animal(.dismount): "arrow.down.to.line"
        case .animal: "hand.raised.fill"
        case .scene: game.target?.symbol ?? "hand.raised.fill"
        case .object, nil: "hand.tap.fill"
        }
        h.jump = game.jumpLabel ?? ""
        h.canGesture = s.phase != .intro && !h.isAsleep && !h.finished && h.choices.isEmpty
        if !h.canGesture { closeGestures() }
        if isChoosingGesture {
            h.gestures = FreeGesture.offered.map { HUDState.Gesture(id: $0, refusal: game.gestures.refusal($0) ?? "", isOn: game.gestures.isOn($0)) }
        }
        panel.fill(&h, game, dt)
        if h != hud { hud = h }
    }

    /// In steps of 5, so that the interface does not change at every frame.
    private func degrees(_ radians: Double) -> Int { Int((radians * 180 / .pi / 5).rounded()) * 5 }

    private func showRadar(_ game: GameSimulation, _ goal: Vec2?, _ route: [Vec2]) {
        let turn = Double(degrees(game.hero.heading))
        // Half a metre is less than one point and a half of the round map.
        let own = game.episodes?.play, pin = own?.owns(game.pin) == true ? nil : game.pin?.at, zone = own?.zone, needs = game.episodes?.streetPins.map(\.at) ?? []
        guard distance(radar.at, game.hero.pos) > 0.5 || radar.heading != turn || radar.goal != goal || radar.pin != pin || radar.zone != zone?.at || radar.needs != needs else { return }
        radar = RadarState(at: game.hero.pos, heading: turn, goal: zone == nil ? goal : nil, pin: pin, route: route, zone: zone?.at, zoneRadius: zone?.radius ?? 0, needs: needs)
    }

    /// As src/village-hud.ts: in a house, at work, at something of the village or with a jar to deliver.
    private func showHousehold(_ game: GameSimulation, _ h: inout HUDState) {
        let life = game.life, home = game.world.physics.home(at: game.hero.pos)
        let near = switch game.action {
        case .fixture, .station, .gift, .fillAtShore: true
        default: false
        }
        if let goal = game.market?.destination {
            let to = Vec2(goal.x, goal.z)
            h.delivery = Int(distance(game.hero.pos, to).rounded())
            h.deliveryBearing = degrees(game.bearing(to))
        }
        guard home != nil || life.job != nil || near || h.delivery != nil else { return }
        let coins = life.trade.coins, place = home?.name ?? "Cafarnaum"
        h.house = "\(place) · \(game.hourLabel) · \(coins) \(coins == 1 ? "moeda" : "moedas")"
        h.bag = "Grãos \(life.bag.grain)   Água \(life.bag.water)   Farinha \(life.bag.flour)   Pão \(life.bag.bread)"
        if life.trade.figs > 0 { h.bag += "   Figos \(life.trade.figs)" }
        if let job = life.job {
            h.work = job.kind == .mill ? "Moendo os grãos" : "Assando o pão"
            h.workDone = ((1 - job.remaining / job.kind.seconds) * 50).rounded() / 50
        }
    }

    func renderer(in view: MTKView) throws -> AnyObject {
        guard let assets else { throw LoadError("Cafarnaum ainda não abriu.") }
        let renderer = try Renderer(view: view, assets: assets) { [weak self] dt, aspect in self?.frame(dt, aspect: aspect) }
        renderer.screen.report { [weak self] in
            guard let self else { return }
            measure = Self.tellsMeasures ? $0 + String(format: " · abriu em %.0f s", opening) : ""
        }
        screen = renderer.screen
        if let chosen { renderer.screen.choose(chosen) }
        renderer.screen.drawsOut = drawsOut
        return renderer
    }

    // MARK: The Temple

    private static let templeEpisode = "mt-templo"

    /// Leaves Galilee as it is and opens the court of the Temple.
    func enterTemple() {
        guard temple == nil, let game, let assets else { return }
        letGo()
        writeSave()
        seeking?.cancel()
        menuOpen = false
        temple = TempleModel(assets, save: game.save, isVisiting: game.isVisiting, sensitivity: sensitivity, chosen: chosen, drawsOut: drawsOut, sound: sound,
                             keep: { [weak self] in self?.keepTemple($0) ?? false }, leave: { [weak self] in self?.leaveTemple($0) })
    }

    private func keepTemple(_ save: Save) -> Bool {
        guard let game else { return false }
        game.adopt(Self.templeEpisode, from: save)
        isTempleDone = true
        guard maySave else { return false }
        savingWorks = store.write(game.save)
        return savingWorks
    }

    private func leaveTemple(_ way: TempleModel.Way) {
        temple = nil
        sound?.scene.leaveCourt()
        if way == .episodes { openMenu(.missions) }
    }

    // MARK: The menu

    func openMenu(_ page: MenuPage) {
        guard stage == .playing, !menuOpen, let game else { return }
        letGo()
        closeGestures()
        self.page = page
        readJournal(game)
        menuOpen = true
        seekWay()
        sound?.scene.pause(true)
        writeSave()
    }

    func closeMenu() {
        menuOpen = false
        seeking?.cancel()
        sound?.scene.pause(false)
    }

    private func readJournal(_ game: GameSimulation) {
        let life = game.life, s = game.missions, away = game.distanceToGoal, story = game.story
        let view = game.view
        var j = Journal()
        j.objective = view?.objective ?? (s.phase == .done ? game.world.episode.titulo : game.world.episode.missoes[min(s.mission, game.world.episode.missoes.count - 1)].objetivo)
        j.guidance = PlayerText.settled(view?.guidance ?? Journey.hint(s, distance: away))
        j.places = story?.region.places.count ?? 0
        j.delivered = life.trade.delivered
        j.period = game.home.isFixed ? life.period.label : "\(game.home.clock.day)º dia · \(game.hourLabel)"
        j.bag = [("coin", "Moedas", life.trade.coins), ("wheat", "Grãos", life.bag.grain), ("water", "Água", life.bag.water),
                 ("flour", "Farinha", life.bag.flour), ("bread", "Pão", life.bag.bread), ("figs", "Figos", life.trade.figs)].map { Journal.Item(id: $0.0, name: $0.1, count: $0.2) }
        j.errand = game.errands
        j.isVisiting = game.isVisiting
        journal = j
        way = WayState(game)
        crafts = game.tasks.cards
        foundPlaces = story.map { t in t.region.places.filter { t.region.found.contains($0.id) } } ?? []
        readingStep = game.readingStep
        favour = game.favour
        lakeMarks = game.lakeMarks + game.yardMarks + game.regionMarks + game.homeMarks + game.missionMarks
        missions = game.missionCards(temple: templePassage)
        runningMission = game.episodes?.isRunning == true ? missions.first { $0.id == game.episodes?.play?.episode.id } : nil
    }

    /// Marks what was tapped on the map. False when nobody can stand there.
    func mark(at p: Vec2, pointsPerMetre: Double) -> Bool {
        guard let game else { return false }
        // A finger covers about 22 points; a boat is worth more than the water around it.
        let boat = lakeMarks.min { distance($0.pin.at, p) < distance($1.pin.at, p) }.flatMap { distance($0.pin.at, p) * pointsPerMetre < 22 ? $0.pin : nil }
        guard let found = boat ?? VillageMap.pick(p, game, pointsPerMetre: pointsPerMetre) else { return false }
        setPin(found)
        return true
    }

    func canMark(_ place: VillageTasks.Destination) -> Bool { game.flatMap { VillageMap.pin(place, $0) } != nil }

    func mark(_ place: VillageTasks.Destination) {
        guard let game, let found = VillageMap.pin(place, game) else { return }
        setPin(found)
        page = .map
    }

    func setPin(_ p: MapPin?) {
        game?.pin = p
        pin = p
        radar.pin = p?.at
        seekWay()
    }

    /// The game waits while the menu is open, but the way to the mark is still looked for.
    private func seekWay() {
        seeking?.cancel()
        guard let game else { return }
        game.lookForPath()
        way = WayState(game)
        guard way.isPending else { return }
        seeking = Task { [weak self] in
            while !Task.isCancelled, let self, self.menuOpen, self.way.isPending {
                game.lookForPath()
                self.way = WayState(game)
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    /// Leaves the map and is led to the marked place.
    func follow() {
        guard let game, game.followPath() else { return }
        closeMenu()
    }

    func togglePace() { game?.togglePace() }

    func startErrands() {
        guard let game, game.startErrands() else { return }
        readJournal(game)
        setPin(game.pin)
        page = .map
    }

    func pauseErrands() {
        guard let game, game.pauseErrands() else { return }
        readJournal(game)
        setPin(game.pin)
    }

    func recover() {
        guard let game, game.recover() else { return }
        closeMenu()
    }

    // MARK: Saving

    private func letGo() {
        release()
        input = GameInput()
        game?.objects?.hands.cancelPress()
    }

    /// The world stands still from here on. iOS tells it twice when he goes to another app.
    func leaving() {
        if away == nil { away = Date() }
        letGo()
        temple?.letGo()
        temple?.isAway = true
        sound?.stop()
        prologue?.hold(true)
        writeSave()
    }

    /// After a glance at something else the game goes on. After longer it waits behind the menu until his thumbs are back.
    func returning() {
        let gone = away.map { -$0.timeIntervalSinceNow } ?? 0
        away = nil
        temple?.isAway = false
        guard stage == .playing || temple != nil else { return }
        if let prologue { prologue.hold(false); if !prologue.isLeaving { return } }
        sound?.start()
        if gone > 5, temple == nil, !isArriving { openMenu(.journey) }
    }

    /// A mission of the open world was lived to the end. That belongs to the save, as in the first passage.
    private func keepLived(_ game: GameSimulation) {
        guard maySave, !Diagnostics.isActive else { return }
        savingWorks = store.write(game.save)
    }

    private func writeSave() {
        sinceSave = 0
        guard let game, maySave, stage == .playing else { return }
        var save = game.checkpoint(now: Self.now)
        // A visit has kept its own place now, with the house and the workshops, and leaves the mission as it was.
        if game.isVisiting { return }
        // Whoever leaves in the middle of the opening has not begun yet, and sees it from its start the next time.
        if isArriving || prologue?.isRepeat == false { save.current = nil }
        // One that failed, for want of room for a moment, is tried again the next time.
        savingWorks = store.write(save)
    }

    // MARK: Touch

    func jump() { closeGestures(); input.jump = true }
    func act() { closeGestures(); input.action = true }
    func switchAction() { closeGestures(); game?.switchTarget() }
    /// Opens the fan of the gestures, or closes it.
    func toggleGestures() { fan.toggle(at: CACurrentMediaTime()) }
    /// What he cannot do now says why, and the fan stays for something else.
    func choose(_ g: HUDState.Gesture) {
        input.gesture = g.id
        if g.refusal.isEmpty { closeGestures() }
    }
    func touchedWorld() { closeGestures() }
    private func closeGestures() { if fan.isOpen { fan.close(at: CACurrentMediaTime()) } }
    /// The second tap of a quick finger in the fan does not open it.
    func openMap() { if fan.mapListens(at: CACurrentMediaTime()) { openMenu(.map) } }
    /// The finger is on the action button. Holding it throws what he carries.
    func holdAction(_ down: Bool) { input.actionHeld = down }

    func look(_ dx: Double, _ dy: Double) {
        guard stage == .playing else { return }
        input.lookX += dx
        input.lookY += dy
    }
}

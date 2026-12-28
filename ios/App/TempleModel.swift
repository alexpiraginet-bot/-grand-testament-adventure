import GTACore
import MetalKit
import Observation
import UIKit

/// The phase of the Temple of Jerusalem (Matthew 21:12–13), apart from Galilee: its own court, light and people.
@MainActor @Observable
final class TempleModel: Thumbs {
    enum Stage: Equatable { case loading, start, playing, over, failed(String) }
    enum Way { case galilee, episodes }

    /// What the screen says. It is only replaced when something in it changes.
    struct HUD: Equatable {
        var objective = "", counter = "", guide = ""
        /// Direction of the arrow from straight ahead, in steps of 5 degrees.
        var bearing = 0
        var line: TempleData.Line?
        var action: String?
        var symbol = "hand.raised.fill"
    }

    private(set) var stage = Stage.loading
    private(set) var hud = HUD()
    /// The question whether he goes back to Galilee.
    private(set) var question: TempleSimulation.Journey?
    private(set) var isSaved = false
    private(set) var data: TempleData?
    private(set) var assets: TempleAssets?
    private(set) var measure = ""
    /// He was walking in the region without a mission when he came here.
    let isVisiting: Bool
    var stick: StickView?
    var stickRest = CGPoint(x: 88, y: 700)
    @ObservationIgnored var input = GameInput()
    /// Something else covers the screen: a call, the control centre, another app.
    @ObservationIgnored var isAway = false

    @ObservationIgnored private var game: TempleSimulation?
    @ObservationIgnored private var crowd: TempleCrowd?
    private let galilee: SceneAssets, save: Save, sensitivity: Double, chosen: QualityTier?, drawsOut: Bool, sound: SoundOutput?
    /// Writes the save when the passage ends. False when the phone could not.
    private let keep: (Save) -> Bool
    private let leave: (Way) -> Void

    private struct Loaded: @unchecked Sendable {
        let assets: TempleAssets, game: TempleSimulation, crowd: TempleCrowd
        let tones: [TempleCue.Tone: SoundSamples]
    }

    init(_ galilee: SceneAssets, save: Save, isVisiting: Bool, sensitivity: Double, chosen: QualityTier?, drawsOut: Bool, sound: SoundOutput?, keep: @escaping (Save) -> Bool, leave: @escaping (Way) -> Void) {
        (self.galilee, self.save, self.isVisiting, self.sensitivity) = (galilee, save, isVisiting, sensitivity)
        (self.chosen, self.drawsOut, self.sound, self.keep, self.leave) = (chosen, drawsOut, sound, keep, leave)
    }

    func load() async {
        guard game == nil else { return }
        stage = .loading
        do {
            let loaded = try await Task.detached(priority: .userInitiated) { [galilee, save] in
                let file = try SceneryFile(Resource.data("templo.bin")) { packed, _ in try (packed as NSData).decompressed(using: .zlib) as Data }
                let assets = try TempleAssets(file, galilee)
                let game = try TempleSimulation(JSONDecoder().decode(TempleData.self, from: Resource.data("templo.json")), save: save)
                if let model = assets.hero?.model, !game.wear(model, walks: assets.walks) { throw LoadError("O esqueleto do herói não é o que o jogo conhece.") }
                let crowd = TempleCrowd(game, catalog: assets.people.catalog)
                crowd.portraits = assets.people.portraits
                let tones = TempleCue.Tone.allCases.map { ($0, $0.samples) }
                return Loaded(assets: assets, game: game, crowd: crowd, tones: Dictionary(uniqueKeysWithValues: tones))
            }.value
            loaded.game.sensitivity = sensitivity
            loaded.game.shakes = !UIAccessibility.isReduceMotionEnabled
            sound?.scene.enterCourt(loaded.tones)
            (game, crowd, assets, data) = (loaded.game, loaded.crowd, loaded.assets, loaded.game.data)
            stage = .start
            if Diagnostics.entersTemple {
                begin()
                if let place = Diagnostics.place { loaded.game.stand(at: place.pos, heading: place.heading) }
            }
        } catch {
            stage = .failed(error.localizedDescription)
        }
    }

    // MARK: Play

    func begin() {
        game?.begin()
        stage = .playing
        sound?.start()
    }

    /// The renderer asks for one frame at a time, on the main thread.
    func frame(_ dt: Double, aspect: Double) -> TempleFrame? {
        guard !isAway, let assets, let game, let crowd else { return nil }
        let events = game.update(dt, stage == .playing ? input : GameInput(), now: (Date().timeIntervalSince1970 * 1000).rounded())
        (input.lookX, input.lookY, input.action) = (0, 0, false)
        sound?.scene.play(game.cues)
        if events.contains(.episodeDone) { isSaved = keep(game.save) }
        refresh(game)
        let camera = game.camera(aspect: aspect), place = Point3(game.hero.pos, y: 0)
        let hero = game.showsHero(aspect: aspect)
            ? FrameState.Hero(position: place, heading: game.facing, walkTime: game.walkTime, walkWeight: game.walkWeight, joints: game.joints, folds: []) : nil
        return TempleFrame(camera: camera, hero: hero, place: place, time: game.time, pieces: assets.shapes.drawn(game, limit: TempleRenderer.maxPieces),
                           people: crowd.update(game, dt, eye: camera.eye), joints: crowd.joints)
    }

    private func refresh(_ game: TempleSimulation) {
        var h = HUD()
        h.objective = game.mission.objetivo
        h.counter = game.counter ?? ""
        h.line = game.state.line
        if let guide = game.guide { (h.guide, h.bearing) = (guide.text, Int((guide.bearing * 180 / .pi / 5).rounded()) * 5) }
        if let label = game.actionLabel, !label.isEmpty {
            h.action = label
            h.symbol = switch label {
            case "Viajar à Galileia": "figure.walk"
            case "Ver Jerusalém", "Olhar o portão": "eye.fill"
            default: game.mission.id == .word ? "text.bubble.fill" : "hand.raised.fill"
            }
        }
        if h != hud { hud = h }
        if question != game.journey {
            question = game.journey
            if question != nil { letGo() }
        }
        if game.isOver, stage == .playing { stage = .over; letGo() }
    }

    func act() { input.action = true }
    func faceGuide() { game?.faceGuide() }
    func askToLeave() { game?.askToLeave() }
    func stay() {
        game?.stay()
        question = nil
    }

    func look(_ dx: Double, _ dy: Double) {
        guard stage == .playing, question == nil else { return }
        input.lookX += dx
        input.lookY += dy
    }

    /// The passage from the start, with everything standing again.
    func playAgain() {
        guard let old = game, let assets else { return }
        let next = TempleSimulation(old.data, save: old.save)
        if let model = assets.hero?.model { next.wear(model, walks: assets.walks) }
        (next.sensitivity, next.shakes) = (old.sensitivity, old.shakes)
        let people = TempleCrowd(next, catalog: assets.people.catalog)
        people.portraits = assets.people.portraits
        (game, crowd) = (next, people)
        begin()
    }

    func go(_ way: Way) { leave(way) }

    func letGo() {
        release()
        input = GameInput()
    }

    func renderer(in view: MTKView) throws -> AnyObject {
        guard let assets else { throw LoadError("O pátio do Templo ainda não abriu.") }
        let renderer = try TempleRenderer(view: view, assets: assets) { [weak self] dt, aspect in self?.frame(dt, aspect: aspect) }
        renderer.screen.report { [weak self] in self?.measure = GameModel.tellsMeasures ? $0 : "" }
        if let chosen { renderer.screen.choose(chosen) }
        renderer.screen.drawsOut = drawsOut
        return renderer
    }
}

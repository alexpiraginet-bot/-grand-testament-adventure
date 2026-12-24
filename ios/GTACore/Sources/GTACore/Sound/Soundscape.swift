// Everything the player hears: asks the game what happened in the frame and hands the sounds to the mixer.
import Foundation

public final class Soundscape {
    public let mixer: SoundMixer
    /// The recordings, as they become ready. A missing one is silence, never an error.
    public var tape: SoundSamples?, effects: SoundSamples?, voices: SoundSamples?
    public var nature: [NatureKind: SoundSamples] = [:]
    public var weather: [WeatherTone: SoundSamples] = [:]
    /// More takes of the short sounds, computed in the workshop, and where his steps fall on grass.
    public var workshop: WorkshopTakes?, meadow: Meadow?
    public var muted = false { didSet { if muted != oldValue { applyLevel() } } }
    /// Counts what was started, for measuring.
    public private(set) var started = 0

    private let habitats: [NatureEmitter]
    private let town = TownSound(), wild = NatureSound(), street = StreetVoices()
    private var chimes: [Chime: SoundSamples] = [:]
    private var court: [TempleCue.Tone: SoundSamples] = [:]
    private var calls: [String: Int] = [:]
    private let rope = WellSound()
    private var speech: Int?, winch: Int?, yard: Int?
    private let sky = WeatherSound()
    private var loops: [WeatherTone: (id: Int, left: Double)] = [:]
    private var paused = false

    public init(rate: Double, habitats: [NatureEmitter]) {
        mixer = SoundMixer(rate: rate)
        self.habitats = habitats
        for c in Chime.allCases { chimes[c] = c.samples }
    }

    private func applyLevel() {
        mixer.setLevel(.world, muted || paused ? 0 : 1)
        mixer.setLevel(.interface, muted ? 0 : 1)
    }

    /// The world stops, as behind a menu or when the app leaves the screen.
    public func pause(_ on: Bool) {
        guard on != paused else { return }
        paused = on
        if on {
            mixer.silence(.world)
            town.stop(); wild.stop(); street.clear()
            calls.removeAll()
            loops.removeAll()
            (speech, winch, yard) = (nil, nil, nil)
        }
        applyLevel()
    }

    public func play(_ chime: Chime) { mixer.play(chimes[chime]!, gain: 1, bus: .interface) }

    /// The sounds of the village end and those of the court of the Temple begin. They take a moment to compute, so make them before.
    public func enterCourt(_ tones: [TempleCue.Tone: SoundSamples]) {
        clear()
        court = tones
    }
    public func leaveCourt() {
        clear()
        court = [:]
    }
    private func clear() { pause(true); pause(false) }

    public func play(_ cues: [TempleCue]) {
        for c in cues {
            guard let tone = court[c.tone] else { continue }
            mixer.play(tone, gain: c.gain, rate: c.rate, after: c.after, fadeIn: c.fade, fadeOut: c.fade)
        }
    }

    /// After each update of the game.
    public func update(_ dt: Double, _ game: GameSimulation, _ events: [MissionEvent]) {
        guard dt > 0, !paused else { return }
        mixer.setHush(game.senses.hush)
        for e in events {
            switch e {
            case .missionStart(let k): play(k == 0 ? .begin : .mission)
            case .line: play(.line)
            case .missionDone(let k): if k < game.world.episode.missoes.count - 1 { play(.done) }
            case .episodeDone: play(.finale)
            case .follow: break
            }
        }
        for e in game.storyEvents {
            switch e {
            case .line: play(.line)
            case .done: play(.done)
            case .found, .begin: break
            }
        }
        let yaw = game.yaw, here = game.hero.pos
        for u in game.talk.spoken { street.say(u.key, u.who, priority: u.priority, ttl: 0.72) }
        for e in street.update(dt, ear: here, yaw: yaw, place: { id in id.map { game.people?.crowd.people[$0].pos } ?? here }) {
            switch e {
            case .start(let offset, let duration, let gain, let pan):
                guard let voices else { continue }
                speech = mixer.play(voices, from: offset, lasting: duration, gain: gain, pan: pan, fadeIn: 0.009, fadeOut: 0.009)
                started += 1
            case .move(let gain, let pan): if let speech { mixer.move(speech, gain: gain, pan: pan, over: 0.045) }
            case .fade: if let speech { mixer.stop(speech, over: 0.03) }
            }
        }
        town.begin(dt)
        for d in game.deeds { if d.id == "stone:skip" { town.skip(d.strength) } else { town.deed(d.id, service: d.service, coins: d.coins) } }
        let around = mix(game)
        town.world(dt, around)
        if let animals = game.animals { town.animals(animals.sounds(dt, around)) }
        let grass = town.cues.contains { $0.kind == .dirt } && (meadow?.grown(here) ?? 0) > 0.3
        for c in town.cues {
            if let own = workshop?.next(for: c.kind, onGrass: grass) {
                mixer.play(own.samples, from: own.from, lasting: own.lasting, gain: c.gain, rate: c.rate, pan: c.pan, after: c.after, fadeOut: 0.004)
                started += 1
                continue
            }
            guard let samples = c.source == .tape ? tape : effects else { continue }
            let first = Double(c.offset) / samples.rate, length = Double(c.length) / samples.rate
            mixer.play(samples, from: first, lasting: length, gain: c.gain, rate: c.rate, pan: c.pan, after: c.after, fadeOut: 0.004)
            started += 1
        }
        made(game)
        air(dt, game, indoors: game.world.physics.isRoofed(here, feet: game.motion.y))
        let ear = Point3(x: here.x, y: game.motion.y + 1.55, z: here.z)
        for e in wild.update(dt, ear: ear, yaw: yaw, habitats + (game.animals?.visible.map(\.emitter) ?? []), lengths: nature.mapValues(\.seconds)) {
            switch e {
            case .start(let id, let kind, let offset, let duration, let gain, let pan):
                let fade = min(0.22, duration / 4)
                calls[id] = mixer.play(nature[kind]!, from: offset, lasting: duration, gain: gain, pan: pan, fadeIn: min(0.08, fade), fadeOut: fade)
                started += 1
            case .move(let id, let gain, let pan): if let call = calls[id] { mixer.move(call, gain: gain, pan: pan, over: 0.12) }
            case .stop(let id): if let call = calls.removeValue(forKey: id) { mixer.stop(call) }
            }
        }
    }

    /// Wind, rain and thunder. A loop that ends is followed by another of the same, one over the other for a moment.
    private func air(_ dt: Double, _ game: GameSimulation, indoors: Bool) {
        for level in WeatherSound.levels(game.climate.air, at: game.hero.pos, indoors: indoors) {
            guard let samples = weather[level.tone] else { continue }
            if level.gain < 0.004 {
                if let now = loops.removeValue(forKey: level.tone) { mixer.stop(now.id, over: 0.8) }
                continue
            }
            if var now = loops[level.tone], now.left > Self.lap {
                now.left -= dt
                loops[level.tone] = now
                mixer.move(now.id, gain: level.gain, pan: nil, over: 0.35)
            } else {
                let id = mixer.play(samples, gain: level.gain, rate: level.rate, fadeIn: Self.lap, fadeOut: Self.lap, isNoise: true)
                loops[level.tone] = (id, samples.seconds / level.rate)
                started += 1
            }
        }
        if let power = sky.struck(game.climate), let samples = weather[.thunder] {
            mixer.play(samples, gain: (0.24 + 0.4 * power) * (indoors ? 0.6 : 1), rate: 0.86 + 0.2 * power, fadeIn: 0.03)
            started += 1
        }
    }
    private static let lap = 1.0

    /// The rope of the well and the two sounds of the donkey, which are computed and not recorded.
    private func made(_ game: GameSimulation) {
        switch rope.update(game.draw.rig?.frame, enabled: true, boosted: game.draw.boosted) {
        case .play(let take, let from, let lasting, let rate):
            if let winch { mixer.stop(winch, over: WellSound.fadeOut) }
            winch = mixer.play(WellSound.samples(take), from: from, lasting: lasting, gain: WellSound.gain, rate: rate, fadeIn: WellSound.fadeIn, fadeOut: WellSound.fadeOut)
            started += 1
        case .stop:
            if let winch { mixer.stop(winch, over: WellSound.fadeOut) }
            winch = nil
        case nil: break
        }
        for cue in game.animals?.bond.takeCues() ?? [] {
            if let yard { mixer.stop(yard, over: 0.07) }
            yard = nil
            guard let sound = cue == .whistle ? YardSound.whistle : cue == .rub ? .rub : nil else { continue }
            yard = mixer.play(sound.recording, gain: sound.gain)
            started += 1
        }
    }

    private func mix(_ game: GameSimulation) -> TownMix {
        let p = game.hero.pos, m = game.motion, world = game.world
        var s = TownMix()
        s.pos = p
        s.yaw = game.yaw
        s.heading = game.hero.heading
        s.speed = hypot(m.vx, m.vz)
        s.height = m.y
        s.walkTime = game.walkTime
        s.deck = world.quay?.deck(p.x, p.z) != nil
        s.night = game.life.period == .night
        s.net = game.fishing.map { ($0.phase, $0.casts, $0.elapsed) }
        s.dialogue = game.missions.phase == .line || street.speaking
        s.fire = game.stage?.lamps.values.filter(\.isFire).map { Vec2($0.at.x, $0.at.z) }.min { squared($0, p) < squared($1, p) }
        if let home = world.physics.home(at: p) {
            s.inside = true
            if let mat = home.fixtures.first(where: { $0.kind == .mat }) {
                let q = localPoint(home.plan, p.x, p.z)
                s.onMat = abs(q.x - mat.x) < 0.61 && abs(q.z - mat.z) < 0.786
            }
        }
        for r in game.people?.crowd.near ?? [] where squared(r.pos, p) < (r.tool == nil ? 196 : 676) {
            var one = TownMix.Passer(id: r.id, pos: r.pos, speed: r.speed, stride: r.stride, stall: r.station?.kind)
            if let tool = r.tool, r.gesture == .work || r.gesture == .tend { one.tool = tool; one.strokes = tool.landed(r.time + r.phase) }
            s.people.append(one)
        }
        s.movement.wet = m.wet
        s.movement.onLake = m.onLake
        s.movement.airborne = m.airborne
        s.movement.climbing = m.mode == .climb || game.roofs?.ascent.isActive == true
        s.movement.rung = game.roofs?.rung ?? 0
        s.movement.terrace = game.roofs?.terrace != nil
        s.movement.grabbed = m.grabbed
        s.movement.stone = m.onStone
        s.movement.leap = m.leap
        s.movement.swim = m.swim
        s.movement.stroke = m.stroke
        s.movement.depth = m.depth
        s.movement.land = m.landed
        s.movement.splash = m.splash
        s.movement.bump = game.brushed
        return s
    }
}

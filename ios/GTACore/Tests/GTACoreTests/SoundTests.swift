// Every sound of a scripted walk against the ones that the original started (gerar-sons.mjs), and the mixer by its samples.
import Foundation
import XCTest
@testable import GTACore

private struct SoundReference: Decodable {
    struct Person: Decodable { let id: Int; let x, z, stride: Double; let station: String }
    struct Block: Decodable {
        let frames: Int, dt, x, z, yaw, heading, speed, height: Double, deck: Bool, inside: Int, night, talk, wet: Bool
        let swim, depth: Double, air, climb, stone: Bool, impulse, when: Int, force, side: Double, crowd: Int, gait: Double
        let deed, service: String, coins: Int, skip: Double, net: Int
        let sounds: [[Double]]
    }
    struct Habitat: Decodable { let id, kind: String; let x, y, z, radius: Double }
    let kinds: [String]
    let people: [Person]
    let blocks: [Block]
    let habitats: [Habitat]
    let lengths: [String: Double]
    let starts: [[Double]]
    static let shared = try! JSONDecoder().decode(SoundReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/sound.json"))
}

private struct Turned: Placed { let x = 0.0, z = 0.0, rot = 0.3 }

final class SoundTests: XCTestCase {
    func testAWalkSoundsAsInTheOriginal() {
        let reference = SoundReference.shared, town = TownSound()
        XCTAssertEqual(reference.kinds, Foley.allCases.map(\.rawValue))
        var walk = 0.0, stroke = 0.0, total = 0, casts = 0
        let phases: [(from: Int, phase: Fishing.Phase)] = [(2, .casting), (8, .waiting), (14, .strike), (17, .full), (19, .haul)]
        var people = reference.people.map { TownMix.Passer(id: $0.id, pos: Vec2($0.x, $0.z), speed: 0, stride: $0.stride, stall: Service(rawValue: $0.station)) }
        for (n, b) in reference.blocks.enumerated() {
            var expected = b.sounds[...]
            if b.net > 0 { casts += 1 }
            for f in 0..<b.frames {
                walk += b.dt * min(2.1, max(0.55, b.speed / 2.5))
                stroke += b.dt * 5
                for i in people.indices {
                    people[i].stride += b.dt * b.gait * 4.2
                    people[i].speed = b.gait * (people[i].id % 2 == 1 ? 1 : 0.2)
                }
                let hit = f == b.when ? b.impulse : 0
                var s = TownMix()
                (s.pos, s.yaw, s.heading, s.speed, s.height, s.walkTime) = (Vec2(b.x, b.z), b.yaw, b.heading, b.speed, b.height, walk)
                (s.deck, s.inside, s.night, s.dialogue) = (b.deck, b.inside > 0, b.night, b.talk)
                if b.inside == 2 {
                    let q = localPoint(Turned(), b.x, b.z)
                    s.onMat = abs(q.x - 1) < 0.61 && abs(q.z - 0.5) < 0.786
                }
                s.people = Array(people.prefix(b.crowd))
                let phase = b.net == 0 ? nil : phases.last { f >= $0.from && !(b.net == 2 && $0.phase == .full) }?.phase
                s.net = (phase ?? .idle, b.net > 0 && f < 2 ? casts - 1 : casts, f < 2 ? 0 : Double(f - 2) * b.dt)
                s.movement.wet = b.wet
                s.movement.airborne = b.air
                s.movement.swim = b.swim
                s.movement.stroke = stroke
                s.movement.depth = b.depth
                s.movement.climbing = b.climb
                s.movement.stone = b.stone
                switch hit {
                case 1: s.movement.leap = true
                case 2: s.movement.land = b.force
                case 3: s.movement.splash = b.force
                case 4: s.movement.bump = b.force * b.side
                case 5: s.movement.rung = b.side
                case 6: s.movement.grabbed = true
                default: break
                }
                town.begin(b.dt)
                if f == 5 && !b.deed.isEmpty { town.deed(b.deed, service: b.service, coins: b.coins) }
                if f == 7 && b.skip > 0 { town.skip(b.skip, pan: b.side * 0.4) }
                town.world(b.dt, s)
                for cue in town.cues {
                    guard let e = expected.popFirst() else { return XCTFail("extra sound in block \(n), frame \(f)") }
                    XCTAssertEqual(Int(e[0]), f, "block \(n)")
                    if e[1] < 0 {
                        XCTAssertEqual(cue.source, .tape)
                        XCTAssertEqual(cue.offset, Int(e[2]), "block \(n) frame \(f)")
                    } else {
                        XCTAssertEqual(cue.source, .effects)
                        XCTAssertEqual(cue.offset, SoundTables.effects[Foley.allCases[Int(e[1])]]![0], "block \(n) frame \(f)")
                    }
                    near(cue.gain, e[3], 2e-6, "gain, block \(n)")
                    near(cue.rate, e[4], 2e-6, "rate, block \(n)")
                    near(cue.pan ?? 9, e[5], 2e-6, "pan, block \(n)")
                    near(cue.after, e[6], 2e-6, "after, block \(n)")
                    total += 1
                }
                if let next = expected.first, Int(next[0]) <= f { return XCTFail("missing sound in block \(n), frame \(f): \(next)") }
            }
        }
        XCTAssertGreaterThan(total, 700)
    }

    func testBirdsAndTheLakeCallWhenTheOriginalOnesDo() {
        let r = SoundReference.shared, wild = NatureSound()
        let emitters = r.habitats.map { NatureEmitter(id: "habitat:" + $0.id, kind: NatureKind(rawValue: $0.kind)!, x: $0.x, y: $0.y, z: $0.z, radius: $0.radius) }
        let lengths = Dictionary(uniqueKeysWithValues: r.lengths.map { (NatureKind(rawValue: $0.key)!, $0.value) })
        var found: [[Double]] = []
        for i in 0..<1500 {
            for e in wild.update(0.1, ear: Point3(x: Double(i) * 0.03 - 20, y: 1.5, z: 6), yaw: 0, emitters, lengths: lengths) {
                guard case .start(let id, _, _, let duration, let gain, let pan) = e else { continue }
                XCTAssertLessThanOrEqual(abs(pan), 1)
                found.append([Double(i), Double(emitters.firstIndex { $0.id == id }!), gain, duration])
            }
        }
        XCTAssertEqual(found.count, r.starts.count)
        for (a, e) in zip(found, r.starts) { for k in 0..<4 { near(a[k], e[k], 2e-6, "\(a) \(e)") } }
    }

    func testTheMixerKeepsTimePlaceAndLevel() {
        let mixer = SoundMixer(rate: 48000), tone = SoundSamples((0..<24000).map { _ in 0.5 }, rate: 24000)
        var l = [Float](repeating: 9, count: 480), r = l
        func block() { mixer.render(&l, &r, 480) }
        block()
        XCTAssertEqual(l.map(abs).max(), 0)
        mixer.play(tone, lasting: 0.02, gain: 0.5, pan: -1, after: 0.005)
        block()
        XCTAssertEqual(l[239], 0)
        XCTAssertEqual(l[300], 0.5 * 0.5 * 0.7, accuracy: 1e-4)
        XCTAssertEqual(r[300], 0, accuracy: 1e-6)
        block(); block()
        // 5 ms of waiting and 20 ms of sound, then silence.
        XCTAssertEqual(l[230], 0.175, accuracy: 1e-4)
        XCTAssertEqual(l[260], 0)
        // Twice the speed lasts half the time, and both ears get the same without a place.
        mixer.play(tone, lasting: 0.02, gain: 0.5, rate: 2)
        block()
        XCTAssertEqual(l[470], r[470])
        XCTAssertGreaterThan(l[470], 0.17)
        block()
        XCTAssertEqual(l[10], 0)
        // The level of a bus glides to silence.
        mixer.play(tone, gain: 0.5)
        mixer.setLevel(.world, 0)
        for _ in 0..<40 { block() }
        XCTAssertLessThan(l[400], 1e-4)
    }

    func testTheRecordingsAreWhole() throws {
        let tape = try XCTUnwrap(SoundSamples(wav: Repo.data("public/audio/vila/" + SoundTables.tapeFile)))
        let effects = try XCTUnwrap(SoundSamples(wav: Repo.data("ios/Dados/efeitos.wav")))
        for takes in SoundTables.tape.values { for t in takes { XCTAssertLessThanOrEqual(t[0] + t[1], tape.data.count) } }
        for e in SoundTables.effects.values {
            XCTAssertLessThanOrEqual(e[0] + e[1], effects.data.count)
            XCTAssertGreaterThan(effects.data[e[0]..<e[0] + e[1]].map(abs).max()!, 0.05)
        }
        for c in Chime.allCases {
            let peak = c.samples.data.map(abs).max()!
            XCTAssertGreaterThan(peak, 0.03)
            XCTAssertLessThan(peak, 1)
        }
        XCTAssertEqual(SoundTables.voices.count, 45)
        XCTAssertNil(SoundSamples(wav: Data(count: 60)))
    }

    /// Walks the real village and listens to what comes out.
    func testTheVillageIsHeard() throws {
        let game = try GameVillageTests.game(), sound = Soundscape(rate: 48000, habitats: try XCTUnwrap(SceneryTests.file).get().habitats)
        sound.tape = SoundSamples(wav: try Repo.data("public/audio/vila/" + SoundTables.tapeFile))
        sound.effects = SoundSamples(wav: try Repo.data("ios/Dados/efeitos.wav"))
        let silent = SoundSamples([Float](repeating: 0.2, count: 48000), rate: 8000)
        (sound.voices, sound.nature) = (SoundSamples([Float](repeating: 0.2, count: 600000), rate: 8000), [.birds: silent, .lake: silent])
        var input = GameInput(), l = [Float](repeating: 0, count: 800), r = l, peak: Float = 0, heard = 0
        input.moveY = 1
        for i in 0..<900 {
            let events = game.update(1.0 / 60, input, now: 0)
            sound.update(1.0 / 60, game, i == 0 ? [.missionStart(0)] : events)
            sound.mixer.render(&l, &r, 800)
            let top = max(l.map(abs).max()!, r.map(abs).max()!)
            peak = max(peak, top)
            if top > 0.002 { heard += 1 }
        }
        XCTAssertGreaterThan(sound.started, 15)
        XCTAssertGreaterThan(heard, 200)
        XCTAssertLessThan(peak, 1)
        sound.pause(true)
        for _ in 0..<20 { sound.mixer.render(&l, &r, 800) }
        XCTAssertLessThan(l.map(abs).max()!, 1e-3)
    }
}

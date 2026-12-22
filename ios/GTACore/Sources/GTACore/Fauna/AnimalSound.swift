// What the animals of the yards let hear: the part of src/town-audio.ts for hooves, pecks and troughs, their calls for
// src/fauna-audio.ts, and the whistle and the hand on the coat of src/yard-sound.ts.
import Foundation

/// A take of one material, for the private `play` of `TownSound`.
public struct AnimalNoise: Equatable, Sendable {
    public let kind: Foley
    public let gain: Double
    public var rate = 1.0, after = 0.0
    public let pan: Double
    /// Gives way to the nearer sounds.
    public var isAmbient = false
}

/// The hooves of the donkey that he rides, as they strike in this frame. Bits as in `DonkeyStride`.
public struct HoofBeat: Equatable, Sendable { public let strikes: Int, trot: Double }

struct AnimalSound {
    private struct Heard { var time = 0.0, elapsed = -1.0, response: AnimalCue.Response?, next = 0.0 }
    private var heard: [String: Heard] = [:], time = 0.0

    /// Once for every frame, after the animals moved. `mounted` sounds only by its hooves.
    mutating func update(_ dt: Double, _ mix: TownMix, _ animals: [Animal], mounted: Animal?, hooves: HoofBeat?, random: () -> Double) -> [AnimalNoise] {
        time += dt
        var out: [AnimalNoise] = []
        if let hooves, mounted != nil {
            let isHard = mix.footing == .stone
            var after = 0.0
            for i in 0..<4 where hooves.strikes & 1 << i != 0 {
                let pan = mix.bodyPan(i % 2 == 1 ? 0.16 : -0.16, 0.02), rate = (i < 2 ? 1.02 : 0.91) + (isHard ? 0.09 : 0) + 0.055 * random()
                out.append(AnimalNoise(kind: .hoof, gain: 0.105 + 0.025 * hooves.trot, rate: rate, after: after, pan: pan))
                if isHard { out.append(AnimalNoise(kind: .stone, gain: 0.037, rate: 1.18, after: after, pan: pan)) }
                after += 0.024
            }
        }
        for a in animals where a !== mounted {
            let far = distance(mix.pos, a.pos)
            if far >= 9 { continue }
            let level = pow(1 - far / 9, 1.6) * (mix.inside ? 0.17 : 1) * (mix.dialogue ? 0.56 : 1), cue = a.cue
            var h = heard[a.id] ?? Heard()
            func play(_ kind: Foley, _ gain: Double, _ rate: Double = 1, isAmbient: Bool = false) {
                out.append(AnimalNoise(kind: kind, gain: gain * level, rate: rate, pan: mix.pan(a.pos), isAmbient: isAmbient))
            }
            if let cue, cue.response == .water || cue.response == .grain {
                func isPassing(_ t: Double) -> Bool { cue.elapsed >= t && cue.elapsed < t + dt + 0.001 && (h.response != cue.response || h.elapsed < t) }
                if a.kind == .chicken {
                    if isPassing(0.59) { play(.grain, 0.117) }
                    if isPassing(1.22) || isPassing(1.74) || isPassing(2.27) { play(.peck, 0.135, 0.93 + 0.17 * random()) }
                } else {
                    if isPassing(0.64) { play(.clay, 0.077, 0.85) }
                    if isPassing(1.12) || isPassing(2.05) { play(.pour, 0.061, 0.83) }
                }
            } else if a.kind == .donkey, a.speed > 0.11, time >= h.next {
                play(.hoof, 0.099, clamp(0.88 + 0.2 * a.speed, 0.85, 1.13), isAmbient: true)
                h.next = time + clamp(0.45 / a.speed, 0.36, 1.12)
            }
            (h.elapsed, h.response, h.time) = (cue?.elapsed ?? -1, cue?.response, time)
            heard[a.id] = h
        }
        heard = heard.filter { time - $0.value.time <= 1 }
        return out
    }
}

extension Animal {
    /// Its voice, for `NatureSound`.
    public var emitter: NatureEmitter {
        NatureEmitter(id: "animal:" + id, kind: kind == .chicken ? .chicken : .donkey, x: pos.x, y: y, z: pos.z, eating: cue?.response == .grain || cue?.response == .water)
    }
}

/// Two short sounds made here. A new one ends the one before; `stop` fades it with a time constant of 13 ms and ends it after 70 ms.
public enum YardSound: CaseIterable, Sendable {
    case rub, whistle
    public var gain: Double { self == .rub ? 0.82 : 0.84 }
    private static let rubbing = YardSound.rub.samples, whistling = YardSound.whistle.samples
    /// `samples`, computed once.
    var recording: SoundSamples { self == .rub ? Self.rubbing : Self.whistling }

    public var samples: SoundSamples {
        let rate = 24000.0, tau = 2 * Double.pi
        var out = [Float](repeating: 0, count: self == .rub ? 74640 : 24960), seed: UInt32 = 981859
        func noise() -> Double { seed = seed &* 1664525 &+ 1013904223; return Double(seed) / 2147483648 - 1 }
        func pulse(_ t: Double, _ d: Double, _ start: Double, _ end: Double) -> Double { ease(t / start) * ease((d - t) / end) }
        var air = 0.0, body = 0.0, soft = 0.0
        if self == .rub {
            // A broad rustle of cloth over the slower, lower layer of the hand, with a short rest after each stroke.
            var lift = 0.0, grain = 0.0
            for n in out.indices {
                let t = Double(n) / rate, w = noise()
                grain += 0.003 * (noise() - grain)
                air += 0.52 * (w - air); body += 0.12 * (w - body); soft += 0.018 * (body - soft); lift += 0.047 * (w - lift)
                let p = t - 0.54, q = t - 1.68
                let there: Double = pulse(p, 0.81, 0.34, 0.43) + 0.71 * pulse(p - 0.72, 0.34, 0.16, 0.18)
                let again: Double = 0.87 * pulse(q, 0.84, 0.31, 0.37) + 0.59 * pulse(q - 0.72, 0.48, 0.18, 0.28)
                let cloth: Double = 0.063 * (body - soft) + 0.026 * (air - body) + 0.081 * (lift - soft)
                out[n] = Float((there + again) * (1 + 0.4 * tanh(16 * grain)) * cloth)
            }
            return SoundSamples(out, rate: rate)
        }
        // A rising breath and then a longer, falling note.
        var breath = 0.0, phase = 0.0
        for n in out.indices {
            let s = Double(n) / rate, isSecond = s > 0.363, t = s - (isSecond ? 0.398 : 0.04), d = isSecond ? 0.594 : 0.275, w = noise()
            air += 0.57 * (w - air); body += 0.24 * (w - body); soft += 0.055 * (body - soft)
            breath += 0.0035 * (noise() - breath)
            let u = clamp(t / d), lip = ease(t / 0.083), release = ease((u - 0.57) / 0.435)
            let base: Double = isSecond ? 1440 + 275 * lip - 536 * release + 60 * sin(u * .pi) : 1080 + 365 * lip + 58 * u - 56 * release
            phase = (phase + tau * (base + 23 * sin(32 * t) * u + 98 * breath) / rate).truncatingRemainder(dividingBy: tau)
            let wind: Double = (air - body) * 0.031 + (body - soft) * 0.032, level = pulse(t, d, isSecond ? 0.068 : 0.047, isSecond ? 0.143 : 0.05)
            let tone: Double = sin(phase) + 0.102 * sin(2 * phase + 0.33) + 0.025 * sin(3 * phase)
            let blown: Double = pulse(t + 0.037, d + 0.073, 0.052, 0.085) * wind * (1.27 - 0.79 * level)
            out[n] = Float(level * (isSecond ? 0.095 : 0.086) * (1 + 1.91 * breath) * tone + blown)
        }
        return SoundSamples(out, rate: rate)
    }
}

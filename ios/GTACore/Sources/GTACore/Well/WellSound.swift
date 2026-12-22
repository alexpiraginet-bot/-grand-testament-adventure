// The drum, the pail and the water of the well: port of src/well-sound.ts. It only decides what is heard; SoundMixer plays it.
import Foundation

public final class WellSound {
    public enum Take: Sendable { case draw, splash }
    /// `play` takes the place of what was heard before. Times are seconds of the recording; without a length it plays to its end.
    public enum Cue: Equatable, Sendable {
        case play(Take, from: Double, lasting: Double?, rate: Double)
        case stop
    }
    /// Level of both takes, and the seconds in which they appear and vanish.
    public static let gain = 0.88, fadeIn = 0.012, fadeOut = 0.065

    /// Each gesture has its own part of the recording, so a slow phone never lets the pail fall before it was tipped.
    private static let spans = [(0.52, 1.86), (1.90, 3.13), (3.62, 4.91), (5.20, Winch.duration)]
    private var stage = -1, playing: (once: Bool, rate: Double)?
    private var returning = false, dropped = false

    public init() {}

    private func stop() -> Cue? {
        stage = -1
        defer { playing = nil }
        return playing == nil ? nil : .stop
    }

    /// Once per frame with the frame of the well in motion. The clock of the game leads, also when he pulls with more strength.
    public func update(_ f: WinchFrame?, enabled: Bool, boosted: Bool) -> Cue? {
        guard let f else {
            (dropped, returning) = (false, false)
            return playing?.once == true && enabled ? nil : stop()
        }
        if !enabled { return stop() }
        if let start = f.releaseAt {
            let cut = returning ? nil : stop()
            returning = true
            guard !dropped, let splash = f.splashAt, splash > start, f.t >= splash else { return cut }
            dropped = true
            playing = (true, 1)
            return .play(.splash, from: min(0.2, f.t - splash), lasting: nil, rate: 1)
        }
        (dropped, returning) = (false, false)
        guard let now = Self.spans.firstIndex(where: { f.t >= $0.0 && f.t < $0.1 }) else { return stop() }
        let rate = boosted && f.t >= 1 && f.t < 2.59 ? 1.15 : 1
        if now == stage && (playing == nil || playing!.rate == rate) { return nil }
        // Another speed continues from this instant.
        stage = now
        playing = (false, rate)
        return .play(.draw, from: f.t, lasting: max(0.02, Self.spans[now].1 - f.t), rate: rate)
    }

    /// The recording, made once: the drum rasps at each pull, and drops ring against the clay with a pitch that rises as the flask fills.
    public static func samples(_ take: Take) -> SoundSamples { take == .draw ? draw : splash }
    private static let draw = synthesis(.draw), splash = synthesis(.splash)

    private static func synthesis(_ take: Take) -> SoundSamples {
        let rate = 24000.0, tau = 2 * Double.pi, draw = take == .draw
        let n = Int((rate * (draw ? Winch.duration : 0.56)).rounded(.up))
        var pcm = [Float](repeating: 0, count: n), seed: UInt32 = 3469319
        func unit() -> Double {
            seed = seed &* 1664525 &+ 1013904223
            return Double(seed) / 4294967296
        }
        func ring(_ at: Double, _ freq: Double, _ tail: Double, _ gain: Double, _ chirp: Double = 0) {
            let start = Int((at * rate + 0.5).rounded(.down)), end = min(n, start + Int((tail * 5 * rate + 0.5).rounded(.down)))
            let decay = exp(-1 / (rate * tail))
            var level = gain
            for i in stride(from: start, to: end, by: 1) {
                let t = Double(i - start) / rate
                pcm[i] = Float(Double(pcm[i]) + level * ease(t / 0.002) * sin(tau * freq * t * (1 + chirp * t)))
                level *= decay
            }
        }
        func hit(_ at: Double, _ gain: Double) {
            for (freq, level, tail) in [(127.0, 0.075, 0.060), (311, 0.034, 0.041), (472, 0.024, 0.022), (820, 0.016, 0.024), (2016, 0.012, 0.009)] {
                ring(at, freq, tail, level * gain)
            }
        }
        func bubble(_ t: Double, _ volume: Double) {
            for _ in 0..<35 {
                let s = unit(), d = unit(), at = t + 0.24 * d * d, freq = 315 + s * s * 1820
                let tail = 0.013 + 0.012 * unit(), level = volume * (1 - d) * (0.011 + 0.014 * unit())
                ring(at, freq, tail, level, 3 + unit() * 7)
            }
        }
        let impact = draw ? Winch.plunge : 0.008
        bubble(impact, 1.05)
        hit(impact + 0.011, 0.45)
        if draw {
            for (at, gain) in [(0.665, 0.41), (1.70, 0.36), (1.94, 0.27), (2.89, 0.4), (5.244, 0.6), (5.543, 0.6)] { hit(at, gain) }
            bubble(0.825, 0.42)
            bubble(1.39, 0.28)
            var at = 3.67
            while at < 4.65 {
                let water = Winch.flow(at - 0.18), u = at - 3.67, freq = 640 + u * 350 + unit() * 232
                ring(at, freq, 0.021, 0.027 * water, 1.5 + unit())
                ring(at, 1650 + 1230 * unit(), 0.009, 0.013 * water, 5.7)
                at += 0.004 + unit() * 0.014
            }
            for k in 0..<8 {
                let start = 1.49 + Double(k) * 0.13 + unit() * 0.05
                ring(start, 875 + unit() * 547, 0.024, 0.017 * (1 - Double(k) / 8), 4.91)
            }
        }
        var grain = 0.0, barrel = 0.0, hiss = 0.0, fizz = 0.0, phase = 0.0
        for i in 0..<n {
            let t = Double(i) / rate, w = 2 * unit() - 1
            grain += 0.002 * (w - grain)
            barrel += 0.098 * (w - barrel)
            hiss += 0.63 * (w - hiss)
            fizz += 0.30 * (w - fizz)
            func wave(_ a: Double, _ b: Double) -> Double { ease((t - a) / 0.12) * ease((b - t) / 0.15) }
            let force = draw ? wave(0.54, 0.9) + wave(1, 1.71) + wave(1.96, 2.61) + 0.91 * wave(5.25, 5.90) : 0
            phase += tau * (89 + 61 * force + 13 * sin(t * 19) + 242 * grain) / rate
            let creak = 0.009 * sin(phase) + 0.006 * sin(phase * 2.1) + 0.005 * sin(phase * 3.02)
            let roll = force * (0.84 + 6 * grain) * (0.055 * (barrel - grain) + 0.013 * (hiss - fizz) + creak)
            func spray(_ at: Double) -> Double { ease((t - at) / 0.019) * exp(-max(0, t - at) * 13.5) }
            let spatter = spray(impact) + (draw ? 0.52 * spray(0.83) + 0.33 * spray(1.40) : 0), pour = draw ? Winch.flow(t - 0.18) : 0
            let stream = (0.047 * (fizz - barrel) + 0.025 * (hiss - fizz) + 0.022 * barrel) * (pour + spatter * 1.65)
            pcm[i] = Float((Double(pcm[i]) + roll + stream) * ease(Double(n - i - 1) / (0.04 * rate)))
        }
        return SoundSamples(pcm, rate: rate)
    }
}

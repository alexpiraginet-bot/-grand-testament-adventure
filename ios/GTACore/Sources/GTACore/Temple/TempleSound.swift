// The sound of the court, made from noise and tones as in src/templo/sound.ts: wood landing on stone, coins running over
// the floor, the air of a large open place, and a mark when a line of Scripture comes on. There are no recordings.
import Foundation

/// One sound to start in this frame. It plays the same in both ears.
public struct TempleCue: Equatable, Sendable {
    public enum Tone: Hashable, CaseIterable, Sendable { case air, table, wood, coin, line, word }
    public let tone: Tone
    public var gain = 1.0, rate = 1.0
    /// Seconds from now.
    public var after = 0.0
    /// Seconds in which it comes in and goes away.
    public var fade = 0.0
}

/// Decides what is heard. `SoundMixer` plays it with the samples of each tone.
struct TempleSound {
    private static let airLength = 8.0, airFade = 0.5
    private var random = SeededRandom(2113)
    private var debt = 0.0, airLeft = 0.0

    mutating func landed(_ t: TemplePhysics.Thud) -> TempleCue? {
        t.strength < 0.06 ? nil : TempleCue(tone: t.kind == .table ? .table : .wood, gain: t.strength)
    }

    /// `money` is how much of it is moving, 0...1: more of it, more chimes.
    mutating func update(_ dt: Double, money: Double) -> [TempleCue] {
        var cues: [TempleCue] = []
        airLeft -= dt
        if airLeft <= 0 {
            airLeft = Self.airLength - Self.airFade
            cues.append(TempleCue(tone: .air, fade: Self.airFade))
        }
        debt = money <= 0.004 ? 0 : debt + money * 55 * dt
        while debt >= 1 {
            debt -= 1
            cues.append(TempleCue(tone: .coin, gain: (0.028 + 0.03 * random.next()) / 0.058, rate: (3100 + random.next() * 4200) / 5200, after: random.next() * 0.03))
        }
        return cues
    }

    static func line(_ line: TempleData.Line) -> TempleCue { TempleCue(tone: line.versiculo == "Matt.21.13" ? .word : .line) }

    // MARK: Synthesis

    fileprivate static func samples(_ tone: TempleCue.Tone) -> SoundSamples {
        let rate = 48000.0
        /// Up in `attack` seconds and down exponentially until `end`, where it is as low as `floor`.
        func envelope(_ t: Double, _ peak: Double, _ attack: Double, _ end: Double, _ floor: Double) -> Double {
            t < attack ? peak * t / attack : peak * pow(floor / peak, min(1, (t - attack) / (end - attack)))
        }
        func render(_ seconds: Double, _ value: (Double) -> Double) -> [Double] { (0..<Int(seconds * rate)).map { value(Double($0) / rate) } }
        /// A tone that glides from one pitch to another in `over` seconds.
        func glide(_ seconds: Double, from a: Double, to b: Double, over: Double, _ level: (Double) -> Double) -> [Double] {
            var turn = 0.0
            return render(seconds) { t in
                defer { turn += 2 * .pi * a * pow(b / a, min(1, t / over)) / rate }
                return level(t) * sin(turn)
            }
        }
        func bell(_ tones: [(Double, Double, Double)]) -> [Double] {
            render(tones.map { $0.1 + $0.2 + 0.05 }.max()!) { t in
                tones.reduce(0) { sum, tone in
                    let (f, delay, length) = tone, s = t - delay
                    if s < 0 || s > length + 0.05 { return sum }
                    return sum + envelope(s, 0.07, 0.03, length, 0.0004) * 2 / .pi * asin(sin(2 * .pi * f * s))
                }
            }
        }
        func knock(_ peak: Double, _ pitch: Double, _ speed: Double, _ end: Double) -> [Double] {
            let noise = filtered(brown(Int(0.5 * speed * rate) + 2), pitch, rate, band: true, speed: speed)
            return zip(render(0.5) { envelope($0, peak, 0.006, end, 0.0008) }, noise).map(*)
        }
        var out: [Double]
        switch tone {
        case .air: out = filtered(brown(Int(airLength * rate)), 520, rate, band: false, speed: 1).map { $0 * 0.05 }
        case .table:
            let body = glide(0.32, from: 82, to: 44, over: 0.2) { envelope($0, 0.5, 0, 0.3, 0.0008) }
            out = knock(1.5, 190, 0.9, 0.42)
            for i in body.indices { out[i] += body[i] }
        case .wood: out = knock(0.7, 620, 1.7, 0.2)
        case .coin: out = glide(0.2, from: 5200, to: 5200 * 0.985, over: 0.09) { envelope($0, 0.058, 0.002, 0.115, 0.0003) }
        case .line: out = bell([(587.3, 0, 0.5)])
        case .word: out = bell([(392, 0, 1.4), (587.3, 0.12, 1.6), (784, 0.26, 1.9)])
        }
        return SoundSamples(out.map { Float($0 * 0.9) }, rate: rate)
    }

    /// Low rumbling noise.
    private static func brown(_ count: Int) -> [Double] {
        var random = SeededRandom(7), last = 0.0
        return (0..<count).map { _ in
            last = (last + 0.02 * (random.next() * 2 - 1)) / 1.02
            return last * 3.5
        }
    }

    /// The low-pass and band-pass filters of the browser, over noise played at another speed.
    private static func filtered(_ x: [Double], _ pitch: Double, _ rate: Double, band: Bool, speed: Double) -> [Double] {
        let w = 2 * .pi * pitch / rate, c = cos(w), alpha = sin(w) / (2 * (band ? 0.8 : pow(10, 0.05)))
        let b0 = band ? alpha : (1 - c) / 2, b1 = band ? 0 : 1 - c, b2 = band ? -alpha : (1 - c) / 2
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
        return (0..<Int(Double(x.count - 1) / speed)).map { i in
            let at = Double(i) * speed, k = Int(at), x0 = mix(x[k], x[k + 1], at - Double(k))
            let y0 = (b0 * x0 + b1 * x1 + b2 * x2 + 2 * c * y1 - (1 - alpha) * y2) / (1 + alpha)
            (x2, x1, y2, y1) = (x1, x0, y1, y0)
            return y0
        }
    }
}

extension TempleCue.Tone {
    /// The sound itself, at 48 kHz.
    public var samples: SoundSamples { TempleSound.samples(self) }
}

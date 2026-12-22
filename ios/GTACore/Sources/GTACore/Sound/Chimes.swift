// The small sounds of the missions: port of the synthesised ones in src/audio.ts.
import Foundation

public enum Chime: Hashable, CaseIterable, Sendable {
    case begin, mission, line, done, finale

    /// The sound itself, at 48 kHz.
    public var samples: SoundSamples {
        var out: [Double] = []
        let rate = 48000.0
        func put(_ at: Double, _ seconds: Double, _ value: (Double) -> Double) {
            let first = Int(at * rate), count = Int(seconds * rate)
            if out.count < first + count { out += Array(repeating: 0, count: first + count - out.count) }
            for i in 0..<count { out[first + i] += value(Double(i) / rate) }
        }
        func tone(_ f: Double, _ seconds: Double, _ amp: Double, _ decay: Double, at: Double = 0, attack: Double = 0.004) {
            for (times, share) in [(1.0, 1.0), (2.0, 0.25)] {
                put(at, seconds + decay * 4) { t in
                    let level = t < attack ? t / attack : exp(-(t - attack) / decay)
                    return amp * share * level * sin(2 * .pi * f * times * t)
                }
            }
        }
        func thump(_ amp: Double) {
            var turn = 0.0
            put(0, 0.8) { t in
                let f = 90 * pow(46.0 / 90, min(1, t / 0.2))
                turn += 2 * .pi * f / rate
                return amp * exp(-t / 0.16) * sin(turn)
            }
        }
        switch self {
        case .begin: thump(0.55)
        case .mission: thump(0.28)
        case .line: tone(660, 0.09, 0.06, 0.03)
        case .done: tone(880, 0.5, 0.17, 0.16); tone(1318.5, 0.7, 0.17, 0.22, at: 0.1)
        case .finale:
            thump(0.5)
            for (i, f) in [293.66, 440.0, 587.33, 739.99].enumerated() { tone(f, 2.6, 0.12, 0.9, at: 0.05 * Double(i), attack: 0.05) }
        }
        return SoundSamples(out.map { Float($0) }, rate: rate)
    }
}

// Port of cadence() in src/foot-gait.ts. The foot placement of that file (contact, heel roll, stairs) is not ported yet.
import Foundation

/// Playback rate of the delivered walk clip for a ground speed. `grade` is rise over run, `load` 1 with both hands full.
public func cadence(_ speed: Double, grade: Double = 0, load: Double = 0) -> Double {
    if speed <= 0.06 { return 0 }
    let native: Double
    if speed <= 1.2 { native = 0.68 + 0.42 * speed / 1.2 }
    else if speed <= 2.5 { native = 1.10 + 0.58 * (speed - 1.2) / 1.3 }
    else { native = 1.68 + (0.17 + 0.084 * load) * min(1, (speed - 2.5) / 2.7) }
    let steep = ease((abs(grade) - 0.22) / (0.48 - 0.22))
    return min(2.24, native * (1 + 0.32 * steep))
}

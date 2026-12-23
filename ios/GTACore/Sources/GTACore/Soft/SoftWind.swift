// How the wind of a place moves an awning or a sail: the loops are of the same length and phase, so two neighbours can be mixed.
import Foundation

public struct SoftWind: Sendable {
    /// Clips from the weakest to the strongest.
    private let clips: [Int]
    /// The wind at which each of them is alone. Below the first one the cloth comes to rest.
    static let steps = [0.25, 0.6, 1.0]
    /// Seconds ahead of the others, and how fast time goes for this one.
    let phase, pace: Double

    /// `place` makes neighbours differ, always in the same way.
    public init?(_ piece: SoftPiece, at place: Vec2, clips names: [String] = ["brisa", "vento", "rajada"]) {
        let found = names.compactMap(piece.clip)
        guard found.count == Self.steps.count, found.count == names.count else { return nil }
        clips = found
        let a = sin(place.x * 12.9898 + place.z * 78.233) * 43758.5453, b = sin(place.x * 39.346 + place.z * 11.135) * 24634.6345
        phase = (a - a.rounded(.down)) * piece.clips[found[0]].duration
        pace = 0.94 + 0.12 * (b - b.rounded(.down))
    }

    /// `wind`: 0 still air, 1 a gust.
    public func play(_ wind: Double, time: Double) -> (SoftPlay, SoftPlay, share: Double) {
        let w = wind.isFinite ? clamp(wind) : 0, t = time * pace + phase, s = Self.steps
        if w <= s[0] { return (.rest, SoftPlay(clips[0], t), w / s[0]) }
        let i = w < s[1] ? 0 : 1
        return (SoftPlay(clips[i], t), SoftPlay(clips[i + 1], t), clamp((w - s[i]) / (s[i + 1] - s[i])))
    }

    /// Wind that comes and goes around `mean`, in slow waves that cross the village with the gusts of the trees.
    public static func strength(mean: Double, at p: Vec2, time t: Double) -> Double {
        let far = p.x * 0.27 + p.z * 0.31
        return clamp(mean * (1 + 0.42 * sin(far * 0.2 + t * 0.41) + 0.27 * sin(far * 0.5 + t * 0.97 + 1.3) + 0.14 * sin(far + t * 1.34)))
    }
}

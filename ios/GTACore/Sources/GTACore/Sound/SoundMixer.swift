// Adds the voices into stereo. The audio thread calls `render`; everything else comes from the game. There is no Apple code here,
// so the same mix can be rendered and measured on any machine.
import Foundation

/// A mono recording in memory.
public final class SoundSamples: @unchecked Sendable {
    public let data: [Float]
    public let rate: Double
    public init(_ data: [Float], rate: Double) { self.data = data; self.rate = rate }
    public var seconds: Double { Double(data.count) / rate }

    /// A WAV of 16 bit mono samples.
    public convenience init?(wav: Data) {
        let b = [UInt8](wav)
        func u32(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 | Int(b[i + 2]) << 16 | Int(b[i + 3]) << 24 }
        guard b.count > 44, b[0...3].elementsEqual("RIFF".utf8), b[8...11].elementsEqual("WAVE".utf8), b[36...39].elementsEqual("data".utf8),
              b[20] == 1, b[22] == 1, b[34] == 16, u32(40) == b.count - 44 else { return nil }
        self.init((0..<(b.count - 44) / 2).map { Float(Int16(bitPattern: UInt16(b[44 + $0 * 2]) | UInt16(b[45 + $0 * 2]) << 8)) / 32768 }, rate: Double(u32(24)))
    }
}

public final class SoundMixer: @unchecked Sendable {
    /// The world goes quiet when the game stops; the interface does not.
    public enum Bus: Int, Sendable { case world, interface }

    private struct Voice {
        let id: Int
        let samples: SoundSamples
        let bus: Bus
        var position, step: Double
        let start, end: Double
        /// Output frames before it starts.
        var wait: Int
        var left, right, toLeft, toRight: Float
        /// Share of the way to the new level that each frame covers.
        var glide: Float
        let fadeIn, fadeOut: Double
        let isNoise: Bool
        var cut: Float = 1, cutStep: Float = 0
    }
    private enum Change { case level(Int, Float, Float, Double), cut(Int, Double), silence(Bus) }

    public let rate: Double
    private let lock = NSLock()
    private var incoming: [Voice] = [], changes: [Change] = [], targets: [Float] = [0.7, 0.7]
    // Only the audio thread touches these.
    private var voices: [Voice] = [], levels: [Float] = [0.7, 0.7]
    private var next = 0
    private var wantedHush: Float = 0, hush: Float = 0, low: (Float, Float) = (0, 0)

    public init(rate: Double) {
        self.rate = rate
        incoming.reserveCapacity(64); voices.reserveCapacity(64); changes.reserveCapacity(128)
    }

    /// Equal power, as the panner of the browser. Without a place it is the same in both ears.
    private static func ears(_ gain: Double, _ pan: Double?) -> (Float, Float) {
        guard let pan else { return (Float(gain), Float(gain)) }
        let a = (clamp(pan, -1, 1) + 1) * .pi / 4
        return (Float(gain * cos(a)), Float(gain * sin(a)))
    }

    /// Times in seconds of the recording. Returns a number to change or stop it.
    /// Two noises that take turns keep their loudness only when their powers add up to one.
    @discardableResult
    public func play(_ samples: SoundSamples, from offset: Double = 0, lasting: Double? = nil, gain: Double, rate speed: Double = 1, pan: Double? = nil,
                     after: Double = 0, bus: Bus = .world, fadeIn: Double = 0, fadeOut: Double = 0, isNoise: Bool = false) -> Int {
        let start = max(0, offset * samples.rate), end = min(Double(samples.data.count) - 1, start + (lasting ?? .infinity) * samples.rate)
        let (l, r) = Self.ears(gain, pan)
        lock.lock()
        defer { lock.unlock() }
        next += 1
        guard end > start, speed > 0 else { return next }
        incoming.append(Voice(id: next, samples: samples, bus: bus, position: start, step: speed * samples.rate / rate, start: start, end: end, wait: Int(max(0, after) * rate),
                              left: l, right: r, toLeft: l, toRight: r, glide: 1, fadeIn: fadeIn * samples.rate, fadeOut: fadeOut * samples.rate, isNoise: isNoise))
        return next
    }

    public func move(_ id: Int, gain: Double, pan: Double?, over seconds: Double) {
        let (l, r) = Self.ears(gain, pan)
        lock.lock(); changes.append(.level(id, l, r, seconds)); lock.unlock()
    }

    public func stop(_ id: Int, over seconds: Double = 0.03) { lock.lock(); changes.append(.cut(id, seconds)); lock.unlock() }

    /// Ends everything on a bus.
    public func silence(_ bus: Bus) { lock.lock(); changes.append(.silence(bus)); incoming.removeAll { $0.bus == bus }; lock.unlock() }

    /// 0 is silent. The change takes a few hundredths of a second.
    public func setLevel(_ bus: Bus, _ level: Double) { lock.lock(); targets[bus.rawValue] = Float(level * 0.7); lock.unlock() }

    /// 0 is the world as it sounds, 1 as somebody hears it who hardly hears: dull and far away.
    public func setHush(_ amount: Double) { lock.lock(); wantedHush = Float(clamp(amount)); lock.unlock() }

    public func render(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, _ frames: Int) {
        for i in 0..<frames { left[i] = 0; right[i] = 0 }
        // If the game is writing at this very moment, its sounds start in the next block.
        var goal = levels, dull = hush
        if lock.try() {
            voices.append(contentsOf: incoming)
            incoming.removeAll(keepingCapacity: true)
            for change in changes { apply(change) }
            changes.removeAll(keepingCapacity: true)
            goal = targets
            dull = wantedHush
            lock.unlock()
        }
        let glide = Float(1 - exp(-1 / (0.025 * rate)))
        for n in voices.indices { add(n, goal, glide, left, right, frames) }
        let settled = Float(1 - pow(1 - Double(glide), Double(frames)))
        for b in levels.indices { levels[b] += (goal[b] - levels[b]) * settled }
        voices.removeAll { $0.position >= $0.end || $0.cut <= 0 }
        if dull > 0 || hush > 0.001 { soften(dull, left, right, frames) }
    }
    /// Only what is below a few hundred hertz comes through, and little of that.
    private func soften(_ to: Float, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, _ frames: Int) {
        let glide = Float(1 - exp(-1 / (0.35 * rate))), pass = Float(1 - exp(-2 * .pi * 260 / rate))
        for i in 0..<frames {
            hush += (to - hush) * glide
            low.0 += (left[i] - low.0) * pass
            low.1 += (right[i] - low.1) * pass
            left[i] += (low.0 * 0.6 - left[i]) * hush
            right[i] += (low.1 * 0.6 - right[i]) * hush
        }
    }

    private func apply(_ change: Change) {
        switch change {
        case .level(let id, let l, let r, let seconds):
            guard let n = voices.firstIndex(where: { $0.id == id }) else { return }
            voices[n].toLeft = l
            voices[n].toRight = r
            voices[n].glide = seconds > 0 ? Float(1 - exp(-1 / (seconds * rate))) : 1
        case .cut(let id, let seconds):
            guard let n = voices.firstIndex(where: { $0.id == id }) else { return }
            voices[n].cutStep = seconds > 0 ? Float(1 / (seconds * rate)) : 1
        case .silence(let bus):
            for n in voices.indices where voices[n].bus == bus { voices[n].cutStep = Float(1 / (0.02 * rate)) }
        }
    }

    private func add(_ n: Int, _ goal: [Float], _ glide: Float, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, _ frames: Int) {
        var v = voices[n]
        let skipped = min(v.wait, frames)
        v.wait -= skipped
        var bus = levels[v.bus.rawValue]
        let to = goal[v.bus.rawValue]
        if skipped < frames {
            v.samples.data.withUnsafeBufferPointer { data in
                for i in skipped..<frames {
                    if v.position >= v.end || v.cut <= 0 { break }
                    let k = Int(v.position), part = Float(v.position - Double(k))
                    let a = data[k], b = data[min(k + 1, data.count - 1)]
                    var level = v.cut
                    var fade = 1.0
                    if v.position - v.start < v.fadeIn { fade = (v.position - v.start) / v.fadeIn }
                    if v.end - v.position < v.fadeOut { fade *= (v.end - v.position) / v.fadeOut }
                    if fade < 1 { level *= Float(v.isNoise ? fade.squareRoot() : fade) }
                    v.left += (v.toLeft - v.left) * v.glide
                    v.right += (v.toRight - v.right) * v.glide
                    bus += (to - bus) * glide
                    let s = (a + (b - a) * part) * level * bus
                    left[i] += s * v.left
                    right[i] += s * v.right
                    v.position += v.step
                    v.cut -= v.cutStep
                }
            }
        }
        voices[n] = v
    }
}

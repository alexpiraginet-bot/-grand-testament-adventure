// Steps from side to side on the boards of a boat: port of src/boat-deck.ts.
import Foundation

public struct DeckWalk: Equatable, Sendable {
    public private(set) var isActive = false, isReturning = false
    /// Towards the bow and to starboard of the seat.
    public private(set) var x = 0.0, z = 0.0
    public private(set) var roll = 0.0, pitch = 0.0, speed = 0.0, facing = 0.0
    private var bankSpeed = 0.0, trimSpeed = 0.0, vx = 0.0, vz = 0.0

    mutating func toggle() {
        if isActive { isReturning = true } else { isActive = true }
    }
    mutating func reset() { self = DeckWalk() }

    /// The hull gets no order while he walks. The skiff has raised boards; in the other boats he stands lower.
    mutating func tick(_ input: Helm, _ delta: Double, scale: Double, isRaised: Bool = true) -> Helm {
        guard isActive else { return input }
        guard delta > 0, delta.isFinite else { return Helm() }
        let water = Floatation.skiff, dt = min(0.5, delta), steps = Int(ceil(dt * 120)), h = dt / Double(steps)
        let pace = (input.run ? 1.58 : 1.03) / max(1, hypot(input.x, input.y)), width = (isRaised ? 0.626 : 0.57) * scale, length = (isRaised ? 0.38 : 0.278) * scale
        let load = HullResponse.crewKg / (1000 * pow(scale / 0.93, 4)), slow = (0.93 / scale).squareRoot()
        let rollRate = water.rollRate * slow, trimRate = water.pitchRate * slow, from = (x, z), ease = 1 - exp(-h * 23)
        func wrap(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
        for _ in 0..<steps {
            let u = isReturning ? clamp(-x * 13, -1.36, 1.36) : input.y * pace, v = isReturning ? clamp(-z * 13, -1.36, 1.36) : input.x * pace
            vx += (u - vx) * ease
            vz += (v - vz) * ease
            x = clamp(x + vx * h, -length, length)
            z = clamp(z + vz * h, -width, width)
            if abs(x) == length { vx = 0 }
            if abs(z) == width { vz = 0 }
            let target = isReturning ? 0 : hypot(u, v) > 0.075 ? atan2(v, u) : facing
            facing += clamp(wrap(target - facing), -h * 8.6, h * 8.6)
            // His weight lowers the side where he stands.
            let bank = load * z / water.rollMoment, trim = -load * x / water.pitchMoment
            bankSpeed += h * (rollRate * rollRate * (bank - roll) - 1.34 * rollRate * bankSpeed)
            trimSpeed += h * (trimRate * trimRate * (trim - pitch) - 1.44 * trimRate * trimSpeed)
            roll += bankSpeed * h
            pitch += trimSpeed * h
        }
        speed = hypot(x - from.0, z - from.1) / dt
        if isReturning && hypot(x, z) < 0.006 && abs(wrap(facing)) < 0.01 && abs(roll) < 0.0025 && abs(pitch) < 0.0025 { reset() }
        return Helm()
    }
}

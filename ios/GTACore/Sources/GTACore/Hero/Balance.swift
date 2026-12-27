// How a body carries its own mass: it leans into a start, back from a stop and into a bend, sways and breathes while it stands,
// and its arms hang like pendulums. Everything follows from the way the figure really went, so whoever moves it needs to say nothing.
import Foundation

final class Balance {
    /// Radians: forward and to the right, of the whole figure over its feet.
    private(set) var forward = 0.0, sideways = 0.0
    /// Radians that the arms are behind the body, positive to the rear.
    private(set) var arms = 0.0
    /// How far the gaze is ahead of a turn, clockwise, and the chest, which goes after it.
    private(set) var lead = 0.0, chestLead = 0.0
    /// Metres that the hips are over one leg, to the right, and how full the lungs are, -1…1, with the strength of the breath.
    private(set) var shift = 0.0, breath = 0.0, effort = 0.0

    private var last: Triple?, heading = 0.0, vx = 0.0, vz = 0.0, ax = 0.0, az = 0.0
    private var forwardRate = 0.0, sideRate = 0.0, armRate = 0.0, turning = 0.0
    private var clock = 0.0, air = 0.0, standing = 0.0, leg = 1.0, change = 6.0
    private let most: (walk: Double, run: Double), aside: Double, back, fling: Double, swing: Double
    /// How far the hips go over the leg that carries him while he waits. Jesus stands on both.
    let sideStep: Double

    /// `walksCalmly` for the recorded walk: at 1.5 m/s nobody braces himself against a stop, and his hands do not fly ahead of him.
    init(_ bearing: Bearing, walksCalmly: Bool = false) {
        most = bearing == .command ? (walksCalmly ? 0.015 : 0.10, walksCalmly ? 0.025 : 0.22) : (walksCalmly ? 0.07 : 0.14, walksCalmly ? 0.18 : 0.27)
        aside = bearing == .command && walksCalmly ? 0.4 : 0.6
        // Quick steps take the way out of him who stops. He need not lean back and stretch out his hands.
        back = walksCalmly ? 0.3 : 1
        sideStep = walksCalmly && bearing == .recorded ? 0.030 : 0.017
        swing = walksCalmly ? 0.16 : 0.55
        fling = walksCalmly ? 0.16 : 0.55
    }

    /// `weight` is how much his feet carry him: 0 in the water, in the air, on a seat, a ladder or a boat.
    /// Whoever knows where he turns to looks there before the rest of him comes round.
    func update(_ dt: Double, _ place: Triple, heading now: Double, towards goal: Double? = nil, speed: Double, weight: Double) {
        guard dt > 0 else { return }
        defer { (last, heading) = (place, now) }
        clock += dt
        guard let last, place.distance(to: last) < 0.9 else { return rest() }
        let ux = (place.x - last.x) / dt, uz = (place.z - last.z) / dt
        let spin = clamp(turnBetween(heading, now) / dt, -9, 9)
        let k = 1 - exp(-dt / 0.045), j = 1 - exp(-dt / 0.06)
        let nx = mix(vx, ux, k), nz = mix(vz, uz, k)
        ax = mix(ax, clamp((nx - vx) / dt, -9, 9), j)
        az = mix(az, clamp((nz - vz) / dt, -9, 9), j)
        (vx, vz) = (nx, nz)
        turning.approach(spin, 11, dt)

        // The line from the feet to the centre of mass points along gravity and what pushes him, as far as a man lets it.
        let fx = sin(now), fz = -cos(now), pace = hypot(vx, vz), limit = mix(most.walk, most.run, smoothstep(pace, 2, 4.6))
        let hang = mix(swing, fling, smoothstep(pace, 2, 4.6))
        let g = 9.81, along = (ax * fx + az * fz) / g, across = (ax * -fz + az * fx) / g
        // To the side the hips give way before the head does: the figure keeps its line even in a sharp bend.
        func soft(_ a: Double, _ limit: Double) -> Double { limit * tanh(0.8 * a / limit) * weight }
        // An inverted pendulum held by the ankles: a little late, and once past its goal before it rests.
        let steps = max(1, Int((dt * 120).rounded(.up))), h = dt / Double(steps)
        for _ in 0..<steps {
            forwardRate += ((soft(along, along < 0 ? limit * back : limit) - forward) * 92 - forwardRate * 13.5) * h
            forward += forwardRate * h
            sideRate += ((soft(across, limit * aside) - sideways) * 92 - sideRate * 14.5) * h
            sideways += sideRate * h
            // An arm of 0.6 m swings with 4 radians a second; the elbow and the sleeve take the swing away.
            armRate += (-arms * 16.4 - armRate * 4.6 + clamp(along, -0.6, 0.6) * 16.4 * hang * weight) * h
            arms += armRate * h
        }
        lead.approach(clamp(goal.map { 0.65 * turnBetween(now, $0) } ?? turning * 0.13, -0.5, 0.5) * weight, goal == nil ? 9 : 13, dt)
        chestLead.approach(lead, 7, dt)

        // Work makes the breath deep and fast, and it takes a while to come back.
        let work = clamp((pace - 1.6) / 3.4)
        effort.approach(work, work > effort ? 0.11 : 0.045, dt)
        air += dt * mix(0.23, 0.62, effort) * 2 * .pi
        breath = sin(air) + 0.22 * sin(2 * air + 0.6)

        // Nobody stands still: the weight goes from one leg to the other now and then, and the body sways over its ankles.
        standing.approach(speed < 0.06 ? weight : 0, speed < 0.06 ? 1.4 : 9, dt)
        change -= speed < 0.06 ? dt : 0
        if change <= 0 { leg = -leg; change = 6.5 + 5.5 * abs(sin(clock * 1.7)) }
        shift.approach(leg * sideStep * standing, 1.6, dt)
    }

    /// Small and never twice the same, in radians.
    var sway: (forward: Double, sideways: Double) {
        let a = sin(clock * 1.31) + 0.6 * sin(clock * 2.17 + 1), b = sin(clock * 0.97 + 2) + 0.5 * sin(clock * 1.83)
        return (0.0021 * a * standing, 0.0017 * b * standing)
    }

    private func rest() {
        (vx, vz, ax, az, forwardRate, sideRate, armRate, turning) = (0, 0, 0, 0, 0, 0, 0, 0)
        (forward, sideways, arms, lead, shift) = (0, 0, 0, 0, 0)
        chestLead = 0
    }

    /// Of the whole figure around the ground between his feet.
    var lean: Rotation3 {
        let s = sway
        return .aroundX(-(forward + s.forward) * 0.55) * .aroundZ(-(sideways + s.sideways))
    }
}

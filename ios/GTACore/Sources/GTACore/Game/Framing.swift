// The camera that follows him.
import Foundation

extension GameSimulation {
    /// High enough for those ahead to be seen above his head, as in the reference film.
    static let restingPitch = 0.28

    func look(_ input: GameInput, _ dt: Double) {
        lookIdle = input.lookX != 0 || input.lookY != 0 ? 0 : lookIdle + dt
        // Touch gain 1.6 of input.ts, then the orbit rates of main.ts.
        let gain = 1.6 * sensitivity / 100
        yaw += input.lookX * gain * 0.0042
        // Close behind him while he walks. It draws back when he runs, and to have those who follow him in the picture.
        let followers = Double(calling?.friends.filter { $0.duty == .following }.count ?? 0)
        let wanted = 0.75 * smoothstep(hypot(motion.vx, motion.vz), 2.2, 5) + 0.6 * followers
        roomBehind += (wanted - roomBehind) * (1 - exp(-1.6 * dt))
        pitch = clamp(pitch + input.lookY * gain * 0.003, -0.25, 0.85)
    }

    /// `aspect` is width by height of the picture.
    public func camera(portrait: Bool, aspect: Double? = nil) -> CameraPose {
        let pose = bedside(orbit(portrait: portrait, aspect: aspect ?? (portrait ? 0.46 : 2.17)))
        shown = pose
        return pose
    }

    /// He is outside and nothing but his own feet moves him, so that a gesture can have its own picture.
    private var isOutside: Bool {
        missions.phase != .intro && hasFreeHands && ride?.isActive != true && afloat < 0.05 && !motion.inMotion && !motion.wet && !isAboveStreet && !rest.isActive
            && animals?.trip.isActive != true && world.physics.home(at: hero.pos) == nil
    }

    private func orbit(portrait: Bool, aspect: Double) -> CameraPose {
        let physics = world.physics, trip = animals?.trip
        let base = (portrait ? 2.95 : 2.9) + roomBehind
        let fov = portrait ? 62.0 : 52.0
        let indoors = !isAboveStreet && physics.home(at: hero.pos) != nil
        let lift = trip?.cameraLift ?? 0
        let range = missions.phase == .intro ? 7 : indoors ? min(2.48, base) : mix(base * (1 - 0.18 * motion.swim), portrait ? 13.6 : 11.75, afloat) + 1.65 * lift
        let angle = missions.phase == .intro ? 0.24 : indoors ? min(0.39, pitch) : pitch + 0.075 * (motion.swim + afloat)
        // On the waves the camera keeps the seat and only a part of the hop.
        let follow = ride.map { $0.isActive && !$0.isCrossing ? $0.seat.y + 0.36 * (motion.y - $0.seat.y) : motion.followY } ?? motion.followY
        let turn = missions.phase == .intro ? yaw + 0.12 * time : yaw
        let head = Point3(x: hero.pos.x, y: max(0.54, follow + 1.55 + lift - rest.cameraDrop - (bed?.cameraDrop ?? 0)), z: hero.pos.z)
        var eye = Point3(x: head.x - sin(turn) * cos(angle) * range, y: head.y + sin(angle) * range,
                         z: head.z + cos(turn) * cos(angle) * range)
        eye.y = max(eye.y, max(world.floor(eye.x, eye.z), 0) + 0.4)
        let hit = min(physics.cameraRay(head, eye, radius: 0.16), handwork?.bench.ray(head, eye, 0.16) ?? 1, region?.yards?.ray(head, eye) ?? 1)
        if hit < 1 {
            let length = (eye - head).size, u = max(0.095, hit * length - 0.055) / max(length, 0.001)
            eye = head.toward(eye, u)
        }
        // Sitting, the face stays above the buttons. Near a wall the arm of the camera is short, and so is the correction.
        let length = (eye - head).size, near = smoothstep(length, 0.65, 2.82)
        let side = (trip?.mount ?? 0) * 0.21 * smoothstep(length, 0.6, 2.6)
        let aim = Point3(x: head.x + cos(turn) * side, y: head.y - (rest.cameraTilt + (bed?.cameraTilt ?? 0) + saddleTilt) * near - abs(side) * 0.38, z: head.z + sin(turn) * side)
        return showing(CameraPose(eye: eye, target: aim, fov: fov), head: head, aspect: aspect)
    }

    /// The hand on the donkey and the rope of the well have their own pictures, unless he has just turned the camera himself.
    private func showing(_ usual: CameraPose, head: Point3, aspect: Double) -> CameraPose {
        var pose = usual
        let dt = max(0, time - framedAt)
        framedAt = time
        guard isOutside else {
            patCamera?.reset()
            wellCamera.reset()
            return pose
        }
        if let animals {
            let bond = animals.bond
            _ = patCamera?.update(head: Double3(head), &pose, dt, aspect: aspect, bond.isActive ? lookIdle > 0.62 ? bond.reserved : nil : bond.waiting,
                                  flank: bond.side, seconds: bond.seconds, palm: animals.figures.palm?.point)
        }
        wellCamera.update(head: head, &pose, dt, aspect: aspect, well: lookIdle > 0.62 ? draw.station : nil, side: draw.side,
                          frame: draw.isActive ? draw.rig?.frame : nil,
                          guide: visit?.framed.map { .init(at: Point3($0.pos, y: $0.y), height: $0.height) })
        return pose
    }
}

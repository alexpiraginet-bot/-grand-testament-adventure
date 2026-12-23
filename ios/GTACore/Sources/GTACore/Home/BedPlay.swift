// The bed as he uses it: the buttons beside it, who moves him there, the picture of the night, and the morning after it.
import Foundation

public enum BedAction: Equatable, Sendable { case sit, lie, leave }

extension GameSimulation {
    /// After supper, and until the first light. By day the bed is a place to sit and rest.
    var isBedtime: Bool { home.clock.hour >= 17.2 || home.clock.hour < DayClock.dawn }

    /// The first buttons of the room, or all of them while he is on the bed.
    func bedTargets(alone: Bool) -> [ActionTarget] {
        guard let bed else { return [] }
        let floor = bed.house.plan.y
        func offer(_ action: BedAction, _ label: String) -> ActionTarget {
            ActionTarget(action: .bed(action), kind: .act, label: label, anchor: alone ? hero.pos : bed.edge, height: alone ? motion.y : floor, reached: alone)
        }
        if alone {
            let leave = bed.leaveLabel.map { offer(.leave, $0) }
            return (bed.isSitting && isBedtime ? [offer(.lie, "Deitar-se")] : []) + (leave.map { [$0] } ?? [])
        }
        guard !bed.isActive, isIdle, bed.isNear(hero.pos) else { return [] }
        return [isBedtime ? offer(.lie, "Deitar-se") : offer(.sit, "Sentar-se e descansar")]
    }

    func use(_ action: BedAction) {
        guard let bed else { return }
        switch action {
        case .leave: bed.leave()
        case .sit, .lie:
            if !bed.begin(sleeping: action == .lie, hero, motion), !bed.isActive { life.say("Chegue mais perto da cama, com as mãos livres.", 2.6); return }
            did(Deed(id: action == .lie ? "bed:lie" : "bed:sit"))
        }
        focus = nil
    }

    /// After he has moved: the lamp goes out with him, and the night runs.
    func keepBed() {
        guard let bed, let house = home.house?.id else { return }
        // Blown out once it is down, for good.
        if bed.lampLight == 0 && life.lamps.contains(house) { life.setLamp(house, false) }
        guard bed.hasFallenAsleep else { return }
        bed.hasFallenAsleep = false
        fallAsleep()
        home.clock.run(to: DayClock.rising, in: BedRest.falling + BedRest.night)
    }

    // MARK: The picture

    /// Beside the bed the camera stands still and low. While he sleeps it looks over the roofs of the village, where the stars go by
    /// until the sun comes up behind the hills on the other side of the lake.
    func bedside(_ usual: CameraPose) -> CameraPose {
        guard let bed, bed.framing > 0 else { return usual }
        let plan = bed.house.plan
        func at(_ x: Double, _ y: Double, _ z: Double) -> Point3 { Point3(buildingPoint(plan, x, z), y: plan.y + y) }
        if bed.isUnderTheSky {
            // East, past the palm behind the house, and slowly down from the stars to the lake.
            let u = bed.night, eye = at(-4.3, plan.h + 3.7, -1), way = mix(1.46, 1.55, u), up = mix(0.34, -0.05, smoothstep(u, 0.1, 0.95))
            return CameraPose(eye: eye, target: Point3(x: eye.x + 10 * sin(way) * cos(up), y: eye.y + 10 * sin(up), z: eye.z - 10 * cos(way) * cos(up)), fov: 58)
        }
        let k = bed.framing, still = CameraPose(eye: at(1.6, 1.32, -0.84), target: at(2.66, 0.56, -2.26), fov: 50)
        func between(_ a: Point3, _ b: Point3) -> Point3 { a.toward(b, k) }
        return CameraPose(eye: between(usual.eye, still.eye), target: between(usual.target, still.target), fov: mix(usual.fov, still.fov, k))
    }
}

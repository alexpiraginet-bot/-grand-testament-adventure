import Foundation
import XCTest
@testable import GTACore

/// What the original rider did, written by ios/tools/gerar-referencias-montaria.mjs.
private struct RidingReference: Decodable {
    typealias Value = FaunaReference.Value
    struct Input: Decodable {
        let go, push: [Double]?, run, brake, ahead: Bool?, frames: Int?, people: [[Double]]?
        let use: String?, ok: Bool?, offers: [[Value]]?, pins: [[Value]]?
    }
    struct Ride: Decodable { let inputs: [Input]; let samples: [[Double]]; let notes: [[Value]] }
    struct Way: Decodable { let scale, side, bank: Double; let at, origin, seated: [Double]; let frames: [[Double]] }
    struct Transfer: Decodable { let pad: [String: [Double]]; let rides: [Way] }
    let ride: Ride, transfer: Transfer

    static let shared = try! JSONDecoder().decode(RidingReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/riding.json"))
}

final class RidingTests: XCTestCase {
    private final class People { var here: [[Double]] = [] }

    /// He mounts, thinks better of it, mounts, rides around the corner at a trot, meets what stands in the way, a person and walls,
    /// cannot get off among people, comes back from the other side and pushes the stick in 44 directions: 152 seconds.
    func testHisRidesThroughTheVillageAreThoseOfTheOriginal() {
        let ride = RidingReference.shared.ride, people = People(), dt = 1.0 / 60
        let yards = Yards(trees: []) { x, z, r in people.here.contains { ($0[0] - x) * ($0[0] - x) + ($0[1] - z) * ($0[1] - z) < (r + $0[2]) * (r + $0[2]) } }
        let animals = yards.animals, trip = animals.trip, physics = yards.physics, player = Walker(pos: yards.start)
        let phases: [RidingTrip.Phase] = [.foot, .approach, .mount, .ride, .brake, .stopping, .return, .dismount, .leave]
        var frame = 0, samples = ride.samples[...], notes = ride.notes[...], said = "", beats = 0
        yards.life.bag.grain = 2
        yards.life.bag.water = 2

        func hear() {
            guard yards.life.notice != said else { return }
            said = yards.life.notice
            let e = notes.popFirst()
            XCTAssertEqual(Double(frame), e?[0].number)
            XCTAssertEqual(said, e?[1].text)
        }
        func ground() -> Double { trip.isActive ? trip.y : physics.heightAt(player.pos.x, player.pos.z) }

        func step(_ input: RidingReference.Input) {
            var way = Vec2(input.push?[0] ?? 0, input.push?[1] ?? 0)
            if let go = input.go {
                let d = hypot(go[0] - player.pos.x, go[1] - player.pos.z)
                way = Vec2((go[0] - player.pos.x) / d, (go[1] - player.pos.z) / d)
            }
            let before = player.pos
            if trip.isActive {
                trip.advance(dt, player, .init(x: way.x, z: way.z, runs: input.run ?? false, brakes: input.brake ?? false, mayBackUp: input.ahead != true))
            } else if way.x != 0 || way.z != 0 {
                player.pos = physics.moveBody(player.pos, dx: way.x * 2.5 * dt, dz: way.z * 2.5 * dt, feetY: ground(), grounded: true) { _, _ in false }
                player.heading = atan2(way.x, -way.z)
            }
            let y = ground()
            yards.life.tick(dt, player.pos)
            animals.update(dt, .init(player, y: y, vx: (player.pos.x - before.x) / dt, vz: (player.pos.z - before.z) / dt))
            let tilt = trip.cameraTilt(dt), moves = trip.isActive && !trip.isSeated
            frame += 1
            hear()
            guard frame % (moves ? 6 : 20) == 0, let e = samples.popFirst() else { return }
            let discs = trip.bodies(), what = "quadro \(frame)"
            XCTAssertEqual(trip.phase, phases[Int(e[0])], what)
            var now = [trip.mount, player.pos.x, y, player.pos.z, player.heading, tilt, trip.cameraLift]
            if let a = trip.animal {
                now += [a.pos.x, a.y, a.pos.z, a.heading, a.speed, a.incline.pitch, a.incline.roll]
                now += [(trip.isBlocked ? 1 : 0) + (trip.canStop ? 2 : 0) + (trip.goesBack ? 4 : 0), Double(discs.count)]
                now += discs.suffix(2).flatMap { [$0.pos.x, $0.pos.z, $0.radius] }
            }
            XCTAssertEqual(now.count, e.count - 1, what)
            for (i, (v, w)) in zip(now, e.dropFirst()).enumerated() { near(v, w, 2e-5, "\(what), valor \(i)") }
        }

        for input in ride.inputs {
            if let pins = input.pins {
                let now = trip.pins(player.pos)
                XCTAssertEqual(now.map(\.label), pins.map { $0[2].text })
                XCTAssertEqual(now.map(\.note), pins.map { $0[3].text })
                for (a, b) in zip(now, pins) { near(a.pos.x, b[0].number, 2e-5, "x"); near(a.pos.z, b[1].number, 2e-5, "z") }
            } else if let use = input.use {
                let y = ground(), list = animals.only(player.pos, y) ?? animals.arrange(animals.targets(player.pos, y, mayRide: true), player.pos, y, mayTouch: false)
                XCTAssertEqual(list.map(\.action.deed), input.offers?.map { $0[0].text })
                XCTAssertEqual(list.map(\.label), input.offers?.map { $0[1].text })
                for (a, b) in zip(list, input.offers ?? []) { for (v, w) in zip([a.anchor.x, a.anchor.z, a.height], b[2...]) { near(v, w.number, 2e-5, a.label) } }
                guard let chosen = list.first(where: { $0.action.deed == use }) else { return XCTFail("\(use) falta no quadro \(frame)") }
                XCTAssertEqual(animals.use(chosen.action, player, y), input.ok)
                hear()
            } else {
                if let now = input.people { people.here = now }
                for _ in 0..<(input.frames ?? 0) { step(input); if (testRun?.failureCount ?? 0) > 0 { return } }
            }
            beats += 1
        }
        XCTAssertTrue(samples.isEmpty && notes.isEmpty)
        XCTAssertEqual(trip.phase, .foot)
        print("RASTRO montaria: \(frame) quadros, \(beats) comandos")
    }

    /// Hips, hands, knees and feet at 31 moments between the street and the saddle: both sides, four sizes, level and on a bank.
    func testHisBodyGoesUpAndSitsAsInTheOriginal() {
        let transfer = RidingReference.shared.transfer
        func point(_ name: String) -> Double3 { let p = transfer.pad[name]!; return Double3(p[0], p[1], p[2]) }
        let pad = PadGrip(seat: point("seat"), leftHand: point("leftHand"), rightHand: point("rightHand"), leftKnee: point("leftKnee"), rightKnee: point("rightKnee"))
        func compare(_ f: SaddleFrame, _ e: [Double], _ what: String) {
            let places = ([f.pelvis] + f.hands + f.knees + f.feet).flatMap { [$0.x, $0.y, $0.z] }
            let values = places + [f.lean, f.roll, f.yaw] + f.grips + f.heels + f.palms + [f.blend]
            XCTAssertEqual(values.count, e.count)
            for (i, (v, w)) in zip(values, e).enumerated() { near(v, w, 2e-5, "\(what), valor \(i)") }
        }
        for ride in transfer.rides {
            let turn = Rotation3(yaw: -0.7) * .aroundX(0.05) * .aroundZ(ride.side * ride.bank)
            let seat = RidingSeat(place: Frame3(at: Double3(3, 1.2, -4), turn: turn, size: ride.scale), grip: pad, stride: DonkeyStride())
            let origin = seat.place.inside(Double3(ride.at[0], ride.at[1], ride.at[2])), seated = seat.rider(mount: 1, from: nil)
            for (v, w) in zip([origin.x, origin.y, origin.z], ride.origin) { near(v, w, 2e-5, "lugar") }
            compare(SaddleFrame(seated, on: SaddleFrame.saddle(seated)), ride.seated, "sentado \(ride.scale)")
            for e in ride.frames { compare(SaddleFrame(seat.rider(mount: e[0], from: origin), from: origin.point), Array(e.dropFirst()), "\(ride.scale), \(e[0])") }
        }
    }
}

/// The mesh of the hero itself; without the private files both tests are skipped.
final class RiderBodyTests: XCTestCase {
    private struct Measures: Decodable {
        struct Hand: Decodable { let side, t, scale: Double; let hero, palm, bones: [Double] }
        struct Ride: Decodable { let side, scale, bank, mount: Double; let gait, foot, place, bones, pad, reach: [Double]; let moved: Int }
        let hands: [Hand], rides: [Ride]
    }
    private static let bones = ["Hips", "Head"] + ["Left", "Right"].flatMap { s in ["ForeArm", "Hand", "HandIndex3", "HandThumb3", "Leg", "Foot", "ToeBase"].map { s + $0 } }
    private func triple(_ v: [Double], _ i: Int = 0) -> Double3 { Double3(v[i], v[i + 1], v[i + 2]) }
    private func compare(_ a: [Double3], _ b: [Double], _ eps: Double, _ what: String) {
        XCTAssertEqual(3 * a.count, b.count, what)
        for (i, p) in a.enumerated() where 3 * i + 2 < b.count { XCTAssertLessThan((p - triple(b, 3 * i)).length, eps, "\(what), \(i): \(p)") }
    }

    /// The bones of the mesh itself: hips, head, elbows, hands, fingers, knees and feet, and how far his skin reaches with the
    /// tunic on the saddle. Only these two layers, on the standing pose.
    func testHisOwnBonesStrokeTheNeckAndSitOnTheBack() throws {
        guard let glb = try? Repo.data("ios/PrivateAssets/heroi.glb") else { throw XCTSkip("the private hero was not imported") }
        let model = try SkinnedModel(glb: glb), rig = model.makeRig(), tunic = HeroTunic(model)
        rig.visual.turn = Rotation3(yaw: .pi)
        rig.visual.position.y = Double(model.standingOffset)
        model.clip.pose(rig, time: 0, walk: 0)
        rig.root.refresh()
        let petting = try XCTUnwrap(PettingPose(rig)), saddle = try XCTUnwrap(RidingPose(rig))
        let e = try JSONDecoder().decode(Measures.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/fauna-measures.json"))
        func places() -> [Double3] { rig.root.refresh(); return Self.bones.compactMap { rig[$0]?.world.position } }
        func stand(_ at: Double3, _ yaw: Double) { (rig.root.position, rig.root.turn) = (at, Rotation3(yaw: yaw)) }

        for (i, h) in e.hands.enumerated() {
            stand(triple(h.hero), h.hero[3])
            petting.apply(PettingHand(side: h.side, t: h.t, point: triple(h.palm).point, normal: triple(h.palm, 3).point, scale: h.scale))
            compare(places(), h.bones, 2e-3, "hand \(i)")
            petting.restore()
        }
        for (i, r) in e.rides.enumerated() {
            let place = Frame3(at: Double3(3, 1.2, -4), turn: Rotation3(yaw: -0.7) * .aroundX(0.05) * .aroundZ(r.bank), size: r.scale)
            let grip = PadGrip(seat: triple(r.pad), leftHand: triple(r.pad, 3), rightHand: triple(r.pad, 6), leftKnee: triple(r.pad, 9), rightKnee: triple(r.pad, 12))
            let seat = RidingSeat(place: place, grip: grip, stride: DonkeyStride(phase: r.gait[0], speed: r.gait[1], turn: r.gait[2], trot: r.gait[3])), foot = triple(r.foot)
            let rider = seat.rider(mount: r.mount, from: r.mount < 1 ? place.inside(foot) : nil)
            if i > 0, e.rides[i - 1].scale != r.scale { saddle.apply(0, nil) }
            stand(foot, 0.3)
            saddle.apply(1.0 / 60, rider)
            compare(places(), r.bones, 1e-3, "ride \(i)")
            compare([rig.root.position], Array(r.place[..<3]), 1e-3, "place \(i)")

            let joints = model.jointMatrices(of: rig, seenFrom: Placement(position: foot, turn: Rotation3(yaw: 0.3)))
            let world = Frame3(at: foot, turn: Rotation3(yaw: 0.3)), folds = tunic.drape(joints, world.matrix, over: rider)
            near(Double(folds.count), Double(r.moved), 6, "tunic \(i)")
            var skin = model.vertices, low = Double3(repeating: .infinity), high = -low, sum = Double3()
            for t in folds { (skin[t.vertex].px, skin[t.vertex].py, skin[t.vertex].pz) = (t.position.x, t.position.y, t.position.z) }
            for v in skin {
                let p = world.point(v.moved(by: joints))
                (low, high, sum) = (pointwiseMin(low, p), pointwiseMax(high, p), sum + p)
            }
            compare([low, high, sum / Double(skin.count)], r.reach, 2e-3, "skin \(i)")
            saddle.restore()
        }
    }

    /// With the real meshes, as the app runs it: his hand on the neck, then up, a stretch of the street, and down again. His body
    /// never jumps, sits on the blanket with both hands on the rope, and goes back to his own walk.
    func testTheMeshesCarryHimThroughAWholeRide() throws {
        guard let glb = try? Repo.data("ios/PrivateAssets/heroi.glb") else { throw XCTSkip("the private hero was not imported") }
        let model = try SkinnedModel(glb: glb), yards = Yards(models: [try FaunaTests.model(.donkey), try FaunaTests.model(.chicken)])
        let body = try XCTUnwrap(HeroBody(model) { yards.physics.supportAt($0, $1, feetY: .infinity, grounded: false) }), tunic = HeroTunic(model)
        let animals = yards.animals, trip = animals.trip, dt = 1.0 / 60, player = Walker(pos: yards.start), feet = Traversal()
        let world = yards.world(feet), bond = animals.bond
        var last: Point3?, jump = 0.0, joints: [Mat4] = [], place = Mat4.identity
        func step(_ reins: RidingTrip.Reins = .init(x: 0, z: 0, runs: false, brakes: false, mayBackUp: true)) {
            bond.prepare(dt, allowed: !trip.isActive, manual: false)
            if trip.isActive { trip.advance(dt, player, reins) } else if bond.isActive { feet.update(dt, player, bond.advance(player, dt), world) }
            let y = trip.isActive ? trip.y : yards.physics.heightAt(player.pos.x, player.pos.z)
            yards.life.tick(dt, player.pos)
            animals.update(dt, .init(player, y: y))
            var state = HeroPoseState()
            (state.position, state.heading) = (Point3(player.pos, y: y), player.heading)
            (state.rider, state.petting) = (animals.rider, animals.petting)
            joints = body.pose(dt, state)
            place = Mat4.translation(Float3(Float(player.pos.x), Float(y), Float(player.pos.z))) * Mat4.rotationY(Float(-player.heading))
            let now = body.points.hips
            if let last { jump = max(jump, GTACore.distance(last, now)) }
            last = now
            XCTAssertTrue(joints.allSatisfy { m in [m.c0, m.c1, m.c2, m.c3].allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite } })
        }
        for _ in 0..<30 { step() }
        XCTAssertEqual(joints.count, 65)
        let donkey = try XCTUnwrap(animals.visible.first { $0.kind == .donkey })
        XCTAssertEqual(animals.pin(.donkey, near: player.pos), MapPin(at: donkey.pos, label: "Jumento"))
        player.pos = Vec2(-13.39636, 43.32273)
        feet.reset(player.pos, floor: yards.physics.heightAt(player.pos.x, player.pos.z))
        for _ in 0..<10 { step() }

        XCTAssertTrue(animals.use(.pat(donkey.id), player, donkey.y))
        var strokes = 0, nearest = Double.infinity
        for _ in 0..<600 where bond.isActive || bond.touch != nil {
            step()
            guard let hand = animals.petting else { continue }
            strokes += 1
            nearest = min(nearest, GTACore.distance(body.points.knuckles[hand.side > 0 ? 1 : 0], hand.point))
        }
        XCTAssertGreaterThan(strokes, 100)
        XCTAssertLessThan(nearest, 0.09, "the hand reaches the neck")
        for _ in 0..<60 { step() }
        XCTAssertNil(animals.petting)

        XCTAssertTrue(animals.use(.mount(donkey.id), player, donkey.y), yards.life.notice)
        jump = 0
        for _ in 0..<600 where !trip.isSeated { step() }
        XCTAssertTrue(trip.isSeated)
        var held: [ClosedRange<Double>] = [1...1, 1...1]
        for i in 0..<150 {
            step(.init(x: sin(donkey.heading), z: -cos(donkey.heading), runs: i > 75, brakes: false, mayBackUp: false))
            let rider = try XCTUnwrap(animals.rider)
            func world(_ p: Point3) -> Point3 { (Double3(rider.position) + rider.turn.turning(Double3(p) * rider.scale)).point }
            XCTAssertLessThan(GTACore.distance(body.points.hips, world(rider.seat)), 0.16)
            for side in 0...1 {
                // From the wrist to the rope in the closed hand: as long as the arm reaches it, this length belongs to the hand.
                let d = GTACore.distance(body.points.wrists[side], world(rider.hands[side]))
                held[side] = i == 0 ? d...d : min(held[side].lowerBound, d)...max(held[side].upperBound, d)
            }
        }
        for h in held { XCTAssertLessThan(h.upperBound, 0.15); XCTAssertLessThan(h.upperBound - h.lowerBound, 1e-3) }
        XCTAssertGreaterThan(tunic.drape(joints, place, over: try XCTUnwrap(animals.rider)).count, 2000)
        for _ in 0..<240 { step() }
        XCTAssertTrue(animals.use(.dismount, player, trip.y), yards.life.notice)
        for _ in 0..<600 where trip.isActive { step() }
        XCTAssertFalse(trip.isActive)
        XCTAssertLessThan(jump, 0.06)
        step()
        XCTAssertNil(animals.rider)
        print("RASTRO corpo: passo maior \(jump) m, \(strokes) quadros de carinho a \(nearest) m, punhos \(held)")
    }
}

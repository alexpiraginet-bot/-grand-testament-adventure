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
        func compare(_ f: RiderFrame, _ e: [Double], _ what: String) {
            let places = [f.pelvis, f.left.hand, f.right.hand, f.left.knee, f.right.knee, f.left.foot, f.right.foot].flatMap { [$0.x, $0.y, $0.z] }
            let values = places + [f.lean, f.roll, f.yaw, f.left.grip, f.right.grip, f.left.heel, f.right.heel, f.left.palm, f.right.palm, f.blend]
            XCTAssertEqual(values.count, e.count)
            for (i, (v, w)) in zip(values, e).enumerated() { near(v, w, 2e-5, "\(what), valor \(i)") }
        }
        for ride in transfer.rides {
            let turn = Rotation3(yaw: -0.7) * .aroundX(0.05) * .aroundZ(ride.side * ride.bank), seat = Frame3(at: Double3(3, 1.2, -4), turn: turn, size: ride.scale)
            let origin = seat.inside(Double3(ride.at[0], ride.at[1], ride.at[2]))
            for (v, w) in zip([origin.x, origin.y, origin.z], ride.origin) { near(v, w, 2e-5, "lugar") }
            compare(RiderFrame(pad, scale: ride.scale), ride.seated, "sentado \(ride.scale)")
            for e in ride.frames { compare(RiderFrame(climbing: e[0], side: ride.side, from: origin, pad, scale: ride.scale), Array(e.dropFirst()), "\(ride.scale), \(e[0])") }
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
    /// tunic on the saddle.
    func testHisOwnBonesStrokeTheNeckAndSitOnTheBack() throws {
        guard let glb = try? Repo.data("ios/PrivateAssets/heroi.glb") else { throw XCTSkip("the private hero was not imported") }
        let model = try SkinnedModel(glb: glb), rig = try HeroRig(model, glb: glb)
        let e = try JSONDecoder().decode(Measures.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/fauna-measures.json"))
        func places(_ body: HeroRig.Body) -> [Double3] { Self.bones.compactMap { rig.bone($0, body) } }

        // Walking, he is the hero of SkinnedModel.
        let own = rig.figure(rig.street(Frame3(), walking: 0.6, 0.4)).joints, theirs = model.jointMatrices(time: 0.4, walk: 0.6)
        for v in stride(from: 0, to: model.vertices.count, by: 97).map({ model.vertices[$0] }) {
            let a = v.moved(by: own), b = v.moved(by: theirs)
            compare([a], [-b.x, b.y + Double(model.standingOffset), -b.z], 1e-4, "walk")
        }

        var pose = PatPose()
        for (i, h) in e.hands.enumerated() {
            let hero = Frame3(at: triple(h.hero), turn: Rotation3(yaw: h.hero[3])), touch = NeckTouch(animal: "", side: h.side, t: h.t, scale: h.scale)
            var body = rig.street(hero, walking: 0, 0)
            rig.stroke(try XCTUnwrap(pose.update(touch, palm: (triple(h.palm), triple(h.palm, 3)), hero: hero)), &body)
            compare(places(body), h.bones, 1e-3, "hand \(i)")
        }

        var last: RiderPose?
        for (i, r) in e.rides.enumerated() {
            let place = Frame3(at: Double3(3, 1.2, -4), turn: Rotation3(yaw: -0.7) * .aroundX(0.05) * .aroundZ(r.bank), size: r.scale), climbs = r.mount < 1
            let grip = PadGrip(seat: triple(r.pad), leftHand: triple(r.pad, 3), rightHand: triple(r.pad, 6), leftKnee: triple(r.pad, 9), rightKnee: triple(r.pad, 12))
            let seat = RidingSeat(place: place, grip: grip, stride: DonkeyStride(phase: r.gait[0], speed: r.gait[1], turn: r.gait[2], trot: r.gait[3])), foot = triple(r.foot)
            let frame = climbs ? RiderFrame(climbing: r.mount, side: r.side, from: place.inside(foot), grip, scale: r.scale) : RiderFrame(grip, scale: r.scale)
            if i > 0, e.rides[i - 1].scale != r.scale { last = nil }
            let rider = RiderPose(frame, seat, mount: r.mount, isClimbing: climbs, after: last, 1.0 / 60)
            last = rider
            var body = rig.street(Frame3(at: foot, turn: Rotation3(yaw: 0.3)), walking: 0, 0)
            rig.ride(rider, &body)
            compare([body.at.at], Array(r.place[..<3]), 1e-3, "place \(i)")
            compare(places(body), r.bones, 1e-3, "ride \(i)")

            let figure = rig.figure(body), tunic = rig.tunic.drape(figure.joints, figure.place, over: seat, mount: r.mount)
            near(Double(tunic.count), Double(r.moved), 6, "tunic \(i)")
            var skin = model.vertices, low = Double3(repeating: .infinity), high = -low, sum = Double3()
            for t in tunic { (skin[t.vertex].px, skin[t.vertex].py, skin[t.vertex].pz) = (t.position.x, t.position.y, t.position.z) }
            for v in skin {
                let p = body.at.point(v.moved(by: figure.joints))
                (low, high, sum) = (pointwiseMin(low, p), pointwiseMax(high, p), sum + p)
            }
            compare([low, high, sum / Double(skin.count)], r.reach, 2e-3, "skin \(i)")
        }
    }

    /// With the real meshes, as the app runs it: his hand on the neck, then up, a stretch of the street, and down again. His body
    /// never jumps, sits on the blanket with both hands on the rope, and goes back to his own walk.
    func testTheMeshesCarryHimThroughAWholeRide() throws {
        guard let glb = try? Repo.data("ios/PrivateAssets/heroi.glb") else { throw XCTSkip("the private hero was not imported") }
        let rig = try HeroRig(SkinnedModel(glb: glb), glb: glb), yards = Yards(models: [try FaunaTests.model(.donkey), try FaunaTests.model(.chicken)])
        let animals = yards.animals, trip = animals.trip, dt = 1.0 / 60, player = Walker(pos: yards.start), feet = Traversal()
        let world = yards.world(feet), bond = animals.bond
        animals.heroRig = rig
        var last: Double3?, jump = 0.0, frame = 0
        func step(_ reins: RidingTrip.Reins = .init(x: 0, z: 0, runs: false, brakes: false, mayBackUp: true)) throws {
            bond.prepare(dt, allowed: !trip.isActive, manual: false)
            if trip.isActive { trip.advance(dt, player, reins) } else if bond.isActive { feet.update(dt, player, bond.advance(player, dt), world) }
            let y = trip.isActive ? trip.y : yards.physics.heightAt(player.pos.x, player.pos.z)
            yards.life.tick(dt, player.pos)
            animals.update(dt, .init(player, y: y))
            frame += 1
            guard frame % 6 == 0 else { return }
            guard let figure = animals.heroFigure(walking: 0, time: 0) else { last = nil; return }
            let p = figure.place.c3
            let now = Double3(Double(p.x), Double(p.y), Double(p.z))
            if let last { jump = max(jump, (now - last).length) }
            last = now
            XCTAssertEqual(figure.joints.count, 65)
            XCTAssertTrue(figure.joints.allSatisfy { m in [m.c0, m.c1, m.c2, m.c3].allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite } })
        }
        for _ in 0..<30 { try step() }
        let donkey = try XCTUnwrap(animals.visible.first { $0.kind == .donkey })
        XCTAssertNil(animals.heroFigure(walking: 0, time: 0))
        XCTAssertEqual(animals.pin(.donkey, near: player.pos), MapPin(at: donkey.pos, label: "Jumento"))
        player.pos = Vec2(-13.39636, 43.32273)
        feet.reset(player.pos, floor: yards.physics.heightAt(player.pos.x, player.pos.z))
        for _ in 0..<10 { try step() }

        XCTAssertTrue(animals.use(.pat(donkey.id), player, donkey.y))
        var strokes = 0
        for _ in 0..<600 where bond.isActive || bond.touch != nil { try step(); strokes += animals.reach == nil ? 0 : 1 }
        XCTAssertGreaterThan(strokes, 100)
        for _ in 0..<60 { try step() }
        XCTAssertNil(animals.heroFigure(walking: 0, time: 0))

        XCTAssertTrue(animals.use(.mount(donkey.id), player, donkey.y), yards.life.notice)
        jump = 0
        for _ in 0..<600 where !trip.isSeated { try step() }
        XCTAssertTrue(trip.isSeated)
        XCTAssertLessThan(jump, 0.2)
        var held: [String: Double] = [:]
        for i in 0..<150 {
            try step(.init(x: sin(donkey.heading), z: -cos(donkey.heading), runs: i > 75, brakes: false, mayBackUp: false))
            let rider = try XCTUnwrap(animals.rider), seat = rider.seat
            var body = rig.street(Frame3(), walking: 0, 0)
            rig.ride(rider, &body)
            XCTAssertLessThan((try XCTUnwrap(rig.bone("Hips", body)) - seat.place.point(seat.grip.seat)).length, 0.16)
            for (name, rope) in [("LeftHand", seat.grip.leftHand), ("RightHand", seat.grip.rightHand)] {
                // From the wrist to the rope in the closed hand: as long as the arm reaches it, this length belongs to the hand.
                let d = (try XCTUnwrap(rig.bone(name, body)) - seat.place.point(rope)).length
                near(d, held[name, default: d], 1e-3, name)
                held[name] = held[name] ?? d
                XCTAssertLessThan(d, 0.15, name)
            }
        }
        XCTAssertGreaterThan(animals.heroFigure(walking: 0, time: 0)?.tunic.count ?? 0, 2000)
        for _ in 0..<240 { try step() }
        XCTAssertTrue(animals.use(.dismount, player, trip.y), yards.life.notice)
        for _ in 0..<600 where trip.isActive { try step() }
        XCTAssertFalse(trip.isActive)
        XCTAssertLessThan(jump, 0.25)
        try step()
        XCTAssertNil(animals.heroFigure(walking: 0, time: 0))
        print("RASTRO corpo: passo maior \(jump) m, \(strokes) quadros de carinho, punhos \(held.values.sorted())")
    }
}

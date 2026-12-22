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

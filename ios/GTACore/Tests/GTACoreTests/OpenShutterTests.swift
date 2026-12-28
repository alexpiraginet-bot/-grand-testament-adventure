// What a moving camera draws out, and what it leaves alone. The numbers are read here as `drawnOut` of Shaders.metal reads them.
import XCTest
@testable import GTACore

final class OpenShutterTests: XCTestCase {
    private let step = 1.0 / 60, wide = 1206.0 / 2622

    private func camera(_ at: Point3, _ heading: Double = 0, fov: Double = 62) -> CameraPose {
        CameraPose(eye: at, target: Point3(x: at.x + 3 * sin(heading), y: at.y - 0.4, z: at.z - 3 * cos(heading)), fov: fov)
    }
    /// The numbers after a step from `a` to `b`.
    private func numbers(_ a: CameraPose, _ b: CameraPose, step: Double? = nil, samples: Int = 8, rooms: [SharpRoom]? = [], lake: Double? = nil) -> [Float4]? {
        var s = OpenShutter()
        XCTAssertNil(s.follow(a, aspect: wide, step: 1.0 / 60, samples: samples, rooms: rooms, lake: lake), "o primeiro quadro não tem de onde vir")
        return s.follow(b, aspect: wide, step: step ?? self.step, samples: samples, rooms: rooms, lake: lake)
    }
    private func times(_ a: Float4, _ b: Float4) -> Double { Double((a * b).sum()) }
    /// How far a point of the picture is drawn out, as a share of the height, before the longest way is cut.
    private func drawn(_ n: [Float4], _ x: Double, _ y: Double, far z: Double) -> Double {
        let at = Float4(Float(x * z), Float(y * z), Float(z), 1), was = n[0] * at.x + n[1] * at.y + n[2] * at.z + n[3] * at.w
        let dx = (x - Double(was.x / was.w)) * wide / 2, dy = (y - Double(was.y / was.w)) / 2
        return max(0, hypot(dx, dy) * Double(n[5].x) * (1 + Double(n[6].y) * (x * x + y * y)) - Double(n[6].x))
    }
    /// 1 at the walls of a room.
    private func around(_ n: [Float4], _ c: CameraPose, _ p: Point3, room: Int = 0) -> Double {
        let u = place(c, p)
        return (0..<3).map { abs(times(n[8 + 3 * room + $0], u)) }.max()!
    }
    /// A place of the world as the shader knows it: its point in the picture times how far it is, and how far it is.
    private func place(_ c: CameraPose, _ p: Point3) -> Float4 {
        let m = Mat4.perspective(fovY: Float(c.fov * .pi / 180), aspect: Float(wide), near: 0.1) * Mat4.look(from: Float3(0, 0, 0), to: f(c.target - c.eye))
        let d = f(p - c.eye), v = m * Float4(d.x, d.y, d.z, 1)
        return Float4(v.x, v.y, v.w, 1)
    }
    private func f(_ p: Point3) -> Float3 { Float3(Float(p.x), Float(p.y), Float(p.z)) }

    func testAStillCameraDrawsNothingOut() {
        let c = camera(Point3(x: 4, y: 2.4, z: 80))
        XCTAssertNil(numbers(c, c))
        // The breath of the camera, a millimetre in a step, is nothing.
        let n = numbers(c, camera(Point3(x: 4, y: 2.401, z: 80)))!
        XCTAssertEqual(drawn(n, 0.9, -0.9, far: 2), 0)
    }

    func testARunShowsAtTheRimAndAWalkAlmostNowhere() {
        let a = camera(Point3(x: 4, y: 2.4, z: 80))
        let walk = numbers(a, camera(Point3(x: 4, y: 2.4, z: 80 - 1.4 * step)))!, run = numbers(a, camera(Point3(x: 4, y: 2.4, z: 80 - 5 * step)))!
        // Ground before the feet of the camera, a wall at the side, and the way ahead.
        XCTAssertGreaterThan(drawn(run, 0, -0.95, far: 2.4), 0.0025)
        XCTAssertGreaterThan(drawn(run, 0.95, 0, far: 2.4), 0.001)
        XCTAssertEqual(drawn(run, 0.05, -0.2, far: 12), 0)
        XCTAssertLessThan(drawn(walk, 0, -0.95, far: 2.4), 0.0014)
        XCTAssertLessThan(drawn(walk, 0.95, 0, far: 2.4), 0.0002)
        // A quick turn of the head moves everything, also the hills.
        let turn = numbers(a, camera(a.eye, 3 * step))!
        XCTAssertGreaterThan(drawn(turn, 0, 0, far: 900), 0.007)
    }

    func testTheWayIsTheOneOfTheTwoPicturesAlsoWhereTheirMatricesStartElsewhere() {
        func matrix(_ c: CameraPose) -> (Mat4, Point3) {
            let start = Point3(x: (c.eye.x / 256).rounded() * 256, y: 0, z: (c.eye.z / 256).rounded() * 256)
            return (Mat4.perspective(fovY: Float(c.fov * .pi / 180), aspect: Float(wide), near: 0.1) * Mat4.look(from: f(c.eye - start), to: f(c.target - start)), start)
        }
        var steps = 0
        for x in [100.0, 127.96, 1919.97, -384.02] {
            let a = camera(Point3(x: x, y: 2.4, z: 80), 1.2), b = camera(Point3(x: x + 0.08, y: 2.41, z: 79.97), 1.23), n = numbers(a, b)!, (old, was) = matrix(a), (_, now) = matrix(b)
            if was != now { steps += 1 }
            for p in [Point3(x: x + 4, y: 0, z: 79), Point3(x: x + 3, y: 3, z: 77), Point3(x: x + 60, y: 9, z: 60)] {
                let u = place(b, p), here = n[0] * u.x + n[1] * u.y + n[2] * u.z + n[3] * u.w, q = f(p - was), there = old * Float4(q.x, q.y, q.z, 1)
                XCTAssertEqual(here.x / here.w, there.x / there.w, accuracy: 0.0002)
                XCTAssertEqual(here.y / here.w, there.y / there.w, accuracy: 0.0002)
            }
        }
        XCTAssertEqual(steps, 3, "três destes passos cruzam a borda de 256 m")
    }

    func testACutLeavesNoSmear() {
        let a = camera(Point3(x: 4, y: 2.4, z: 80)), near = Point3(x: 4, y: 2.4, z: 79.95)
        XCTAssertNotNil(numbers(a, camera(near)))
        XCTAssertNil(numbers(a, camera(Point3(x: 7, y: 2.4, z: 80))), "salto")
        XCTAssertNil(numbers(a, camera(near, 1)), "virada de um quadro só")
        // Turning round him, the camera itself goes fast. That is no cut.
        let aim = a.target, far = (aim - a.eye).size, round = CameraPose(eye: Point3(x: aim.x - far * sin(0.2), y: a.eye.y, z: aim.z + far * cos(0.2)), target: aim, fov: 62)
        XCTAssertGreaterThan((round.eye - a.eye).size, OpenShutter.fastest * step)
        XCTAssertNotNil(numbers(a, round), "volta em torno dele")
        XCTAssertNil(numbers(a, camera(near, fov: 34)), "outra lente")
        XCTAssertNil(numbers(a, camera(near), step: 0.1), "depois de uma pausa")
        XCTAssertNil(numbers(a, camera(near), samples: 0), "desligado")
        var s = OpenShutter()
        _ = s.follow(a, aspect: wide, step: step, samples: 8, rooms: [], lake: nil)
        XCTAssertNil(s.follow(camera(near), aspect: 1 / wide, step: step, samples: 8, rooms: [], lake: nil), "o aparelho girou")
        // The picture after a cut goes on as usual, and switching the blur on again does not reach back.
        XCTAssertNotNil(s.follow(camera(Point3(x: 4, y: 2.4, z: 79.9)), aspect: 1 / wide, step: step, samples: 8, rooms: [], lake: nil))
    }

    /// Out of the clouds the eye falls too fast for a shutter. Left to the rule for cuts, the smear began from one picture to the next, over the roofs.
    func testNothingIsDrawnOutWhileTheCameraComesDownFromTheSky() throws {
        for hurry in [99.0, 2] {
            let g = try GameVillageTests.game(begins: false)
            g.begin()
            var run = GameInput()
            (run.moveY, run.run) = (1, true)
            var s = OpenShutter(), t = 0.0, after = 0, ran = 0.0
            func next(_ input: GameInput) -> [Float4]? {
                _ = g.update(step, input, now: t)
                t += step
                return s.follow(g.camera(portrait: true, aspect: wide), aspect: wide, step: step, samples: 8, rooms: g.goingAlong, lake: 0)
            }
            _ = next(GameInput())
            g.comeDown()
            while t < 14 {
                if t >= hurry { g.hurryArrival() }
                let isFalling = g.isArriving, n = next(run)
                if isFalling, g.isArriving { XCTAssertNil(n, "\(t)"); continue }
                // The first picture of the game itself goes on where the way down ended.
                if after < 3, let n { XCTAssertEqual([drawn(n, 0.95, 0, far: 3), drawn(n, 0, -0.95, far: 2.4)].max()!, 0, "\(t)") }
                after += 1
                if let n { ran = max(ran, drawn(n, 0, -0.95, far: 2.4)) }
            }
            XCTAssertGreaterThan(after, 60)
            XCTAssertGreaterThan(ran, 0.002, "e na corrida logo depois ele volta")
        }
    }

    func testTheShutterIsOpenForTheSameTimeAtEveryPace() {
        let a = camera(Point3(x: 4, y: 2.4, z: 80))
        let fast = numbers(a, camera(Point3(x: 4, y: 2.4, z: 80 - 5 / 60.0)))!, slow = numbers(a, camera(Point3(x: 4, y: 2.4, z: 80 - 5 / 30.0)), step: 1.0 / 30)!
        XCTAssertEqual(fast[5].x, 0.25, accuracy: 0.0001)
        XCTAssertEqual(drawn(fast, 0.9, -0.9, far: 3), drawn(slow, 0.9, -0.9, far: 3), accuracy: 0.0002)
        // The boat is seen from twelve metres off. There half a picture shows what runs past.
        func sail(_ z: Double) -> CameraPose { CameraPose(eye: Point3(x: 20, y: 5, z: z), target: Point3(x: 20, y: 0.5, z: z - 12), fov: 62) }
        let boat = numbers(sail(400), sail(400 - 3 * step))!
        XCTAssertEqual(boat[5].x, 0.5, accuracy: 0.0001)
        XCTAssertGreaterThan(drawn(boat, 0.8, -0.9, far: 6), 0.001)
        // Never farther than the samples can fill.
        XCTAssertLessThan(fast[5].y, 0.02)
    }

    func testTheFaceOfTheLakeCounts() {
        let c = camera(Point3(x: 4, y: 3.2, z: 380)), n = numbers(c, camera(Point3(x: 4, y: 3.2, z: 379.9)), lake: 0)!, now = camera(Point3(x: 4, y: 3.2, z: 379.9))
        XCTAssertEqual(times(n[4], place(now, Point3(x: 6, y: -1.5, z: 370))), -1.5, accuracy: 0.001)
        XCTAssertEqual(n[4].w, 3.2, accuracy: 0.001)
        // In the court of the Temple there is none, and the paving may lie as low as it likes.
        XCTAssertGreaterThan(times(numbers(c, now)![4], place(now, Point3(x: 6, y: -1.5, z: 370))), 0)
    }

    /// The numbers for the camera of the game, moved a hand to the side, with what goes along with him.
    private func beside(_ g: GameSimulation) -> (numbers: [Float4], camera: CameraPose)? {
        let a = g.camera(portrait: true, aspect: wide)
        var b = a
        (b.eye.x, b.target.x) = (a.eye.x + 0.05, a.target.x + 0.05)
        return numbers(a, b, rooms: g.goingAlong).map { ($0, b) }
    }
    private func least(_ n: [Float4], _ c: CameraPose, _ p: Point3) -> Double { (0..<Int(n[5].w)).map { around(n, c, p, room: $0) }.min()! }

    func testHeStaysSharpAndTheGroundAwayFromHimDoesNot() throws {
        let g = GameSimulation(try Shared.world(), save: Save(now: 0, id: "teste")), feet = g.motion.y, p = g.hero.pos
        let (n, c) = try XCTUnwrap(beside(g))
        XCTAssertEqual(n[5].w, 1)
        for y in [0.05, 1.0, 1.78] { XCTAssertLessThan(least(n, c, Point3(x: p.x + 0.2, y: feet + y, z: p.z - 0.2)), 1, "\(y)") }
        XCTAssertGreaterThan(least(n, c, Point3(x: p.x + 1.6, y: feet, z: p.z)), 1.4)
        // The frame that spares the other pixels the second look holds all of him, and not the whole picture.
        for y in [0.0, 1.8] {
            let u = place(c, Point3(x: p.x, y: feet + y, z: p.z))
            XCTAssertLessThan(abs(u.x / u.z - n[7].x), n[7].z)
            XCTAssertLessThan(abs(u.y / u.z - n[7].y), n[7].w)
        }
        XCTAssertLessThan(n[7].z * n[7].w, 0.8)
    }

    func testTheBoatUnderHimStaysSharpAndTheWaterBesideItDoesNot() throws {
        let g = try GameVillageTests.game(), ride = try XCTUnwrap(g.ride), spot = ride.helm.gangway.spot(1)
        (g.hero.pos, g.yaw) = (Vec2(spot.x, spot.z), 0)
        g.motion.reset(g.hero.pos, floor: g.world.floor(spot.x, spot.z))
        for i in 0..<1500 where ride.others.state(1) != .channel {
            var input = GameInput()
            if i > 10, !ride.isActive { if g.target?.label == "Embarcar · Enseada" { input.action = true } else if g.hasChoice { g.switchTarget() } }
            g.update(1.0 / 60, input, now: 0)
        }
        XCTAssertEqual(ride.others.state(1), .channel)
        let (n, c) = try XCTUnwrap(beside(g)), pose = ride.helmPose, s = ride.helmScale
        XCTAssertGreaterThanOrEqual(n[5].w, 3)
        func at(_ p: Point3) -> Point3 { let q = pose.rotation.turning(p * s); return Point3(x: q.x + pose.x, y: q.y + pose.y, z: q.z + pose.z) }
        for (t, u, side) in [(-0.95, 1.0, 1.0), (0, 1, 1), (0, 1, -1), (0.95, 1, 1), (0, 0.1, 1)] { XCTAssertLessThan(least(n, c, at(Fleet.hull(t, u, side))), 1, "tábua \(t) \(u)") }
        for z in [-2.08, 2.08] { XCTAssertLessThan(least(n, c, at(Point3(x: 1.9, y: VoyageSail.height, z: z))), 1, "verga") }
        XCTAssertLessThan(least(n, c, ride.seat), 1)
        XCTAssertGreaterThan(least(n, c, at(Point3(x: 0, y: 0, z: 2.6))), 1.4)
    }

    func testTheDonkeyUnderHimStaysSharp() throws {
        guard let beast = try? Repo.data("ios/PrivateAssets/jumento-512.glb") else { throw XCTSkip("no private model here") }
        let g = try GameVillageTests.game(), heading = 2.71, start = Vec2(-13.4 - sin(heading) * 1.15, 45 + cos(heading) * 1.15)
        g.bring([try AnimalModel(.donkey, glb: beast)])
        (g.hero.pos, g.hero.heading, g.yaw) = (start, heading, heading)
        g.motion.reset(start, floor: g.world.floor(start.x, start.z))
        for i in 0..<900 where g.animals?.trip.isSeated != true {
            var input = GameInput()
            if i > 60, g.animals?.trip.isActive != true { if g.target?.label == "Montar jumento" { input.action = true } else { g.switchTarget() } }
            g.update(1.0 / 60, input, now: 1)
            _ = g.camera(portrait: true)
        }
        let trip = try XCTUnwrap(g.animals?.trip), donkey = try XCTUnwrap(trip.animal)
        XCTAssertTrue(trip.isSeated)
        let (n, c) = try XCTUnwrap(beside(g)), s = donkey.scale
        XCTAssertEqual(n[5].w, 2)
        func at(_ ahead: Double, _ up: Double) -> Point3 { Point3(x: donkey.pos.x + sin(donkey.heading) * ahead, y: donkey.y + up, z: donkey.pos.z - cos(donkey.heading) * ahead) }
        for (a, y) in [(1.0 * s, 1.1 * s), (-0.75 * s, 0.9 * s), (0.5 * s, 0.05), (-0.6 * s, 0.05), (0, 2.1)] { XCTAssertLessThan(least(n, c, at(a, y)), 1, "\(a) \(y)") }
        XCTAssertGreaterThan(least(n, c, at(2.4, 0)), 1.4)
    }
}

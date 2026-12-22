import Foundation
import XCTest
@testable import GTACore

/// What the original animals did, written by ios/tools/gerar-referencias-fauna.mjs.
struct FaunaReference: Decodable {
    enum Value: Decodable {
        case number(Double), text(String)
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let v = try? c.decode(Double.self) { self = .number(v) } else { self = .text((try? c.decode(String.self)) ?? "") }
        }
        var number: Double { if case .number(let v) = self { return v } else { return .nan } }
        var text: String { if case .text(let v) = self { return v } else { return "" } }
    }
    struct Place: Decodable { let at: [Double]; let animals: [[Value]] }
    struct Input: Decodable {
        let go: [Double]?, run, jump: Bool?, frames: Int?
        let use: String?, ok: Bool?, offers: [[Value]]?, bag: [Int]?
    }
    struct Sample: Decodable { let hero, camera: [Double]; let animals: [[Double]] }
    struct Visit: Decodable { let inputs: [Input]; let samples: [Sample]; let notes, noises: [[Value]]; let cues: [String]; let bag: [Int] }
    struct Track: Decodable { let bone: Int; let turns: Bool; let times: [Double]; let values: [[Double]] }
    struct Clip: Decodable { let duration: Double; let tracks: [Track] }
    struct Rig: Decodable { let names: [String]; let parents: [Int]; let rest: [[Double]]; let clips: [Clip] }
    struct Pose: Decodable { let i: Int; let weight: Double; let bones, food: [Double] }
    struct Gestures: Decodable { let rig: Rig; let frames: [Pose] }
    struct Step: Decodable { let i: Int; let stride, hooves, seat, bones: [Double] }
    struct Gait: Decodable { let frames: [Step] }
    struct Sound: Decodable { let count: Int; let energy: Double; let some: [Double] }
    let trees: [[Double]], places: [Place], visit: Visit, gestures: [String: Gestures], gait: Gait, yard: [String: Sound]

    static let shared = try! JSONDecoder().decode(FaunaReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/fauna.json"))
}

/// The two yards of Capernaum with everything that stands in the street.
struct Yards {
    let physics = VillagePhysics(Street.village.terrain, homes: Street.village.homes, extras: Street.complete.exterior)
    let life: Household, animals: AnimalLife, start: Vec2

    init(trees: [[Double]] = FaunaReference.shared.trees, models: [AnimalModel] = [], isPerson: @escaping AnimalGround.Occupied = { _, _, _ in false }) {
        life = Household(physics)
        life.bind("teste", MemoryStore())
        life.bag.grain = 3
        life.bag.water = 3
        let at = Street.village.terrain.meta.points.start
        start = Vec2(at[0], at[1])
        animals = AnimalLife(kinds: [.chicken, .donkey], AnimalFigures(models), life, ground: AnimalGround(physics, obstacles: Street.complete.obstacles, trees: trees),
                             routes: Street.village.routes, buildings: Street.village.homes.map(\.plan), start: start,
                             isPerson: isPerson, isTaken: { _, _, _ in false }, isShore: { _, _ in false })
    }

    /// He walks among them with his real step, and they do not let him through.
    func world(_ m: Traversal) -> TravelSpace {
        var space = TravelSpace { x, z, _, _ in physics.heightAt(x, z) }
        space.move = { p, dx, dz, y, standing in
            let feet = AnimalSpace.Feet(y: y, isStanding: standing, vy: m.vy, speed: hypot(m.vx, m.vz)), slide = animals.pass(p, dx: dx, dz: dz, feet)
            return physics.moveBody(p, dx: slide?.x ?? dx, dz: slide?.z ?? dz, feetY: y, grounded: standing) { animals.space.blocks($0, $1, from: p, feet) }
        }
        return space
    }
}

final class FaunaTests: XCTestCase {
    private let reference = FaunaReference.shared

    func testTheSameAnimalsLiveAroundThePlacesHeVisits() {
        let yards = Yards(), herd = AnimalHerd(yards.animals.ground, routes: Street.village.routes, buildings: Street.village.homes.map(\.plan),
                                               yards: AnimalHerd.yards(start: yards.start), kinds: [.chicken, .donkey])
        for place in reference.places {
            for _ in 0..<6 { _ = herd.update(Vec2(place.at[0], place.at[1]), occupied: { _, _, _ in false }) }
            XCTAssertEqual(herd.animals.map(\.id), place.animals.map { $0[0].text })
            for (a, e) in zip(herd.animals, place.animals) {
                XCTAssertEqual(a.kind, [.chicken, .donkey][Int(e[1].number)])
                for (v, w) in zip([a.pos.x, a.y, a.pos.z, a.heading, a.scale, Double(a.seed), a.time], e[2...]) { near(v, w.number, 2e-5, a.id) }
            }
        }
    }

    /// He runs through the hens, jumps back over them, feeds and leads one, gives the donkey water, leads it around the corner,
    /// pushes against its flank, touches its neck twice and whistles for it: 104 seconds, frame by frame.
    func testHisVisitToTheYardsIsTheOneOfTheOriginal() {
        let visit = reference.visit, yards = Yards(), life = yards.life, animals = yards.animals, bond = animals.bond, dt = 1.0 / 60
        let player = Walker(pos: yards.start), m = Traversal(), world = yards.world(m), mix = TownMix()
        m.reset(player.pos, floor: yards.physics.heightAt(yards.start.x, yards.start.z))
        var camera = PatCamera(yards.physics, ground: animals.ground), random = SeededRandom(551)
        var frame = 0, said = "", samples = visit.samples[...], notes = visit.notes[...], noises = visit.noises[...], cues: [YardCue] = []

        func step(_ input: FaunaReference.Input) {
            let goal = input.go.map { Vec2($0[0], $0[1]) }, d = goal.map { distance($0, player.pos) } ?? 1, last = player.heading
            bond.prepare(dt, allowed: m.standing, manual: goal != nil)
            if bond.isActive { m.update(dt, player, bond.advance(player, dt), world) } else {
                let drive = Drive(x: goal.map { ($0.x - player.pos.x) / d } ?? 0, z: goal.map { ($0.z - player.pos.z) / d } ?? 0, run: input.run ?? false,
                                  jump: input.jump == true && frame % 90 == 0, walkSpeed: animals.care.walkSpeed)
                m.update(dt, player, drive, world)
                bond.releaseTurn(player, from: last, dt)
            }
            if bond.waiting != nil && hypot(m.vx, m.vz) < 0.08 && m.standing { bond.look(player, dt) }
            life.tick(dt, player.pos)
            let head = Double3(player.pos.x, m.y + 1.55, player.pos.z)
            var pose = CameraPose(eye: Point3(x: head.x - sin(0.6) * 4.2, y: head.y + 0.9, z: head.z + cos(0.6) * 4.2), target: head.point, fov: 52)
            let friend = bond.isActive ? bond.reserved : bond.waiting
            let palm = bond.touch.flatMap { t in animals.animals.first { $0.id == t.animal }.map { a in
                Rotation3(yaw: -a.heading).turned(Double3(0.11 * t.side, 1.02, -0.42) * a.scale) + Double3(a.pos.x, a.y, a.pos.z)
            } }
            _ = camera.update(head: head, &pose, dt, aspect: 1.6, friend, flank: bond.side, seconds: bond.seconds, palm: palm)
            animals.update(dt, .init(player, y: m.y, vx: m.vx, vz: m.vz))
            var now = mix
            (now.pos, now.yaw, now.heading, now.speed, now.height) = (player.pos, 0.6, player.heading, hypot(m.vx, m.vz), 5)
            for n in animals.sounds(dt, now, random: { random.next() }) {
                guard let e = noises.popFirst() else { return XCTFail("a noise too many at \(frame)") }
                XCTAssertEqual([String(frame), "\(n.kind)", n.isAmbient ? "1" : "0"], [String(Int(e[0].number)), e[1].text, String(Int(e[6].number))])
                for (v, w) in zip([n.gain, n.rate, n.after, n.pan], e[2..<6]) { near(v, w.number, 2e-4, "\(n.kind) at \(frame)") }
            }
            cues += bond.cues
            bond.cues = []
            frame += 1
            if (life.notice ?? "") != said {
                said = life.notice ?? ""
                let e = notes.popFirst()
                XCTAssertEqual([String(frame), said], [String(Int(e?[0].number ?? 0)), e?[1].text ?? "-"])
            }
            guard frame % 60 == 0, let e = samples.popFirst() else { return }
            let what = "second \(frame / 60)"
            for (v, w) in zip([player.pos.x, m.y, player.pos.z, player.heading, bond.seconds], e.hero) { near(v, w, 1e-4, what + " hero") }
            for (v, w) in zip([pose.eye.x, pose.eye.y, pose.eye.z, pose.target.x, pose.target.y, pose.target.z], e.camera) { near(v, w, 1e-3, what + " camera") }
            for row in e.animals {
                let a = animals.animals[Int(row[0])]
                for (v, w) in zip([a.pos.x, a.y, a.pos.z, a.heading, a.speed, a.isMoving ? 1 : 0, a.incline.pitch, a.incline.roll], row[1...]) { near(v, w, 1e-4, "\(what) \(a.id)") }
            }
        }

        for input in visit.inputs {
            guard let id = input.use else {
                for _ in 0..<(input.frames ?? 0) { step(input) }
                continue
            }
            let offers = bond.options(animals.care.targets(player.pos), player.pos, m.y, allowed: true)
            XCTAssertEqual(offers.map { $0.action.deed }, input.offers!.map { $0[0].text }, "at \(frame)")
            XCTAssertEqual(offers.map(\.label), input.offers!.map { $0[1].text })
            for (o, e) in zip(offers, input.offers!) { for (v, w) in zip([o.anchor.x, o.anchor.z, o.height], e[2...]) { near(v, w.number, 1e-4, o.label) } }
            guard let chosen = offers.first(where: { $0.action.deed == id }) else { return XCTFail("\(id) at \(frame)") }
            XCTAssertEqual(id.hasPrefix("bond:") ? bond.use(chosen.action, player.pos) : animals.care.use(chosen.action, player.pos), input.ok)
            XCTAssertEqual([life.bag.grain, life.bag.water], input.bag)
        }
        XCTAssertEqual(cues.map { "\($0)" }, visit.cues)
        XCTAssert(samples.isEmpty && notes.isEmpty && noises.isEmpty)
        print("RASTRO visita: \(frame) quadros, \(visit.noises.count) sons, jumento a \(distance(player.pos, bond.friend!.pos)) m")
    }

    private func rig(_ r: FaunaReference.Rig) -> AnimalRig {
        let clips = r.clips.map { c in AnimalRig.Clip(duration: c.duration, tracks: c.tracks.map { t in
            AnimalRig.Track(bone: t.bone, turns: t.turns, times: t.times, values: t.values.map { SIMD4($0[0], $0[1], $0[2], $0.count > 3 ? $0[3] : 0) })
        }) }
        return AnimalRig(names: r.names, parents: r.parents, rest: r.rest.map { Frame3(at: Double3($0[0], $0[1], $0[2]), turn: Rotation3(x: $0[3], y: $0[4], z: $0[5], w: $0[6]), size: $0[7]) },
                         walk: clips[0], idle: clips[1])
    }
    private func compare(_ rig: AnimalRig, _ bones: [Frame3], _ expected: [Double], _ what: String, _ eps: Double = 2e-4) {
        for i in bones.indices {
            let f = rig.frame(i, bones), p = f.at, q = f.point(Double3(0.1, 0.2, 0.05))
            for (v, w) in zip([p.x, p.y, p.z, q.x, q.y, q.z], expected[(i * 6)...]) { near(v, w, eps, "\(what) \(rig.names[i])") }
        }
    }

    func testNeckAndHeadFollowTheFoodTheHeroAndTheTwoClips() {
        for (name, e) in reference.gestures {
            let kind: AnimalKind = name == "donkey" ? .donkey : .chicken, rig = rig(e.rig), dt = 1.0 / 30
            let a = Animal(id: "teste:" + name, kind: kind, scale: 1.1, seed: 9133, pos: Vec2(3, -2), y: 1, heading: 0.7)
            a.time = 4
            a.incline = Incline(pitch: 0.05, roll: -0.04)
            guard var gesture = AnimalGesture(kind, rig) else { return XCTFail(name) }
            var walk = 0.0, idle = 0.0, frames = e.frames[...]
            for i in 0..<210 {
                let t = Double(i) * dt, weight = i < 40 ? smoothstep(t, 0.2, 0.9) : 0
                a.time += dt
                a.isMoving = i < 40
                a.cue = nil
                if i >= 60 {
                    var cue = AnimalCue()
                    cue.response = i >= 170 ? .calm : kind == .donkey ? .water : .grain
                    cue.elapsed = Double(i - (i < 170 ? 60 : 170)) * dt
                    cue.duration = 3.55
                    cue.isAttentive = true
                    cue.offeredFrom = i < 170 ? Vec2(2.2, -3.4) : nil
                    a.cue = cue
                }
                walk = (walk + dt).truncatingRemainder(dividingBy: rig.walk.duration)
                idle = (idle + dt).truncatingRemainder(dividingBy: rig.idle.duration)
                var bones = rig.pose(walking: weight, walk, idle: idle)
                gesture.apply(a, near: Vec2(4.5, -3.1), dt, rig, &bones)
                guard i % 14 == 13, let expected = frames.popFirst() else { continue }
                compare(rig, bones, expected.bones, "\(name) \(i)")
                let food = AnimalFood(a)
                var shown: [Double] = []
                func show(_ p: Float4) { let q = a.frame.point(Double3(Double(p.x), Double(p.y), Double(p.z))); shown += [q.x, q.y, q.z] }
                for k in stride(from: 0, to: food?.grains.count ?? 0, by: 5) { show(food!.grains[k].place * Float4(0, 0, 1, 1)) }
                if let b = food?.bowl { show(Float4(b.at.x + 0.1, b.at.y + b.water, b.at.z, 1)) }
                XCTAssertEqual(shown.count, expected.food.count, "\(name) food \(i)")
                for (v, w) in zip(shown, expected.food) { near(v, w, 2e-4, "\(name) food \(i)") }
            }
            XCTAssert(frames.isEmpty)
        }
    }

    /// From standing to a trot, around a curve, on uneven ground, a turn on the spot and backwards.
    func testTheHoovesUnderTheRiderLandAndStayAsInTheOriginal() {
        let rig = rig(reference.gestures["donkey"]!.rig), dt = 1.0 / 30, floor: DonkeyGait.Floor = { 2 + 0.05 * sin(0.9 * $0) + 0.04 * cos(1.1 * $1) }
        guard var gait = DonkeyGait(rig) else { return XCTFail("the skeleton does not fit") }
        var p = Vec2(12, -7), heading = 0.4, speed = 0.0, strikes = 0, idle = 0.0, frames = reference.gait.frames[...]
        for i in 0..<480 {
            let t = Double(i) * dt, goal = t < 1 ? 0 : t < 5 ? 1.2 : t < 9 ? 3.1 : t < 13 ? 0 : -0.5, turn = t > 3 && t < 7 ? 0.6 : t > 11.5 && t < 13 ? -0.9 : 0
            speed += max(-0.08, min(0.06, goal - speed))
            heading += turn * dt
            let s = sin(heading), c = cos(heading)
            p = Vec2(p.x + s * speed * dt, p.z - c * speed * dt)
            func grade(_ dx: Double, _ dz: Double) -> Double { atan2(floor(p.x + 0.43 * dx, p.z + 0.43 * dz) - floor(p.x - 0.43 * dx, p.z - 0.43 * dz), 0.86) }
            let a = Animal(id: "", kind: .donkey, scale: 1.1, seed: 0, pos: p, y: floor(p.x, p.z), heading: heading)
            a.incline = Incline(pitch: grade(s, -c), roll: grade(c, s))
            idle = (idle + dt).truncatingRemainder(dividingBy: rig.idle.duration)
            var bones = rig.pose(walking: 0, 0, idle: idle)
            gait.apply(dt, at: a.frame, floor, rig, &bones)
            let g = gait.stride
            strikes += g.strikes.nonzeroBitCount
            guard i % 24 == 23, let e = frames.popFirst() else { continue }
            let what = "frame \(i)", now = [g.phase.truncatingRemainder(dividingBy: 1), g.cadence, g.speed, g.turn, g.trot, Double(g.contacts), Double(strikes), g.bob, g.sway, g.pitch, g.roll]
            for (v, w) in zip(now, e.stride) { near(v, w, 2e-4, what) }
            for (v, w) in zip(g.hooves.flatMap { [$0.x, $0.y, $0.z] }, e.hooves) { near(v, w, 2e-4, what + " hoof") }
            let seat = g.body.point(Double3(0.09, 1, 0.1))
            for (v, w) in zip([seat.x, seat.y, seat.z], e.seat) { near(v, w, 2e-4, what + " seat") }
            compare(rig, bones, e.bones, what)
        }
        XCTAssert(frames.isEmpty)
    }

    func testTheTwoSoundsOfTheYard() {
        for sound in YardSound.allCases {
            let e = reference.yard["\(sound)"]!, s = sound.samples.data
            XCTAssertEqual(s.count, e.count)
            near(s.reduce(0) { $0 + Double($1) * Double($1) }, e.energy, 0.02, "\(sound)")
            for (i, w) in e.some.enumerated() { near(Double(s[(2 * i + 1) * s.count / 48]), w, 1e-4, "\(sound) \(i)") }
        }
    }

    // MARK: The private meshes

    private struct Measures: Decodable {
        struct Clip: Decodable { let kind: String; let walks: Bool; let t: Double; let reach: [Double] }
        struct Touch: Decodable { let side, t, scale: Double; let palm, reach: [Double] }
        struct Lift: Decodable { let lift: Double; let reach, grip: [Double] }
        struct Pad: Decodable { let vertices, indices: Int; let shade: Double; let lifts: [Lift]; let image: [Int] }
        struct Hand: Decodable { let side, t, scale: Double; let hero, palm, head, wrist, turns: [Double] }
        let clips: [Clip], touches: [Touch], hands: [Hand], pad: Pad
    }
    static func model(_ kind: AnimalKind) throws -> AnimalModel {
        guard let glb = try? Repo.data("ios/PrivateAssets/\(kind == .donkey ? "jumento" : "galinha")-1024.glb") else { throw XCTSkip("the private animals were not imported") }
        return try AnimalModel(kind, glb: glb)
    }
    /// Lowest, highest and middle point of a skin.
    private func reach(_ vertices: [SkinnedVertex], _ joints: [Mat4]) -> [Double] {
        var low = Double3(repeating: .infinity), high = -low, sum = Double3()
        for v in vertices {
            let p = v.moved(by: joints)
            low = pointwiseMin(low, p)
            high = pointwiseMax(high, p)
            sum += p
        }
        sum /= Double(vertices.count)
        return [low.x, low.y, low.z, high.x, high.y, high.z, sum.x, sum.y, sum.z]
    }
    private static func measures() throws -> Measures { try JSONDecoder().decode(Measures.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/fauna-measures.json")) }
    private func compare(_ a: [Double], _ b: [Double], _ eps: Double, _ what: String) {
        XCTAssertEqual(a.count, b.count, what)
        for (v, w) in zip(a, b) { near(v, w, eps, what) }
    }

    func testTheRealHenAndTheRealDonkeyMoveAsInTheOriginal() throws {
        let models = try [AnimalKind.chicken: Self.model(.chicken), .donkey: Self.model(.donkey)]
        let e = try Self.measures()
        for c in e.clips {
            let model = models[c.kind == "donkey" ? .donkey : .chicken]!
            compare(reach(model.vertices, model.matrices(model.rig.pose(walking: c.walks ? 1 : 0, c.t, idle: c.t))), c.reach, 1e-4, "\(c.kind) \(c.walks) \(c.t)")
        }
        let donkey = models[.donkey]!, rig = donkey.rig, neck = try XCTUnwrap(NeckRig(donkey))
        for t in e.touches {
            var bones = rig.pose(walking: 0, 0, idle: t.t.truncatingRemainder(dividingBy: rig.idle.duration))
            let touch = NeckTouch(animal: "", side: t.side, t: t.t, scale: t.scale)
            neck.apply(touch, rig, &bones)
            let joints = donkey.matrices(bones), palm = neck.palm(touch) { donkey.vertices[$0].moved(by: joints) }
            compare([palm.point.x, palm.point.y, palm.point.z], Array(t.palm[..<3]), 1e-4, "palm \(t.side) \(t.t)")
            compare([palm.normal.x, palm.normal.y, palm.normal.z], Array(t.palm[3...]), 2e-3, "normal \(t.side) \(t.t)")
            compare(reach(donkey.vertices, joints), t.reach, 1e-4, "neck \(t.side) \(t.t)")
        }
        let pad = try XCTUnwrap(donkey.pad), bones = rig.pose(walking: 0, 0, idle: 0.7), joints = donkey.matrices(bones)
        XCTAssertEqual([pad.vertices.count, pad.indices.count], [e.pad.vertices, e.pad.indices])
        near(pad.shades.reduce(0) { $0 + Double($1) }, e.pad.shade, 0.05, "shade")
        for l in e.pad.lifts {
            var cloth = pad.vertices
            cloth.replaceSubrange(pad.rope, with: pad.ropeVertices(lift: l.lift))
            compare(reach(cloth, joints), l.reach, 2e-4, "pad \(l.lift)")
        }
        var sums = [0, 0, 0, 0]
        for (i, v) in DonkeyPad.image().enumerated() { sums[i % 4] += Int(v) }
        for (a, b) in zip(sums, e.pad.image) { near(Double(a), Double(b), 40, "image") }
        XCTAssertEqual([donkey.jointCount, models[.chicken]!.jointCount], [23, 22])
    }

    /// Without the meshes: the goals of his arm, his back and his eyes.
    func testHisHandFindsTheNeckAndLeavesIt() throws {
        var pose = PatPose()
        for (i, h) in try Self.measures().hands.enumerated() {
            let hero = Frame3(at: Double3(h.hero[0], h.hero[1], h.hero[2]), turn: Rotation3(yaw: h.hero[3])), touch = NeckTouch(animal: "", side: h.side, t: h.t, scale: h.scale)
            let palm = (point: Double3(h.palm[0], h.palm[1], h.palm[2]), normal: Double3(h.palm[3], h.palm[4], h.palm[5]))
            let reach = try XCTUnwrap(pose.update(touch, palm: palm, hero: hero), "\(i)")
            compare([reach.wrist.x, reach.wrist.y, reach.wrist.z], h.wrist, 1e-5, "wrist \(i)")
            let bends = reach.body + reach.look(from: Point3(x: h.head[0], y: h.head[1], z: h.head[2])) + [reach.fold].compactMap { $0 }
            compare(bends.flatMap { [$0.yaw, $0.pitch, $0.roll] }, h.turns, 1e-4, "turns \(i)")
        }
        XCTAssertNil(pose.update(NeckTouch(animal: "", side: 1, t: 4, scale: 1), palm: (Double3(), Double3(1, 0, 0)), hero: Frame3()))
    }
}

// The well against the original (gerar-referencias-poco.mjs).
import Foundation
import XCTest
@testable import GTACore

private enum Cell: Decodable {
    case number(Double), text(String)
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        self = try (try? c.decode(Double.self)).map(Cell.number) ?? .text(c.decode(String.self))
    }
    var number: Double { if case .number(let v) = self { return v }; return .nan }
    var text: String { if case .text(let s) = self { return s }; return "" }
    var int: Int { Int(number) }
}

private struct WellReference: Decodable {
    struct Part: Decodable { let part: String, at: [Double] }
    struct Surface: Decodable { let rope: Bool, every, count, indices: Int, vertices: [[Double]] }
    struct Picture: Decodable { let frame: [Double], from: Double?, lift: Double, after: Double?, side: Double, parts: [Part], meshes: [Surface] }
    struct Visit: Decodable {
        let x, z, heading, dt: Double, boost: Int, at: Double?, act: String, trade: Int, seconds: Double, holds: Int, totals: [Int], events: [[Cell]], rows: [[Double]]
    }
    struct Take: Decodable { let kind: String, count: Int, level: [Double], samples: [[Double]] }
    struct Shot: Decodable {
        let scene: String, station: Int, edge, floor: Double, base, look, head: [Double], aspect, fov, fps, until, from, seconds: Double, guide: [Double]?, rows: [[Double]]
    }
    let frames, releases: [[Double]], pictures: [Picture], visits: [Visit], takes: [Take], hands: [[Double]], shots: [Shot]
    static let shared = try! JSONDecoder().decode(WellReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/well.json"))
}

private struct WalkReference: Decodable {
    struct Walk: Decodable { let who: Int, from: [Double], path: [[Double]]?, script: [[Cell]], frames: Int, rows: [[Double]], events: [[Cell]] }
    let willing: [Int], walks: [Walk]
    static let shared = try! JSONDecoder().decode(WalkReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/well-walk.json"))
}

private func list(_ p: Point3) -> [Double] { [p.x, p.y, p.z] }
private func point(_ a: some Collection<Double>) -> Point3 { let a = Array(a); return Point3(x: a[0], y: a[1], z: a[2]) }
private func compare(_ a: [Double], _ b: some Collection<Double>, _ eps: Double, _ what: @autoclosure () -> String, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(a.count, b.count, what(), file: file, line: line)
    if let bad = zip(a, b).enumerated().first(where: { !(abs($0.element.0 - $0.element.1) <= eps) }) {
        XCTFail("\(what()) value \(bad.offset): \(bad.element.0) != \(bad.element.1)", file: file, line: line)
    }
}

final class WellTests: XCTestCase {
    private static func well(_ x: Double = 12, _ y: Double = 2, _ z: Double = -77, _ rot: Double = 0.46, id: Int = 7) -> Station {
        let at = Frame(x: x, z: z, rot: rot)
        let posts = [-1.0, 1].map { s -> Obstacle in
            let p = buildingPoint(at, 0.823 * s, 0)
            return Obstacle(x: p.x, z: p.z, hx: 0.094, hz: 0.094, rot: rot, bottom: 1.91, top: 4.29)
        }
        let kerb = Obstacle(x: x, z: z, hx: 0.832, hz: 0.832, rot: rot, bottom: 1.91, top: 2.94)
        return Station(id: id, kind: .well, frame: at, y: y, merchant: nil, approach: buildingPoint(at, 0, 1.54), colliders: [kerb] + posts, canopy: false, district: "Praça")
    }
    private let site = well()

    func testTheWinchFollowsTheSameClock() {
        for e in WellReference.shared.frames {
            let f = Winch.frame(e[1], floor: e[0])
            var a = [f.t] + [f.guide, f.bucket, f.pivot, f.handle].flatMap(list) + [f.tilt, f.bail] + list(f.jar) + [f.jarWeight] + list(f.left) + list(f.right)
            a += [f.leftGrip, f.rightGrip, f.bailGrip] + f.rope.flatMap(list) + f.line.flatMap(list) + [f.turn, f.fill, f.flow, f.level] + list(f.lip) + list(f.mouth)
            compare(a, e.dropFirst(), 2e-5, "floor \(e[0]) t \(e[1])")
        }
        for e in WellReference.shared.releases {
            let f = Winch.release(Winch.frame(e[0], floor: -0.1), e[1], lift: e[2], walk: e[3] == 1 ? Vec2(0.3, 0.2) : nil), what = "release at \(e[0]) after \(e[1])"
            guard e.count > 4 else { XCTAssertNil(f, what); continue }
            guard let f else { XCTFail(what); continue }
            var a = [f.releaseAt ?? -1, f.splashAt ?? -1] + list(f.bucket) + list(f.handle) + list(f.jar)
            a += [f.jarWeight, f.tilt, f.bail, f.fill, f.level, f.turn] + list(f.rope[2]) + list(f.line[0]) + list(f.line[2])
            compare(a, e.dropFirst(4), 2e-5, what)
        }
    }

    func testThePartsTheRopesAndTheWaterAreDrawnAsInTheOriginal() {
        for e in WellReference.shared.pictures {
            var f = Winch.frame(e.after.map { e.frame[0] - $0 } ?? e.frame[0], floor: e.frame[1])
            if let after = e.after { f = Winch.release(f, after, lift: e.lift)! }
            let what = "t \(e.frame[0]) side \(e.side)", place = WellPlace(site, side: e.side)
            // The same pieces, in any order.
            var left = WellPicture.pieces(f, site, e.side)
            XCTAssertEqual(left.count, e.parts.count, what)
            for p in e.parts {
                let i = left.firstIndex { q in
                    let r = q.turn, d = abs(r.x * p.at[3] + r.y * p.at[4] + r.z * p.at[5] + r.w * p.at[6])
                    let scale: Float3 = p.at.count > 7 ? Float3(Float(p.at[7]), Float(p.at[8]), Float(p.at[9])) : Float3(1, 1, 1)
                    return q.part.rawValue == p.part && zip(list(q.at), p.at).allSatisfy { abs($0 - $1) < 3e-5 } && d > 1 - 2e-5
                        && abs(q.scale.x - scale.x) + abs(q.scale.y - scale.y) + abs(q.scale.z - scale.z) < 1e-4
                }
                if let i { left.remove(at: i) } else { XCTFail("\(what): \(p.part) is not at \(p.at)") }
            }
            var ropes = WellMesh(), water = WellMesh()
            WellPicture.weave(f, place, &ropes, &water)
            for (mesh, parts) in [(ropes, e.meshes.filter(\.rope)), (water, e.meshes.filter { !$0.rope })] {
                XCTAssertEqual(mesh.vertices.count, parts.reduce(0) { $0 + $1.count }, what)
                XCTAssertEqual(mesh.indices.count, parts.reduce(0) { $0 + $1.indices }, what)
                XCTAssertTrue(mesh.indices.allSatisfy { Int($0) < mesh.vertices.count })
                var start = 0
                for part in parts where start + part.count <= mesh.vertices.count {
                    for (k, v) in part.vertices.enumerated() {
                        let a = mesh.vertices[start + k * part.every], n = a.normal, c = a.color
                        compare([Double(a.x), Double(a.y), Double(a.z)], v[0..<3], 5e-5, "\(what) vertex \(k)")
                        compare([Double(n.x) / 127, Double(n.y) / 127, Double(n.z) / 127], v[3..<6], 0.01, "\(what) normal \(k)")
                        let colors = [c.x, c.y, c.z] + (part.rope ? [] : [c.w])
                        compare(colors.map { Double(half($0)) }, v[6..<6 + colors.count], 4e-3, "\(what) colour \(k)")
                        if part.rope { compare([Double(a.u), Double(a.v)], v[9..<11], 2e-5, "\(what) texture \(k)") }
                    }
                    start += part.count
                }
            }
        }
    }
    private func half(_ h: UInt16) -> Float {
        let e = Int(h >> 10) & 31, m = Float(h & 1023) / 1024
        return e == 0 ? 0 : (1 + m) * Float(sign: .plus, exponent: e - 15, significand: 1) * (h >> 15 == 1 ? -1 : 1)
    }

    /// From the first press to the last movement of the rope: the walk to the kerb, the words, the sounds, the water and every way to let go.
    func testWholeVisitsToTheWell() {
        let phases: [WellDraw.Phase] = [.idle, .walking, .turning, .arrived, .blocked, .dip, .lift, .tilt, .pour, .lower, .release]
        for (k, e) in WellReference.shared.visits.enumerated() {
            let hero = Walker(pos: buildingPoint(site, e.x, e.z), heading: e.heading), motion = Traversal(), sound = WellSound(), what = "visit \(k)"
            let ground = TravelSpace { _, _, _, _ in 2 }
            var frame = 0, done = false, holds = 0, said = "", events: [String] = [], rows = e.rows[...], rate: Double?, wasPulled = false
            func note(_ parts: Any...) { events.append(([frame] + parts).map { "\($0)" }.joined(separator: " ")) }
            let well = WellDraw(.init(clear: { _, _, _ in true }, fill: { _ in note(e.trade == 1 ? "fill" : "refused"); return e.trade == 1 },
                                      notice: { note("notice", $0, $1) }, hold: { XCTAssertEqual($0, 7); holds += 1 }))
            motion.reset(hero.pos, floor: 2)
            while Double(frame) * e.dt < e.seconds {
                if frame == 3 { note(well.begin(hero.pos, site) ? "begin" : "far") }
                let t = well.hands?.rig.frame.t ?? -1
                if e.boost == 1 && t > 0.5 && well.use(.pull) { note("pull"); wasPulled = true }
                var walk = 0.0, jump = false
                if e.at.map({ t >= $0 }) ?? false || done {
                    if e.act == "drop" && !done { well.use(.drop) }
                    if e.act == "walk" { walk = 1 }
                    if e.act == "jump" { jump = !done }
                    done = true
                }
                let before = hero.heading
                well.prepare(e.dt, allowed: true, manual: walk != 0 || jump, jump: jump)
                let drive = well.advance(hero, y: motion.y, e.dt)
                motion.update(e.dt, hero, walk != 0 || jump ? Drive(x: walk, jump: jump) : drive, ground)
                well.releaseTurn(hero, before: before, e.dt)
                well.afterMove(y: motion.y, hero.pos)
                switch sound.update(well.rig?.frame, enabled: true, boosted: wasPulled) {
                case .play(let take, let from, let lasting, let speed)?:
                    // The original changes the speed of the sound that plays; here it continues from the same instant.
                    if let old = rate, old != speed, take == .draw { note("cue", "rate", speed) } else {
                        note("cue", take == .draw ? "draw" : "splash", rounded(from), lasting.map(rounded) ?? -1, speed)
                    }
                    rate = speed
                case .stop?: note("cue", "stop"); rate = nil
                case nil: break
                }
                let words = ([well.objective] + well.actions.map { $0.action.rawValue + "=" + $0.label }).joined(separator: "|")
                if words != said { said = words; note("says", words) }
                if let r = rows.first, Int(r[0]) == frame {
                    rows.removeFirst()
                    let a = [Double(phases.firstIndex(of: well.phase)!), hero.pos.x, hero.pos.z, motion.y, hero.heading, well.hands?.weight ?? -1, well.hands?.rig.frame.t ?? -1,
                             well.rig?.frame.bucket.y ?? -9, well.rig?.frame.jar.z ?? -9, well.guarding != nil ? 1 : 0, well.isBusy ? 1 : 0]
                    compare(a, r.dropFirst(), 2e-4, "\(what) frame \(frame)")
                }
                frame += 1
            }
            XCTAssertTrue(rows.isEmpty)
            XCTAssertEqual(holds, e.holds, what)
            XCTAssertEqual([well.refills, well.finished, well.cancelled], e.totals, what)
            // A sound that takes the place of another needs no stop of its own.
            let expected = e.events.map { $0.map { cell -> String in if case .number(let v) = cell { return v == v.rounded() ? "\(Int(v))" : "\(v)" }; return cell.text }.joined(separator: " ") }
            let replaced = expected.enumerated().filter { i, s in !(s.hasSuffix("cue stop") && i + 1 < expected.count && expected[i + 1].hasPrefix(s.dropLast(4))) }.map(\.element)
            XCTAssertEqual(events.map(plain), replaced.map(plain), what)
        }
    }
    private func rounded(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }
    /// Numbers to three digits, so that a last bit does not matter.
    private func plain(_ s: String) -> String {
        s.split(separator: " ").map { w in Double(w).map { String(format: "%.3f", $0 == 0 ? 0 : $0) } ?? String(w) }.joined(separator: " ")
    }

    func testTheRecordingsAreTheSame() {
        for (e, take) in zip(WellReference.shared.takes, [WellSound.Take.draw, .splash]) {
            let s = WellSound.samples(take).data, block = 960
            XCTAssertEqual(s.count, e.count)
            for (i, level) in e.level.enumerated() {
                let power = s[(i * block)..<min(s.count, (i + 1) * block)].reduce(0.0) { $0 + Double($1) * Double($1) }
                near(power.squareRoot(), level, 2e-3, "\(e.kind) \(i)")
            }
            for p in e.samples { near(Double(s[Int(p[0])]), p[1], 2e-3, "\(e.kind) sample \(p[0])") }
        }
    }

    func testTheHandsHoldWhatTheOriginalHolds() {
        var held = 0
        for e in WellReference.shared.hands {
            let what = "t \(e[0]) side \(e[2])", rig = WellDraw.Rig(station: site, side: e[2], frame: Winch.frame(e[0], floor: e[1]))
            guard let hands = WellHands(rig) else { XCTFail(what); continue }
            near(hands.lean, e[3], 2e-5, what)
            near(hands.twist, e[4], 2e-4, what)
            for (hand, k) in [(hands.left, 5), (hands.right, 22)] where hand.reach > 0.9999 && e[k + 16] < 1e-4 {
                compare(list(hand.knuckles), e[k..<k + 3], 2e-4, what)
                // The recorded turn has five decimals: its length is not exactly 1.
                let q = hand.turn, r = Array(e[(k + 3)..<(k + 7)]), length = r.reduce(0) { $0 + $1 * $1 }.squareRoot()
                XCTAssertGreaterThan(abs(q.x * r[0] + q.y * r[1] + q.z * r[2] + q.w * r[3]) / length, 1 - 1e-7, what)
                held += 1
                // The elbow lies on the side to which it points.
                let shoulder = point(e[(k + 7)...]), elbow = point(e[(k + 10)...]), wrist = point(e[(k + 13)...])
                func minus(_ a: Point3, _ b: Point3) -> Point3 { Point3(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z) }
                func dot(_ a: Point3, _ b: Point3) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
                func across(_ v: Point3) -> Point3 {
                    let way = minus(wrist, shoulder), t = dot(v, way) / dot(way, way)
                    return minus(v, Point3(x: way.x * t, y: way.y * t, z: way.z * t))
                }
                let a = across(minus(elbow, shoulder)), b = across(hand.elbow)
                if dot(a, a) > 1e-4 { XCTAssertGreaterThan(dot(a, b) / (dot(a, a) * dot(b, b)).squareRoot(), 0.9999, what) }
            }
        }
        XCTAssertGreaterThan(held, 100, "both hands reach the rope, the bow and the flask in most of the frames")
        XCTAssertNil(WellHands(WellDraw.Rig(station: site, side: 1, frame: Winch.frame(0))))
    }

    func testTheCameraTakesTheSameShots() {
        let village = Street.physics
        for (k, e) in WellReference.shared.shots.enumerated() {
            let what = "shot \(k) \(e.scene)", world: WellCamera.World, station: Station
            switch e.scene {
            case "open":
                station = site
                world = .init(ray: { _, _, _ in 1 }, floor: { _, _ in 2.4 + e.floor }, inside: { _, _ in false })
            case "trunk":
                station = Self.well(0, 0, 0, 0, id: 0)
                world = .init(ray: { _, _, _ in 1 }, floor: { _, _ in 0.4 }, inside: { _, _ in false }, trees: { hypot($0 + 2, $1 - 2.97) < 0.25 + $2 })
            default:
                station = Street.complete.market[e.station]
                world = .init(ray: { village.ray($0, $1, radius: $2) }, floor: { village.heightAt($0, $1) + 0.4 }, inside: { village.home(at: Vec2($0, $1)) != nil })
            }
            let view = WellCamera(world), floor = e.scene == "town" ? village.heightAt(e.head[0], e.head[2]) - station.y : e.floor
            let guide = e.guide.map { WellCamera.Bystander(at: point($0[0..<3]), height: $0[3]) }
            var rows = e.rows[...], n = 0, i = Int(e.from * e.fps)
            while Double(i) < e.seconds * e.fps {
                let t = Double(i) / e.fps, free = t >= e.until, step = e.scene == "trunk" ? min(1.18, max(0, t - e.until) * 2) : 0
                func moved(_ p: [Double]) -> Point3 { Point3(x: p[0] + step, y: p[1], z: p[2] + 0.42 * step) }
                var camera = CameraPose(eye: moved(e.base), target: moved(e.look), fov: e.fov)
                let on = view.update(head: moved(e.head), &camera, 1 / e.fps, aspect: e.aspect, well: free ? nil : station, side: e.edge,
                                     frame: t < 0 || free ? nil : Winch.frame(t, floor: floor), guide: guide)
                if let r = rows.first, Int(r[0]) == n {
                    rows.removeFirst()
                    XCTAssertEqual([on ? 1 : 0, view.isFramed ? 1 : 0], [r[1], r[2]], "\(what) at \(t)")
                    compare(list(camera.eye) + list(camera.target), r.dropFirst(3), 2e-3, "\(what) at \(t)")
                }
                n += 1; i += 1
            }
            XCTAssertTrue(rows.isEmpty)
            XCTAssertFalse(view.isActive, what)
        }
    }

    /// The well beside him changes from its baked pieces to the moving ones and back.
    func testTheWellBesideTheHeroIsDrawnWithItsMovingParts() throws {
        guard let file = SceneryTests.file else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let scenery = try file.get(), picture = try WellPicture(scenery, wells: Street.complete.market)
        let wells = Street.complete.market.filter { $0.kind == .well }, w = wells[0], other = wells[1]
        let baked = scenery.chunks.filter { $0.name == "Mercado / well" || $0.name == "Mercado / waiting" }
        XCTAssertEqual(baked.reduce(0) { $0 + $1.instanceCount }, 2 * wells.count, "stone and posts of every well")
        XCTAssertTrue(picture.update(hero: Vec2(w.x + 40, w.z), rig: nil).isEmpty)
        XCTAssertTrue(picture.drawn(limit: 100).instances.isEmpty && picture.ropes.isEmpty)

        let hidden = picture.update(hero: w.approach, rig: nil)
        XCTAssertEqual(picture.well?.id, w.id)
        XCTAssertEqual(hidden.count, 2)
        XCTAssertTrue(hidden.allSatisfy { i in i.instance == i.instance.hidden && baked.contains { ($0.instanceStart..<$0.instanceStart + $0.instanceCount).contains(i.index) } })
        let rest = picture.drawn(limit: 100)
        XCTAssertEqual(rest.instances.count, 14, "two eyes on the posts and one on the lever; neither flask nor drops")
        XCTAssertEqual(rest.runs.reduce(0) { $0 + $1.instances.count }, 14)
        XCTAssertTrue(rest.runs.allSatisfy { scenery.chunks[$0.chunk].name.hasPrefix("Poço / ") })
        XCTAssertFalse(picture.ropes.isEmpty)
        XCTAssertTrue(picture.update(hero: w.approach, rig: nil).isEmpty)

        XCTAssertTrue(picture.update(hero: w.approach, rig: .init(station: w, side: 1, frame: Winch.frame(4))).isEmpty)
        XCTAssertGreaterThan(picture.drawn(limit: 100).instances.count, 14, "the flask came")
        XCTAssertFalse(picture.water.isEmpty)
        // On the way to another well the first one gets its baked pieces back.
        let next = picture.update(hero: other.approach, rig: nil)
        XCTAssertEqual(next.count, 4)
        XCTAssertEqual(Set(next.filter { $0.instance != $0.instance.hidden }.map(\.index)), Set(hidden.map(\.index)))
        XCTAssertEqual(picture.well?.id, other.id)
    }

    // MARK: With a neighbour

    /// `StreetCrowd` with the guide, wired as the hand-over asks for.
    private final class Neighbours {
        let people: [Resident], guide: WellGuide, bodies = StreetNeighbours()
        private let motion: StreetMotion, contact: StreetContact, range = StreetActivity.light.range, limit = StreetActivity.light.limit
        private var near: [Resident] = [], on: Set<Int> = []
        private final class Names { var on: Set<Int> = [] }

        init(_ plan: StreetPlan) {
            let space = StreetSpace(plan), names = Names()
            people = RoutinePlanner(plan, Wardrobe.all, space, bodies).cast()
            motion = StreetMotion(space, bodies, people, plan.harbor)
            contact = StreetContact(bodies, isNear: { names.on.contains($0.id) }, label: StreetCrowd.label) { _, _, _, _ in true }
            guide = WellGuide(space, bodies, plan.market) { names.on.contains($0.id) }
            self.names = names
        }
        private let names: Names

        func update(_ p: Vec2, _ dt: Double) {
            let step = max(0, min(dt, 0.105))
            contact.tick(p, step)
            let guided = guide.actor
            guide.tick(p, step)
            func order(_ r: Resident) -> Double { squared(p, r.pos) * (on.contains(r.id) ? 0.95 : 1) }
            let ranked = people.filter { squared(p, $0.pos) < range * range }.sorted { order($0) == order($1) ? $0.id < $1.id : order($0) < order($1) }
            near = Array(ranked.prefix(limit))
            let distances = near.map { squared(p, $0.pos) }
            motion.frame(p, step, [], eye: nil, inLane: true)
            on = Set(near.map(\.id))
            names.on = on
            if step > 0 { for (r, d) in zip(near, distances) where r !== guided { motion.update(r, step, distance2: d) } }
        }
        func targets(_ p: Vec2) -> [ActionTarget] {
            near.filter { squared($0.pos, p) < 6.25 }.map { ActionTarget(action: .talk($0.id), kind: .talk, label: "Falar · " + StreetCrowd.label($0), anchor: $0.pos, height: $0.y) }
        }
        func move(_ physics: VillagePhysics, _ p: Vec2, _ dx: Double, _ dz: Double, _ y: Double, _ standing: Bool) -> Vec2 {
            let step = contact.pass(p, dx, dz), r = residentRadius + heroRadius
            return physics.moveBody(p, dx: step.x, dz: step.z, feetY: y, grounded: standing) { x, z in
                self.near.contains { let d = squared($0.pos, Vec2(x, z)); return d < r * r && d < squared($0.pos, p) }
            }
        }
    }

    func testANeighbourShowsTheWayAndGoesBackAlone() {
        let physics = Street.physics, reference = WalkReference.shared
        let all = Neighbours(Street.complete)
        XCTAssertEqual(all.people.filter(all.guide.canGuide).map(\.id), reference.willing)
        for e in reference.walks {
            let crowd = Neighbours(Street.complete), guide = crowd.guide, r = crowd.people[e.who], hero = Walker(pos: WorldMeta.point(e.from)), motion = Traversal(), dt = 1.0 / 30
            var frame = 0, events: [String] = [], refills = 0, shown = "", after = 0, script = e.script[...], rows = e.rows[...], choices: [WellVisit.Action] = []
            func note(_ parts: Any...) { events.append(([frame] + parts).map { "\($0)" }.joined(separator: " ")) }
            let trip = WellVisit(hero, crowd.people, guide, .init(
                clear: { physics.clearLine($0, $1) }, free: { !physics.blocked($0.x, $0.z) && physics.home(at: $0) == nil }, notice: { note("notice", $0, $1) },
                say: { note("say", $0.rawValue, $1.id); return true }, hush: { note("hush") }))
            let well = WellDraw(.init(
                clear: { s, p, q in physics.levelGround(p, q, y: s.y) { crowd.bodies.blocked($0, $1, 0.306) } },
                fill: { trip.filled($0.id); refills += 1; note("fill", $0.id); return true }, notice: { note("notice", $0, $1) }, hold: { trip.drawing($0) }))
            var space = TravelSpace { physics.supportAt($0, $1, feetY: $2, grounded: $3) }
            space.ceiling = { physics.ceilingAt($0, $1, feetY: $2) }
            space.move = { crowd.move(physics, $0, $1, $2, $3, $4) }
            hero.heading = heading(from: hero.pos, to: r.pos)
            motion.reset(hero.pos, floor: physics.heightAt(hero.pos.x, hero.pos.z))
            crowd.update(hero.pos, 0)
            while frame < 4200, let step = script.first {
                var list = crowd.targets(hero.pos).filter { physics.clearLine(hero.pos, $0.anchor) }
                if let s = guide.well, distance(hero.pos, Vec2(s.x, s.z)) < 2.2, !well.isBusy {
                    list.append(ActionTarget(action: .station(s.id), kind: .act, label: "Tirar água", anchor: hero.pos, height: motion.y))
                }
                choices = []
                let offers = trip.options(list, height: motion.y, offer: true) { choices.append($0); return .station(-choices.count) }
                let names = offers.compactMap { t -> String? in
                    let label = t.label + (t.explicit ? "!" : "")
                    switch t.action {
                    case .talk(let id): return trip.isActive ? "resident:\(id)=" + label : nil
                    case .station(let i) where i < 0:
                        switch choices[-i - 1] {
                        case .ask(let id): return "well:\(id)=" + label
                        case let other: return "well:\(other)=" + label
                        }
                    case .station(let id): return "station:\(id)=" + label
                    default: return "?"
                    }
                }
                let info = trip.info, text = (names + [info?.objective ?? "", info?.detail ?? ""]).joined(separator: "|")
                if text != shown { shown = text; note("offers", text) }
                let value = step[1], ready: Bool
                switch step[0].text {
                case "at": ready = frame >= value.int
                case "walked": ready = distance(hero.pos, WorldMeta.point(e.from)) > value.number
                case "phase": ready = guide.phase.rawValue == value.text && guide.time > 1.9
                case "reached": ready = trip.hasReachedTheWell
                case "free": ready = refills > 0 && !well.isBusy
                default: ready = frame >= after + value.int
                }
                if ready {
                    script.removeFirst()
                    after = frame
                    let act = step[2].text
                    if act == "end" { break }
                    if act == "draw" { note("draw", well.begin(hero.pos, guide.well!) ? 1 : 0) } else {
                        let action: WellVisit.Action = act == "ask" ? .ask(e.who) : act == "manual" ? .manual : act == "follow" ? .follow : act == "stop" ? .stop : .thanks
                        note("use", trip.use(action) ? 1 : 0)
                    }
                }
                well.prepare(dt, allowed: motion.standing, manual: false)
                trip.prepare(dt, allowed: true, manual: false)
                let before = hero.heading
                let drive = well.isActive ? well.advance(hero, y: motion.y, dt) : trip.isAssisted ? trip.drive(dt) : Drive()
                motion.update(dt, hero, drive, space)
                if !well.isActive { well.releaseTurn(hero, before: before, dt) }
                well.afterMove(y: motion.y, hero.pos)
                crowd.update(hero.pos, dt)
                if let row = rows.first, Int(row[0]) == frame {
                    rows.removeFirst()
                    let phases: [WellGuide.Phase] = [.idle, .greet, .out, .wait, .there, .back]
                    let a = [Double(phases.firstIndex(of: guide.phase)!), hero.pos.x, hero.pos.z, hero.heading, r.pos.x, r.pos.z, r.heading, r.speed, r.stride, trip.isAssisted ? 1 : 0, trip.facing ?? -9]
                    compare(a, row.dropFirst(), 5e-3, "walk \(e.who) frame \(frame)")
                }
                frame += 1
            }
            XCTAssertEqual(frame, e.frames)
            XCTAssertEqual(events.map(plain), e.events.map { $0.map { cell -> String in if case .number(let v) = cell { return "\(v)" }; return cell.text }.joined(separator: " ") }.map(plain), "walk \(e.who)")
        }
    }
}

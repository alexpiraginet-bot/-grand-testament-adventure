import Foundation
import XCTest
@testable import GTACore

/// The woven robe: on a figure of plain numbers, and on the private models of the workshop when they are on this machine.
final class ClothSheetTests: XCTestCase {
    /// Hips, legs, feet and arms, a skirt of twenty by six and one end of the mantle of five by six.
    static let nodes: [Rig.Node] = {
        var out: [Rig.Node] = []
        func add(_ name: String, _ parent: Int, _ x: Double, _ y: Double, _ z: Double) -> Int {
            out.append(Rig.Node(name: name, parent: parent, position: SIMD3(x, y, z), turn: Rotation3()))
            return out.count - 1
        }
        let hips = add("mixamorig:Hips", -1, 0, 1, 0)
        for (side, x) in [("Left", 1.0), ("Right", -1.0)] {
            let up = add("mixamorig:\(side)UpLeg", hips, 0.09 * x, -0.06, 0), knee = add("mixamorig:\(side)Leg", up, 0, -0.42, 0.01)
            let foot = add("mixamorig:\(side)Foot", knee, 0, -0.42, -0.02)
            _ = add("mixamorig:\(side)ToeBase", foot, 0, -0.06, 0.13)
            let arm = add("mixamorig:\(side)Arm", hips, 0.20 * x, 0.45, 0), fore = add("mixamorig:\(side)ForeArm", arm, 0.10 * x, -0.26, 0)
            _ = add("mixamorig:\(side)Hand", fore, 0.06 * x, -0.24, 0.02)
        }
        for r in 1...6 {
            for c in 0..<20 {
                let a = Double(c) * .pi / 10, k = Double(r) * 0.006
                _ = add(String(format: "cloth_tunic_%02d_%d", c, r), hips, sin(a) * (0.17 + k), 0.06 - Double(r) * 0.15, cos(a) * (0.145 + k))
            }
        }
        for r in 1...6 {
            for c in 0..<5 {
                let a = .pi - 0.2 - Double(c) * 0.16, k = 0.035 + Double(r) * 0.006
                _ = add(String(format: "cloth_mantle_back_%02d_%d", c, r), hips, sin(a) * (0.17 + k), 0.10 - Double(r) * 0.10, cos(a) * (0.145 + k))
            }
        }
        return out
    }()
    private struct Worst { var warp = 0.0, weft = 0.0, pleats = 0.0, links = 0, over = 0 }
    func make() throws -> (Rig, ClothSheet) {
        let rig = Rig(Self.nodes)
        rig.root.refresh()
        return (rig, try XCTUnwrap(ClothSheet(rig, bind: Rig(Self.nodes))))
    }
    func step(_ rig: Rig, _ t: Double) {
        rig["LeftUpLeg"]!.turn = Rotation3(axis: .right, -0.45 * sin(t * 5.4))
        rig["RightUpLeg"]!.turn = Rotation3(axis: .right, 0.45 * sin(t * 5.4))
        rig["LeftLeg"]!.turn = Rotation3(axis: .right, 0.5 * max(0, cos(t * 5.4)))
        rig["RightLeg"]!.turn = Rotation3(axis: .right, 0.5 * max(0, -cos(t * 5.4)))
        rig.root.position = Triple(0, 0, t * 1.4)
    }
    /// How much longer the threads are than they were woven: down the cloth, and around it beyond the pleats.
    private func stretch(_ rig: Rig, _ bind: Rig, _ name: String, _ columns: Int, _ rows: Int, _ worst: inout Worst) {
        func at(_ r: Rig, _ c: Int, _ row: Int) -> Triple { r[String(format: "\(name)_%02d_%d", c % columns, row)]!.world.position }
        let isRobe = name == "cloth_tunic"
        for r in 1...rows {
            let k = min(1, Double(r) / 3), pleat = isRobe ? 0.06 + 0.54 * k * k * (3 - 2 * k) : 0.06
            for c in 0..<columns {
                if r < rows { worst.warp = max(worst.warp, at(rig, c, r).distance(to: at(rig, c, r + 1)) / at(bind, c, r).distance(to: at(bind, c, r + 1)) - 1) }
                guard isRobe || c < columns - 1 else { continue }
                let open = at(rig, c, r).distance(to: at(rig, c + 1, r)) / at(bind, c, r).distance(to: at(bind, c + 1, r))
                worst.weft = max(worst.weft, open / (1 + pleat) - 1)
                worst.pleats = max(worst.pleats, open - 1)
            }
        }
    }

    func testOnlyAModelWithAGridHasWovenCloth() throws {
        let plain = Array(Self.nodes.prefix(15))
        XCTAssertNil(ClothSheet(Rig(plain), bind: Rig(plain)))
        XCTAssertEqual(try make().1.names.count, 150)
    }

    func testTheSameFramesGiveTheSameCloth() throws {
        func run() throws -> [Triple] {
            let (rig, cloth) = try make()
            for i in 0..<150 { step(rig, Double(i) / 60); rig.root.refresh(); cloth.update(1 / 60, wind: Triple(2, 0, -1)) }
            return cloth.places
        }
        XCTAssertEqual(try run(), try run())
    }

    func testStandingTheRobeHangsAsItWasCut() throws {
        for heading in [0, 1.3, 4.07] {
            for air in [Triple(), Triple(1, 0, 0), Triple(-1, 0, 0), Triple(0, 0, 1), Triple(0, 0, -1)] {
                let (rig, cloth) = try make(), bind = Rig(Self.nodes)
                bind.root.refresh()
                rig.root.turn = Rotation3(yaw: heading)
                for _ in 0..<180 { rig.root.refresh(); cloth.update(1 / 60, wind: air) }
                for name in cloth.names where name.hasPrefix("cloth_tunic") {
                    let place = rig.root.world.inverse.point(rig[name]!.world.position), was = bind.root.world.inverse.point(bind[name]!.world.position)
                    XCTAssertLessThan(place.distance(to: was), 0.04, "\(name), heading \(heading), wind \(air)")
                }
            }
        }
    }

    func testWalkingStretchesNoThreadAndNoLegComesOut() throws {
        let (rig, cloth) = try make(), bind = Rig(Self.nodes)
        bind.root.refresh()
        var worst = Worst()
        for i in 0..<300 {
            step(rig, Double(i) / 60)
            rig.root.refresh()
            cloth.update(1 / 60, wind: Triple(0.5, 0, 0))
            guard i > 60 else { continue }
            stretch(rig, bind, "cloth_tunic", 20, 6, &worst)
            stretch(rig, bind, "cloth_mantle_back", 5, 6, &worst)
            // The cloth is longer than the way around him by the folds that it was cut with.
            let strained = cloth.strained(beyond: 0.06)
            worst.over += strained.over
            worst.links += strained.all
            for s in ["Left", "Right"] {
                let a = rig[s + "Leg"]!.world.position, b = rig[s + "Foot"]!.world.position
                for name in cloth.names where name.hasPrefix("cloth_tunic") {
                    let p = rig[name]!.world.position, t = clamp((p - a).dot(b - a) / (b - a).dot(b - a))
                    XCTAssertGreaterThan(p.distance(to: a.mixed(with: b, t)), 0.040, "\(name), frame \(i)")
                }
            }
        }
        XCTAssertLessThan(worst.warp, 0.06)
        XCTAssertLessThan(Double(worst.over) / Double(worst.links), 0.01, "threads around that are longer than the open pleats allow")
        XCTAssertLessThan(worst.weft, 0.15, "a single thread at the heel, for a moment")
    }

    /// The picture draws finer folds than the grid has joints. They are never deeper than wool can lie, there are some wherever it hangs, and a leg under it smooths them.
    func testFoldsComeAndGoWithTheSteps() throws {
        let (rig, cloth) = try make()
        var seen = [[Float]](repeating: [], count: 20)
        for i in 0..<360 {
            step(rig, Double(i) / 60)
            rig.root.refresh()
            cloth.update(1 / 60, wind: Triple())
            guard i >= 120 else { continue }
            for c in 0..<20 { seen[c].append(rig[String(format: "cloth_tunic_%02d_5", c)]!.fold) }
        }
        let all = seen.flatMap { $0 }
        XCTAssertGreaterThanOrEqual(all.min()!, 0)
        XCTAssertLessThan(all.max()!, 0.024 * 1.06)
        XCTAssertGreaterThan(all.reduce(0, +) / Float(all.count), 0.003, "the robe is a smooth tube")
        XCTAssertGreaterThan(seen.map { $0.max()! - $0.min()! }.max()!, 0.004, "the folds stand still")
        XCTAssertEqual(rig["LeftLeg"]!.fold, 0)
    }

    func testAfterAStopItComesToRest() throws {
        let (rig, cloth) = try make()
        for i in 0..<180 { step(rig, Double(i) / 60); rig.root.refresh(); cloth.update(1 / 60, wind: Triple()) }
        let last = rig.root.position
        for s in ["LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg"] { rig[s]!.turn = Rotation3() }
        rig.root.position = last
        var stopped: [Triple] = [], later: [Triple] = []
        for i in 0..<180 {
            rig.root.refresh()
            cloth.update(1 / 60, wind: Triple())
            if i == 89 { stopped = cloth.places }
            if i == 104 { later = cloth.places }
        }
        let quarter = zip(stopped, later).map { $0.distance(to: $1) }.sorted()
        XCTAssertLessThan(quarter.last!, 0.03, "a second and a half after the stop, in a quarter of a second")
        XCTAssertLessThan(quarter[quarter.count / 2], 0.006)
        for (a, b) in zip(later, cloth.places) { XCTAssertLessThan(a.distance(to: b), 0.05) }
    }

    func testOnASeatTheRobeLiesOnTheThighsAndFallsFromTheKnees() throws {
        let (rig, cloth) = try make(), bind = Rig(Self.nodes)
        bind.root.refresh()
        for i in 0..<240 {
            let t = min(1, Double(i) / 50)
            for s in ["Left", "Right"] {
                rig["\(s)UpLeg"]!.turn = Rotation3(axis: .right, -1.45 * t)
                rig["\(s)Leg"]!.turn = Rotation3(axis: .right, 1.45 * t)
            }
            rig.root.position = Triple(0, -0.38 * t, 0)
            rig.root.refresh()
            cloth.update(1 / 60, wind: Triple())
        }
        rig.root.refresh()
        let hip = rig["LeftUpLeg"]!.world.position, knee = rig["LeftLeg"]!.world.position
        let front = (1...6).flatMap { r in [18, 19, 0, 1, 2].map { rig[String(format: "cloth_tunic_%02d_%d", $0, r)]!.world.position } }
        XCTAssertGreaterThan(front.map(\.z).max()!, knee.z, "it reaches the knees")
        for p in front where p.z > hip.z + 0.12 && p.z < knee.z - 0.05 { XCTAssertGreaterThan(p.y, knee.y + 0.02, "it lies on the thighs, not in them") }
        XCTAssertLessThan(rig["cloth_tunic_00_6"]!.world.position.y, knee.y + 0.10, "and falls from there")
        for name in cloth.names { XCTAssertLessThan(rig[name]!.world.position.y, 1.0, name) }
        var worst = Worst()
        stretch(rig, bind, "cloth_tunic", 20, 6, &worst)
        XCTAssertLessThan(worst.warp, 0.08)
    }

    func testAQuickTurnWindsTheRobeAndItComesBack() throws {
        let (rig, cloth) = try make(), bind = Rig(Self.nodes)
        bind.root.refresh()
        var worst = Worst()
        for i in 0..<240 {
            rig.root.turn = Rotation3(yaw: min(1, Double(i) / 24) * .pi)
            rig.root.refresh()
            cloth.update(1 / 60, wind: Triple())
            stretch(rig, bind, "cloth_tunic", 20, 6, &worst)
        }
        XCTAssertLessThan(worst.warp, 0.08)
        for name in cloth.names where name.hasPrefix("cloth_tunic") {
            XCTAssertLessThan(rig.root.world.inverse.point(rig[name]!.world.position).distance(to: bind.root.world.inverse.point(bind[name]!.world.position)), 0.06, name)
        }
    }

    func testHoursOfStepsStayWhole() throws {
        let (rig, cloth) = try make()
        // A minute in a debug build, ten in an optimised one, and two hours with PANO_HORAS=2: that takes almost five minutes.
#if DEBUG
        let usual = 60 * 60
#else
        let usual = 10 * 60 * 60
#endif
        let frames = ProcessInfo.processInfo.environment["PANO_HORAS"].flatMap(Int.init).map { $0 * 60 * 60 * 60 } ?? usual
        for i in 0..<frames {
            let t = Double(i % 100_000) / 60
            step(rig, t)
            rig.root.turn = Rotation3(yaw: sin(t * 0.7) * 2)
            rig.root.refresh()
            cloth.update(i % 7 == 0 ? 1 / 30 : 1 / 75, wind: Triple(3 * sin(t), 0, 2))
            if i % 600 == 0 { for p in cloth.places { XCTAssertTrue(p.x.isFinite && p.y.isFinite && p.z.isFinite && p.distance(to: rig.root.position) < 1.6, "frame \(i)") } }
        }
    }

    // MARK: the private models of the workshop, when they are here and have the grid

    /// The private models that have a grid. Without any the test says that it did not run, instead of passing.
    private func models(_ level: String = "") throws -> [(String, SkinnedModel)] {
        let all: [(String, SkinnedModel)] = try ["heroi", "andre", "joao", "tiago", "simao"].compactMap { name in
            guard let data = try? Repo.data("ios/oficina-privada/novo/\(name)\(level).glb") else { return nil }
            let model = try SkinnedModel(glb: data, walk: name == "simao" ? "simao-walk-r11" : "walk")
            return model.makeRig()["cloth_tunic_00_3"] == nil ? nil : (name, model)
        }
        if all.isEmpty { throw XCTSkip("no private model with a cloth grid here (level \"\(level)\")") }
        return all
    }

    /// A sheet that no vertex hangs from moves unseen, while its cloth goes with the body. Every row of every sheet has to hold cloth, near and far.
    func testEverySheetOfTheWorkshopHoldsCloth() throws {
        for level in ["", "-medio", "-longe"] {
            for (name, model) in try models(level) {
                var held = [Float](repeating: 0, count: model.jointCount)
                for v in model.vertices {
                    held[Int(v.joints[0])] += v.weights.x
                    held[Int(v.joints[1])] += v.weights.y
                    held[Int(v.joints[2])] += v.weights.z
                    held[Int(v.joints[3])] += v.weights.w
                }
                var rows: [String: Float] = [:]
                for (i, joint) in model.jointNames.enumerated() where joint.hasPrefix("cloth_tunic") || joint.hasPrefix("cloth_mantle") {
                    let part = joint.split(separator: "_")
                    rows[part.dropLast(2).joined(separator: "_") + " row " + part[part.count - 1], default: 0] += held[i]
                }
                XCTAssertFalse(rows.isEmpty)
                for (row, weight) in rows { XCTAssertGreaterThan(weight, 0.5, "\(name)\(level): nothing hangs from \(row)") }
            }
        }
    }

    /// Three seconds of standing. He stands in the game as his robe was cut. The fishermen stand with bent knees, as they were recorded, and there the thigh pushes the cloth
    /// forward: so their cloth is measured on a body that stands as it was cut, with the same limit, and in the recorded stance it only may not fly away.
    func testTheRobesOfTheWorkshopHangAsTheyWereCut() throws {
        for (name, model) in try models() {
            let bind = model.makeRig()
            bind.root.refresh()
            for heading in [0, 1.3, 4.07] {
                for air in [Point3(x: 0, y: 0, z: 0), Point3(x: 1, y: 0, z: 0), Point3(x: -1, y: 0, z: 0), Point3(x: 0, y: 0, z: 1), Point3(x: 0, y: 0, z: -1)] {
                    let body = try XCTUnwrap(HeroBody(model, bearing: name == "heroi" ? .command : .recorded, ground: { _, _ in 0 }))
                    var s = HeroPoseState()
                    s.heading = heading
                    s.wind = air
                    for _ in 0..<180 { body.update(1 / 60, s) }
                    let stance = hang(body.rig, bind)
                    var cut = stance
                    if name != "heroi" {
                        let rig = model.makeRig(), cloth = try XCTUnwrap(ClothChains(rig, bind: bind))
                        rig.root.turn = Rotation3(yaw: heading) * rig.root.turn
                        for _ in 0..<180 { cloth.update(1 / 60, wind: air) }
                        cut = hang(rig, bind)
                        XCTAssertLessThan(max(stance.left, stance.right), 0.12, "\(name) as recorded, \(stance.name), heading \(heading), wind \(air)")
                    }
                    XCTAssertLessThan(max(cut.left, cut.right), 0.04, "\(name) \(cut.name), heading \(heading), wind \(air)")
                    if air.x == 0, air.z == 0 { XCTAssertEqual(cut.left, cut.right, accuracy: 0.02, "\(name): a lump on one side, heading \(heading)") }
                    if heading == 0, air.x == 0, air.z == 0 { print("MEDIDA \(name) parado: pano a", String(format: "%.1f cm do corte, na pose gravada %.1f cm", max(cut.left, cut.right) * 100, max(stance.left, stance.right) * 100)) }
                }
            }
        }
    }

    /// How far each place of the skirt is from where it was cut, on each side. Cloth hangs plumb: each thread is measured from where the belt holds it, turned with him but not leaned.
    /// In metres: the files count in units of their own.
    private func hang(_ rig: Rig, _ bind: Rig) -> (left: Double, right: Double, name: String) {
        rig.root.refresh()
        let hips = rig["Hips"]!.world, cut = bind["Hips"]!.world, turn = hips.turn * cut.turn.inverse, ahead = turn.turning(Triple(0, 0, 1)), level = Rotation3(yaw: atan2(ahead.x, ahead.z))
        var far = (left: 0.0, right: 0.0, name: "")
        for joint in bind.joints where joint.name.hasPrefix("cloth_tunic") {
            let thread = String(joint.name.dropLast(1)), one = bind[thread + "1"]!.world.position, two = bind[thread + "2"]!.world.position, held = one * 2 - two
            let place = hips.point(cut.inverse.point(held)) + level.turning(joint.world.position - held)
            let away = rig[joint.name]!.world.position.distance(to: place)
            if away > max(far.left, far.right) { far.name = joint.name }
            if joint.world.position.x > 0 { far.left = max(far.left, away) } else { far.right = max(far.right, away) }
        }
        return far
    }

    /// Sixteen phases of a stride and of a run. Leg that is on the outer side of the cloth, above the hem, could be seen from behind or in front.
    func testNoLegComesThroughTheRobesOfTheWorkshop() throws {
        let medium = (try? models("-medio")) ?? [], near = try models()
        for (name, model) in medium + near.filter({ one in !medium.contains { $0.0 == one.0 } }) {   // only the hero has a medium level
            let bind = model.makeRig(), names = model.jointNames   // of the skin: the rig counts all nodes of the file
            let shin = names.map { ($0.hasSuffix("Leg") && !$0.hasSuffix("UpLeg")) || $0.hasSuffix("Foot") }, leg = names.map { $0.hasSuffix("Leg") || $0.hasSuffix("Foot") }, robe = names.map { $0.hasPrefix("cloth_tunic") }
            func weight(_ v: SkinnedVertex, _ of: [Bool]) -> Float {
                let pairs: [(UInt16, Float)] = [(v.joints.x, v.weights.x), (v.joints.y, v.weights.y), (v.joints.z, v.weights.z), (v.joints.w, v.weights.w)]
                return pairs.reduce(Float(0)) { $0 + (of[Int($1.0)] ? $1.1 : 0) }
            }
            let vertices = model.vertices, cloth = vertices.map { weight($0, robe) > 0.5 }
            // Under a short tunic the knee is bare: there it is the thigh that must stay inside.
            // The old files lie on their side in their own space: heights and sides are read where the bind pose stands.
            bind.root.refresh()
            let rest = model.jointMatrices(of: bind, seenFrom: Placement())
            func put(_ v: SkinnedVertex, _ m: [Mat4], _ way: SIMD4<Float>) -> Triple {
                var p = SIMD4<Float>()
                let pairs: [(UInt16, Float)] = [(v.joints.x, v.weights.x), (v.joints.y, v.weights.y), (v.joints.z, v.weights.z), (v.joints.w, v.weights.w)]
                for (j, w) in pairs where w > 0 {
                    let k = m[Int(j)]
                    let x: SIMD4<Float> = k.c0 * way.x, y: SIMD4<Float> = k.c1 * way.y, z: SIMD4<Float> = k.c2 * way.z, o: SIMD4<Float> = k.c3 * way.w
                    let sum: SIMD4<Float> = x + y + z + o
                    p += sum * w
                }
                return Triple(Double(p.x), Double(p.y), Double(p.z))
            }
            let still = vertices.map { put($0, rest, SIMD4($0.px, $0.py, $0.pz, 1)) }, facing = vertices.map { put($0, rest, SIMD4($0.nx, $0.ny, $0.nz, 0)) }
            let hem = vertices.indices.filter { cloth[$0] }.map { still[$0].y }.min() ?? 0
            let thigh = names.map { $0.hasSuffix("UpLeg") }
            let ofLeft = names.map { $0.contains("Left") && ($0.hasSuffix("Leg") || $0.hasSuffix("Foot")) }, ofRight = names.map { $0.contains("Right") && ($0.hasSuffix("Leg") || $0.hasSuffix("Foot")) }
            func hidden(_ of: [Bool]) -> [Int] { vertices.indices.filter { weight(vertices[$0], of) > 0.5 && still[$0].y > hem } }
            let short = hidden(shin).count < 50, legs = hidden(leg)
            let depths: [Double] = vertices.indices.filter { cloth[$0] }.map { still[$0].z }
            let axisZ = depths.reduce(0, +) / Double(max(1, depths.count))
            var triangles: [(Int, Int, Int)] = []   // the outer side only: the lining looks inwards, and the lid that closes the short tunics from below looks down
            for t in stride(from: 0, to: model.indices.count, by: 3) {
                let (a, b, c) = (Int(model.indices[t]), Int(model.indices[t + 1]), Int(model.indices[t + 2]))
                guard cloth[a], cloth[b], cloth[c] else { continue }
                let n = facing[a] + facing[b] + facing[c], sideways = n.x * still[a].x, along = n.z * (still[a].z - axisZ)
                if sideways + along > 0, abs(n.y) < 0.7 * n.length { triangles.append((a, b, c)) }
            }
            // Of two layers at the same place only the outer one is the robe: the edge of that lid slopes, and the skin between it and the robe is seen by nobody.
            func ring(_ t: (Int, Int, Int)) -> (turn: Int, y: Double, r: Double) {
                let c = (still[t.0] + still[t.1] + still[t.2]) * (1.0 / 3)
                return (Int(((atan2(c.x, c.z - axisZ) / (2 * .pi) + 1) * 40).rounded()) % 40, c.y, (c.x * c.x + (c.z - axisZ) * (c.z - axisZ)).squareRoot())
            }
            // His linen is one layer in deep folds: there what lies further in is a valley and not a lining.
            let rings = triangles.map(ring), all = triangles.count, folded = ClothGirthTests.pleats(bind).count > 24
            triangles = triangles.indices.filter { i in
                folded || !rings.contains { [0, 1, 39].contains(($0.turn - rings[i].turn + 40) % 40) && abs($0.y - rings[i].y) < 0.03 && $0.r * 0.80 > rings[i].r }
            }.map { triangles[$0] }
            XCTAssertGreaterThan(triangles.count, all * 7 / 10, "\(name): the outer layer is nearly all of it")
            // The legs of Tiago are the thickest and his robe is the narrowest: four in a thousand places of his shins still touch it from inside, all of them near the hem.
            for speed in [1.4, 4.6] {
                let body = try XCTUnwrap(HeroBody(model, bearing: name == "heroi" ? .command : .recorded, ground: { _, _ in 0 }))
                var s = HeroPoseState(), out = 0, seen = 0, deepest = 0.0
                for i in 0..<184 {
                    s.motion.speed = speed
                    s.position = Point3(x: 0, y: 0, z: -speed * Double(i) / 60)
                    body.update(1 / 60, s)
                    guard i >= 120, i % 4 == 0 else { continue }
                    body.rig.root.refresh()
                    let here = Triple(s.position), m = model.jointMatrices(of: body.rig, seenFrom: Placement(position: here, turn: Rotation3()))
                    func place(_ i: Int) -> Triple { put(vertices[i], m, SIMD4(vertices[i].px, vertices[i].py, vertices[i].pz, 1)) }
                    var at = [Triple](repeating: Triple(), count: vertices.count)
                    for i in vertices.indices where cloth[i] { at[i] = place(i) }
                    for i in legs {
                        // From the knee, which is inside, to the skin: a way through a triangle is a way through the cloth. The way out under the hem crosses none.
                        let side = weight(vertices[i], ofLeft) > weight(vertices[i], ofRight) ? "Left" : "Right"
                        let skin = place(i)
                        var knee = body.rig[side + "Leg"]!.world.position - here
                        if short {
                            let hip = body.rig[side + "UpLeg"]!.world.position - here, bone = knee - hip
                            knee = hip + bone * min(1, max(0, (skin - hip).dot(bone) / max(bone.dot(bone), 1e-9)))
                        }
                        let way = skin - knee, end = way * max(0, 1 - 0.004 / max(way.length, 1e-6))
                        seen += 1
                        var through = 0, last = 0.0, deep = 0.0
                        for (a, b, c) in triangles {
                            guard let t = crossing(knee, end, at[a], at[b], at[c]) else { continue }
                            through += 1
                            if t > last { (last, deep) = (t, (1 - t) * abs(end.dot((at[b] - at[a]).cross(at[c] - at[a]).unit))) }
                        }
                        if through % 2 == 1 { out += 1; deepest = max(deepest, deep) }
                    }
                }
                XCTAssertGreaterThan(seen, 100, "\(name): the test saw no leg")
                print("MEDIDA \(name) a \(speed) m/s: pele fora", out, "de", seen, "no máximo", String(format: "%.1f mm", deepest * 1000))
                XCTAssertLessThan(Double(out) / Double(max(1, seen)), speed > 2 ? 0.01 : name == "tiago" ? 0.005 : 0.001, "\(name) at \(speed) m/s, \(deepest) m")
            }
        }
    }

    /// Where the way from p along d goes through a triangle, from 0 to 1.
    private func crossing(_ p: Triple, _ d: Triple, _ a: Triple, _ b: Triple, _ c: Triple) -> Double? {
        let e1 = b - a, e2 = c - a, h = d.cross(e2), k = e1.dot(h)
        guard abs(k) > 1e-12 else { return nil }
        let s = p - a, u = s.dot(h) / k
        guard u >= 0, u <= 1 else { return nil }
        let q = s.cross(e1), v = d.dot(q) / k
        guard v >= 0, u + v <= 1 else { return nil }
        let t = e2.dot(q) / k
        return t > 0 && t < 1 ? t : nil
    }

    func testCost() throws {
        let (rig, cloth) = try make()
        // The best of ten seconds: in the others the machine did something else besides.
        var best = Double.infinity, spent = 0.0
        for i in 0..<600 {
            step(rig, Double(i) / 60)
            rig.root.refresh()
            let began = DispatchTime.now().uptimeNanoseconds
            cloth.update(1 / 60, wind: Triple(1, 0, 0))
            spent += Double(DispatchTime.now().uptimeNanoseconds - began) / 1e6
            if i % 60 == 59 { best = min(best, spent / 60); spent = 0 }
        }
        print("MEDIDA pano ms por quadro", best)
#if !DEBUG
        XCTAssertLessThan(best, 0.5)
#endif
    }

    /// Under water head down, and over a wall with his knees drawn in: the skirt stays on the side of his feet and does not turn inside out over the belt.
    func testHisRobeDoesNotTurnInsideOut() throws {
        for script in try BodyFile.load("body").scripts where ["swim", "knot", "plunge", "vault", "left vault"].contains(script.name) {
            let body = try HeroWalkTests.body(ground: BodyFile.Figure.grounds[script.ground]!), rig = body.rig
            let columns = (0...).prefix { rig[String(format: "cloth_tunic_%02d_1", $0)] != nil }.count, rows = (1...).prefix { rig["cloth_tunic_00_\($0)"] != nil }.count
            var over = 0, all = 0
            for f in 0...script.frames {
                body.update(script.value("dt", f)!, script.state(f))
                rig.root.refresh()
                let hips = rig["Hips"]!.world.position, way = (rig["LeftFoot"]!.world.position + rig["RightFoot"]!.world.position) * 0.5 - hips
                for c in 0..<columns {
                    let long = rig[String(format: "cloth_tunic_%02d_\(rows)", c)]!.world.position - rig[String(format: "cloth_tunic_%02d_1", c)]!.world.position
                    (over, all) = (over + (long.dot(way) < 0 ? 1 : 0), all + 1)
                }
            }
            print("MEDIDA \(script.name): pregas viradas", over, "de", all)
            XCTAssertLessThan(Double(over) / Double(all), 0.01, script.name)
        }
    }

    /// Pulls threads of a fixed net, the same kind of work as cloth and always the same amount: how fast the processor is just now.
    private static func yardstick(_ x: UnsafeMutablePointer<Double>) {
        for _ in 0..<20 {
            for i in 0..<999 {
                let a = 3 * i, b = 3 * ((i &* 7 &+ 1) % 1000), dx = x[b] - x[a], dy = x[b + 1] - x[a + 1], dz = x[b + 2] - x[a + 2]
                let k = 0.25 * (1 - 1 / (dx * dx + dy * dy + dz * dz + 1e-6).squareRoot())
                x[a] += dx * k; x[a + 1] += dy * k; x[a + 2] += dz * k; x[b] -= dx * k; x[b + 1] -= dy * k; x[b + 2] -= dz * k
            }
        }
    }
    /// What that takes on the PC of the workshop when nobody else is at work, ms.
    private static let yard = 0.100

    /// All his own cloth and hair at a run, worked a second time on the body that has just moved: 0.6 ms of a frame is what he may take.
    /// Other programs slow the processor down, but the yardstick as much as the cloth, and the middle one of many runs counts.
    func testCostOfHisRobe() throws {
        let name = ProcessInfo.processInfo.environment["HEROI"] ?? "jesus-medio", body = try HeroWalkTests.body(name), still = try HeroWalkTests.body(name)
        let cloth = try XCTUnwrap(ClothChains(body.rig, bind: still.rig))
        func clock() -> Double { var t = timespec(); clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t); return Double(t.tv_sec) * 1e3 + Double(t.tv_nsec) / 1e6 }
        let net = UnsafeMutablePointer<Double>.allocate(capacity: 3000)
        defer { net.deallocate() }
        for i in 0..<3000 { net[i] = Double((i &* 7919) % 1000) / 500 }
        var runs: [Double] = [], sticks: [Double] = [], spent = 0.0, stick = 0.0, s = HeroPoseState()
        for i in 0..<900 {
            s.motion.speed = 4.6
            s.position = Point3(x: 0, y: 0, z: -Double(i) / 60 * 4.6)
            body.update(1 / 60, s)
            let began = clock()
            cloth.update(1 / 60, wind: Point3(x: 1, y: 0, z: 0))
            let middle = clock()
            Self.yardstick(net)
            (spent, stick) = (spent + middle - began, stick + clock() - middle)
            if i % 30 == 29 { runs.append(spent / stick * Self.yard); sticks.append(stick / 30); (spent, stick) = (0, 0) }
        }
        runs.sort(); sticks.sort()
        let cost = runs[runs.count / 2]
        print("MEDIDA pano dele ms por quadro", cost, "de", runs[0], "a", runs.last!, "vara", sticks[0], "a", sticks.last!, net[5])
        // Built without -O the same work takes many times as long and says nothing about a phone.
        var isPlain = false
        assert({ isPlain = true; return true }())
        if !isPlain { XCTAssertLessThan(cost, 0.6) }
    }
}

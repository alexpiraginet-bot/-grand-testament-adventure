// The places where the camera lost him on 28/12/2026: he walks there from every side, stands, and looks the four ways round.
// The suite goes to the whole way to the lake and to the worst of the others. LUGARES=todos goes to all of them, LUGARES=<x>,<z> to one, and
// LUGARES_VER=1 tells what is around him where he is not seen. VARRE hunts for new ones over a whole town.
import Foundation
import XCTest
@testable import GTACore

final class SeenEverywhereTests: XCTestCase {
    struct Place { let at: Vec2, group: String }

    static let toTheLake = [(-19, 67), (-19, 68), (-19, 69), (3, 80), (4, 80), (-20, 209), (-10, 272), (-9, 272)]
        .map { Place(at: Vec2(Double($0.0), Double($0.1)), group: "caminho") }
    static let beach = [(-87, 293), (-86, 293), (-85, 294), (-76, 294), (-73, 295), (-50, 300), (-49, 300)]
        .map { Place(at: Vec2(Double($0.0), Double($0.1)), group: "praia") }
    static let north = [(24, -89), (24, -88), (25, -88), (26, -88), (35, -87), (36, -87), (37, -87), (47, -87), (48, -87), (71, -85), (72, -85), (73, -85)]
        .map { Place(at: Vec2(Double($0.0), Double($0.1)), group: "norte") }
    static let towns = [(-5716.5, 5956.1), (-5734.5, 6086.1), (-2736.5, 11929.6), (-6250.3, 2203.9)]
        .map { Place(at: Vec2($0.0, $0.1), group: "cidades") }

    /// Found by the hunt over the ground of the village with the old camera, and not on the list of the Mac.
    static let hunted = [(-74, 294), (-73, 294), (-50, 301), (-19, 209)].map { Place(at: Vec2(Double($0.0), Double($0.1)), group: "varredura") }
    /// The same in the markets of the towns, where the Mac has given only the four worst.
    static let markets = ([
        // Gennesaret
        (-6388.3, 2303.9), (-6356.3, 2329.9), (-6317.3, 2273.9), (-6310.3, 2260.9), (-6307.3, 2327.9), (-6304.3, 2212.9), (-6291.3, 2262.9),
        (-6291.3, 2263.9), (-6291.3, 2264.9), (-6288.3, 2257.9), (-6287.3, 2266.9), (-6286.3, 2274.9), (-6285.3, 2284.9), (-6238.3, 2242.9),
        // Magdala
        (-5716.5, 5960.1), (-5715.5, 5959.1), (-5715.5, 5960.1), (-5713.5, 5960.1), (-5709.5, 5982.1), (-5679.5, 5977.1),
        // Tiberias
        (-2739.5, 11944.6), (-2739.5, 11945.6), (-2735.5, 11921.6), (-2735.5, 11922.6), (-2705.5, 11988.6), (-2678.5, 12004.6), (-2678.5, 12005.6),
        (-2678.5, 12006.6), (-2660.5, 12000.6), (-2659.5, 11998.6), (-2659.5, 11999.6), (-2659.5, 12000.6), (-2658.5, 11992.6), (-2657.5, 11991.6),
        (-2657.5, 11992.6), (-2647.5, 11936.6), (-2647.5, 11937.6), (-2646.5, 11935.6), (-2646.5, 11936.6),
        // Chorazin
        (-1036.7, -3288.1), (-1007.7, -3284.1), (-948.7, -3402.1), (-944.7, -3423.1), (-932.7, -3319.1),
    ] as [(Double, Double)]).map { Place(at: Vec2($0.0, $0.1), group: "mercados") }
    /// Those besides the way to the lake at which the old camera lost him most often, one or two of every kind.
    static let worst = hunted + [beach[1], north[1], north[9], north[10], towns[0], towns[1], towns[2], towns[3], markets[3]]

    /// Where the automatic players of the Mac lost him, or saw the picture leap, on 4746547: he stands on the very spot.
    static let players = [Vec2(-15.47, 160.77), Vec2(9735.52, 25049.36), Vec2(-19141, 20711)]

    /// What came of a visit. `cuts` are leaps of the eye round him in one frame, `restless` the looks in which it had not come to rest after two seconds and a half.
    struct Count {
        var came = 0, lost = 0, frames = 0, cuts = 0, restless = 0, walked = 0, walkedUnseen = 0, turned = 0, turnedUnseen = 0, shut = 0
        /// The nearest that the lens was to his head at the end of a look.
        var nearest = 9.0
        var faults: [String] = []
        static func += (a: inout Count, b: Count) {
            a.came += b.came; a.lost += b.lost; a.frames += b.frames; a.cuts += b.cuts; a.restless += b.restless
            a.walked += b.walked; a.walkedUnseen += b.walkedUnseen; a.turned += b.turned; a.turnedUnseen += b.turnedUnseen
            a.shut += b.shut; a.nearest = min(a.nearest, b.nearest)
            a.faults += b.faults
        }
        var words: String {
            String(format: "%d/%d perdidos, sumido andando %.1f%%, girando %.1f%%, saltos %d, inquietos %d, na parede %d, lente a %.2f m", lost, came, 100 * Double(walkedUnseen) / Double(max(1, walked)), 100 * Double(turnedUnseen) / Double(max(1, turned)), cuts, restless, shut, nearest)
        }
    }

    private let dt = 1.0 / 30, sees = ProcessInfo.processInfo.environment["LUGARES_VER"] != nil

    private func from(_ g: GameSimulation, _ pose: CameraPose) -> Point3 { pose.eye - Point3(g.hero.pos, y: g.motion.followY) }

    private func step(_ g: GameSimulation, _ i: GameInput, _ n: inout Count) -> CameraPose {
        _ = g.update(dt, i, now: 1)
        n.frames += 1
        let pose = g.camera(portrait: true, aspect: 0.46), eye = pose.eye
        // From inside a wall or from under the ground there is no picture. A trunk or the edge of a cloth may pass for a moment.
        if eye.y < g.world.floor(eye.x, eye.z) + 0.2 || g.world.physics.armRay(eye, Point3(x: eye.x, y: eye.y + 0.01, z: eye.z), radius: 0.05, firm: true) < 1 {
            n.shut += 1
            if sees { print("LUGAR    na parede", eye, "ele em", g.hero.pos) }
        }
        return pose
    }

    /// Whether he comes there from 7 m away by the stick alone.
    private func walk(_ g: GameSimulation, to p: Vec2, from side: Double, _ n: inout Count) -> Bool {
        let start = Vec2(p.x + sin(side) * 7, p.z - cos(side) * 7)
        guard g.canStand(start) else { return false }
        g.put(at: start, heading: heading(from: start, to: p))
        _ = step(g, GameInput(), &n)
        for _ in 0..<Int(9 / dt) {
            if distance(g.hero.pos, p) < 1.2 { return true }
            var i = GameInput()
            i.moveY = 0.97
            g.yaw = heading(from: g.hero.pos, to: p) - g.detour.aside.x
            _ = step(g, i, &n)
            n.walked += 1
            if g.heroSeen < 0.5 { n.walkedUnseen += 1 }
        }
        return false
    }

    /// Stands there and looks that way for three seconds.
    private func stand(_ g: GameSimulation, _ degrees: Double, pitch: Double = GameSimulation.restingPitch, _ n: inout Count, _ text: String) -> Bool {
        (g.yaw, g.pitch) = (degrees * .pi / 180, pitch)
        var pose = step(g, GameInput(), &n), last = from(g, pose), rest = 0.0
        for k in 1..<Int(3 / dt) {
            pose = step(g, GameInput(), &n)
            let at = from(g, pose), leap = (at - last).size
            // The arm comes in at once before a wall. A leap to the side or outwards is a cut.
            if leap > 0.9, at.size > last.size - 0.3 { n.cuts += 1; if sees { print("LUGAR    salto \(leap) m no quadro \(k), \(text) \(degrees)°") } }
            if Double(k) * dt > 2.5 { rest += leap }
            last = at
        }
        if rest > 0.08 { n.restless += 1; if sees { print("LUGAR    inquieta: \(rest) m, \(text) \(degrees)°") } }
        // The lens against his head: then the app leaves him out (`Living.swift` draws him from `heroSeen` on, and whole from 0.92 m).
        n.nearest = min(n.nearest, (pose.eye - Point3(g.hero.pos, y: g.motion.followY + 1.55)).size)
        guard g.heroSeen < 0.5 else { return true }
        n.faults.append(String(format: "%@ olhando %.0f°: em (%.2f, %.2f) visto %.2f braço %.2f lado %.2f baixo %.2f", text, degrees, g.hero.pos.x, g.hero.pos.z, g.heroSeen, g.boom.x, g.detour.aside.x, g.detour.dip.x))
        if sees { print("LUGAR", n.faults.last!); describe(g) }
        return false
    }

    /// Once round him with the finger, in three seconds.
    private func turnRound(_ g: GameSimulation, _ n: inout Count) {
        for _ in 0..<Int(3 / dt) {
            var i = GameInput()
            i.lookX = 2 * .pi / 3 * dt / (1.6 * g.sensitivity / 100 * 0.0042)
            _ = step(g, i, &n)
            n.turned += 1
            if g.heroSeen < 0.5 { n.turnedUnseen += 1 }
        }
    }

    /// `turned` is once round him after every arrival instead of only the first.
    func visit(_ g: GameSimulation, _ p: Vec2, turned: Bool = true) -> Count {
        var n = Count()
        for k in 0..<8 {
            guard walk(g, to: p, from: Double(k) * .pi / 4, &n) else { continue }
            n.came += 1
            let seen = [0.0, 90, 180, 270].map { stand(g, $0, &n, String(format: "(%.1f, %.1f) de %d°", p.x, p.z, k * 45)) }
            if seen.contains(false) { n.lost += 1 }
            if turned || n.came == 1 { turnRound(g, &n) }
        }
        return n
    }

    /// On the spot itself, looking twenty-four ways.
    func stand(_ g: GameSimulation, at p: Vec2) -> Count {
        var n = Count()
        for k in 0..<24 {
            g.put(at: p, heading: Double(k) * .pi / 12)
            n.came += 1
            if !stand(g, Double(k) * 15, &n, String(format: "(%.2f, %.2f) no lugar", p.x, p.z)) { n.lost += 1 }
        }
        turnRound(g, &n)
        return n
    }

    private func describe(_ g: GameSimulation) {
        let p = g.hero.pos, y = g.motion.y, physics = g.world.physics, head = Point3(p, y: g.motion.followY + 1.55)
        print("LUGAR   ", String(format: "pés %.2f seguido %.2f chão %.2f terreno %.2f, casa %d, em pé %@", y, g.motion.followY, g.world.floor(p.x, p.z), g.world.terrain.heightAt(p), physics.home(at: p)?.id ?? -1, g.motion.standing ? "sim" : "não"))
        for up in [0.28, 0.05, 0.7, 1.1] {
            let arms = (0..<24).map { k -> String in
                let a = g.yaw + Double(k) * .pi / 12, eye = Point3(x: head.x - sin(a) * cos(up) * 2.46, y: head.y + sin(up) * 2.46, z: head.z + cos(a) * cos(up) * 2.46)
                return String(format: "%.1f", 2.46 * physics.armRay(head, eye, radius: 0.16))
            }
            print("LUGAR    subida \(up): de \(Int(g.yaw * 180 / .pi))° em diante", arms.joined(separator: " "))
        }
        for o in physics.surfaces(near: p, within: 3) where contact(p.x, p.z, o, 1.4) != nil && o.top > y - 0.2 && o.bottom < y + 3 {
            print("LUGAR    sólido", String(format: "de %.2f a %.2f, centro (%.2f %.2f) meio (%.2f %.2f) giro %.2f", o.bottom - y, o.top - y, o.x - p.x, o.z - p.z, o.hx, o.hz, o.rot), o.isPole ? "poste" : o.isSlight ? "fino" : "")
        }
    }

    /// He is seen from every side, whole, and the picture is calm: no cut, no trembling, and never the inside of a wall or of the ground.
    private func check(_ n: Count, _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(n.lost, 0, "\(text): \(n.faults)", file: file, line: line)
        XCTAssertGreaterThan(n.nearest, 0.92, "\(text): the lens is so near his head that he is not drawn whole", file: file, line: line)
        XCTAssertEqual(n.shut, 0, "\(text): a picture from inside a wall or the ground", file: file, line: line)
        XCTAssertEqual(n.cuts, 0, "\(text): the picture leaps", file: file, line: line)
        XCTAssertEqual(n.restless, 0, "\(text): the camera does not come to rest", file: file, line: line)
    }

    func testTheCameraShowsHimWhereItLostHim() throws {
        let asked = ProcessInfo.processInfo.environment["LUGARES"] ?? "", words = asked.split(separator: ",").compactMap { Double($0) }
        let g = try GameVillageTests.game(region: true, wide: true)
        let places = words.count == 2 ? [Place(at: Vec2(words[0], words[1]), group: "um")]
            : asked == "todos" ? Self.toTheLake + Self.beach + Self.north + Self.towns + Self.hunted + Self.markets : Self.toTheLake + Self.worst
        var all = Count()
        for p in places {
            let began = Date(), n = visit(g, p.at, turned: !asked.isEmpty), text = String(format: "(%.1f, %.1f)", p.at.x, p.at.z)
            print("LUGAR", p.group, text, n.words, String(format: "%.1f s", Date().timeIntervalSince(began)))
            check(n, text)
            all += n
        }
        print("LUGAR TUDO", all.words, all.frames, "quadros")
        guard places.count > 1 else { return }
        XCTAssertGreaterThan(all.came, 60, "he hardly gets anywhere: the test shows nothing")
        // On the way there, and while the finger turns the picture, the camera does not go far aside. It must not get worse.
        XCTAssertLessThan(Double(all.walkedUnseen), 0.03 * Double(all.walked))
        XCTAssertLessThan(Double(all.turnedUnseen), 0.25 * Double(all.turned))
    }

    /// Looking up or down there is less room under an awning, or none.
    func testHeIsSeenLookingUpAndDown() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        for p in [Self.toTheLake[1], Self.toTheLake[4], Self.toTheLake[7], Self.north[9]] {
            XCTAssertTrue(g.canStand(p.at), "\(p.at): he cannot stand here, and the test shows nothing")
            for pitch in [-0.25, 0.05, 0.85] {
                var n = Count()
                g.put(at: p.at, heading: 0)
                for k in 0..<4 { n.came += 1; if !stand(g, Double(k) * 90, pitch: pitch, &n, String(format: "(%.1f, %.1f) a %.2f", p.at.x, p.at.z, pitch)) { n.lost += 1 } }
                print("LUGAR altura", String(format: "(%.1f, %.1f) %.2f", p.at.x, p.at.z, pitch), n.words)
                check(n, "\(p.at) \(pitch)")
            }
        }
    }

    func testTheCameraShowsHimWhereThePlayersLostHim() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        for p in Self.players {
            let n = stand(g, at: p)
            print("LUGAR jogadores", String(format: "(%.2f, %.2f) pode estar %@", p.x, p.z, g.canStand(p) ? "sim" : "não"), n.words)
            XCTAssertEqual(n.lost, 0, "\(p): \(n.faults)")
            XCTAssertEqual(n.shut, 0, "\(p): a picture from inside a wall or the ground")
        }
    }

    /// He passes under and beside olive trees, on the way to the lake, in the village and in the open country, and stops there.
    func testNoLeavesCoverThePicture() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        // The one between the street and the lake that everybody passes, and one of every hundred and forty that the app has planted.
        var trees = [Vec2(-15.69, 193.67)]
        let planted = g.world.dressing.lists.filter { $0.key.name == "olive-buds-detail" }.flatMap(\.value).map { Vec2(Double($0.x), Double($0.z)) }.sorted { ($0.x, $0.z) < ($1.x, $1.z) }
        trees += stride(from: 0, to: planted.count, by: 140).map { planted[$0] }
        let field = try XCTUnwrap(g.region?.grove.field), wild = (-12..<12).flatMap { field.cell($0, -8).roots.filter { $0.kind == .olive }.prefix(1).map(\.at) }
        trees += wild.prefix(4)
        XCTAssertGreaterThan(trees.count, 8)
        XCTAssertFalse(wild.isEmpty, "no olive tree in the open country: the test shows only half")
        var frames = 0, covered = 0, near = 0, cuts = 0, inwards = 0.0, spent = 0.0, slowest = 0.0
        for tree in trees {
            for k in 0..<4 {
                let way = Double(k) * .pi / 2 + 0.3, side = k % 2 == 0 ? 1.1 : 2.0
                let from = Vec2(tree.x - sin(way) * 7 - cos(way) * side, tree.z + cos(way) * 7 - sin(way) * side)
                guard g.canStand(from) else { continue }
                g.put(at: from, heading: way)
                var last: Point3?
                for f in 0..<(9 * 30) {
                    var i = GameInput()
                    i.moveY = f < 7 * 30 ? 0.97 : 0
                    _ = g.update(dt, i, now: 1)
                    let began = Date(), pose = g.camera(portrait: true, aspect: 0.46), took = Date().timeIntervalSince(began), at = self.from(g, pose)
                    (spent, slowest) = (spent + took, max(slowest, took))
                    let leaves = g.world.physics.foliage(at: g.hero.pos) + field.crowns(near: g.hero.pos, within: VillagePhysics.armReach)
                    frames += 1
                    if !leaves.isEmpty { near += 1 }
                    if leaves.contains(where: { $0.holds(pose.eye) }) { covered += 1 }
                    // As in `stand`: round him or outwards it is a cut. Inwards the arm comes quickly before a wall or a trunk.
                    if let last { if at.size > last.size - 0.3 { cuts += (at - last).size > 0.9 ? 1 : 0 } else { inwards = max(inwards, (at - last).size) } }
                    last = at
                }
            }
        }
        print("LUGAR folhas", trees.count, "árvores,", frames, "quadros,", near, "com folhas perto, lente nas folhas em", covered, "saltos", cuts,
              String(format: "para dentro no máximo %.2f m num quadro,", inwards),
              String(format: "câmera %.3f ms por quadro, o pior %.1f ms", 1000 * spent / Double(max(1, frames)), 1000 * slowest))
        XCTAssertGreaterThan(near, 5000, "he hardly comes near a tree: the test shows nothing")
        // Before the arm knew of them it was six pictures in a hundred, now it is less than one. The eye still glides past the first leaves instead of leaping before them.
        XCTAssertLessThan(Double(covered), 0.008 * Double(frames))
        XCTAssertEqual(cuts, 0, "the picture leaps")
        XCTAssertLessThan(inwards, 1.5, "the leaves cut the arm off at once")
    }

    /// VARRE=<town or 0 for the village>,<metres from its middle>,<step>: stands on every point of the ground there, first without the streets
    /// around him, and walks to each one where he was not seen.
    func testNowhereInATownIsHeLost() throws {
        let words = (ProcessInfo.processInfo.environment["VARRE"] ?? "").split(separator: ",").compactMap { Double($0) }
        guard words.count >= 3 else { throw XCTSkip("a long hunt: VARRE=<town>,<metres>,<step>") }
        var g = try GameVillageTests.game(region: true, wide: true)
        let towns = g.world.galilee?.towns ?? []
        for (i, t) in towns.enumerated() { print("LUGAR cidade", i + 1, t.site.name, t.center) }
        let middle = words[0] == 0 ? Vec2(0, 110) : towns[Int(words[0]) - 1].center, half = words[1], name = words[0] == 0 ? "vila" : towns[Int(words[0]) - 1].site.name
        var stood = 0, tried = 0, suspects: [Vec2] = [], lost: [(Vec2, Count)] = []
        // What stands in a street is there only when he is near: the game has to go on under him.
        var fresh = Vec2(1e9, 1e9), jumps = 0
        for x in stride(from: middle.x - half, through: middle.x + half, by: words[2]) {
            for z in stride(from: middle.z - (words[0] == 0 ? 210 : half), through: middle.z + (words[0] == 0 ? 210 : half), by: words[2]) {
                let p = Vec2(x, z)
                guard g.canStand(p), g.world.terrain.heightAt(p) > 0.1 else { continue }
                stood += 1
                if distance(p, fresh) > 8 {
                    // Thousands of jumps with hardly a step between them are more than the physics of the loose things has places for.
                    jumps += 1
                    if jumps % 400 == 0 { g = try GameVillageTests.game(region: true, wide: true); fresh = Vec2(1e9, 1e9) }
                    g.put(at: p, heading: 0)
                    for _ in 0..<(distance(p, fresh) > 30 ? 60 : 2) { g.update(dt, GameInput(), now: 1) }
                    fresh = p
                }
                var isBad = false
                for k in 0..<4 where !isBad {
                    g.put(at: p, heading: Double(k) * .pi / 2)
                    (g.lookIdle, g.boomedAt) = (9, -9)
                    _ = g.camera(portrait: true, aspect: 0.46)
                    // The detour of the first picture may be a leap: from here on it goes as in the game.
                    if g.boom.x > 2, g.detour.aside.x == 0, g.detour.dip.x == 0 { continue }
                    tried += 1
                    g.detour.reset()
                    for _ in 0..<90 { g.boomedAt = g.time - dt; _ = g.camera(portrait: true, aspect: 0.46) }
                    isBad = g.heroSeen < 0.5
                }
                if isBad { suspects.append(p) }
            }
        }
        print("LUGAR VARRE", name, stood, "pontos,", tried, "olhares sem lugar atrás,", suspects.count, "suspeitos")
        for (i, p) in suspects.enumerated() {
            if i % 25 == 0 { g = try GameVillageTests.game(region: true, wide: true) }
            let n = visit(g, p)
            if n.lost > 0 { lost.append((p, n)) }
        }
        print("LUGAR VARRE", name, lost.count, "lugares em que ele some chegando a pé")
        for (p, n) in lost { print(String(format: "LUGAR SOME %@ (%.1f, %.1f)", name, p.x, p.z), n.words); for f in n.faults.prefix(3) { print("LUGAR  ", f) } }
    }
}

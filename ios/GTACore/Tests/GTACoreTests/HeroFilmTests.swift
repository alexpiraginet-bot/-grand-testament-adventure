import XCTest
@testable import GTACore

/// The hero led by the stick, with the mass that he has in the game: starts, stops, turns and runs as a player sees them.
final class HeroFilmTests: XCTestCase {
    /// One picture of a film.
    struct Moment {
        var time = 0.0, speed = 0.0, heading = 0.0, place = Vec2(0, 0), at: [Triple] = [], stands = [false, false], low = [Triple(), Triple()]
    }
    static let watched = ["Hips", "Spine2", "Neck", "Head", "HeadTop_End"] + ["Left", "Right"].flatMap { s in ["Arm", "ForeArm", "Hand", "HandMiddle1", "UpLeg", "Leg", "Foot", "ToeBase"].map { s + $0 } }
    static let stillFor = 1.0

    /// `stick` gives the push to the right and ahead and the run button at a time. Before 0 he stands.
    static func film(_ man: (String, Manner, Bearing), seconds: Double, skin: ((Double, [Float3]) -> Void)? = nil, _ stick: (Double) -> (Double, Double, Bool)) throws -> [Moment] {
        let body = try HeroWalkTests.body(man.0, man.1, man.2), walker = Walker(), motion = Traversal()
        let model = skin == nil ? nil : try SkinnedModel(glb: Repo.data("ios/PrivateAssets/\(man.0).glb"), walk: "walk")
        let space = TravelSpace { _, _, _, _ in 0 }
        motion.reset(walker.pos, floor: 0)
        let rig = body.rig, joints = watched.map { rig[$0]! }, dt = 1.0 / 60
        var out: [Moment] = [], s = HeroPoseState(), t = -stillFor
        while t < seconds {
            t += dt
            let (x, y, run) = t < 0 ? (0, 0, false) : stick(t)
            var d = Drive(x: x, z: -y, run: run)
            d.hasWeight = true
            motion.update(dt, walker, d, space)
            (s.position, s.heading) = (Point3(walker.pos, y: 0), walker.heading)
            s.motion = motion.pose
            s.motion.speed = hypot(motion.vx, motion.vz)
            body.update(dt, s)
            rig.root.refresh()
            if let skin, let model {
                let bones = model.jointMatrices(of: rig, seenFrom: Placement(position: Triple(s.position), turn: Rotation3(yaw: -s.heading)))
                skin(t, model.vertices.map { SkinnedModel.skin($0, bones) })
            }
            var m = Moment(time: t, speed: s.motion.speed, heading: walker.heading, place: walker.pos, at: joints.map(\.world.position))
            for (i, leg) in body.feet!.legs.enumerated() {
                m.stands[i] = leg.isStance
                m.low[i] = leg.fine.map(\.place).min { $0.y < $1.y }!
            }
            out.append(m)
        }
        return out
    }

    /// The films that somebody who looks for faults would take. FILME names a folder for their numbers.
    func testFilms() throws {
        guard let folder = ProcessInfo.processInfo.environment["FILME"] else { throw XCTSkip("Só com FILME") }
        let he = HeroWalkTests.men[0]
        var films: [(String, (String, Manner, Bearing), Double, (Double) -> (Double, Double, Bool))] = [
            ("anda", he, 9, { _ in (0, 0.8, false) }), ("cheio", he, 9, { _ in (0, 1, false) }), ("lento", he, 9, { _ in (0, 0.388, false) }),
            ("corre", he, 6, { _ in (0, 1, true) }), ("freia", he, 6, { ($0 < 3 ? (0, 1, true) : (0, 0, false)) }),
            ("para", he, 6, { ($0 < 3 ? (0, 0.8, false) : (0, 0, false)) }), ("meia", he, 4, { _ in (0, -0.8, false) }),
            ("volta", he, 6, { ($0 < 3 ? (0, 0.8, false) : (0, -0.8, false)) }), ("acelera", he, 6, { ($0 < 3 ? (0, 0.8, false) : (0, 1, true)) }),
        ]
        for man in HeroWalkTests.men.dropFirst() { films.append((man.0, man, 9, { _ in (0, 0.8, false) })) }
        for (name, man, seconds, stick) in films {
            // One vertex after the other, three numbers of four bytes, every third picture of the films in which cloth meets cloth.
            var cloth = Data(), count = 0
            let shown: [String: ClosedRange<Double>] = ["anda": 4...6.2, "cheio": 4...6, "corre": 4...5.4, "meia": 0...2.4, "volta": 3...5.4, "freia": 3...5]
            let f = try Self.film(man, seconds: seconds, skin: shown[name].map { range in { t, v in
                guard range.contains(t) else { return }
                count += 1
                if count % 3 == 0 { v.flatMap { [$0.x, $0.y, $0.z] }.withUnsafeBytes { cloth.append(contentsOf: $0) } }
            } }, stick)
            if !cloth.isEmpty { try cloth.write(to: URL(fileURLWithPath: "\(folder)/\(name).pele")) }
            var text = "t,v,h,px,pz," + Self.watched.flatMap { n in ["x", "y", "z"].map { n + "." + $0 } }.joined(separator: ",") + ",sl,sr,llx,lly,llz,lrx,lry,lrz\n"
            for m in f {
                var row = [m.time, m.speed, m.heading, m.place.x, m.place.z]
                for p in m.at { row += [p.x, p.y, p.z] }
                row += [m.stands[0] ? 1 : 0, m.stands[1] ? 1 : 0]
                for p in m.low { row += [p.x, p.y, p.z] }
                text += row.map { String(format: "%.5f", $0) }.joined(separator: ",") + "\n"
            }
            try text.write(toFile: "\(folder)/\(name).csv", atomically: true, encoding: .utf8)
        }
    }
}

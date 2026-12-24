// Not a test of the game: writes how a robe moves for the viewer of the workshop, only when asked.
//   PANO=/tmp/pano HEROI=ios/PrivateAssets/jesus-medio.glb .../GTACoreTests-test-runner --testing-library xctest GTACoreTests.ClothFilm
import XCTest
@testable import GTACore

final class ClothFilm: XCTestCase {
    /// `PANO` is a folder with `trama.json` (numbers of the weave to try, may be missing); each film leaves there its joint matrices, and the mesh its weights.
    func testWriteTheRobeForTheEye() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["PANO"] else { throw XCTSkip("only with PANO") }
        if let own = FileManager.default.contents(atPath: folder + "/trama.json") {
            var base = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ClothSheet.Weave.linen)) as! [String: Any]
            for (k, v) in try JSONSerialization.jsonObject(with: own) as! [String: Any] { base[k] = v }
            ClothSheet.Weave.linen = try JSONDecoder().decode(ClothSheet.Weave.self, from: JSONSerialization.data(withJSONObject: base))
        }
        let model = try SkinnedModel(glb: Repo.data(env["HEROI"] ?? "ios/PrivateAssets/jesus-medio.glb"), walk: "walk")
        var skin: [Float] = []
        for v in model.vertices { skin += [Float(v.joints.x), Float(v.joints.y), Float(v.joints.z), Float(v.joints.w), v.weights.x, v.weights.y, v.weights.z, v.weights.w] }
        try skin.withUnsafeBytes { try Data($0).write(to: URL(fileURLWithPath: folder + "/pesos.f32")) }
        let films: [String: (Double, (Double) -> (Double, Double, Bool))] = [
            "anda": (6, { _ in (0, 0.8, false) }), "corre": (5, { _ in (0, 1, true) }), "para": (5, { t in (0, t < 2.5 ? 1 : 0, true) }),
            "vira": (6, { t in t < 2 ? (0, 0.8, false) : t < 4 ? (1, 0, false) : (0, -0.8, false) }), "parado": (3, { _ in (0, 0, false) })]
        for name in (env["FILMES"] ?? "anda").split(separator: ",").map(String.init) {
            guard let film = films[name] else { continue }
            let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), ground: { _, _ in 0 }))
            let walker = Walker(), motion = Traversal(), space = TravelSpace { _, _, _, _ in 0 }, dt = 1.0 / 60
            motion.reset(walker.pos, floor: 0)
            var out: [Float] = [], s = HeroPoseState(), t = -1.0, spent = 0.0, frames = 0
            while t < film.0 {
                t += dt
                let (x, y, run) = t < 0 ? (0, 0, false) : film.1(t)
                var d = Drive(x: x, z: -y, run: run)
                d.hasWeight = true
                motion.update(dt, walker, d, space)
                (s.position, s.heading) = (Point3(walker.pos, y: 0), walker.heading)
                s.motion = motion.pose
                s.motion.speed = hypot(motion.vx, motion.vz)
                let from = DispatchTime.now().uptimeNanoseconds
                body.update(dt, s)
                spent += Double(DispatchTime.now().uptimeNanoseconds - from); frames += 1
                body.rig.root.refresh()
                guard t >= 0 else { continue }
                for m in model.jointMatrices(of: body.rig, seenFrom: Placement(position: Triple(s.position), turn: Rotation3(yaw: -s.heading))) {
                    for c in [m.c0, m.c1, m.c2, m.c3] { out += [c.x, c.y, c.z, c.w] }
                }
            }
            try out.withUnsafeBytes { try Data($0).write(to: URL(fileURLWithPath: folder + "/\(name).f32")) }
            print("\(name): corpo inteiro \((spent / Double(frames) / 1e4).rounded() / 100) ms por quadro")
        }
    }

    /// Every movement that the scripts of the body have, with him in it: `corpo.f32` gets eight moments of each script, and `corpo.txt` their names.
    func testWriteAllHisMovements() throws {
        guard let folder = ProcessInfo.processInfo.environment["PANO"], ProcessInfo.processInfo.environment["FILMES"] == "corpo" else { throw XCTSkip("only with PANO and FILMES=corpo") }
        let model = try SkinnedModel(glb: Repo.data(ProcessInfo.processInfo.environment["HEROI"] ?? "ios/PrivateAssets/jesus.glb"), walk: "walk")
        var out: [Float] = [], names = ""
        for script in try ["body", "body-deeds", "body-company"].flatMap({ try BodyFile.load($0).scripts }) {
            let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), ground: BodyFile.Figure.grounds[script.ground]!)), moments = Set((1...8).map { script.frames * $0 / 8 })
            for f in 0...script.frames {
                let s = script.state(f)
                body.update(script.value("dt", f)!, s)
                guard moments.contains(f) else { continue }
                body.rig.root.refresh()
                for m in model.jointMatrices(of: body.rig, seenFrom: Placement(position: Triple(s.position), turn: Rotation3(yaw: -s.heading))) { for c in [m.c0, m.c1, m.c2, m.c3] { out += [c.x, c.y, c.z, c.w] } }
            }
            names += script.name + "\n"
        }
        try out.withUnsafeBytes { try Data($0).write(to: URL(fileURLWithPath: folder + "/corpo.f32")) }
        try names.write(toFile: folder + "/corpo.txt", atomically: true, encoding: .utf8)
    }
}

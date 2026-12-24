// A quick drawing of posed people, to look at a pose in seconds and not in the minutes that the preview takes.
//   FOLHA=/tmp/folha.png .../GTACoreTests-test-runner --testing-library xctest GTACoreTests.PoseSheet
// Without FOLHA in the environment it draws nothing.
import Foundation
import XCTest
@testable import GTACore

/// Triangles in grey light, seen from far away. The ground is a line.
struct Sketch {
    let width, height: Int
    private(set) var pixels: [UInt8]
    private var depth: [Float]
    init(_ width: Int, _ height: Int) {
        (self.width, self.height) = (width, height)
        pixels = [UInt8](repeating: 236, count: width * height * 3)
        depth = [Float](repeating: -.infinity, count: width * height)
    }

    /// Where a cell begins, how many pixels a metre has, the point of the world in the middle of its ground, and from where it is seen (heading, 0 = north).
    struct View { var x = 0, y = 0, width = 240, height = 300, scale: Float = 120, at = Point3(x: 0, y: 0, z: 0), from = 0.0, down = 0.18 }

    private func eye(_ v: View, _ p: Float3) -> Float3 {
        let c = Float(cos(v.from)), s = Float(sin(v.from)), d = Float3(p.x - Float(v.at.x), p.y - Float(v.at.y), p.z - Float(v.at.z))
        // Seen from `from`: the right of the picture is the left of who looks from there to the middle.
        let right = -d.x * c - d.z * s, near = d.x * s - d.z * c, k = Float(v.down)
        return Float3(right, d.y - near * k, near + d.y * k)
    }

    mutating func ground(_ v: View) {
        for i in -6...6 {
            line(v, Float3(Float(v.at.x) + Float(i) * 0.25, Float(v.at.y), Float(v.at.z) - 1.5), Float3(Float(v.at.x) + Float(i) * 0.25, Float(v.at.y), Float(v.at.z) + 1.5))
            line(v, Float3(Float(v.at.x) - 1.5, Float(v.at.y), Float(v.at.z) + Float(i) * 0.25), Float3(Float(v.at.x) + 1.5, Float(v.at.y), Float(v.at.z) + Float(i) * 0.25))
        }
    }
    mutating func line(_ v: View, _ a: Float3, _ b: Float3, _ color: SIMD3<Float> = SIMD3(200, 192, 178)) {
        let p = eye(v, a), q = eye(v, b)
        for i in 0...200 {
            let t = Float(i) / 200, e = p + (q - p) * t
            put(v, Int(e.x * v.scale + Float(v.width) / 2), Int(Float(v.height) * 0.86 - e.y * v.scale), e.z - 0.02, color)
        }
    }
    private mutating func put(_ v: View, _ x: Int, _ y: Int, _ z: Float, _ c: SIMD3<Float>) {
        guard x >= 0, y >= 0, x < v.width, y < v.height else { return }
        let i = (v.y + y) * width + v.x + x
        guard i >= 0, i < depth.count, z > depth[i] else { return }
        depth[i] = z
        for k in 0..<3 { pixels[i * 3 + k] = UInt8(max(0, min(255, c[k]))) }
    }

    mutating func draw(_ v: View, _ surface: PersonSurface, root: Mat4, joints: [Mat4], color: (SkinnedVertex, Float) -> SIMD3<Float>) {
        let points = surface.vertices.enumerated().map { i, s -> (Float3, SIMD3<Float>) in
            var p = Float3(0, 0, 0), n = Float3(0, 0, 0)
            let w = [s.weights.x, s.weights.y, s.weights.z, s.weights.w]
            for k in 0..<4 where w[k] > 0 {
                let j = Int(s.joints[k]), m = joints[j < PersonSurface.hem || joints.count > 40 ? j : j - PersonSurface.hem + 31]
                p += m.point(Float3(s.px, s.py, s.pz)) * w[k]
                n += (m.point(Float3(s.px + s.nx, s.py + s.ny, s.pz + s.nz)) - m.point(Float3(s.px, s.py, s.pz))) * w[k]
            }
            let q = root.point(p), out = eye(View(from: v.from, down: v.down), root.point(p + n) - q), e = eye(v, q)
            let size = max(0.001, (out.x * out.x + out.y * out.y + out.z * out.z).squareRoot())
            let light = max(0.12, 0.34 + 0.44 * out.z / size + 0.3 * out.y / size)
            return (e, color(s, surface.dye.isEmpty ? 0 : surface.dye[i]) * min(1.15, light))
        }
        for t in stride(from: 0, to: surface.indices.count, by: 3) {
            let (a, ca) = points[Int(surface.indices[t])], (b, cb) = points[Int(surface.indices[t + 1])], (c, cc) = points[Int(surface.indices[t + 2])]
            func px(_ e: Float3) -> (Float, Float) { (e.x * v.scale + Float(v.width) / 2, Float(v.height) * 0.86 - e.y * v.scale) }
            let (ax, ay) = px(a), (bx, by) = px(b), (cx, cy) = px(c), area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
            if abs(area) < 0.0001 { continue }
            let x0 = max(0, Int(min(ax, bx, cx))), x1 = min(v.width - 1, Int(max(ax, bx, cx)) + 1), y0 = max(0, Int(min(ay, by, cy))), y1 = min(v.height - 1, Int(max(ay, by, cy)) + 1)
            if x0 > x1 || y0 > y1 { continue }
            for y in y0...y1 {
                for x in x0...x1 {
                    let fx = Float(x) + 0.5, fy = Float(y) + 0.5
                    let u = ((bx - fx) * (cy - fy) - (by - fy) * (cx - fx)) / area, w = ((cx - fx) * (ay - fy) - (cy - fy) * (ax - fx)) / area, r = 1 - u - w
                    if u < 0 || w < 0 || r < 0 { continue }
                    let shade = ca * u + cb * w + cc * r
                    put(v, x, y, a.z * u + b.z * w + c.z * r, shade)
                }
            }
        }
    }

    /// The hero, whose joints already look north at the origin.
    mutating func draw(_ v: View, _ model: SkinnedModel, _ joints: [Mat4]) {
        draw(v, PersonSurface(part: .body, vertices: model.vertices, indices: model.indices, dye: [], cover: []), root: .identity, joints: joints) { _, _ in SIMD3(212, 200, 186) }
    }

    func png() -> Data {
        var table = [UInt32](repeating: 0, count: 256)
        for n in 0..<256 { var c = UInt32(n); for _ in 0..<8 { c = c & 1 == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }; table[n] = c }
        func big(_ v: UInt32) -> [UInt8] { [UInt8(v >> 24), UInt8(v >> 16 & 255), UInt8(v >> 8 & 255), UInt8(v & 255)] }
        func chunk(_ name: String, _ body: [UInt8]) -> [UInt8] {
            let all = Array(name.utf8) + body
            var c: UInt32 = 0xFFFFFFFF
            for b in all { c = table[Int((c ^ UInt32(b)) & 255)] ^ (c >> 8) }
            return big(UInt32(body.count)) + all + big(c ^ 0xFFFFFFFF)
        }
        var raw: [UInt8] = []
        raw.reserveCapacity(height * (width * 3 + 1))
        for y in 0..<height { raw.append(0); raw += pixels[y * width * 3..<(y + 1) * width * 3] }
        var a: UInt32 = 1, b: UInt32 = 0
        for v in raw { a = (a + UInt32(v)) % 65521; b = (b + a) % 65521 }
        var z: [UInt8] = [0x78, 0x01], at = 0
        while at < raw.count {
            let n = min(65535, raw.count - at)
            z += [at + n == raw.count ? 1 : 0, UInt8(n & 255), UInt8(n >> 8), UInt8(~n & 255), UInt8((~n >> 8) & 255)]
            z += raw[at..<at + n]
            at += n
        }
        z += big(b << 16 | a)
        return Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + chunk("IHDR", big(UInt32(width)) + big(UInt32(height)) + [8, 2, 0, 0, 0]) + chunk("IDAT", z) + chunk("IEND", []))
    }
}

final class PoseSheet: XCTestCase {
    static let postures: [(String, Posture)] = [("standing", .standing), ("stooped", .stooped), ("bent", .bent), ("crouching", .crouching), ("oneKnee", .oneKnee), ("kneeling", .kneeling), ("onHeels", .onHeels),
        ("bowed", .bowed), ("sitting", .sitting), ("seated", .seated(0.42)), ("propped", .propped), ("lying", .lying)]
    static let bearings: [(String, Bearings)] = [("rest", .rest), ("sickArm", .sickArm), ("coverFace", .coverFace), ("coverEar", .coverEar), ("pain", .pain), ("plead", .plead), ("thanks", .thanks),
        ("praise", .praise), ("wrapped", .wrapped), ("staff", .staff), ("pole", .pole(isLeft: false)), ("point", .point), ("offer", .offer), ("embrace", .embrace), ("folded", .folded), ("staffBeside", .staffBeside),
        ("coverMouth", .coverMouth), ("grope", .grope), ("crutch", .crutch), ("clutchHead", .clutchHead), ("showHand", .showHand), ("armful", .armful)]

    static func poses(_ which: String, height: Double) -> [(String, StageBody)] {
        if which == "bracos" {
            return bearings.map { name, b in
                var p = Posture.standing.pose(height: height)
                b.dress(&p)
                return (name, StageBody(pose: p))
            }
        }
        if which == "maos" {
            let list: [(Posture, Bearings)] = [(.seated(0.42), .hiddenHand), (.standing, .hiddenHand), (.standing, .stretch), (.standing, .bothHands), (.oneKnee, .lay), (.seated(0.42), .ashamed)]
            return list.map { q, b in
                var p = q.pose(height: height)
                b.dress(&p)
                return ("\(q) \(b)", StageBody(pose: p))
            }
        }
        if which == "doentes" {
            let list: [(Posture, Bearings)] = [(.bent, .staffBeside), (.bent, .staff), (.stooped, .staffBeside), (.standing, .staffBeside), (.standing, .grope), (.stooped, .crutch), (.stooped, .coverMouth), (.stooped, .clutchHead), (.crouching, .clutchHead), (.standing, .sickArm), (.standing, .showHand), (.standing, .armful), (.standing, .coverEar), (.lying, .rest)]
            return list.map { q, b in
                var p = q.pose(height: height)
                b.dress(&p)
                return ("\(q) \(b)", StageBody(pose: p))
            }
        }
        return postures.map { name, q in (name, StageBody(pose: q.pose(height: height))) }
    }

    /// A stage on flat ground without a village.
    static func bare(_ catalog: PersonCatalog) -> Stage {
        Stage(catalog, StageGround(floor: { _, _ in 0 }, support: { _, _, _ in 0 }, move: { p, dx, dz, _ in Vec2(p.x + dx, p.z + dz) }, mesh: WalkMesh(blocked: { _, _ in false }, height: { _, _ in 0 }), sees: { _, _ in true }))
    }

    /// Moments of a small scene: the seconds, and what is on the stage then.
    static func moments(_ which: String, _ stage: Stage, _ who: String) -> [Double] {
        let look = StageLook(who)
        switch which {
        case "levantar":
            let p = stage.enter("a", look, at: Vec2(0, 0), .lying)!
            p.take(.standing, .thanks)
            return [0, 0.5, 0.95, 1.3, 1.7, 2.1, 2.5, 2.9, 3.4, 4.2]
        case "ajoelhar":
            let p = stage.enter("a", look, at: Vec2(0, 0))!
            p.take(.onHeels, .plead)
            return [0, 0.3, 0.6, 0.9, 1.2, 1.5, 2.2]
        case "andar":
            let p = stage.enter("a", look, at: Vec2(0, 1.2), .stooped, .sickArm)!
            p.go(to: Vec2(0, -1.2), pace: 0.6)
            return [0.5, 0.9, 1.3, 1.7, 2.1, 2.5, 3]
        case "maca":
            let men = (0..<4).map { stage.enter("b\($0)", .man($0), at: Vec2(0, 0))! }
            let l = stage.litter(men, with: stage.enter("a", look, at: Vec2(0, 0), .lying), at: Vec2(0, 0.6), heading: 0, isUp: true)
            l.go(to: Vec2(0, -0.4))
            return [0, 0.8, 1.6, 2.4]
        case "abraco":
            let a = stage.enter("a", look, at: Vec2(0, 0.24), heading: 0)!, b = stage.enter("b", .woman(2), at: Vec2(0, -0.24), heading: .pi)!
            stage.embrace(a, b)
            return [0, 0.6, 1.2, 2]
        default: return []
        }
    }

    func testSheet() throws {
        let env = ProcessInfo.processInfo.environment
        guard let out = env["FOLHA"] else { return }
        let catalog = try PersonCatalog(json: Repo.data("src/data/portraits.json"))
        let who = (env["QUEM"] ?? "pescador,padeira").split(separator: ",").map(String.init), which = env["POSES"] ?? "corpo"
        let views = (env["VISTAS"] ?? "35,90").split(separator: ",").compactMap { Double($0) }
        var meshes: [String: PersonLevel] = [:]
        func mesh(_ id: String) throws -> PersonLevel {
            if let m = meshes[id] { return m }
            let spec = try XCTUnwrap(catalog.people[id]), m = try PersonMesh(file: Repo.data("public/" + spec.street.url), spec: spec, detail: .street).levels[1]
            meshes[id] = PersonLevel(body: m.body.hemmed(spec.rig), face: m.face)
            return meshes[id]!
        }
        func draw(_ sheet: inout Sketch, _ v: Sketch.View, _ figure: String, _ root: Mat4, _ joints: [Mat4]) throws {
            let m = try mesh(figure)
            sheet.draw(v, m.body, root: root, joints: joints) { _, dye in dye > 0.3 ? SIMD3(196, 176, 150) : SIMD3(176, 128, 100) }
            sheet.draw(v, m.face, root: root, joints: joints) { _, _ in SIMD3(206, 152, 122) }
        }
        let tall = 270
        if which == "jesus" {
            guard let bytes = try? Data(contentsOf: Repo.root.appendingPathComponent("ios/PrivateAssets/jesus-medio.glb")) else { return print("RASTRO no private model") }
            let model = try SkinnedModel(glb: bytes)
            func ahead(_ y: Double, _ d: Double) -> Point3 { Point3(x: 0, y: y, z: -d) }
            let list: [CareHold] = [
                CareHold(.lay, weight: 1, point: ahead(1.62, 0.5), normal: Point3(x: 0, y: 0.3, z: 1)), CareHold(.lay, weight: 1, point: ahead(1.27, 0.46)),
                CareHold(.lay, weight: 1, knee: 1, point: ahead(0.5, 0.68)), CareHold(.lay, weight: 1, knee: 1, point: ahead(0.95, 0.55)),
                CareHold(.lay, weight: 0.5, knee: 0.5, point: ahead(0.5, 0.68)), CareHold(.lift, weight: 1, knee: 1, point: ahead(0.52, 0.6), normal: Point3(x: 0, y: -1, z: 0)),
                CareHold(.lift, weight: 1, point: ahead(1.02, 0.45), normal: Point3(x: 0, y: -1, z: 0)), CareHold(.command, weight: 1, gaze: ahead(1.5, 3)),
                CareHold(.bless, weight: 1, gaze: ahead(1.5, 3)), CareHold(.breakBread, weight: 1), CareHold(.pray, weight: 1)]
            let cell = 230
            var sheet = Sketch(list.count * cell, views.count * tall)
            for (column, care) in list.enumerated() {
                let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true) { _, _ in 0 })
                var s = HeroPoseState()
                for _ in 0..<40 { _ = body.pose(1.0 / 60, s) }
                s.care = care
                for i in 1...60 {
                    s.care!.weight = care.weight * min(1, Double(i) / 30)
                    s.care!.knee = care.knee * min(1, Double(i) / 30)
                    s.care!.progress = Double(i) / 60
                    _ = body.pose(1.0 / 60, s)
                }
                let joints = body.pose(1.0 / 60, s)
                for (k, from) in views.enumerated() {
                    let v = Sketch.View(x: column * cell, y: k * tall, width: cell, height: tall, scale: 118, from: from * .pi / 180)
                    sheet.ground(v)
                    sheet.draw(v, model, joints)
                }
            }
            try sheet.png().write(to: URL(fileURLWithPath: out))
            return
        }
        if !["corpo", "bracos", "doentes", "maos"].contains(which) {
            let cell = which == "maca" ? 420 : 230
            var sheet: Sketch?
            for (row, id) in who.enumerated() {
                let stage = Self.bare(catalog), times = Self.moments(which, stage, id)
                if sheet == nil { sheet = Sketch(times.count * cell, who.count * views.count * tall) }
                var now = 0.0
                for (column, t) in times.enumerated() {
                    repeat {
                        let dt = min(1.0 / 60, max(0, t - now))
                        stage.update(dt, hero: Point3(x: 0, y: 0, z: -3), others: [], eye: Point3(x: 4, y: 1.6, z: -4))
                        now += max(dt, 1e-9)
                    } while now < t - 1e-6
                    for (k, from) in views.enumerated() {
                        let v = Sketch.View(x: column * cell, y: (row * views.count + k) * tall, width: cell, height: tall, scale: 118, from: from * .pi / 180)
                        sheet!.ground(v)
                        for p in stage.picture.people { try draw(&sheet!, v, p.figure, p.root, stage.picture.joints[p.id]!) }
                        for c in stage.picture.cords {
                            for w in stride(from: -1.0, through: 1, by: 0.5) {
                                let d = Float(w) * c.radius
                                sheet!.line(v, Float3(c.ax + d, c.ay, c.az), Float3(c.bx + d, c.by, c.bz), SIMD3(150, 118, 70))
                            }
                        }
                    }
                }
            }
            try sheet!.png().write(to: URL(fileURLWithPath: out))
            return
        }
        let count = Self.poses(which, height: 1.7).count, cell = 230
        var sheet = Sketch(count * cell, who.count * views.count * tall)
        for (row, id) in who.enumerated() {
            let spec = try XCTUnwrap(catalog.people[id])
            for (column, pose) in Self.poses(which, height: spec.rig.height).enumerated() {
                let actor = PersonActor(PersonFigure(spec))
                actor.act(FigureState(at: Point3(x: 0, y: 0, z: 0), height: spec.rig.height, build: 1, heading: 0, time: 1), pose.1, dt: 1, distance: 6, portrait: false)
                for (k, from) in views.enumerated() {
                    let v = Sketch.View(x: column * cell, y: (row * views.count + k) * tall, width: cell, height: tall, scale: 118, from: from * .pi / 180)
                    sheet.ground(v)
                    try draw(&sheet, v, id, actor.root, actor.staged)
                }
            }
        }
        try sheet.png().write(to: URL(fileURLWithPath: out))
        print("RASTRO", Self.poses(which, height: 1.7).map(\.0))
    }
}

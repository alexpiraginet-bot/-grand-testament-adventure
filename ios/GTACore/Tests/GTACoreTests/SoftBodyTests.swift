import Foundation
import XCTest
@testable import GTACore

/// SHA-256 without CryptoKit, so that the file is checked where there is no Apple SDK too.
private func sha256(_ data: Data) -> String {
    func root(_ n: Double, _ k: Double) -> UInt32 { let r = pow(n, 1 / k); return UInt32(truncatingIfNeeded: UInt64((r - r.rounded(.down)) * 4294967296)) }
    var primes: [Int] = [], n = 2
    while primes.count < 64 { if primes.allSatisfy({ n % $0 != 0 }) { primes.append(n) }; n += 1 }
    let k = primes.map { root(Double($0), 3) }
    var h = primes.prefix(8).map { root(Double($0), 2) }, bytes = [UInt8](data) + [0x80]
    while bytes.count % 64 != 56 { bytes.append(0) }
    for i in (0..<8).reversed() { bytes.append(UInt8(truncatingIfNeeded: (data.count * 8) >> (i * 8))) }
    func turn(_ x: UInt32, _ n: UInt32) -> UInt32 { x >> n | x << (32 - n) }
    var w = [UInt32](repeating: 0, count: 64)
    for block in stride(from: 0, to: bytes.count, by: 64) {
        for i in 0..<16 { let j = block + i * 4; w[i] = UInt32(bytes[j]) << 24 | UInt32(bytes[j + 1]) << 16 | UInt32(bytes[j + 2]) << 8 | UInt32(bytes[j + 3]) }
        for i in 16..<64 {
            let a = w[i - 15], b = w[i - 2], s = turn(a, 7) ^ turn(a, 18) ^ (a >> 3), t = turn(b, 17) ^ turn(b, 19) ^ (b >> 10)
            w[i] = w[i - 16] &+ s &+ w[i - 7] &+ t
        }
        var v = h
        for i in 0..<64 {
            let s = turn(v[4], 6) ^ turn(v[4], 11) ^ turn(v[4], 25), c = (v[4] & v[5]) ^ (~v[4] & v[6]), one = v[7] &+ s &+ c &+ k[i] &+ w[i]
            let t = turn(v[0], 2) ^ turn(v[0], 13) ^ turn(v[0], 22), m = (v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2])
            v = [one &+ t &+ m, v[0], v[1], v[2], v[3] &+ one, v[4], v[5], v[6]]
        }
        for i in 0..<8 { h[i] = h[i] &+ v[i] }
    }
    return h.map { String(format: "%08x", $0) }.joined()
}

final class SoftBodyTests: XCTestCase {
    static let json = try! Repo.data("ios/Dados/oficina/moveis.json"), body = try! Repo.data("ios/Dados/oficina/moveis.bin")
    static let file = Result { try SoftFile(json: json, body: body, hash: sha256) }

    private func piece(_ name: String) throws -> SoftPiece { try XCTUnwrap(Self.file.get()[name], name) }
    private func size(_ v: Float3) -> Double { Double(dot(v, v).squareRoot()) }
    private func isWhole(_ m: [Mat4]) -> Bool { m.allSatisfy { $0.c0.isWhole && $0.c1.isWhole && $0.c2.isWhole && $0.c3.isWhole } }
    /// Largest and mean way between two poses, in metres.
    private func apart(_ a: [Float3], _ b: [Float3]) -> (most: Double, mean: Double) {
        let d = zip(a, b).map { size($0 - $1) }
        return (d.max() ?? 0, d.reduce(0, +) / Double(max(1, d.count)))
    }
    private func places(_ b: SoftBody, _ m: SoftMesh, every: Int = 1) -> [Float3] { stride(from: 0, to: m.vertices.count, by: every).map { b.place($0, of: m) } }

    func testTheHashOfTheTestsIsRight() {
        XCTAssertEqual(sha256(Data("abc".utf8)), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testTheFileIsWholeAndSmall() throws {
        let file = try Self.file.get()
        XCTAssertLessThan(Self.body.count, 2_500_000)
        XCTAssertEqual(MemoryLayout<SoftVertex>.stride, 32)
        for p in file.pieces {
            XCTAssertLessThanOrEqual(p.joints.count * MemoryLayout<Mat4>.stride, 4096, p.name)
            for m in [p.near, p.far].compactMap({ $0 }) { XCTAssertGreaterThan(m.indices.count, 0); XCTAssertGreaterThan(m.brightness, 0) }
            print("MOVEIS", p.name, p.near.vertices.count, "v", p.near.indices.count / 3, "t", p.joints.count, "joints", p.clips.map { "\($0.name) \($0.frames)" }.joined(separator: ", "))
        }
        XCTAssertEqual(try piece("rede").clips.map(\.name), ["reunida", "lançar", "cair", "puxar", "arrastar", "monte"])
        XCTAssertEqual(try piece("toldo").clips.map(\.name), ["brisa", "vento", "rajada"])
        XCTAssertTrue((32...48).contains(try piece("rede").joints.count))
    }

    func testDamagedFilesAreRefused() throws {
        var changed = Self.body
        changed[changed.startIndex + 1234] ^= 1
        XCTAssertThrowsError(try SoftFile(json: Self.json, body: changed, hash: sha256)) { XCTAssertEqual($0 as? SoftError, .damaged("hash")) }
        XCTAssertThrowsError(try SoftFile(json: Self.json, body: Self.body.dropLast(4), hash: sha256)) { XCTAssertEqual($0 as? SoftError, .damaged("tamanho")) }
        // A list that points outside the file, with the right hash.
        let text = String(decoding: Self.json, as: UTF8.self), at = try XCTUnwrap(text.range(of: "\"offset\": 0,"))
        XCTAssertThrowsError(try SoftFile(json: Data(text.replacingCharacters(in: at, with: "\"offset\": \(Self.body.count),").utf8), body: Self.body, hash: sha256)) { XCTAssertEqual($0 as? SoftError, .damaged("bloco")) }
        XCTAssertThrowsError(try SoftFile(json: Data(text.replacingCharacters(in: at, with: "\"offset\": -4,").utf8), body: Self.body, hash: sha256))
    }

    func testAtRestTheJointsDoNothing() throws {
        for p in try Self.file.get().pieces {
            var b = SoftBody(p)
            b.pose(.rest)
            for i in stride(from: 0, to: p.near.vertices.count, by: 7) { XCTAssertLessThan(size(b.place(i, of: p.near) - p.near.place(i)), 2e-5) }
        }
    }

    func testLoopsCloseAndEveryPoseIsWhole() throws {
        for p in try Self.file.get().pieces {
            var b = SoftBody(p)
            for (c, clip) in p.clips.enumerated() {
                var before: [Float3]?, steps: [Double] = [], seam = 0.0
                for f in 0...clip.frames {
                    b.pose(SoftPlay(c, Double(f) / SoftFile.rate))
                    XCTAssertTrue(isWhole(b.joints), "\(p.name) \(clip.name) \(f)")
                    let now = places(b, p.near, every: 5)
                    for q in now { XCTAssertTrue((q - p.low).min() > -0.06 && (p.high - q).min() > -0.06, "\(p.name) \(clip.name) \(f) outside its box") }
                    if let before { let d = apart(before, now); if f == clip.frames { seam = d.most } else { steps.append(d.most) } }
                    before = now
                }
                let most = steps.max() ?? 0
                print("MOVEIS", p.name, clip.name, "largest step", Int(most * 1000), "mm, seam", Int(seam * 1000), "mm")
                if clip.loops {
                    XCTAssertLessThan(seam, max(0.004, most * 1.25), "\(p.name) \(clip.name)")
                    b.pose(SoftPlay(c, 0.3)); let a = b.joints
                    b.pose(SoftPlay(c, 0.3 + clip.duration)); XCTAssertLessThan(zip(a, b.joints).map { size(Float3($0.c3.x, $0.c3.y, $0.c3.z) - Float3($1.c3.x, $1.c3.y, $1.c3.z)) }.max()!, 1e-4)
                    b.pose(SoftPlay(c, -clip.duration + 0.3)); XCTAssertLessThan(zip(a, b.joints).map { size(Float3($0.c3.x, $0.c3.y, $0.c3.z) - Float3($1.c3.x, $1.c3.y, $1.c3.z)) }.max()!, 1e-4)
                } else {
                    b.pose(SoftPlay(c, clip.duration)); let a = b.joints
                    b.pose(SoftPlay(c, 1e6)); XCTAssertEqual(a, b.joints)
                }
                b.pose(SoftPlay(c, .nan)); XCTAssertTrue(isWhole(b.joints))
            }
        }
    }

    func testTheCornersOfTheAwningStayWhereTheyAreTied() throws {
        let p = try piece("toldo"), corners = [Float3(-1.75, 2.72, -1.375), Float3(1.75, 2.72, -1.375), Float3(-1.75, 2.24, 1.375), Float3(1.75, 2.24, 1.375)]
        var b = SoftBody(p), most = 0.0
        for m in [p.near, try XCTUnwrap(p.far)] {
            let tied = corners.map { c in m.vertices.indices.min { size(m.place($0) - c) < size(m.place($1) - c) }! }
            for (i, c) in zip(tied, corners) { XCTAssertLessThan(size(m.place(i) - c), 0.09) }
            for step in 0..<240 {
                let t = Double(step) / 37
                b.pose(SoftPlay(step % 2, t), SoftPlay(1 + step % 2, t), share: Double(step % 11) / 10)
                for i in tied { most = max(most, size(b.place(i, of: m) - m.place(i))) }
            }
        }
        print("MOVEIS corners move", most * 1000, "mm")
        XCTAssertLessThan(most, 0.001)
    }

    func testAStrongerWindMovesTheAwningMore() throws {
        let p = try piece("toldo"), wind = try XCTUnwrap(SoftWind(p, at: Vec2(3, 4)))
        var b = SoftBody(p), moved: [Double] = []
        for w in [0, 0.25, 0.6, 1.0] {
            var before: [Float3]?, sum = 0.0
            for f in 0..<120 {
                let (a, c, share) = wind.play(w, time: Double(f) / 30)
                b.pose(a, c, share: share)
                let now = places(b, p.near, every: 9)
                if let before { sum += apart(before, now).mean }
                before = now
            }
            moved.append(sum / 119 * 30)
        }
        print("MOVEIS speed of the cloth in still air, breeze, wind and gust", moved.map { String(format: "%.3f m/s", $0) })
        XCTAssertEqual(moved[0], 0, accuracy: 1e-6)
        XCTAssertGreaterThan(moved[1], 0.005); XCTAssertGreaterThan(moved[2], moved[1] * 1.5); XCTAssertGreaterThan(moved[3], moved[2] * 1.2)
        // No jump where one pair of clips takes over from the other.
        for w in SoftWind.steps {
            let (a, c, s) = wind.play(w - 1e-6, time: 2), (d, e, u) = wind.play(w + 1e-6, time: 2)
            b.pose(a, c, share: s); let left = places(b, p.near, every: 9)
            b.pose(d, e, share: u); XCTAssertLessThan(apart(left, places(b, p.near, every: 9)).most, 0.001)
        }
        XCTAssertNotEqual(wind.phase, SoftWind(p, at: Vec2(9, 4))?.phase)
        XCTAssertEqual(wind.phase, SoftWind(p, at: Vec2(3, 4))?.phase)
        for t in stride(from: 0.0, to: 90, by: 0.5) { XCTAssertTrue((0...1).contains(SoftWind.strength(mean: 0.5, at: Vec2(20, -7), time: t))) }
    }

    func testTheNetFollowsTheThrowWithoutJumps() throws {
        let p = try piece("rede"), hands = Point3(x: 100, y: 1.1, z: 50), aim = Vec2(100, 54), d = Vec2(0, 1)
        var b = SoftBody(p), before: [Float3]?, round = CastRound(), worst = (0.0, 0.0), most: [String: Double] = [:]
        func bed(_ x: Double, _ z: Double) -> Double { -0.16 - 0.024 * (z - 50) }
        for f in 0..<Int(CastRound.whole * 60) * 2 {
            let clock = (Double(f) / 60).truncatingRemainder(dividingBy: CastRound.whole)
            round.clock = clock
            if clock >= CastRound.thrown, round.release == nil { round.release = Point3(x: 100, y: 1.4, z: 50.3) }
            if clock < 0.02 { round.release = nil }
            // The hands move with the swing up to where they let go.
            var h = hands
            if clock > CastRound.hold { let k = ease((clock - CastRound.hold) / CastRound.swing) * (1 - ease((clock - CastRound.thrown) / 1.5)); h.y += 0.27 * k; h.z += 0.3 * k }
            let c = try XCTUnwrap(SoftCast(p, round, hands: h, aim: aim, toward: d, surface: 0, bed: bed))
            XCTAssertEqual(c.yaw, 0, accuracy: 1e-9)
            b.pose(c.from, c.to, share: c.share)
            let now = places(b, p.near, every: 6).map { $0 + Float3(Float(c.place.x - 100), Float(c.place.y), Float(c.place.z - 50)) }
            if let before {
                let s = apart(before, now).most, part = clock < CastRound.hold ? "hold" : clock < CastRound.thrown ? "swing" : clock < CastRound.landed ? "flight" : clock < CastRound.pull ? "bed" : clock < CastRound.gathered ? "haul" : "lift"
                most[part] = max(most[part] ?? 0, s)
                if s > worst.0 { worst = (s, clock) }
            }
            before = now
            // Nothing goes through the bed by more than the skeleton is wrong.
            if clock > CastRound.landed { for q in now { XCTAssertGreaterThan(Double(q.y) - bed(100, 50 + Double(q.z)), -0.14, "\(clock)") } }
        }
        print("MOVEIS largest step at 60 Hz", most.mapValues { "\(Int($0 * 1000)) mm" }.sorted { $0.key < $1.key }, "worst at", worst.1)
        XCTAssertLessThan(worst.0, 0.30)
    }

    func testANetThatIsLetGoComesToTheGround() throws {
        let p = try piece("rede")
        var b = SoftBody(p)
        for clock in [0.4, 2.2, 2.9, 4.5, 6.4, 8.8, 11.0] {
            var round = CastRound()
            round.clock = clock
            round.release = Point3(x: 0, y: 1.4, z: 0.3)
            let form = round.form(grip: Point3(x: 0, y: 1.1, z: 0), aim: Vec2(0, 4), front: Vec2(0, 1), toward: Vec2(0, 1), surface: 0, bed: -0.2)
            round.dropped = (6, form)
            // The hands are far away by then.
            let c = try XCTUnwrap(SoftCast(p, round, hands: Point3(x: 30, y: 1.1, z: 0), aim: Vec2(0, 4), toward: Vec2(0, 1), surface: 0) { _, _ in -0.2 })
            b.pose(c.from, c.to, share: c.share)
            let y = places(b, p.near, every: 3).map { Double($0.y) + c.place.y }
            print("MOVEIS let go at", clock, "lies between", y.min()!, y.max()!, "at", c.place)
            XCTAssertLessThan(abs(c.place.x), 0.5); XCTAssertGreaterThan(y.min()!, -0.36); XCTAssertLessThan(y.max()!, 0.45)
        }
    }

    // MARK: The rope

    private func floor(_ x: Double, _ z: Double) -> Double { 0.1 * sin(x) + 0.05 * z }

    func testTheRopeKeepsItsLength() {
        for held in [true, false] {
            var r = RopeChain(from: Point3(x: 0, y: 1.4, z: 0), to: Point3(x: 1.6, y: 1.2, z: 0)), worst = 0.0
            for f in 0..<600 {
                let t = Double(f) / 60, a = Point3(x: 0.4 * sin(t * 3), y: 1.4 + 0.3 * sin(t * 2), z: 0.3 * cos(t * 1.7)), b = Point3(x: 1.6 + 0.9 * sin(t * 1.3), y: 1.1 + 0.4 * cos(t * 2.1), z: 0.5 * sin(t))
                r.advance(1.0 / 60, from: a, to: held ? b : nil, ground: floor)
                XCTAssertEqual(r.places[0], a)
                let far = hypot(hypot(a.x - b.x, a.y - b.y), a.z - b.z)
                if held, far < 2.99 { XCTAssertEqual(r.places[15], b) }
                worst = max(worst, abs(r.stretched / 3 - 1))
                for p in r.places.dropFirst().dropLast(held ? 1 : 0) { XCTAssertTrue(p.x.isFinite && p.y.isFinite && p.z.isFinite); XCTAssertGreaterThan(p.y, floor(p.x, p.z) - 0.001) }
            }
            print("MOVEIS rope, both ends \(held): off its length by at most", worst * 100, "%")
            XCTAssertLessThan(worst, 0.02)
        }
    }

    func testARopePulledTooFarSlipsAndDoesNotStretch() {
        var r = RopeChain(from: Point3(x: 0, y: 2, z: 0), to: Point3(x: 2.5, y: 2, z: 0))
        for f in 0..<120 { r.advance(1.0 / 60, from: Point3(x: 0, y: 2, z: 0), to: Point3(x: 2.5 + Double(f) / 30, y: 2, z: 0), ground: { _, _ in 0 }) }
        XCTAssertLessThan(abs(r.stretched / 3 - 1), 0.02)
        XCTAssertLessThan(r.places[15].x, 3.01)
    }

    func testTheDrawnRopeStaysAroundTheChain() throws {
        let p = try piece("corda")
        var r = RopeChain(from: Point3(x: 5, y: 1.4, z: 2), to: Point3(x: 6.6, y: 1.2, z: 2)), b = SoftBody(p), joints = b.joints, worst = 0.0
        XCTAssertEqual(p.joints.count, RopeChain.points)
        for f in 0..<240 {
            let t = Double(f) / 60, a = Point3(x: 5 + 0.3 * sin(t * 3), y: 1.4, z: 2)
            r.advance(1.0 / 60, from: a, to: f < 120 ? Point3(x: 6.6, y: 1.2 + 0.3 * sin(t * 5), z: 2) : nil, ground: { _, _ in 0 })
            r.joints(p.joints, origin: a, into: &joints)
            b.pose(joints)
            XCTAssertTrue(isWhole(b.joints))
            // The middle of each ring of six sides (the seventh vertex closes it): the thickness of the rope does not count.
            for ring in 0..<181 {
                let q = (0..<6).map { b.place(ring * 7 + $0, of: p.near) }.reduce(Float3(0, 0, 0), +) / 6, at = Point3(x: Double(q.x) + a.x, y: Double(q.y) + a.y, z: Double(q.z) + a.z)
                // To the nearest piece of the chain.
                worst = max(worst, (1..<RopeChain.points).map { k -> Double in
                    let s = r.places[k - 1], e = r.places[k], d = e - s, w = at - s, h = clamp((w.x * d.x + w.y * d.y + w.z * d.z) / max(1e-9, d.x * d.x + d.y * d.y + d.z * d.z))
                    return (at - (s + d * h)).size
                }.min()!)
            }
        }
        print("MOVEIS the middle of the drawn rope is at most", worst * 1000, "mm from the chain")
        XCTAssertLessThan(worst, 0.06)
    }

    func testTheSackEndsAsItBegan() throws {
        let p = try piece("saco"), lift = try XCTUnwrap(p.clip("erguer")), carry = try XCTUnwrap(p.clip("carregar")), fall = try XCTUnwrap(p.clip("cair"))
        var b = SoftBody(p)
        func pose(_ c: Int, _ t: Double) -> [Float3] { b.pose(SoftPlay(c, t)); return places(b, p.near) }
        let rest = pose(-1, 0)
        XCTAssertLessThan(apart(rest, pose(lift, 0)).most, 0.012)
        XCTAssertLessThan(apart(pose(lift, 99), pose(carry, 0)).most, 0.02)
        XCTAssertLessThan(apart(pose(carry, 0), pose(fall, 0)).most, 0.02)
        XCTAssertLessThan(apart(rest, pose(fall, 99)).most, 0.012)
        // Held by the middle, its ends hang lower than on the ground.
        let up = pose(carry, 0.2), neck = rest.indices.filter { rest[$0].x > 0.4 }
        XCTAssertLessThan(neck.map { Double(up[$0].y - rest[$0].y) }.reduce(0, +) / Double(neck.count), -0.08)
        XCTAssertEqual(p.clips[fall].height.count, p.clips[fall].frames); XCTAssertEqual(p.clips[fall].height.last, 0)
        // It does not sink into the ground while it falls.
        for f in 0..<p.clips[fall].frames { let y = pose(fall, Double(f) / 30).map(\.y).min()!; XCTAssertGreaterThan(y + p.clips[fall].height[f], -0.05, "\(f)") }
    }

    /// Not a check: writes what the engine computes, for the pictures of `ios/tools/oficina/moveis/fotos.py`. Only with MOVEIS_OUT.
    func testWriteForThePictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["MOVEIS_OUT"] else { throw XCTSkip("no MOVEIS_OUT") }
        let out = URL(fileURLWithPath: folder)
        var data: [Float] = []
        func add(_ p: Point3, _ yaw: Double, _ m: [Mat4]) { data += [Float(p.x), Float(p.y), Float(p.z), Float(yaw)]; for q in m { for c in [q.c0, q.c1, q.c2, q.c3] { data += [c.x, c.y, c.z] } } }
        func save(_ name: String) throws { try data.withUnsafeBytes { Data($0) }.write(to: out.appendingPathComponent(name)); data = [] }
        let net = try piece("rede")
        var b = SoftBody(net), round = CastRound()
        for f in 0..<Int((CastRound.whole + 0.5) * 30) {
            let clock = (Double(f) / 30 + 0.4).truncatingRemainder(dividingBy: CastRound.whole)
            round.clock = clock
            var h = Point3(x: 0.02 * sin(clock * 3), y: 1.11 + 0.01 * sin(clock * 6), z: 0.4)
            if clock > CastRound.hold { let u = min(1, (clock - CastRound.hold) / CastRound.swing), k = 1 - ease((clock - CastRound.thrown) / 1.5); h.y += (0.12 * ease(u) + 0.1 * sin(.pi * u)) * k; h.z += (-0.34 * sin(.pi * min(1, u * 1.6)) * (1 - u) + 0.3 * u * u) * k }
            if clock >= CastRound.thrown, round.release == nil { round.release = h; round.release!.y += 0.03 }
            let c = SoftCast(net, round, hands: h, aim: Vec2(0, 4.35), toward: Vec2(0, 1), surface: 0) { _, _ in -0.255 }!
            b.pose(c.from, c.to, share: c.share)
            add(c.place, c.yaw, b.joints)
        }
        try save("motor-rede.bin")
        let rope = try piece("corda")
        var r = RopeChain(from: Point3(x: -0.9, y: 1.2, z: 0), to: Point3(x: 0.9, y: 1.2, z: 0)), j = b.joints
        j = Array(j.prefix(16))
        for f in 0..<180 {
            let t = Double(f) / 60, a = Point3(x: -0.9 + 0.35 * sin(t * 2.5), y: 1.2 + 0.2 * sin(t * 4), z: 0.2 * sin(t * 2)), e = Point3(x: 0.9, y: 1.2, z: 0)
            r.advance(1.0 / 60, from: a, to: t < 1.1 ? e : nil, ground: { _, _ in 0 })
            if f % 2 == 0 { r.joints(rope.joints, origin: a, into: &j); add(a, 0, j) }
        }
        try save("motor-corda.bin")
        let awning = try piece("toldo"), wind = SoftWind(awning, at: Vec2(3, 4))!
        var s = SoftBody(awning)
        for f in 0..<240 { let t = Double(f) / 30, (a, c, k) = wind.play(min(1, t / 7), time: t); s.pose(a, c, share: k); add(Point3(x: 0, y: 0, z: 0), 0, s.joints) }
        try save("motor-toldo.bin")
    }

    func testTheSameHandsGiveTheSameRope() {
        func run(_ dt: Double, _ n: Int) -> [Point3] {
            var r = RopeChain(from: Point3(x: 0, y: 1, z: 0), to: Point3(x: 2, y: 1, z: 0))
            for i in 0..<n { let t = Double(i) * dt; r.advance(dt, from: Point3(x: 0.2 * sin(t), y: 1, z: 0), to: nil, ground: floor) }
            return r.places
        }
        XCTAssertEqual(run(1.0 / 60, 400), run(1.0 / 60, 400))
        var r = RopeChain(from: Point3(x: 0, y: 1, z: 0), to: Point3(x: 2, y: 1, z: 0)); let before = r.places
        r.advance(.nan, from: Point3(x: 0, y: 1, z: 0), ground: floor); r.advance(-1, from: Point3(x: 0, y: 1, z: 0), ground: floor)
        XCTAssertEqual(r.places, before)
        r.advance(30, from: Point3(x: 0, y: 1, z: 0), ground: floor)
        XCTAssertTrue(r.places.allSatisfy { $0.y.isFinite })
    }

    func testOneBodyIsCheap() throws {
        let p = try piece("rede")
        var b = SoftBody(p)
        let start = Date()
        for i in 0..<2000 { b.pose(SoftPlay(3, Double(i) / 60), SoftPlay(0, 1), share: 0.5) }
        print("MOVEIS one blended pose of 48 joints:", Date().timeIntervalSince(start) / 2000 * 1e6, "µs")
    }
}

private extension Float4 { var isWhole: Bool { x.isFinite && y.isFinite && z.isFinite && w.isFinite } }

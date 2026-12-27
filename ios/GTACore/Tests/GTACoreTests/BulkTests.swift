import XCTest
@testable import GTACore

/// The room of a body in a pose (View/Bulk.swift): what lies outside of it may not be drawn, so no point of the skin ever does.
final class BulkTests: XCTestCase {
    private func holds(_ b: Bulk, _ p: Float3) -> Bool {
        let d = p - b.center
        return abs(d.x) <= b.half.x + 0.002 && abs(d.y) <= b.half.y + 0.002 && abs(d.z) <= b.half.z + 0.002 && dot(d, d).squareRoot() <= b.radius + 0.002
    }

    /// Everybody of the street while walking, working and sitting: each vertex is in the room of all of him and in that of one of his parts.
    func testTheSkinStaysInTheRoomOfItsPose() throws {
        var volume: Float = 0, parts: Float = 0, figures = 0
        for spec in try PersonCatalog(json: Repo.data("src/data/portraits.json")).people.values {
            let actor = PersonActor(PersonFigure(spec)), mesh = try PersonMesh(file: Repo.data("public/" + spec.street.url), spec: spec, detail: .street)
            let surfaces = mesh.levels.flatMap { [$0.body.vertices, $0.face.vertices] }, room = BodyRoom(surfaces)
            for (k, gesture) in [Gesture.work, .idle, .idle].enumerated() {
                var state = FigureState(at: Point3(x: 40, y: 3, z: -12), height: 1.7, build: 1, heading: Double(k) * 1.1)
                (state.gesture, state.speed) = (gesture, k == 1 ? 1.2 : 0)
                for _ in 0..<30 { actor.update(state, dt: 1.0 / 30, distance: 3, portrait: false) }
                let bones = actor.joints, hem = bones.count >= 35 ? Array(bones[31..<35]) : PersonSurface.skirt.map { bones[Int($0)] }
                let all = Array(bones.prefix(31)) + hem, root = Mat4.translation(Float3(40, 3, -12)), pose = room.taken(root: root, more: 0) { all[$0] }
                for v in surfaces.joined() {
                    let p = root.point(SkinnedModel.skin(v, all))
                    XCTAssertTrue(holds(pose.whole, p) && pose.parts.contains { holds($0, p) }, "\(spec.id): \(p) fora de \(pose.whole)")
                }
                // What the folds write into the last row changes nothing.
                let marked = room.taken(root: root, more: 0) { var m = all[$0]; (m.c0.w, m.c1.w, m.c2.w) = (0.02, -0.03, 0.01); return m }
                XCTAssertEqual(marked.whole.half, pose.whole.half)
                let h = pose.whole.half
                volume += 8 * h.x * h.y * h.z
                parts += pose.parts.reduce(0) { $0 + 8 * $1.half.x * $1.half.y * $1.half.z }
                figures += 1
            }
        }
        // A ball around somebody holds more than five cubic metres.
        XCTAssertLessThan(volume / Float(figures), 1.6, "a caixa de uma pessoa ficou grande demais para esconder alguma coisa")
        XCTAssertLessThan(parts, volume * 1.2)
    }

    /// The awnings, nets and tents that bend with their joints.
    func testTheClothStaysInTheRoomOfItsPose() throws {
        for piece in try SoftBodyTests.file.get().pieces {
            let room = BodyRoom(piece.near)
            var body = SoftBody(piece)
            for clip in piece.clips.indices {
                for k in 0..<5 {
                    body.pose(SoftPlay(clip, piece.clips[clip].duration * Double(k) / 4))
                    // As an awning stands: turned, taller than made, and far from the middle of the world.
                    let turn = Rotation3(yaw: 0.9 + Double(k)), at = SceneryInstance(at: Point3(x: -140.5, y: 3, z: 77), turn, scale: Float3(1.25, 1.5, 0.75))
                    let pose = room.taken(root: at.matrix, more: 0) { body.joints[$0] }
                    for i in stride(from: 0, to: piece.near.vertices.count, by: 3) {
                        let own = body.place(i, of: piece.near), way = turn.turning(Point3(x: Double(own.x) * 1.25, y: Double(own.y) * 1.5, z: Double(own.z) * 0.75))
                        let p = Float3(at.x + Float(way.x), at.y + Float(way.y), at.z + Float(way.z))
                        XCTAssertTrue(holds(pose.whole, p) && pose.parts.contains { holds($0, p) }, "\(piece.name) \(piece.clips[clip].name): \(p)")
                    }
                }
            }
        }
    }

    /// Turned, stretched and moved, a box still holds its corners, and the box of what stands straight stays as small as it was.
    func testAMovedBoxHoldsItsCorners() {
        var r = SeededRandom(7)
        for k in 0..<200 {
            func any(_ s: Double) -> Float { Float((r.next() * 2 - 1) * s) }
            let b = Bulk(Float3(any(3), any(3), any(3)), half: Float3(abs(any(2)), abs(any(2)), abs(any(2))))
            let q = Rotation3(axis: Point3(x: 0.6, y: 0, z: 0.8), Double(any(3))), s = 0.3 + abs(any(2))
            func way(_ x: Double, _ y: Double, _ z: Double) -> Float4 { let p = q.turning(Point3(x: x, y: y, z: z)); return Float4(Float(p.x) * s, Float(p.y), Float(p.z), 0) }
            let m = Mat4(way(1, 0, 0), way(0, 1, 0), way(0, 0, 1), Float4(any(9), any(9), any(9), 1)), moved = b.moved(by: m)
            for i in 0..<8 { XCTAssertTrue(holds(moved, m.point(b.center + b.half * Float3(i & 1 == 0 ? 1 : -1, i & 2 == 0 ? 1 : -1, i & 4 == 0 ? 1 : -1))), "\(k)") }
        }
        let b = Bulk(Float3(1, 2, 3), half: Float3(4, 0.5, 2)), same = b.moved(by: Mat4.translation(Float3(5, 0, 0)))
        XCTAssertEqual(same.center, Float3(6, 2, 3))
        XCTAssertEqual(same.half, b.half)
    }
}

import Foundation
import XCTest
@testable import GTACore

private let gestures: [Gesture] = [.idle, .greet, .serve, .carry, .work, .pardon]

final class PeoplePoseTests: XCTestCase {
    /// The first three rows, as the generator writes them.
    private func rows(_ m: Mat4) -> [Double] {
        (0..<3).flatMap { r in [m.c0[r], m.c1[r], m.c2[r], m.c3[r]].map(Double.init) }
    }

    private func compare(_ got: [Double], _ want: [Double], _ eps: Double, _ what: String) {
        XCTAssertEqual(got.count, want.count, what)
        let worst = zip(got, want).map { abs($0 - $1) }.max() ?? 0
        XCTAssert(worst <= eps, "\(what): off by \(worst)")
    }

    private func person(height: Double, heading: Double = 0.7, stride: Double = 0, purpose: Purpose = .neighbour, occupation: Int = 2) -> Resident {
        let r = Resident(id: 4, model: 0, palette: 0, occupation: occupation, purpose: purpose, station: nil, watch: nil, deck: false,
                         route: [Vec2(0, 0), Vec2(1, 1)], pos: Vec2(12.5, -7.75), y: 3.25, heading: heading, height: height, build: 1.03,
                         stride: stride, phase: 1.9, pace: 1, wait: 0)
        r.time = 4.3
        r.lod = 0
        return r
    }

    /// The scenes of gerar-referencias-pessoas.mjs, in the same order.
    private func scenes(_ height: Double) -> [Resident] {
        func bump(_ t: Double, _ spoken: Bool, _ lean: Double) -> StreetReaction {
            let r = StreetReaction(strength: 0.8, spoken: spoken, dx: 1, dz: 0, side: 1, lean: lean, motion: .wait)
            r.elapsed = t
            return r
        }
        func make(_ r: Resident, _ change: (Resident) -> Void = { _ in }) -> Resident { change(r); return r }
        return [
            person(height: height),
            make(person(height: height, stride: 1.1)) { $0.speed = 0.7; $0.look = 0.3 },
            make(person(height: height, heading: -2.4, stride: 4.4)) { $0.speed = 0.4 },
            make(person(height: height)) { $0.gesture = .serve; $0.time = 7.7 },
            make(person(height: height)) { $0.gesture = .work; $0.time = 9.1 },
            make(person(height: height)) { $0.gesture = .greet; $0.attention = 4.1; $0.time = 2.2; $0.look = -0.4 },
            make(person(height: height)) { $0.gesture = .greet; $0.attention = 1.2; $0.time = 3.9 },
            make(person(height: height)) { $0.gesture = .carry; $0.time = 5 },
            make(person(height: height, stride: 2.3, purpose: .shopper, occupation: 3)) { $0.speed = 0.8 },
            make(person(height: height, stride: 5.2, purpose: .shopper, occupation: 0)) { $0.speed = 0.8; $0.look = 0.5 },
            make(person(height: height)) { $0.reaction = bump(0.2, true, 1) },
            make(person(height: height)) { $0.reaction = bump(1.9, true, -1) },
            make(person(height: height, stride: 0.8)) { $0.reaction = bump(0.8, false, -1); $0.speed = 0.5 },
        ]
    }

    func testEveryPoseOfEveryFigureMatchesTheOriginal() {
        XCTAssertEqual(PeopleReference.shared.poses.count, 10)
        for (n, figure) in PeopleReference.shared.poses.enumerated() {
            let shared = PersonFigure(People.catalog.people[figure.id]!)
            let people = scenes(1.56 + Double(n) * 0.025)
            XCTAssertEqual(people.count, figure.shots.count)
            for (i, (r, shot)) in zip(people, figure.shots).enumerated() {
                let actor = PersonActor(shared)
                actor.update(r, dt: 1 / 60, distance: 4, portrait: true)
                XCTAssertEqual(actor.level, shot.level)
                compare(rows(actor.root), shot.root, 2e-5, "\(figure.id) \(i) root")
                compare(actor.joints.flatMap(rows), shot.joints, 1.2e-4, "\(figure.id) \(i) joints")
                XCTAssertEqual(actor.basket == nil, shot.basket == nil, "\(figure.id) \(i) basket")
                if let basket = actor.basket, let want = shot.basket { compare(rows(basket), want, 2e-5, "\(figure.id) \(i) basket") }
            }
        }
    }

    func testGesturesBlendAndLevelsChangeAsInTheOriginal() {
        let blend = PeopleReference.shared.blend
        let actor = PersonActor(PersonFigure(People.catalog.people[blend.id]!)), r = person(height: 1.71)
        for (i, f) in blend.frames.enumerated() {
            r.gesture = gestures[f.gesture]; r.attention = f.attention; r.speed = f.speed; r.stride = f.stride
            r.time = f.time; r.look = f.look; r.lod = f.lod
            actor.update(r, dt: f.dt, distance: f.distance, portrait: true)
            XCTAssertEqual(actor.level, f.level, "frame \(i)")
            compare([0, 5, 6, 8, 13, 25, 29].flatMap { rows(actor.joints[$0]) }, f.joints, 1.2e-4, "frame \(i)")
        }
        XCTAssertEqual(Set(blend.frames.map(\.level)), [0, 1, 2, 3])
    }

    /// A person is never taller, wider or lower than a person: the pose is applied to the real vertices.
    func testPosedBodiesKeepHumanProportions() throws {
        for id in PersonCatalog.cast {
            let mesh = try People.mesh(id, .street), actor = PersonActor(PersonFigure(People.catalog.people[id]!))
            for r in scenes(1.7) {
                actor.update(r, dt: 1 / 60, distance: 9, portrait: false)
                XCTAssertEqual(actor.level, 1)
                var low = Float.infinity, high = -Float.infinity, wide: Float = 0
                for v in mesh.levels[0].body.vertices + mesh.levels[0].face.vertices {
                    var p = Float3(0, 0, 0)
                    for (j, w) in [(v.joints.x, v.weights.x), (v.joints.y, v.weights.y), (v.joints.z, v.weights.z), (v.joints.w, v.weights.w)] where w > 0 {
                        p += actor.joints[Int(j)].point(Float3(v.px, v.py, v.pz)) * w
                    }
                    let q = actor.root.point(p)
                    low = min(low, q.y); high = max(high, q.y)
                    wide = max(wide, hypotf(q.x - 12.5, q.z + 7.75))
                }
                XCTAssert(low > 3.25 - 0.06 && low < 3.25 + 0.06, "\(id) feet at \(low - 3.25)")
                XCTAssert(high > 3.25 + 1.55 && high < 3.25 + 1.95, "\(id) head at \(high - 3.25)")
                XCTAssert(wide < 0.95, "\(id) reaches \(wide)")
            }
        }
    }

    func testBasketsMatchTheOriginalWeave() {
        for b in PeopleReference.shared.baskets {
            let mesh = BasketMesh(Cargo(rawValue: b.kind)!, level: b.level), what = "\(b.kind) \(b.level)"
            XCTAssertEqual([mesh.positions.count, mesh.normals.count, mesh.colors.count, mesh.indices.count], [b.count, b.count, b.count, b.indices], what)
            XCTAssertEqual(mesh.indices.withUnsafeBytes { Int(crc32([UInt8]($0))) }, b.order, what)
            for s in b.samples {
                let i = Int(s[0]), got = [mesh.positions[i], mesh.normals[i], mesh.colors[i]].flatMap { [Double($0.x), Double($0.y), Double($0.z)] }
                compare(got, Array(s[1...]), 2e-4, "\(what) vertex \(i)")
            }
        }
    }
}

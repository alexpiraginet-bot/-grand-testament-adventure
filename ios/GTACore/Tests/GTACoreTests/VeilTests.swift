import XCTest
@testable import GTACore

/// What the walls hide (View/Veil.swift): never something that a straight line can reach, and most of what stands behind a house.
final class VeilTests: XCTestCase {
    /// Does the line from `a` to `b` meet the box on its way?
    private func meets(_ a: Triple, _ b: Triple, _ o: Obstacle) -> Bool {
        let c = cos(o.rot), s = sin(o.rot)
        func own(_ p: Triple) -> Triple { let u = p.x - o.x, v = p.z - o.z; return Triple(u * c - v * s, p.y, u * s + v * c) }
        let p = own(a), q = own(b)
        var from = 0.0, to = 1.0
        for (p, q, low, high) in [(p.x, q.x, -o.hx, o.hx), (p.y, q.y, o.bottom, o.top), (p.z, q.z, -o.hz, o.hz)] {
            if abs(q - p) < 1e-12 { if p < low || p > high { return false }; continue }
            let u = (low - p) / (q - p), v = (high - p) / (q - p)
            from = max(from, min(u, v)); to = min(to, max(u, v))
        }
        return from < to
    }

    private func triple(_ p: Float3) -> Triple { Triple(Double(p.x), Double(p.y), Double(p.z)) }

    private func ball(_ r: inout SeededRandom) -> Float3 {
        let z = r.next() * 2 - 1, a = r.next() * 2 * .pi, q = (1 - z * z).squareRoot()
        return Float3(Float(q * cos(a)), Float(z), Float(q * sin(a)))
    }

    /// Walls and balls at random: no line from the eye, or from the sun, reaches a ball that is called hidden.
    func testNeverHidesWhatALineCanReach() {
        var r = SeededRandom(2412), hidden = 0, boxes = 0
        for round in 0..<60 {
            let isSun = round % 2 == 1, origin = Float3(Float(round * 256 - 5000), 0, 3000)
            let eye = origin + Float3(Float(r.next() * 20 - 10), 1.4 + Float(r.next() * 3), Float(r.next() * 20 - 10))
            let veil = Veil(); var picture = Mat4.identity
            let toSun = normalized(Float3(Float(r.next() * 2 - 1), 0.25 + Float(r.next()), Float(r.next() * 2 - 1)))
            if isSun {
                let turn = Mat4.look(from: toSun, to: Float3(0, 0, 0)), c = turn.point(eye - origin)
                picture = Mat4.orthographic(halfWidth: 24, halfHeight: 24, near: 1, far: 300) * Mat4.translation(Float3(-c.x, -c.y, -c.z - 150)) * turn
                veil.begin(picture, origin: origin, columns: 256, rows: 256, slack: (0, 0))
            } else {
                let a = Float(r.next() * 6.28)
                picture = Mat4.perspective(fovY: 0.96, aspect: round % 4 == 0 ? 0.46 : 2.1, near: 0.1) * Mat4.look(from: eye - origin, to: eye - origin + Float3(cos(a), -0.15, sin(a)))
                veil.begin(picture, origin: origin, columns: 200, rows: 160)
            }
            var walls: [Obstacle] = []
            for _ in 0..<9 {
                let o = Obstacle(x: Double(eye.x) + r.next() * 24 - 12, z: Double(eye.z) + r.next() * 24 - 12, hx: 1 + r.next() * 5, hz: 0.17, rot: r.next() * 6.28, bottom: -0.5, top: 2 + r.next() * 2)
                walls.append(o); veil.add(Blind(o))
            }
            veil.close()
            for thing in 0..<600 {
                let c = eye + Float3(Float(r.next() * 44 - 22), Float(r.next() * 3) - eye.y, Float(r.next() * 44 - 22)), radius = Float(0.1 + r.next() * 1.3)
                // Every third is a box, long or tall like the ground and like people, and some of its points are its corners.
                let isBox = thing % 3 == 0
                let half = isBox ? Float3(Float(0.05 + r.next() * 1.4), Float(0.05 + r.next()), Float(0.05 + r.next() * 1.4)) : Float3(repeating: radius)
                guard veil.hides(isBox ? Bulk(c, half: half) : Bulk(c, radius)) else { continue }
                hidden += 1
                boxes += isBox ? 1 : 0
                for k in 0..<24 {
                    func side() -> Float { k < 8 ? (r.next() < 0.5 ? -1 : 1) : Float(r.next() * 2 - 1) }
                    let p = c + (isBox ? Float3(side(), side(), side()) * half : ball(&r) * radius), from = isSun ? p + toSun * 200 : eye
                    let q = p - origin, on = picture * Float4(q.x, q.y, q.z, 1)
                    // What lies beside the picture is left out by its edges, not by the walls.
                    if abs(on.x) > on.w || abs(on.y) > on.w { continue }
                    XCTAssertTrue(walls.contains { meets(triple(from), triple(p), $0) }, "ronda \(round): uma linha chega a \(p)")
                }
            }
        }
        XCTAssertGreaterThan(hidden, 600, "quase nada ficou escondido")
        XCTAssertGreaterThan(boxes, 200, "quase nenhuma caixa ficou escondida")
    }

    /// A house of the village: whoever stands behind it is hidden, also behind its corners and behind the seams of its walls, and not behind its open door.
    func testAHouseHidesWhoStandsBehindIt() throws {
        let house = Shared.houses.first { $0.style == .court }!, plan = house.plan
        let front = buildingPoint(plan, 0, plan.d / 2 + 6), ahead = buildingPoint(plan, 0, 0), eye = Float3(Float(front.x), Float(plan.y + 1.8), Float(front.z))
        let origin = Float3(0, 0, 0), veil = Veil()
        func look(_ walls: [Blind]) {
            veil.begin(Mat4.perspective(fovY: 0.96, aspect: 2.16, near: 0.1) * Mat4.look(from: eye, to: Float3(Float(ahead.x), Float(plan.y + 1.4), Float(ahead.z))), origin: origin, columns: 256, rows: 120)
            for b in walls { veil.add(b) }
            veil.close()
        }
        func behind(_ x: Double) -> Bool { let p = buildingPoint(plan, x, -plan.d / 2 - 1.6); return veil.hides(Float3(Float(p.x), Float(plan.y + 0.9), Float(p.z)), 1.1) }
        look(Blind.of(house.walls, in: plan))
        let gate = house.gate.x
        XCTAssertTrue(behind(gate + 2.6) || behind(gate - 2.6))
        XCTAssertFalse(behind(plan.w * 2.2), "ao lado da casa vê-se tudo")
    }

    /// Two walls that only touch leave no line of light between them, and a gap that is really there stays open.
    func testASeamHidesAndAGapDoesNot() {
        let plan = Building(x: 40, z: -30, w: 6, d: 0.34, h: 3, rot: 0.7)
        func behind(_ left: Block, _ right: Block, joined: Bool) -> Bool {
            let front = buildingPoint(plan, 0.3, 7), far = buildingPoint(plan, 0, -4), eye = Float3(Float(front.x), 1.7, Float(front.z)), veil = Veil()
            veil.begin(Mat4.perspective(fovY: 0.96, aspect: 2.16, near: 0.1) * Mat4.look(from: eye, to: Float3(Float(far.x), 1.5, Float(far.z))), origin: Float3(0, 0, 0), columns: 256, rows: 120)
            for b in joined ? Blind.of([left, right], in: plan) : [left, right].map({ Blind(solid(plan, $0)) }) { veil.add(b) }
            veil.close()
            return veil.hides(Float3(Float(far.x), 1, Float(far.z)), 0.9)
        }
        let left = Block(x: -1.5, z: 0, w: 3, d: 0.34, bottom: 0, top: 3), right = Block(x: 1.5, z: 0, w: 3, d: 0.34, bottom: 0, top: 3)
        XCTAssertTrue(behind(left, right, joined: true))
        XCTAssertFalse(behind(left, right, joined: false), "sem juntar as paredes a emenda também esconde, e o ensaio não prova nada")
        var apart = right
        apart.x += 0.1
        XCTAssertFalse(behind(left, apart, joined: true), "por um vão de dez centímetros vê-se quem está atrás")
    }
}

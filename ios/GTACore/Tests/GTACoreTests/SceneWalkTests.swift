import XCTest
@testable import GTACore

/// Somebody of a mission on recorded walks: he walks like the people of the street, and kneels, sits and lies as his pose says.
final class SceneWalkTests: XCTestCase {
    private static let people = ["pescador", "tecela", "anciao", "escriba", "hortela"]
    private static let specs = try! PersonCatalog(json: Repo.data("src/data/portraits.json")).people

    /// Two bodies that do the same: one with the recordings, one with the formulas.
    private final class Pair {
        let recorded, plain: PersonActor
        let height: Double
        var state: FigureState, pose = StagePose()
        init(_ spec: PersonSpec, _ manner: Manner) throws {
            recorded = PersonActor(PersonFigure(spec, walks: try Walks.library.get()))
            plain = PersonActor(PersonFigure(spec))
            height = spec.rig.height
            state = FigureState(at: Point3(x: 0, y: 0, z: 0), height: height, build: 1, heading: 0.6, phase: 1.3, isNear: true, manner: manner)
        }
        func step(_ dt: Double, _ speed: Double, carried: Vec2 = Vec2(0, 0)) {
            state.at.x += sin(state.heading) * speed * dt + carried.x * dt
            state.at.z += -cos(state.heading) * speed * dt + carried.z * dt
            state.speed = speed
            state.time += dt
            state.stride += speed * dt * 6
            for a in [recorded, plain] { a.act(state, StageBody(pose: pose, tremble: 0), dt: dt, distance: 6, portrait: false) }
        }
        /// He passes to another posture in the seconds that a scene takes for it.
        func take(_ p: Posture, seconds: Double = 1.3, each: () -> Void) {
            let from = pose, to = p.pose(height: height), n = Int(seconds * 60)
            for i in 1...n {
                let t = Double(i) / Double(n)
                pose = from.mixed(with: to, t * t * (3 - 2 * t))
                step(1 / 60, 0)
                each()
            }
        }
        /// Head, chest, hips, hands and feet.
        func marks(_ a: PersonActor) -> [Point3] { [5, 3, 0, 14, 26, 9, 21, 10, 22].map { a.joint($0) } }
    }
    private func away(_ a: Point3, _ b: Point3) -> Double { ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) + (a.z - b.z) * (a.z - b.z)).squareRoot() }

    func testHeWalksAsRecordedAndNothingJumpsWhenHeKneelsAndRises() throws {
        for (n, id) in Self.people.enumerated() {
            let spec = try XCTUnwrap(Self.specs[id]), m = [Manner.common, .quiet, .old, .broad, .bent][n], p = try Pair(spec, m), v = min(1, m.fastest * 0.9)
            var last: [Point3]?, slides: [Double] = [], fastest = (0.0, ""), what = "", formula = 0.0
            func look() {
                let now = p.marks(p.recorded)
                if let last {
                    for (a, b) in zip(now, last) where away(a, b) * 60 > fastest.0 { fastest = (away(a, b) * 60, what) }
                    if what == "anda" { slides.append(min(hypot(now[7].x - last[7].x, now[7].z - last[7].z), hypot(now[8].x - last[8].x, now[8].z - last[8].z)) * 60) }
                }
                last = now
            }
            func walk(_ seconds: Double) {
                let count = Int(seconds * 60)
                for i in 0..<count {
                    what = i > 50 && i < count - 40 ? "anda" : "sai ou para"
                    p.step(1 / 60, v * clamp(Double(i) / 25) * clamp(Double(count - i) / 18))
                    look()
                    if what == "anda" { formula = max(formula, away(p.recorded.joint(9), p.plain.joint(9))) }
                }
            }
            for _ in 0..<60 { p.step(1 / 60, 0) }
            walk(4)
            what = "ajoelha"
            p.take(.kneeling, each: look)
            for _ in 0..<60 { p.step(1 / 60, 0); look() }
            what = "levanta"
            p.take(.standing, each: look)
            walk(3)
            slides.sort()
            XCTAssertLessThan(slides[slides.count / 2], 0.02, "\(id): the standing foot slides")
            XCTAssertLessThan(fastest.0, 5.2 * v + 0.9, "\(id): something jumps while he \(fastest.1)")
            XCTAssertGreaterThan(formula, 0.05, "\(id): he still walks by the formula")
        }
    }

    func testPosturesAreThoseOfTheScene() throws {
        for id in Self.people {
            for posture in [Posture.kneeling, .onHeels, .bowed, .sitting, .seated(0.45), .lying, .propped, .crouching, .oneKnee] {
                let p = try Pair(try XCTUnwrap(Self.specs[id]), .common)
                for _ in 0..<30 { p.step(1 / 60, 0) }
                p.take(posture) {}
                for _ in 0..<90 { p.step(1 / 60, 0) }
                for (k, (a, b)) in zip(p.marks(p.recorded), p.marks(p.plain)).enumerated() {
                    XCTAssertLessThan(away(a, b), 0.02, "\(id), \(posture), mark \(k)")
                }
            }
        }
    }

    /// In a boat or on a stretcher he is moved without a step of his own: his feet go along with what he stands on.
    func testWhoIsCarriedTakesNoSteps() throws {
        let p = try Pair(try XCTUnwrap(Self.specs["pescador"]), .common)
        for _ in 0..<90 { p.step(1 / 60, 0) }
        let foot = p.recorded.joint(10), at = p.state.at
        for _ in 0..<120 {
            p.step(1 / 60, 0, carried: Vec2(0.8, 0.5))
            let f = p.recorded.joint(10)
            XCTAssertEqual(f.x - p.state.at.x, foot.x - at.x, accuracy: 0.03)
            XCTAssertEqual(f.z - p.state.at.z, foot.z - at.z, accuracy: 0.03)
        }
    }
}

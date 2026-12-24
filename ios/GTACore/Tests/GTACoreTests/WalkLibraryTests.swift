import XCTest
@testable import GTACore

enum Walks { static let library = Result { try WalkLibrary(Repo.data("ios/Dados/andares.json"), motions: Repo.data("ios/Dados/movimento.bin")) } }

/// The recorded walks as numbers: a person's cadence and step, feet that stay on the ground, and no jump anywhere.
final class WalkLibraryTests: XCTestCase {
    private func stride(_ m: Manner, _ speed: Double, turning: Double = 0, leg: Double = WalkPose.leg) throws -> Stride {
        var s = Stride(m)
        for _ in 0..<120 { s.advance(1 / 60, speed: speed, turning: turning, leg: leg, in: try Walks.library.get()) }
        return s
    }

    func testStepsAreThoseOfAPerson() throws {
        // Grown people at their own pace: 100 to 125 steps a minute at 1.3 m/s, each about 0.7 m long, and slower and shorter ones below.
        let common = try stride(.common, 1.3)
        XCTAssertEqual(120 / common.time, 112, accuracy: 13)
        XCTAssertEqual(common.length / 2, 0.69, accuracy: 0.07)
        var last = 0.0
        for v in Swift.stride(from: 0.2, through: 2.2, by: 0.1) {
            let s = try stride(.common, v)
            XCTAssertEqual(s.length, v * s.time, accuracy: 0.001)
            XCTAssertGreaterThan(s.length, last, "a faster walk has longer steps, at \(v)")
            last = s.length
        }
        let small = try stride(.common, 1.0, leg: 0.78), tall = try stride(.common, 1.0, leg: 0.95)
        XCTAssertLessThan(small.time, tall.time, "short legs step faster")
        XCTAssertGreaterThan(try stride(.lame, 0.6).other, 0.3)
        XCTAssertLessThan(try stride(.lame, 0.6).other, 0.45, "a limp has one short step")
    }

    func testTheFootOnTheGroundStays() throws {
        for m in Manner.allCases {
            for v in [0.35, 0.8, 1.2, 1.6] where v < 1 || ![.old, .lame, .dragging, .groping].contains(m) {
                let s = try stride(m, v)
                var low = Double.infinity, slides: [Double] = []
                let feet = (0..<200).map { s.pose(later: Double($0) / 200).left }
                for f in feet { low = min(low, f.y) }
                // In the middle of the contact the ankle goes back exactly as fast as the body goes ahead.
                for i in 0..<199 where feet[i].y < low + 0.012 && feet[i + 1].y < low + 0.012 {
                    slides.append(abs((feet[i + 1].z - feet[i].z) * WalkPose.leg + s.length / 200) / (s.length / 200))
                }
                slides.sort()
                XCTAssertGreaterThan(slides.count, 20, "\(m) at \(v)")
                XCTAssertLessThan(slides[slides.count / 2], 0.3, "\(m) at \(v): the foot slides")
            }
        }
    }

    func testNothingJumps() throws {
        let library = try Walks.library.get()
        for m in Manner.allCases {
            var s = Stride(m), last: WalkPose?, fastest = 0.0, toes = 0.0
            for i in 0..<900 {
                let t = Double(i) / 60, v = m.fastest * (0.5 + 0.42 * sin(t * 0.9))
                s.advance(1 / 60, speed: max(0, v), turning: sin(t * 0.7) * 1.4, leg: 0.84, in: library)
                let p = s.pose()
                if let last {
                    for part in WalkPose.Part.allCases {
                        let rate = 2 * acos(min(1, abs((p.turns[part.rawValue] * last.turns[part.rawValue]).sum()))) * 60
                        if part == .leftToes || part == .rightToes { toes = max(toes, rate) } else { fastest = max(fastest, rate) }
                    }
                }
                last = p
            }
            // In the recordings themselves an elbow reaches 11 radians a second and the toes 14, at 1.9 m/s.
            XCTAssertLessThan(fastest, 15, "\(m): a joint turns by \(fastest) radians a second")
            XCTAssertLessThan(toes, 19, "\(m): the toes turn by \(toes) radians a second")
        }
        for m in Manner.allCases {
            let n = 400, seconds = library.stands[m.waiting]!.seconds
            let poses = (0...n).map { library.waiting(m.waiting, at: seconds * Double($0) / Double(n)) }
            for (a, b) in zip(poses, poses.dropFirst()) { for (x, y) in zip(a.turns, b.turns) { XCTAssertLessThan(2 * acos(min(1, abs((x * y).sum()))), 0.05, "\(m) waits with a jerk") } }
        }
    }

    /// Legs and arms of another size, with the arms halfway down.
    private let small: [WalkPose.Part: SIMD3<Double>] = [
        .hips: .init(0, 0.92, 0), .leftArm: .init(0.18, 1.4, 0), .leftFore: .init(0.3, 1.14, 0.01), .leftHand: .init(0.4, 0.9, 0.04), .rightArm: .init(-0.18, 1.4, 0), .rightFore: .init(-0.3, 1.14, 0.01),
        .rightHand: .init(-0.4, 0.9, 0.04), .leftThigh: .init(0.09, 0.9, 0), .leftShin: .init(0.09, 0.49, 0.01), .leftFoot: .init(0.1, 0.08, 0), .rightThigh: .init(-0.09, 0.9, 0),
        .rightShin: .init(-0.09, 0.49, 0.01), .rightFoot: .init(-0.1, 0.08, 0)]

    func testABodyOfOtherBonesWalksOnItsOwnLegs() throws {
        let library = try Walks.library.get(), small = small, fit = WalkFit(library) { small[$0] ?? .init(0, 0, 0) }
        func bone(_ b: WalkFit.Body, _ from: WalkPose.Part, _ to: WalkPose.Part) -> SIMD3<Double> { turned(b.turns[from.rawValue], small[to]! - small[from]!) }
        for m in Manner.allCases {
            let s = try stride(m, min(1.1, m.fastest), leg: fit.leg)
            var lowest = Double.infinity, slides: [Double] = [], last: SIMD3<Double>?
            for i in 0..<200 {
                let b = fit.body(s.pose(later: Double(i) / 200 - s.phase)), hip = b.pelvis + bone(b, .hips, .leftThigh), knee = hip + bone(b, .leftThigh, .leftShin), ankle = knee + bone(b, .leftShin, .leftFoot)
                lowest = min(lowest, ankle.y)
                // The knee is before the line from hip to ankle, never behind it.
                let t = (hip.y - knee.y) / (hip.y - ankle.y)
                XCTAssertGreaterThan(knee.z - (hip.z + (ankle.z - hip.z) * t), -0.02, "\(m) at \(i): the knee bends backwards")
                let arm = bone(b, .leftArm, .leftFore)
                XCTAssertLessThan(arm.y / (arm * arm).sum().squareRoot(), -0.7, "\(m): the arm hangs")
                if let last, i > 28, i < 68 { slides.append(abs(ankle.z - last.z + s.length / 200)) }
                last = ankle
            }
            XCTAssertEqual(lowest, 0.08, accuracy: 0.02, "\(m) neither floats nor sinks")
            XCTAssertLessThan(slides.reduce(0, +), 0.05, "\(m): the foot on the ground slides \(slides.reduce(0, +)) m")
        }
        let still = fit.body(library.waiting("passeio", at: 3))
        XCTAssertGreaterThan(still.pelvis.y, 0.88, "he stands on straight legs")
    }
}

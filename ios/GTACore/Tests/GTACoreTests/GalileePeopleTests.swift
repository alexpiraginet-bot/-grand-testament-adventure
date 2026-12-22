import Foundation
import XCTest
@testable import GTACore

private struct Traffic: Decodable {
    struct Sample: Decodable { let frame, active: Int; let hero: [Double]; let near: [[Double]] }
    struct Watch: Decodable { let name: String; let road, from, seconds: Int; let square: [Double]; let speed: Double; let samples: [Sample] }
    let total, first, travelling: Int
    let people: [[Double]]
    let watches: [Watch]
}

/// Who lives in the towns around the lake, and who is on the roads between them.
final class GalileePeopleTests: XCTestCase {
    private static let reference = try! JSONDecoder().decode(Traffic.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/galilee-people.json"))
    private let purposes: [Purpose] = [.vendor, .shopper, .traveller, .neighbour, .conversation, .shore]
    private let gestures: [Gesture] = [.idle, .greet, .serve, .carry, .work, .pardon]

    func testTheTownsHaveTheSamePeople() {
        let reference = Self.reference, crowd = StreetCrowd(region: Lake.plan), people = crowd.people
        XCTAssertEqual(people.count, reference.total)
        XCTAssertEqual(people.filter(\.loop).count, reference.travelling)
        XCTAssertEqual(people.first(where: \.loop)?.id, reference.first)
        for e in reference.people {
            let r = people[Int(e[0])], what = "person \(r.id)"
            let who: [Int] = [r.id, r.model, r.palette, r.occupation, purposes.firstIndex(of: r.purpose)!, r.station?.id ?? -1, r.partner ?? -1, r.travellingWith ?? -1, r.loop ? 1 : 0, r.route.count]
            XCTAssertEqual(who, e[0..<10].map { Int($0) }, what)
            for (a, b) in zip([r.pos.x, r.pos.z, r.y, r.heading, r.height, r.build, r.phase, r.pace, r.stride], e[10...]) { near(a, b, 1e-3, what) }
        }
    }

    func testTravellersPassAsInTheOriginalOverMinutes() {
        for w in Self.reference.watches {
            let crowd = StreetCrowd(region: Lake.plan), line = w.road < 0 ? [Vec2(w.square[0], w.square[1])] : Lake.galilee.roads[w.road].points, dt = 1.0 / 20
            var i = w.from, p = line[i], samples = w.samples[...]
            crowd.update(player: p, dt: 0)
            for frame in 1...(w.seconds * 20) {
                var left = w.speed * dt
                while left > 1e-9 && i + 1 < line.count {
                    let q = line[i + 1], d = distance(p, q)
                    if d <= left { (p, i, left) = (q, i + 1, left - d) } else { (p, left) = (Vec2(p.x + (q.x - p.x) * left / d, p.z + (q.z - p.z) * left / d), 0) }
                }
                crowd.update(player: p, dt: dt, eye: p)
                guard let e = samples.first, e.frame == frame else { continue }
                samples.removeFirst()
                let what = "\(w.name) frame \(frame)"
                near(p, Vec2(e.hero[0], e.hero[1]), 1e-3, what)
                // The stalls of a square stand on a circle, so the order of equal distances says nothing.
                let shown = crowd.near.sorted { $0.id < $1.id }, original = e.near.sorted { $0[0] < $1[0] }
                XCTAssertEqual(shown.map(\.id), original.map { Int($0[0]) }, what)
                for (r, v) in zip(shown, original) {
                    let who = "\(what) person \(r.id)"
                    near(r.pos, Vec2(v[1], v[2]), 3e-3, who)
                    near(r.y, v[3], 3e-3, who)
                    // At the end of a path he turns by exactly half a circle, and the last digit decides to which side.
                    if r.speed > 0.05 { near((r.heading - v[4]).remainder(dividingBy: 2 * .pi), 0, 1e-2, who + " heading") }
                    near(r.speed, v[5], 6e-3, who + " speed")
                    XCTAssertEqual([gestures.firstIndex(of: r.gesture)!, r.lod], [Int(v[6]), Int(v[7])], who)
                }
            }
            XCTAssert(samples.isEmpty, w.name)
        }
    }
}

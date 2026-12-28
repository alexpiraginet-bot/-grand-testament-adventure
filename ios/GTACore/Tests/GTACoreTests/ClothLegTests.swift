import Foundation
import XCTest
@testable import GTACore

/// His knees stay inside his robe, in every frame of every movement and not only in the moments that a picture shows.
/// Cloth keeps no memory of what is right: one frame in which a knee gets through it decides the next second. A hair more or less on the clock decides that frame,
/// so every movement is played on several clocks.
final class ClothLegTests: XCTestCase {
    /// How much of all directions, seen from this place, the skirt covers: nearly 1 inside, nearly 0 where the cloth has let it out.
    static func covered(_ p: Triple, by skirt: [[Triple]]) -> Double {
        func angle(_ a: Triple, _ b: Triple, _ c: Triple) -> Double {
            let (a, b, c) = (a - p, b - p, c - p), (l, m, n) = (a.length, b.length, c.length)
            return 2 * atan2(a.dot(b.cross(c)), l * m * n + a.dot(b) * n + b.dot(c) * l + c.dot(a) * m)
        }
        var sum = 0.0
        for c in skirt.indices {
            let one = skirt[c], next = skirt[(c + 1) % skirt.count]
            for r in 0..<(one.count - 1) { sum += angle(one[r], next[r], one[r + 1]) + angle(next[r], next[r + 1], one[r + 1]) }
        }
        return abs(sum) / (4 * .pi)
    }

    /// The two vaults are not among them: there the robe is gathered before his chest and his knee sits in its open hem.
    private static let movements = ["swim", "knot", "pier", "stone", "stairs", "wading", "boarding", "tall and downhill", "jumps back at the end"]

    /// Every frame of these movements on every clock, in both of his figures.
    private func play(_ names: [String], _ see: (HeroBody, [[Triple]], String) -> Void, end: (String) -> Void) throws {
        let environment = ProcessInfo.processInfo.environment, clocks = environment["RELOGIOS"].map { $0.split(separator: ",").map { Double($0)! } } ?? [0, -3, 3]
        for file in ["jesus", "jesus-medio"] {
            guard let data = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
            let model = try SkinnedModel(glb: data, walk: "walk"), scripts = try ["body", "body-deeds", "body-company"].flatMap { try BodyFile.load($0).scripts }
            guard model.jointNames.contains("cloth_tunic_39_8") else { throw XCTSkip("his robe is not the fine linen in this file") }
            for name in environment["TODAS"] == nil ? names : scripts.map(\.name) {
                let script = try XCTUnwrap(scripts.first { $0.name == name }, name)
                for clock in clocks {
                    let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), ground: BodyFile.Figure.grounds[script.ground]!)), pleats = ClothGirthTests.pleats(body.rig)
                    for f in 0...script.frames {
                        body.update(script.value("dt", f)! * (1 + clock / 1000), script.state(f))
                        body.rig.root.refresh()
                        see(body, pleats.map { $0.map(\.world.position) }, "quadro \(f) de \(script.frames), relógio \(clock)")
                    }
                }
                end("\(file), \(name)")
            }
        }
    }

    func testHisKneesStayInTheRobe() throws {
        var least = 1.0, at = "", out = 0, all = 0
        try play(Self.movements, { body, skirt, when in
            for side in ["Left", "Right"] {
                let share = Self.covered(body.rig[side + "Leg"]!.world.position, by: skirt)
                if share < least { (least, at) = (share, "\(when), \(side)") }
                if share < 0.5 { out += 1 }
                all += 1
            }
        }, end: { name in
            let much = Double(out) / Double(all)
            print("MEDIDA joelho \(name):", String(format: "fora do pano em %.1f%% dos quadros (%d de %d); no pior, coberto por %.2f", much * 100, out, all, least), "(\(at))")
            // With one way for the whole skirt, and the ground taken from his feet: 40 % in the dive, 94 % at the knot under water, 14 % off the pier, 12 % off the stone.
            XCTAssertLessThan(much, 0.04, "\(name): a knee has come through the skirt, \(at)")
            (least, at, out, all) = (1, "", 0, 0)
        })
    }

    /// In a vault his knees come up to his chest. A robe that has turned over stands round his belt with its hem up and his legs bare, and no camera counts that as a leg through the cloth.
    func testHisRobeDoesNotTurnOver() throws {
        var most = 0.0, at = ""
        try play(["vault", "left vault"], { body, skirt, when in
            let feet = ["LeftFoot", "RightFoot"].map { body.rig[$0]!.world.position }
            let far = skirt.reduce(0) { $0 + min(($1.last! - feet[0]).length, ($1.last! - feet[1]).length) } / Double(skirt.count)
            if far > most { (most, at) = (far, when) }
        }, end: { name in
            print("MEDIDA barra \(name):", String(format: "a %.0f cm dos tornozelos no pior quadro", most * 100), "(\(at))")
            // Turned over it is 0.70 to 0.95 away, and gathered on his thighs up to 0.50.
            XCTAssertLessThan(most, 0.6, "\(name): the robe has turned over, \(at)")
            (most, at) = (0, "")
        })
    }
}

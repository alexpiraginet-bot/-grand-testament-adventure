// What he does of himself wherever he stands: pray, bless and sit down. Measured on his body and on the people of the street.
import Foundation
import XCTest
@testable import GTACore

final class FreeGesturesTests: XCTestCase {
    /// An open place by the houses, with people round about.
    private static let square = Vec2(-3.6, 77)

    private func player(_ memory: PhoneMemory = PhoneMemory(), at: Vec2 = square, resume: Bool = false) throws -> WayPlayer {
        let p = try WayPlayer(memory: memory, at: at, heading: 3, resume: resume, missions: MissionPlayer.book())
        p.run(1)
        return p
    }
    /// Beside somebody of the street who can see him, where he could also sit down.
    private func besideSomebody(_ p: WayPlayer, walks: Bool? = nil) throws -> Resident {
        let g = p.g, crowd = try XCTUnwrap(g.people?.crowd)
        for _ in 0..<120 {
            for r in crowd.near.prefix(30) where r !== crowd.guide.actor && r.heed == 0 && (walks.map { $0 == (r.speed > 0.5) } ?? true) {
                for k in 0..<8 {
                    let a = Double(k) * .pi / 4, q = Vec2(r.pos.x + cos(a) * 2.4, r.pos.z + sin(a) * 2.4)
                    guard g.isFirm(q), g.world.physics.clearLine(q, r.pos), abs(g.world.floor(q.x, q.z) - r.y) < 0.4 else { continue }
                    g.put(at: q, heading: heading(from: q, to: r.pos))
                    p.run(1.0 / 30)
                    if g.gestures.refusal(.sit) == nil { return r }
                }
            }
            p.run(0.5)
        }
        throw XCTSkip("nobody comes by here")
    }

    // MARK: The posture

    private struct Posture { var lean = 0.0, back = 0.0, hips = 0.0, feet = 0.0 }
    /// How far his head is from over his hips, how much the back is bent, and how high hips and feet are over the ground.
    private func posture(_ g: GameSimulation) throws -> Posture {
        guard let rig = g.body?.rig else { throw XCTSkip("the private hero was not imported") }
        func at(_ name: String) throws -> Triple { try XCTUnwrap(rig[name]).livePosition }
        let head = try at("Head"), hips = try at("Hips"), chest = try at("Spine2")
        let line = (head - hips).unit, middle = chest - hips
        return Posture(lean: hypot(head.x - hips.x, head.z - hips.z), back: (middle - line * middle.dot(line)).length, hips: hips.y - g.motion.y,
                       feet: min(try at("LeftFoot").y, try at("RightFoot").y) - g.motion.y)
    }

    /// From the first to the last frame of each gesture his back is long and upright.
    func testHeIsUprightAllTheWay() throws {
        for list: [FreeGesture] in [[.pray], [.bless], [.sit], [.sit, .pray], [.sit, .bless]] {
            let p = try player()
            var worst = Posture()
            p.each = { [unowned p] in
                guard let now = try? self.posture(p.g) else { return }
                worst.lean = max(worst.lean, now.lean); worst.back = max(worst.back, now.back)
            }
            _ = try posture(p.g)
            for g in list { p.run(2.6, gesture: g) }
            XCTAssertTrue(p.g.gestures.isActive, "\(list)")
            p.run(1.4, stick: Vec2(0, 1))
            XCTAssertLessThan(worst.lean, 0.16, "\(list): his head is not over his hips")
            XCTAssertLessThan(worst.back, 0.09, "\(list): his back is bent")
        }
    }

    // MARK: Prayer

    func testWherePrayerIsTheStreetGrowsQuietAndTheGospelIsHeard() throws {
        let p = try player(), g = p.g
        func eye() -> (far: Double, high: Double) { let c = g.camera(portrait: true); return (hypot(c.eye.x - g.hero.pos.x, c.eye.z - g.hero.pos.z), c.eye.y - g.motion.y) }
        p.run(2)
        let before = eye()
        XCTAssertEqual(g.senses.hush, 0)
        XCTAssertNil(g.gestures.verse)
        p.run(3, gesture: .pray)
        XCTAssertGreaterThan(g.senses.hush, 0.5)
        XCTAssertNil(g.gestures.verse, "the words come after a moment of silence")
        XCTAssertTrue(p.run(2) { g.gestures.verse != nil })
        let text = try XCTUnwrap(MissionPlayer.book().first { $0.passage.versiculos["Mark.1.35"] != nil }).passage.line("Mark.1.35")
        XCTAssertEqual(g.gestures.verse, text)
        XCTAssertTrue(text.ref.contains("1:35"), text.ref)
        p.run(1.5)
        let near = eye()
        XCTAssertLessThan(near.far, before.far * 0.95)
        XCTAssertLessThan(near.high, before.high - 0.1)
        // It lasts as long as he stays, and it is over as soon as he walks.
        p.run(20)
        XCTAssertTrue(g.gestures.isOn(.pray))
        p.run(1.4, stick: Vec2(0, 1))
        XCTAssertNil(g.gestures.act)
        p.run(2)
        XCTAssertEqual(g.senses.hush, 0)
        // The next prayer has the other passage of Mark.
        p.run(4.5, gesture: .pray)
        XCTAssertNotNil(g.gestures.verse)
        XCTAssertNotEqual(g.gestures.verse, text)
    }

    func testPeopleNearHimFallSilentWithRespect() throws {
        let p = try player(), r = try besideSomebody(p, walks: true), g = p.g, crowd = try XCTUnwrap(g.people?.crowd)
        p.run(3.5, gesture: .pray)
        XCTAssertTrue(g.gestures.witnesses.contains(r.id), "\(g.gestures.witnesses)")
        XCTAssertLessThanOrEqual(g.gestures.witnesses.count, crowd.activity.witnesses)
        XCTAssertLessThan(r.speed, 0.05, "he walks on")
        XCTAssertGreaterThan(r.bow, 0.5)
        // Nobody stands there for ever.
        XCTAssertTrue(p.run(25) { r.heed == 0 && r.bow == 0 })
        XCTAssertTrue(p.run(8) { r.speed > 0.3 }, "he never goes on")
    }

    // MARK: Blessing

    func testWhoIsBlessedTurnsAnswersAndRemembersIt() throws {
        let memory = PhoneMemory(), p = try player(memory), r = try besideSomebody(p), g = p.g
        // Not over his shoulder: he turns to him first.
        g.hero.heading += 2.5
        p.run(1.0 / 30, gesture: .bless)
        XCTAssertTrue(p.run(4) { g.talk.current.map { FreeGestures.Words.answers.contains($0.text) } ?? false }, p.where)
        let first = try XCTUnwrap(g.gestures.witnesses.first), who = try XCTUnwrap(g.people?.crowd.people[first])
        XCTAssertLessThan(abs(turnBetween(g.hero.heading, heading(from: g.hero.pos, to: who.pos))), 0.45)
        XCTAssertLessThan(abs(turnBetween(who.heading, heading(from: who.pos, to: g.hero.pos))), 0.5, "whoever is blessed looks at him")
        XCTAssertTrue(g.gestures.witnesses.contains(r.id))
        XCTAssertTrue(p.run(4) { g.gestures.act == nil }, "a blessing ends by itself")
        XCTAssertEqual(g.life.bag.bread, 0)
        // He greets him by it, today and after the phone was closed.
        XCTAssertTrue(FreeGestures.Words.today.contains(try XCTUnwrap(g.gestures.greeting(who))))
        let again = try player(memory), same = try XCTUnwrap(again.g.people?.crowd.people[first])
        let words = [again.g.gestures.greeting(same), again.g.gestures.greeting(same)].compactMap { $0 }
        XCTAssertEqual(words.count, 1, "every second time he has something else to say")
        let other = try XCTUnwrap(again.g.people?.crowd.people.first { r in !g.gestures.witnesses.contains(r.id) && again.g.gestures.greeting(r) == nil })
        XCTAssertNil(again.g.gestures.greeting(other))
    }

    /// Later he comes up to him with it, without being asked.
    func testHeIsGreetedByWhomHeBlessed() throws {
        let p = try player(), r = try besideSomebody(p), g = p.g
        p.run(5.5, gesture: .bless)
        XCTAssertTrue(g.gestures.witnesses.isEmpty)
        var heard: String?
        p.each = { [unowned p] in if let t = p.g.talk.current?.text, FreeGestures.Words.today.contains(t) { heard = t } }
        for _ in 0..<40 where heard == nil {
            let at = r.pos
            if let k = (0..<8).first(where: { k in let a = Double(k) * .pi / 4; return g.isFirm(Vec2(at.x + cos(a) * 1.5, at.z + sin(a) * 1.5)) }) {
                let a = Double(k) * .pi / 4
                g.put(at: Vec2(at.x + cos(a) * 1.5, at.z + sin(a) * 1.5), heading: 0)
            }
            p.run(3)
        }
        XCTAssertNotNil(heard)
    }

    // MARK: Sitting

    func testHeSitsOnTheGroundAndGetsUpByWalking() throws {
        let p = try player(), g = p.g
        XCTAssertNil(g.gestures.refusal(.sit))
        let at = g.hero.pos, high = g.camera(portrait: true).eye.y
        var told: [String] = []
        p.each = { [unowned p] in told += p.g.deeds.map(\.id) }
        p.run(3, gesture: .sit)
        XCTAssertEqual(told, ["gesture:sentar"], "heard once")
        XCTAssertFalse(deedCues("gesture:sentar").isEmpty)
        XCTAssertEqual(g.gestures.seat, 1)
        XCTAssertLessThan(distance(g.hero.pos, at), 0.02)
        XCTAssertLessThan(g.camera(portrait: true).eye.y, high - 0.3)
        if g.body != nil {
            let now = try posture(g)
            XCTAssertEqual(now.hips, 0.125, accuracy: 0.03)
            XCTAssertGreaterThan(now.feet, 0.02, "a foot in the ground")
            XCTAssertLessThan(now.feet, 0.12, "a foot in the air")
        }
        XCTAssertEqual(g.jumpLabel, "Levantar")
        // His hands are free for a blessing while he sits, and he stays where he is.
        p.run(2, gesture: .bless)
        XCTAssertEqual(g.gestures.act, .bless)
        XCTAssertEqual(g.gestures.seat, 1)
        // First he stands, then he goes.
        p.run(0.3, stick: Vec2(0, 1))
        XCTAssertLessThan(distance(g.hero.pos, at), 0.03)
        XCTAssertTrue(p.run(2, stick: Vec2(0, 1)) { g.gestures.seat == 0 && distance(g.hero.pos, at) > 0.4 })
        XCTAssertFalse(g.gestures.isActive)
    }

    /// Stiff as in the saddle the robe stood over his knees like a cushion, went far ahead of his feet and hid his hands.
    func testTheRobeLiesOnHisKneesAndHangsAgain() throws {
        let p = try player(), g = p.g
        guard let rig = g.body?.rig else { throw XCTSkip("the private hero was not imported") }
        let skirt = rig.joints.filter { $0.name.hasPrefix("cloth_tunic") }
        guard !skirt.isEmpty, let row = skirt.compactMap({ Int($0.name.split(separator: "_").last!) }).max() else { throw XCTSkip("no woven robe") }
        let hem = skirt.filter { $0.name.hasSuffix("_\(row)") }
        func high() -> Double { hem.map { $0.livePosition.y - g.motion.y }.reduce(0, +) / Double(hem.count) }
        let before = high()
        p.run(4, gesture: .sit)
        let feet = try ["LeftFoot", "RightFoot"].map { try XCTUnwrap(rig[$0]).livePosition }, hips = try XCTUnwrap(rig["Hips"]).livePosition
        let out = hem.map { hypot($0.livePosition.x - hips.x, $0.livePosition.z - hips.z) }.max()!, reach = feet.map { hypot($0.x - hips.x, $0.z - hips.z) }.max()!
        XCTAssertLessThan(out, reach + 0.27, "the hem goes far ahead of his feet")
        for side in ["Left", "Right"] {
            let knee = try XCTUnwrap(rig[side + "Leg"]).livePosition, hand = try XCTUnwrap(rig[side + "Hand"]).livePosition
            XCTAssertLessThan(distance(Vec2(hand.x, hand.z), Vec2(knee.x, knee.z)), 0.22, "his palm is on the thigh")
            let over = skirt.map(\.livePosition).filter { hypot($0.x - hand.x, $0.z - hand.z) < 0.09 }.map { $0.y - hand.y }.max() ?? -1
            XCTAssertLessThan(over, 0.035, "the robe hides his hand")
        }
        p.run(4, stick: Vec2(0, 1))
        p.run(3)
        XCTAssertEqual(high(), before, accuracy: 0.05, "the hem hangs as it did")
    }

    func testHeSitsOnlyOnFirmAndEvenGround() throws {
        let p = try player(), g = p.g
        var why: Set<String> = []
        for r in g.world.homes.prefix(30) {
            for k in 0..<12 {
                let a = Double(k) * .pi / 6, q = Vec2(r.plan.x + cos(a) * 4.6, r.plan.z + sin(a) * 4.6)
                guard g.isFirm(q) else { continue }
                g.put(at: q, heading: 0)
                p.run(1.0 / 30)
                if let no = g.gestures.refusal(.sit) { why.insert(no); p.run(0.2, gesture: .sit); XCTAssertFalse(g.gestures.isSeated); XCTAssertTrue(p.notices.contains(no)) }
            }
        }
        XCTAssertTrue(why.contains("O chão aqui não é plano.") || why.contains("Aqui não há espaço para se sentar."), "\(why)")
    }

    // MARK: What stands in the way

    func testTheMissionHasHisHands() throws {
        let p = try MissionPlayer("mc-sogra", step: 4), g = p.g
        XCTAssertEqual(p.play.step.tipo, .levantar)
        for f in FreeGesture.known { XCTAssertNotNil(g.gestures.refusal(f), "\(f)") }
        var input = GameInput()
        input.gesture = .pray
        g.update(1.0 / 30, input, now: 1)
        XCTAssertFalse(g.gestures.isActive)
        XCTAssertNil(g.gestures.verse)
    }

    func testAMissionThatBeginsEndsTheGesture() throws {
        let p = try player(), g = p.g
        p.run(3, gesture: .sit)
        p.run(2, gesture: .pray)
        XCTAssertTrue(g.gestures.isSeated)
        XCTAssertTrue(g.playEpisode("mc-sogra"))
        p.run(2.5)
        XCTAssertFalse(g.gestures.isSeated && g.gestures.refusal(.sit) != nil)
        XCTAssertEqual(g.gestures.stillness, 0)
    }

    /// In the water there is no gesture, and one that goes on is over.
    func testNotInTheWater() throws {
        let p = try player(at: Vec2(-3.6, 77)), g = p.g
        p.run(2, gesture: .pray)
        XCTAssertTrue(g.gestures.isOn(.pray))
        let lake = try XCTUnwrap((0..<400).lazy.map { Vec2(Self.square.x, Self.square.z + Double($0)) }.first { g.world.floor($0.x, $0.z) < -0.6 })
        g.put(at: lake, heading: 0)
        p.run(0.5)
        XCTAssertFalse(g.gestures.isActive)
        XCTAssertEqual(g.gestures.refusal(.pray), "Saia da água primeiro.", "at \(g.hero.pos) of \(lake), floor \(g.world.floor(lake.x, lake.z)), y \(g.motion.y), depth \(g.motion.depth)")
        p.run(0.5, gesture: .sit)
        XCTAssertFalse(g.gestures.isActive)
    }

    func testWithAJarInHisArmsOrOnTheDonkeyHeCannot() throws {
        let p = try player(), g = p.g, work = try XCTUnwrap(g.handwork), table = work.bench.tables[0]
        let jar = try XCTUnwrap(work.bench.items.first { $0.kind == .jar && $0.table == 0 })
        g.put(at: table.approach, heading: heading(from: table.approach, to: jar.place))
        p.run(1.5, gesture: .bless)
        XCTAssertTrue(g.gestures.isActive)
        XCTAssertTrue(p.press("Pegar jarro"))
        p.run(0.8)
        XCTAssertTrue(g.carrying)
        XCTAssertFalse(g.gestures.isActive, "he blesses with a jar in his arms")
        for f in FreeGesture.known { XCTAssertEqual(g.gestures.refusal(f), "Suas mãos estão ocupadas.") }
        p.run(0.3, gesture: .pray)
        XCTAssertFalse(g.gestures.isActive)
        XCTAssertTrue(p.notices.contains("Suas mãos estão ocupadas."), "\(p.notices)")
        g.hero.heading += .pi
        XCTAssertTrue(p.press("Pôr no chão"))
        p.run(1)
        XCTAssertNil(g.gestures.refusal(.pray))

        let animals = try XCTUnwrap(g.animals), donkey = try XCTUnwrap(animals.visible.first { $0.kind == .donkey }), side = Vec2(cos(donkey.heading), sin(donkey.heading))
        let beside = try XCTUnwrap([1.0, -1.0].map { Vec2(donkey.pos.x + side.x * 1.15 * $0, donkey.pos.z + side.z * 1.15 * $0) }.first { g.canStand($0) })
        g.put(at: beside, heading: heading(from: beside, to: donkey.pos))
        p.run(0.1)
        XCTAssertTrue(p.press("Montar jumento"))
        p.run(4)
        XCTAssertTrue(animals.trip.isActive)
        for f in FreeGesture.known { XCTAssertEqual(g.gestures.refusal(f), "Desça do jumento primeiro.") }
    }

    /// Who is led on along the way gets up first, and the way goes on.
    func testTheWayTakesHimFromTheGround() throws {
        let p = try player(), g = p.g
        p.run(3, gesture: .sit)
        g.pin = MapPin(at: try XCTUnwrap(g.world.homes.map(\.plan).map { Vec2($0.x, $0.z) }.max { distance($0, g.hero.pos) < distance($1, g.hero.pos) }), label: "Longe daqui")
        XCTAssertTrue(p.run(20) { g.canFollow }, "\(g.walkBlock ?? "no way")")
        XCTAssertTrue(g.followPath())
        let at = g.hero.pos
        p.each = { [unowned p] in if p.g.gestures.seat > 0.1 { XCTAssertLessThan(distance(p.g.hero.pos, at), 0.02, "he slides along the ground") } }
        XCTAssertTrue(p.run(12) { g.gestures.seat == 0 && distance(g.hero.pos, at) > 2 }, "\(g.gestures.seat), \(distance(g.hero.pos, at)) m, \(g.cruise.status)")
        XCTAssertFalse(g.gestures.isActive)
    }

    // MARK: The buttons

    func testTheFanLeavesEveryOtherButtonFree() {
        for (w, h, wide) in [(375.0, 667.0, false), (402, 778, false), (440, 860, false), (667, 375, true), (750, 382, true), (956 - 124, 420, true)] {
            let l = PanelLayout(width: w, height: h, isWide: wide), name = "\(w)×\(h)"
            XCTAssertEqual(l.fan.count, FreeGesture.allCases.count)
            XCTAssertEqual(l.controls.filter { $0 == l.gesture }.count, 1)
            for c in l.controls where c != l.gesture { XCTAssertFalse(l.gesture.meets(c), "\(name) \(c)") }
            for part in [l.map, l.progress, l.words] { XCTAssertFalse(l.gesture.meets(part), "\(name) \(part)") }
            for (i, f) in l.fan.enumerated() {
                XCTAssert(f.width >= 44 && f.height >= 44, name)
                XCTAssert(f.x >= 0 && f.y >= 0 && f.x + f.width <= w && f.y + f.height <= h, "\(name) \(f)")
                for c in l.controls { XCTAssertFalse(f.meets(c), "\(name) \(i) \(f) \(c)") }
                for o in l.fan[(i + 1)...] { XCTAssertFalse(f.meets(o), name) }
            }
            // On its side the captions stay between the stick and the button.
            if wide { XCTAssertGreaterThan(w - 16 - 134 - 16 - l.speechEnd, 280, name) }
        }
    }

    func testEveryGestureHasItsNameAndNobodyPromisesAnything() {
        XCTAssertEqual(Set(FreeGesture.allCases.map(\.label)).count, FreeGesture.allCases.count)
        XCTAssertEqual(FreeGesture.known, [.pray, .bless, .sit])
    }
}

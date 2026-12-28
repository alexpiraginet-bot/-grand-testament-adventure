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

    /// Before somebody who can take the bread or come along.
    private func toSomebodyFree(_ p: WayPlayer, _ what: FreeGesture) throws {
        let g = p.g, people = try XCTUnwrap(g.people)
        for _ in 0..<120 {
            for r in people.crowd.near.prefix(30) where people.circle.isFree(r, hour: people.hour) && distance(r.pos, g.hero.pos) < 6 {
                g.put(at: g.hero.pos, heading: heading(from: g.hero.pos, to: r.pos))
                if g.gestures.refusal(what) == nil { return }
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
        for list: [FreeGesture] in [[.pray], [.bless], [.sit], [.sit, .pray], [.sit, .bless], [.teach], [.sit, .teach], [.breakBread], [.call]] {
            let p = try player()
            p.g.life.bag.bread = 1
            if let last = list.last, last == .breakBread || last == .call { try toSomebodyFree(p, last) }
            var worst = Posture()
            p.each = { [unowned p] in
                guard let now = try? self.posture(p.g) else { return }
                worst.lean = max(worst.lean, now.lean); worst.back = max(worst.back, now.back)
            }
            _ = try posture(p.g)
            for g in list { p.run(2.6, gesture: g) }
            XCTAssertTrue(p.g.gestures.isActive, "\(list)")
            if list == [.breakBread] { p.run(7) }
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
        XCTAssertEqual(g.heroSeated, 0)
        let at = g.hero.pos, high = g.camera(portrait: true).eye.y
        var told: [String] = []
        p.each = { [unowned p] in told += p.g.deeds.map(\.id) }
        p.run(3, gesture: .sit)
        XCTAssertEqual(told, ["gesture:sentar"], "heard once")
        XCTAssertEqual(g.heroSeated, 1)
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
        XCTAssertEqual(g.heroSeated, 0, "at a walk his calves are seen")
        XCTAssertFalse(g.gestures.isActive)
    }

    /// Firm and wide as in the saddle the robe stood over his knees like a cushion and hid his hands. As narrow as on his feet, a bare knee came through it.
    func testTheRobeLiesOnHisKneesAndHangsAgain() throws {
        guard let glb = try? Repo.data("ios/PrivateAssets/jesus-medio.glb") else { throw XCTSkip("no private model here") }
        let model = try SkinnedModel(glb: glb, walk: "walk"), names = model.makeRig().joints.map(\.name), legs = model.joints.map { names[$0].hasSuffix("Leg") || names[$0].hasSuffix("Foot") || names[$0].contains("Toe") }, hands = model.joints.map { names[$0].contains("Hand") }
        for turned in [0, 2.9, 4.4] {
            let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), ground: { _, _ in 0 })), rig = body.rig
            let skirt = rig.joints.filter { $0.name.hasPrefix("cloth_tunic") }, row = try XCTUnwrap(skirt.compactMap { Int($0.name.split(separator: "_").last!) }.max()), hem = skirt.filter { $0.name.hasSuffix("_\(row)") }
            var s = HeroPoseState(), seat = 0.0
            s.heading = turned
            func run(_ seconds: Double, to goal: Double) {
                for _ in 0..<Int(seconds * 30) {
                    seat = goal > seat ? min(goal, seat + 1.0 / 30 / FreeGestures.down) : max(goal, seat - 1.0 / 30 / FreeGestures.up)
                    s.grounded = ease(seat)
                    body.update(1.0 / 30, s)
                    rig.root.refresh()
                }
            }
            func high() -> Double { hem.map(\.livePosition.y).reduce(0, +) / Double(hem.count) }
            run(1, to: 0)
            let before = high()
            run(4, to: 1)
            for side in ["Left", "Right"] {
                let knee = try XCTUnwrap(rig[side + "Leg"]).livePosition, hand = try XCTUnwrap(rig[side + "Hand"]).livePosition
                XCTAssertLessThan(hypot(hand.x - knee.x, hand.z - knee.z), 0.22, "his palm is on the thigh")
            }
            let shown = model.jointMatrices(of: rig, seenFrom: Placement(position: Triple(), turn: Rotation3(yaw: -turned)))
            print("MEDIDA sentado pernas", inSight(model, legs, shown), "sem esconder", inSight(model, legs, shown, seated: 0), "maos", inSight(model, hands, shown))
            XCTAssertLessThan(inSight(model, legs, shown), 40, "a leg or a foot comes through the robe, he looks to \(turned)")
            XCTAssertGreaterThan(inSight(model, hands, shown), 1600, "the robe hides his hands, he looks to \(turned)")
            run(2.5, to: 0)
            XCTAssertEqual(high(), before, accuracy: 0.03, "the hem hangs as it did")
        }
    }

    /// Cloth is never the same twice: with another heading or another frame rate another fold slips. So his way to the ground and back is looked at in several, as it is drawn.
    func testNoShinShowsOnTheWayDownAndUp() throws {
        guard let glb = try? Repo.data("ios/PrivateAssets/jesus-medio.glb") else { throw XCTSkip("no private model here") }
        let model = try SkinnedModel(glb: glb, walk: "walk"), bind = model.makeRig(), names = bind.joints.map(\.name), legs = model.joints.map { names[$0].hasSuffix("Leg") }
        bind.root.refresh()
        // His ankles may be seen when the hem lifts, as at a walk.
        let knee = try XCTUnwrap(bind["LeftLeg"]).world.position.y, foot = try XCTUnwrap(bind["LeftFoot"]).world.position.y, places = model.jointMatrices(of: bind)
        let isHigh = model.vertices.map { Double(SkinnedModel.skin($0, places).y) > foot + (knee - foot) * 0.3 }
        XCTAssertEqual(model.count(seated: 0), model.hair)
        XCTAssertLessThan(model.count(seated: 0.5), model.hair, "his shins are not known")
        XCTAssertLessThan(model.count(seated: 1), model.count(seated: 0.5), "his feet are not known")
        XCTAssertGreaterThan(model.count(seated: 1), model.hair * 3 / 4, "more than his legs would be missing")
        var shown = 0
        for (hz, turned) in [(60.0, 0.0), (60, 2.9), (30, 0), (30, 2.9), (30, 4.4), (120, 1.3)] {
            let body = try XCTUnwrap(HeroBody(model, bearing: .command, hasWeight: true, walks: Walks.library.get(), ground: { _, _ in 0 }))
            var s = HeroPoseState(), seat = 0.0, most = 0, whole = 0
            s.heading = turned
            for f in 0..<Int(5.4 * hz) {
                let t = Double(f) / hz
                if t > 1, t < 4 { seat = min(1, seat + 1 / hz / FreeGestures.down) } else if t >= 4 { seat = max(0, seat - 1 / hz / FreeGestures.up) }
                s.grounded = ease(seat)
                body.update(1 / hz, s)
                guard f % Int(hz / 15) == 0, t > 1 else { continue }
                body.rig.root.refresh()
                let now = model.jointMatrices(of: body.rig, seenFrom: Placement(position: Triple(), turn: Rotation3(yaw: -turned)))
                most = max(most, inSight(model, legs, now, only: isHigh, seated: s.grounded))
                whole = max(whole, inSight(model, legs, now, only: isHigh, seated: 0))
            }
            print("MEDIDA pernas no caminho", hz, turned, most, "sem esconder", whole)
            shown = max(shown, whole)
            XCTAssertLessThan(most, 20, "at \(hz) Hz, he looks to \(turned)")
        }
        XCTAssertGreaterThan(shown, 100, "the cloth covers them by itself now, and nothing has to be left out")
    }

    /// Every body that the levels of quality give him, or his legs would come through on some iPhones only.
    func testEveryBodyOfHisKnowsWhatHisRobeCovers() throws {
        for file in ["jesus", "jesus-medio", "jesus-4096"] {
            guard let glb = try? Repo.data("ios/PrivateAssets/\(file).glb") else { throw XCTSkip("no private model here") }
            let model = try SkinnedModel(glb: glb, walk: "walk"), all = model.count(seated: 0), way = model.count(seated: 0.5), down = model.count(seated: 1)
            print("MEDIDA corpo", file, all / 3, way / 3, down / 3, "triangulos")
            XCTAssertLessThan(way, all, file)
            XCTAssertLessThan(down, way, file)
        }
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

    func testWithAJarInHisArmsHeCannot() throws {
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
    }

    func testOnTheDonkeyHeCannot() throws {
        let p = try player(), g = p.g
        guard let animals = g.animals else { throw XCTSkip("no private donkey here") }
        let donkey = try XCTUnwrap(animals.visible.first { $0.kind == .donkey }), side = Vec2(cos(donkey.heading), sin(donkey.heading))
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

    /// The Mac photographed the open fan over "Bíblia Livre · Marcos 1:35". A verse is never seen without where it is written.
    func testTheOpenFanNeverCoversTheWords() {
        for (w, h, wide) in [(375.0, 647.0, false), (375, 667, false), (393, 759, false), (402, 778, false), (440, 860, false), (667, 375, true), (734, 372, true), (750, 382, true), (832, 419, true)] {
            let l = PanelLayout(width: w, height: h, isWide: wide), name = "\(w)×\(h)"
            for isChoosing in [false, true] {
                let side = l.captionSides(isChoosing: isChoosing), foot = l.captionFoot(isChoosing: isChoosing)
                // Upright the first lines belong to the task and the menu.
                let top = wide ? 16.0 : 106
                let words = PanelLayout.Box(x: 16 + side.left, y: top, width: w - 32 - side.left - side.right, height: h - 16 - foot - top)
                XCTAssertGreaterThan(words.height, wide ? 120 : 200, "\(name) \(isChoosing)")
                guard isChoosing else { if !wide { XCTAssertFalse(words.meets(l.map), name) }; continue }
                for f in l.fan { XCTAssertFalse(words.meets(f), "\(name): \(words) \(f)") }
                if wide {
                    XCTAssertGreaterThan(words.width, 500, name)
                    for c in l.controls { XCTAssertFalse(words.meets(c), "\(name): \(words) \(c)") }
                }
            }
        }
    }

    func testTheNameOfAGestureNeverBreaksInsideAWord() {
        XCTAssertEqual(FreeGesture.breakBread.lines, ["Repartir", "o pão"])
        for g in FreeGesture.allCases where g != .breakBread { XCTAssertEqual(g.lines, [g.label]) }
    }

    func testEveryGestureHasItsNameAndNobodyPromisesAnything() {
        XCTAssertEqual(Set(FreeGesture.allCases.map(\.label)).count, FreeGesture.allCases.count)
        XCTAssertEqual(FreeGesture.known, [.pray, .bless, .sit, .teach, .breakBread, .call])
        // His robe is torn open over the shins when he sits on the ground. This line changes on the day when a picture from the front shows it closed.
        XCTAssertEqual(FreeGesture.offered, [.pray, .bless, .teach, .breakBread, .call])
    }
}

/// So many squares of 5 mm of these parts of him, as he is drawn, are seen from the front, from both sides and from above. `above` leaves out what is lower, `without` takes other parts of him away.
func inSight(_ model: SkinnedModel, _ isPart: [Bool], _ m: [Mat4], only: [Bool]? = nil, above: Float = -.infinity, without: [Bool]? = nil, from: [Int] = [0, 1, 2, 3], seated: Double = 1) -> Int {
    let n = 460, points = model.vertices.map { SkinnedModel.skin($0, m) }
    let first = model.vertices.map { v in let w = [v.weights.x, v.weights.y, v.weights.z, v.weights.w]; return Int(v.joints[w.indices.max { w[$0] < w[$1] }!]) }
    let parts = first.map { isPart[$0] }, gone = without.map { w in first.map { w[$0] } }
    let views: [(Float3) -> (Float, Float, Float)] = [{ ($0.x + 1.15, $0.y + 0.1, -$0.z) }, { (1.1 - $0.z, $0.y + 0.1, $0.x) }, { (1.1 - $0.z, $0.y + 0.1, -$0.x) }, { ($0.x + 1.15, 1.1 - $0.z, $0.y) }]
    var seen = 0
    for view in from.map({ views[$0] }) {
        var depth = [Float](repeating: -.infinity, count: n * n), isShown = [Bool](repeating: false, count: n * n)
        // As the game draws him: what his robe leaves of the body, and all of his hair, which is the lid of his head for who looks from above.
        for f in Array(stride(from: 0, to: model.count(seated: seated), by: 3)) + Array(stride(from: model.hair, to: model.indices.count, by: 3)) {
            let k = (0..<3).map { Int(model.indices[f + $0]) }, c = k.map { view(points[$0]) }, x = c.map { $0.0 * 200 }, y = c.map { $0.1 * 200 }
            let area = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
            if let gone, k.filter({ gone[$0] }).count >= 2 { continue }
            guard abs(area) > 1e-6, x.min()! > 0, y.min()! > 0, x.max()! < Float(n - 1), y.max()! < Float(n - 1) else { continue }
            let isOne = k.filter { parts[$0] && only?[$0] != false && points[$0].y > above }.count >= 2
            for v in Int(y.min()!)...Int(y.max()! + 1) {
                for u in Int(x.min()!)...Int(x.max()! + 1) {
                    let a = ((y[1] - y[2]) * (Float(u) - x[2]) + (x[2] - x[1]) * (Float(v) - y[2])) / area, b = ((y[2] - y[0]) * (Float(u) - x[2]) + (x[0] - x[2]) * (Float(v) - y[2])) / area
                    guard a >= -0.01, b >= -0.01, a + b <= 1.01 else { continue }
                    let d = a * c[0].2 + b * c[1].2 + (1 - a - b) * c[2].2, i = v * n + u
                    if d > depth[i] { (depth[i], isShown[i]) = (d, isOne) }
                }
            }
        }
        seen += isShown.filter { $0 }.count
    }
    return seen
}

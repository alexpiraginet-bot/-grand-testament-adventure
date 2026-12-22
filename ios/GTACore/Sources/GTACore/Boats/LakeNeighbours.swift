// The people of the lake as the game meets them: who can be greeted from the water, the basket that one of them lost, and
// what the button and the panel say about both (the parts of src/main.ts for harbor.crew and harbor.carrier).
import Foundation

public final class LakeNeighbours {
    public let crew: FishingCrew
    let creel = Creel()
    private let lived: WorldRecord
    private var said: (line: SpokenLine, until: Double, fromWater: Bool)?
    private(set) var offer: CreelFavour.Offer?
    private(set) var sailor: FishingCrew.Person?
    /// The one who hears him can lend his boat, or have it back.
    private(set) var loan: FisherLoan.Offer?

    init(_ catalog: PersonCatalog, _ lived: WorldRecord) { (crew, self.lived) = (FishingCrew(catalog), lived) }

    var stage: WorldRecord.Stage? { lived.stage(CreelFavour.id) }
    var goal: CreelFavour.Goal? { CreelFavour.goal(stage, basket: creel.drift.point) }
    /// Something said over the water, while it is on screen.
    var spoken: SpokenLine? { said?.line }

    func clear() {
        said = nil
        creel.reset()
    }

    /// Before the button: the basket moves with the water and the boats, and old words go.
    func float(_ time: Double, _ dt: Double, _ fleet: [BoatPose], isWading: Bool, _ wave: BoatPose.Wave) {
        if let s = said, s.until <= time || s.fromWater && !isWading { said = nil }
        if stage == .accepted { creel.float(time, dt, { fleet.indices.contains($0) ? fleet[$0] : nil }, wave) }
    }

    /// What can be done here. `context` is nil when he has no hand or no word free.
    func look(_ context: CreelFavour.Context?, _ boats: FreeBoats?, time: Double) {
        (offer, sailor, loan) = (nil, nil, nil)
        guard var c = context, said == nil else { return }
        if stage == .accepted { c.basket = creel.drift.point } else { c.owner = crew.target(c.pos, time: time, errand: CreelFavour.owner) }
        offer = CreelFavour.offer(stage, c)
        if c.aboard { return }
        sailor = crew.target(c.pos, time: time)
        if offer == nil { loan = boats?.loan.offer(c.pos, owner: sailor, basket: stage) }
    }

    func greet(_ boat: Int, _ p: Vec2, time: Double) -> Bool {
        guard let line = crew.greet(boat, p, time: time) else { return false }
        said = (SpokenLine(speaker: "Pescador", text: line), time + 3.1, true)
        return true
    }

    /// The helm changes hands, if both are still there and still.
    func handOver(_ boat: Int, isReturn: Bool, _ boats: FreeBoats, _ p: Vec2, time: Double) -> Bool {
        guard let o = boats.loan.offer(p, owner: crew.target(p, time: time), basket: stage), o.boat == boat, o.isReturn == isReturn,
              let line = boats.handOver(o, { self.crew.acknowledge($0, p, time: time) }) else { return false }
        said = (SpokenLine(speaker: "Pescador", text: line), time + 3.2, false)
        return true
    }

    /// Nil when it was too late; false when it counts only for this visit.
    func help(_ step: CreelFavour.Step, _ context: CreelFavour.Context?, time: Double, now: Double) -> Bool? {
        guard var c = context else { return nil }
        if stage == .accepted { c.basket = creel.drift.point } else { c.owner = crew.target(c.pos, time: time, errand: CreelFavour.owner) }
        guard let reply = CreelFavour.use(stage, step, c), step == .pick || crew.acknowledge(CreelFavour.owner, c.pos, time: time) else { return nil }
        said = (reply.line, time + reply.seconds, false)
        return lived.reach(CreelFavour.id, reply.stage, now: now)
    }
}

/// The basket and its cord as they are drawn.
public struct CreelPicture: Equatable, Sendable {
    public var at: Point3
    public var turn: Rotation3
    public var hasStraps: Bool
    /// It lies in the boat of its owner and is drawn plain from afar.
    public var isHome: Bool
}

public struct LakeHint: Equatable, Sendable {
    public let title, message: String
    public let at: Vec2?
    /// Metres, nil when the mark on the map already says it.
    public let distance: Double?
}

extension GameSimulation {
    /// Where the map can point for the lost basket, from before he knows about it until it is back.
    public var favour: CreelFavour.Goal? { neighbours.flatMap { $0.stage == nil ? CreelFavour.lead : $0.goal } }

    /// What the panel says about the basket. During a mission it speaks only when he can already do something for it.
    var favourHint: LakeHint? {
        guard let n = neighbours, missions.phase == .play || missions.phase == .done, ride?.isActive != true || ride?.isManual == true,
              !motion.climbing else { return nil }
        let tracked = pin.map(CreelFavour.isPin) ?? false
        if pin != nil && !tracked { return nil }
        let help = n.offer.map { CreelFavour.hint($0, isShown: target?.action == .creel($0.step)) }
        if let g = n.goal {
            let d = distance(g.at, hero.pos)
            guard d < 130, missions.phase == .done || tracked || help != nil else { return nil }
            return LakeHint(title: g.objective, message: help ?? g.guidance, at: g.at, distance: tracked ? nil : d)
        }
        return help.map { LakeHint(title: "O cesto do pescador", message: $0, at: nil, distance: nil) }
    }
}

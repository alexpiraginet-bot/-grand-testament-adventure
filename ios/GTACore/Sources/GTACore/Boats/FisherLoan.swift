// A fisherman lends the helm of the boat where he works: port of src/fisher-loan.ts. It is a permission for one boat at a
// time; the fisherman stays on it, at the stern.
import Foundation

public final class FisherLoan {
    /// What can be asked of the one who hears him now.
    public struct Offer: Equatable, Sendable {
        public let boat: Int, isReturn: Bool
        let at: Vec2, height: Double
        public var label: String { isReturn ? "Devolver o leme" : "Pedir o leme" }
    }

    private static let range = 4.8
    /// The boat that he may take.
    public private(set) var id: Int?

    func permits(_ boat: Int) -> Bool { id == boat }
    func reset() { id = nil }

    /// `owner` is the fisherman who can be greeted. The one who lost his basket waits for it first.
    func offer(_ p: Vec2, owner: FishingCrew.Person?, basket: WorldRecord.Stage?) -> Offer? {
        guard let o = owner, Fleet.fishers.contains(o.boat), id == nil || id == o.boat, o.boat != CreelFavour.owner || basket == .completed else { return nil }
        let d = distance(p, o.at)
        guard (d + o.height).isFinite, d <= Self.range else { return nil }
        return Offer(boat: o.boat, isReturn: id == o.boat, at: o.at, height: o.height)
    }

    /// What he answers; nil when the boat did not change hands.
    func use(_ offer: Offer, _ transfer: (Int, Bool) -> Bool) -> String? {
        guard transfer(offer.boat, offer.isReturn) else { return nil }
        id = offer.isReturn ? nil : offer.boat
        return offer.isReturn ? "Obrigado! Vou pescar por aqui." : "Pode subir pela lateral. Eu fico na popa."
    }

    /// The boat was already moving at its work: it slows down from that speed.
    static func coast(_ id: Int, _ time: Double, yaw: Double) -> (speed: Double, sway: Double) {
        let plan = Fleet.plans[id], speed = plan.drift * 0.047 * cos(time * 0.047 + Double(id))
        return (speed * cos(yaw - plan.rot), speed * sin(yaw - plan.rot))
    }

    static func hint(_ offer: Offer?, isShown: Bool) -> String? {
        offer.map { isShown ? "Toque em “\($0.label)” para confirmar." : "Toque em “Trocar ação” para selecionar “\($0.label)”." }
    }
}

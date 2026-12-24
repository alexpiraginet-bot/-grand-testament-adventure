// What the panel says to a swimmer about the boats around him, and what the map shows of them: the parts of
// src/traversal-shore.ts, src/fisher-markers.ts and src/main.ts for the lake.
import Foundation

/// A boat, a boarding place or a fisherman on the map.
public struct LakeMark: Equatable, Sendable {
    public enum Kind: Sendable { case vessel, board, dock, fisher, mount, port, town, home, mission, need }
    public let kind: Kind
    public let pin: MapPin
    /// What can be done there.
    public let note: String
}

extension GameSimulation {
    /// The panel on the lake: the basket first, then the boat or the edge beside him.
    public var lakeHint: LakeHint? { favourHint ?? swimHint }

    private var swimHint: LakeHint? {
        guard missions.phase == .play || missions.phase == .done, ride?.isActive != true, motion.wet, !motion.climbing else { return nil }
        let offer = neighbours?.loan
        let invitation = FisherLoan.hint(offer, isShown: offer.map { target?.action == .loan($0.boat, isReturn: $0.isReturn) } ?? false)
        guard motion.swimming else { return invitation.map { LakeHint(title: freeTitle, message: $0, at: nil, distance: nil) } }
        let climbs = motion.button == .climb, boat = boatBeside
        // During a mission the panel keeps its goal until there is something to do here.
        guard climbs || boat != nil || invitation != nil || missions.phase == .done else { return nil }
        let title = climbs ? motion.atBoat ? "Suba a bordo" : "Suba pela borda" : boat?.label ?? "A nado"
        let message = invitation ?? (climbs ? "Toque em Subir para se apoiar e subir."
            : boat?.message ?? "Corra para nadar mais rápido. Perto do cais, olhe para a beirada para subir.")
        return LakeHint(title: title, message: message, at: nil, distance: nil)
    }

    var freeTitle: String { region == nil ? "Explore Cafarnaum" : "Explore a Galileia" }

    private var boatBeside: (label: String, message: String)? {
        guard let ride, let id = world.quay?.nearestHull(hero.pos) else { return nil }
        if id == Fleet.skiff || Fleet.loose.contains(id) || ride.others.isSwimmable(id) {
            if carrying { return ("Embarque indisponível", "Deixe a carga em terra antes de embarcar.") }
            return (id == Fleet.skiff ? "Barco de pesca" : "Embarcação livre", "Aproxime-se do meio da lateral e use Subir para assumir o leme.")
        }
        return Fleet.tied.contains(id) ? ("Barco amarrado", "Embarque pelo primeiro cais para soltar as amarras.")
            : ("Pescadores a bordo", "A tripulação está trabalhando. Dê passagem à embarcação.")
    }

    /// Everything of the lake that can be marked on the map.
    public var lakeMarks: [LakeMark] {
        guard let ride else { return [] }
        let loan = ride.others.loan.id
        let boats = ride.marks.map { LakeMark(kind: .vessel, pin: MapPin(at: $0.at, label: $0.label), note: "Nade até a lateral e use Subir para assumir o leme.") }
        let piers = ride.tasks.map { t in
            LakeMark(kind: t.isDock ? .dock : .board, pin: MapPin(at: t.at, label: t.label), note: t.isDock ? "Entre devagar no canal para atracar." : "Embarque pela prancha do primeiro cais.")
        }
        let men = Fleet.fishers.compactMap { id -> LakeMark? in
            guard loan == nil || loan == id, id != CreelFavour.owner || neighbours?.stage == .completed, let at = neighbours?.crew.place(id) else { return nil }
            let note = loan == nil ? "Aproxime-se a nado e peça o leme emprestado." : ride.vessel == id ? "Ele está na popa do barco que você conduz." : "Devolva o leme quando terminar."
            return LakeMark(kind: .fisher, pin: MapPin(at: at, label: "Pescador · " + (Fleet.givenName(id) ?? "")), note: note)
        }
        return boats + piers + men
    }

    /// The pin goes along with a boat that drifts, and away when he arrives.
    func follow(_ pin: MapPin) -> MapPin? {
        let boat = lakeMarks.first { $0.pin.label == pin.label }
        return distance(boat?.pin.at ?? pin.at, hero.pos) < (boat == nil ? 2.5 : 3.4) ? nil : boat?.pin ?? pin
    }
}

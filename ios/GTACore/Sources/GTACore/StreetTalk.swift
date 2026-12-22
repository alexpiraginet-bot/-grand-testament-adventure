// What people of the street say: port of the captions of src/local-talk.ts and of `converse` in src/market-play.ts.
// These are lines written for the game, never quotations, and the interface labels them that way.
import Foundation

public struct SpokenLine: Equatable, Sendable {
    public let speaker, text: String
}

public final class StreetTalk {
    /// Services of a stall. The ones that need trade, milling or baking wait for those parts of the game.
    private static let service: [Service: String] = [
        .well: "O poço tem água fresca.", .seat: "Descanse à sombra.",
    ]
    private static let advice = [
        "Se seguir a trilha, você chega à margem do lago.",
        "Os barcos ficam depois das últimas casas, junto ao cais.",
        "Cuidado com os jarros na porta. O barro quebra fácil.",
        "Pode subir pelo muro baixo do pátio, ele é firme.",
    ]

    private var queue: [(line: SpokenLine, from: Double, until: Double)] = []
    private var met: [Int: Double] = [:]
    private var now = 0.0

    public var current: SpokenLine? { queue.first { now >= $0.from && now < $0.until }?.line }

    func tick(_ dt: Double) {
        now += dt
        queue.removeAll { now >= $0.until }
    }

    func greet(_ r: Resident, label: String) {
        let hello = met[r.id].map { now - $0 > 8 ? "Que bom ver você de novo! " : "" } ?? "A paz esteja com você. "
        met[r.id] = now
        let words = r.station.flatMap { Self.service[$0.kind] } ?? Self.advice[(r.occupation + r.id) % Self.advice.count]
        queue = [(SpokenLine(speaker: label, text: hello + words), now, now + 5.2)]
    }

    /// The hero speaks at the contact and the person answers a little later.
    func exchange(_ b: StreetBump) {
        met[b.id] = now
        queue = [(SpokenLine(speaker: "Você", text: b.line), now, now + brushReply),
                 (SpokenLine(speaker: b.speaker, text: b.reply), now + brushReply, now + brushEnd)]
    }

    func clear() { queue = [] }
}

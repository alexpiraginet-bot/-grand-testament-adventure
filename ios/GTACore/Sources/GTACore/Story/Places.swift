// The places of the region that he finds on foot: port of src/places.ts. Each says what kind of fact it is.
import Foundation

public struct Place: Equatable, Sendable {
    public enum Origin: String, Sendable {
        case source = "fonte", passage = "passagem", relief = "relevo"
        public var label: String {
            switch self {
            case .source: return "Lugar com fonte"
            case .passage: return "Posição escolhida pelo jogo"
            case .relief: return "Nome do jogo sobre o relevo real"
            }
        }
        var radius: Double { self == .source ? 60 : self == .passage ? 25 : 30 }
    }
    public let id, name: String
    public let at: Vec2
    public let origin: Origin
    public let ref: String?
}

public struct Region: Sendable {
    public let places: [Place]
    public private(set) var found: Set<String> = []

    init(_ terrain: Terrain, _ ep: EpisodeData, margin: Double) {
        let meta = terrain.meta
        var list = meta.places.map { Place(id: $0.id, name: $0.nome, at: Vec2($0.x, $0.z), origin: .source, ref: nil) }
        func who(_ id: String) -> EpisodeData.Personagem? { ep.personagens.first { $0.id == id } }
        func add(_ id: String, _ name: String, _ p: [Double], _ person: EpisodeData.Personagem) {
            list.append(Place(id: id, name: name, at: WorldMeta.point(p), origin: .passage, ref: verseRef(ep.ref_pt, person.ref)))
        }
        if let first = ep.personagens.first { add("margem", "Margem do \(ep.lugar)", meta.points.beach, first) }
        if let simao = who("simao"), let andre = who("andre") { add("redes", "Redes de \(simao.nome) e \(andre.nome)", meta.points.simao, simao) }
        if let zebedeu = who("zebedeu") { add("barco", "Barco de \(zebedeu.nome)", meta.points.barco_margem, zebedeu) }
        if let centre = meta.places.first, let top = Self.highest(terrain, Vec2(centre.x, centre.z), within: 400, margin: margin) {
            list.append(Place(id: "mirante", name: "Mirante do \(ep.lugar)", at: top, origin: .relief, ref: nil))
        }
        places = list.filter { terrain.inside($0.at.x, $0.at.z, margin: margin) }
    }

    /// The highest point of the relief grid around a place.
    private static func highest(_ t: Terrain, _ around: Vec2, within: Double, margin: Double) -> Vec2? {
        let half = t.meta.size / 2, limit = half - margin, count = Int((t.meta.size / t.meta.step).rounded())
        var best: (at: Vec2, height: Double)?
        for j in 0...count {
            for i in 0...count {
                let p = Vec2(-half + Double(i) * t.meta.step, -half + Double(j) * t.meta.step)
                if abs(p.x) > limit || abs(p.z) > limit || distance(p, around) > within { continue }
                let h = t.heightAt(p)
                if h > 0 && h > (best?.height ?? 0) { best = (p, h) }
            }
        }
        return best?.at
    }

    /// The places where he is now for the first time.
    mutating func discover(_ pos: Vec2) -> [Place] {
        let fresh = places.filter { !found.contains($0.id) && distance($0.at, pos) <= $0.origin.radius }
        for p in fresh { found.insert(p.id) }
        return fresh
    }

    public func nearestUnfound(_ pos: Vec2) -> (place: Place, distance: Double)? {
        var best: (place: Place, distance: Double)?
        for p in places where !found.contains(p.id) {
            let d = distance(p.at, pos)
            if d < best?.distance ?? .infinity { best = (p, d) }
        }
        return best
    }

    /// Which of the eight winds a step points to.
    static func wind(_ dx: Double, _ dz: Double) -> String {
        let eighth = Int((atan2(dx, -dz) / (.pi / 4)).rounded())
        return ["norte", "nordeste", "leste", "sudeste", "sul", "sudoeste", "oeste", "noroeste"][((eighth % 8) + 8) % 8]
    }

    static let key = "gta:places"
    private struct Record: Codable { let v: Int; let ids: [String] }
    mutating func restore(_ text: String?) {
        guard let text, let r = try? JSONDecoder().decode(Record.self, from: Data(text.utf8)), r.v == 1 else { return }
        found = Set(r.ids).intersection(places.map(\.id))
    }
    var record: String {
        "{\"v\":1,\"ids\":[" + places.filter { found.contains($0.id) }.map { "\"\($0.id)\"" }.joined(separator: ",") + "]}"
    }
}

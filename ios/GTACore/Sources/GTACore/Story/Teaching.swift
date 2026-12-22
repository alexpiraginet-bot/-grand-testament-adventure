// The step after the boat, Mark 1:21–22: port of src/teaching-journey.ts. The clauses are the narrator's, literal and with their
// references. Everything else is the game's own. The Bible guides and never locks: nobody asks whether it was read.
import Foundation

public struct TeachingData: Decodable, Sendable {
    public struct Next: Decodable, Sendable { public let ref_pt: String }
    public struct After: Decodable, Sendable { public let versiculo, ref_pt, texto: String }
    public let ref_pt: String
    public let versiculos: [String: String]
    public let a_seguir: Next
    public let depois: After

    /// Mark 1:21 after the clause that the epilogue showed, and Mark 1:22 up to its first comma.
    var lines: [Fala] {
        guard let began = versiculos["Mark.1.21"], let response = versiculos["Mark.1.22"], let cut = began.firstIndex(of: ";"), let comma = response.firstIndex(of: ","),
              let a = verseRef(ref_pt, "Mark.1.21"), let b = verseRef(ref_pt, "Mark.1.22") else { return [] }
        let rest = began[began.index(after: cut)...].trimmingCharacters(in: .whitespaces), first = response[..<comma].trimmingCharacters(in: .whitespaces)
        return rest.isEmpty || first.isEmpty ? [] : [Fala(texto: rest, ref: a), Fala(texto: first, ref: b)]
    }

    /// The house in the words of the verse.
    var onward: String? {
        guard let r = depois.texto.range(of: "vieram à casa de [^,.;]+", options: .regularExpression) else { return nil }
        return String(depois.texto[r].dropFirst("vieram à ".count)).trimmingCharacters(in: .whitespaces)
    }
}

/// Where it happens, chosen by the layout of the village (src/town-life-layout.ts).
public struct TeachingPlace: Decodable, Equatable, Sendable {
    public let court: [Double]
    public let street: [[Double]]
    public let onward: [Double]?
    var at: Vec2 { Vec2(court[0], court[1]) }
    var isWhole: Bool { court.count == 2 && street.allSatisfy { $0.count == 2 } && (onward?.count ?? 2) == 2 }
}

public struct Teaching: Equatable, Sendable {
    public enum Phase: String, Sendable { case off, walk, ready, line, done }
    public enum Event: Equatable, Sendable { case begin, arrived, left, line(Fala), interrupted, done }
    static let radius = 6.0, slack = 1.5, leave = 6.0, onward = 12.0
    public static let action = "Ensinar"

    public private(set) var phase = Phase.off
    public private(set) var line: Fala?
    /// Its opening words are still to be shown.
    private(set) var intro = true
    private var index = 0, left = 0.0

    /// From the last saved fact: "accepted" or "completed".
    init(saved: String?) {
        if saved == "completed" { phase = .done }
        intro = saved == nil
    }
    /// The fact to save.
    var stage: String? { phase == .off ? nil : phase == .done ? "completed" : "accepted" }

    mutating func open() -> [Event] {
        guard phase == .off else { return [] }
        phase = .walk
        return [.begin]
    }

    mutating func step(_ court: Vec2, _ lines: [Fala], pos: Vec2, action: Bool, dt: Double) -> [Event] {
        guard dt > 0, phase != .off, phase != .done else { return [] }
        let d = distance(pos, court)
        if lines.isEmpty { stop(); return [] }
        switch phase {
        case .walk:
            if d > Self.radius { return [] }
            phase = .ready
            return [.arrived]
        case .ready:
            if d > Self.radius + Self.slack { phase = .walk; return [.left] }
            return action ? show(0, lines) : []
        default:
            if d > Self.radius + Self.leave { stop(); return [.interrupted] }
            left -= dt
            if left > 0 { return [] }
            if index + 1 < lines.count { return show(index + 1, lines) }
            stop()
            phase = .done
            return [.done]
        }
    }
    private mutating func stop() { (phase, line, left, index) = (.walk, nil, 0, 0) }
    private mutating func show(_ k: Int, _ lines: [Fala]) -> [Event] {
        (phase, index, line, left) = (.line, k, lines[k], readingTime(lines[k].texto))
        return [.line(lines[k])]
    }

    /// What is ahead of him on the street, from its nearest point.
    static func ahead(_ street: [Vec2], _ pos: Vec2) -> [Vec2] {
        guard street.count > 1 else { return [] }
        var at = 0, best = Double.infinity, on = street[0]
        for i in 0..<street.count - 1 {
            let a = street[i], b = street[i + 1], dx = b.x - a.x, dz = b.z - a.z, l = dx * dx + dz * dz
            let u = l > 0 ? clamp(((pos.x - a.x) * dx + (pos.z - a.z) * dz) / l) : 0, p = Vec2(a.x + u * dx, a.z + u * dz), far = distance(p, pos)
            if far < best { (best, at, on) = (far, i, p) }
        }
        var out = [on]
        for p in street[(at + 1)...] where distance(out.last!, p) > 1e-5 { out.append(p) }
        return out
    }
}

/// What the interface shows of a part of the journey. Only `line` and `announce` are Scripture.
public struct StoryView: Equatable, Sendable {
    /// Over the title, such as the stage of a route.
    public var activity = ""
    public var objective = "", narrative = "", guidance = "", scene = ""
    public var goal: Vec2?
    public var distance: Double?
    public var line: Fala?, announce: Fala?
    public var route: [Vec2] = []
    public init() {}
}

extension Teaching {
    func view(_ place: TeachingPlace, _ d: TeachingData, _ pos: Vec2) -> StoryView? {
        var v = StoryView()
        switch phase {
        case .off: return nil
        case .done:
            let name = d.onward, at = name == nil ? nil : place.onward.map { Vec2($0[0], $0[1]) }
            let far = at.map { GTACore.distance(pos, $0) }, there = (far ?? .infinity) <= Self.onward
            v.goal = there ? nil : at
            v.distance = there ? nil : far
            v.objective = name != nil && at != nil ? "Siga para a \(name!)" : "Explore a cidade"
            v.announce = Fala(texto: d.depois.texto, ref: d.depois.ref_pt)
            v.narrative = "O que ainda se passa na sinagoga (\(d.a_seguir.ref_pt)) não é encenado nesta versão."
            v.guidance = there ? "Esta é a casa que o jogo escolheu para o versículo. A cena ainda está em preparação."
                : at != nil ? "O radar aponta a casa que o jogo escolheu para o versículo. A cena de lá ainda está em preparação."
                : "A continuação da história ainda está em preparação."
            return v
        case .walk, .ready, .line:
            let far = GTACore.distance(pos, place.at)
            v.goal = place.at
            v.distance = far
            v.objective = phase == .walk ? "Vá ao lugar onde a cidade se reúne" : "Comece a ensinar"
            if phase == .walk {
                v.route = Self.ahead(place.street.map { Vec2($0[0], $0[1]) }, pos)
                v.narrative = intro ? "Chegou o sábado. O caminho agora leva ao lugar onde a cidade se reúne." : ""
                v.guidance = far < 35 ? "O lugar fica logo adiante, no pátio aberto." : "Siga pela rua, entre as casas, até o pátio."
            } else {
                v.scene = Journey.developmentNotice
                v.line = line
                if phase == .ready {
                    v.narrative = "Este pátio representa o lugar de reunião da cidade. A posição é uma escolha do jogo."
                    v.guidance = "Toque em \(Self.action) para começar."
                }
            }
            return v
        }
    }
}

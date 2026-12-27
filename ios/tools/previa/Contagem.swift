// What a frame costs: triangles and calls by what they show, the memory that is held, and the time on the processor. Only the preview has this file.
import Foundation
import GTACore
import Metal

// MARK: Triangles and calls

enum Count {
    /// Pieces of the scenery by the beginning of their name, the first that fits. What has no name are walls, roofs and beams of the village.
    private static let families: [(String, [String])] = [
        ("plantas e árvores", ["olive", "palm", "bush", "grass", "herb", "reed", "ground-cover-grass", "ground-cover-herb", "ground-cover-leaf", "Parreiras", "Juncos", "Canas", "Cais / Tamareiras", "Bosque"]),
        ("chão, pedras e areia", ["ground-cover", "Seixos", "Blocos da margem", "Lajes da praia", "Areia", "Feira / rocha", "Feira / afloramento", "Praia", "Palha", "Madeira trazida", "Cais / Lajes", "Contato", "Ofício / Contato"]),
        ("interior das casas", ["Interior"]),
        ("toldos e panos", ["Mercado / canopy", "Mercado / cloth", "Mercado / shade", "Pano", "Feira / tenda", "Feira / toldo", "Toldo", "Coberta", "Estacas", "Cordas estendidas", "Casa / shade", "Terraços distantes / linen", "Terraços distantes / line",
                            "Terraços distantes / reeds", "Cais / Cestaria e coberturas"]),
        ("barcos e redes", ["Barco", "Redes", "Rede", "Conserto", "Pesca", "Feira / rede", "Feira / monte de rede", "Feira / malha", "Feira / boias", "Cais / barca", "Cais / mastro", "Cais / verga", "Cais / prancha", "Cais / amarras", "Cais / cabo", "Cais / Estacas", "Cais / Linho"]),
        ("muros e telhados", ["Cantos", "Lascas", "Embasamento", "Umbreiras", "Postigos", "Degraus", "Nicho", "Pavios", "Reflexo", "Folhas móveis", "Madeiramento", "Montantes", "Escadas", "Rampa", "Feira / muro", "Cais / Cantaria", "Cais / Caiação", "material"]),
    ]
    private static let functions: [String: String] = [
        "landVertex": "chão, pedras e areia", "staticVertex": "chão ao longe", "lakeVertex": "lago", "rippleVertex": "lago", "wakeVertex": "lago", "houseVertex": "casas", "houseShadow": "casas",
        "hullVertex": "barcos e redes", "hullShadow": "barcos e redes", "cordVertex": "barcos e redes", "cordShadow": "barcos e redes", "softVertex": "toldos e panos", "softShadow": "toldos e panos",
        "basketVertex": "mercadorias e vasilhas", "staticShadow": "mercadorias e vasilhas", "wellRopeVertex": "mercadorias e vasilhas", "wellRopeShadow": "mercadorias e vasilhas", "wellWaterVertex": "mercadorias e vasilhas",
        "personVertex": "gente", "personShadow": "gente", "screenVertex": "céu e tela", "contactVertex": "chão, pedras e areia", "rainVertex": "chuva, pó e halos", "splashVertex": "chuva, pó e halos",
        "dustVertex": "chuva, pó e halos", "haloVertex": "chuva, pó e halos", "gloomVertex": "chuva, pó e halos", "swirlVertex": "chuva, pó e halos",
    ]

    static func group(_ d: Preview.Drawer) -> String {
        if d.shown.hasPrefix("peça/") {
            let name = d.shown.dropFirst(5)
            return families.first { $0.1.contains { name.hasPrefix($0) } }?.0 ?? "mercadorias e vasilhas"
        }
        switch d.shown {
        case "gente/0", "gente/1": return "gente perto"
        case "gente/2": return "gente a meia distância"
        case "gente/3": return "gente longe"
        case "Jesus": return "Jesus"
        case "discípulo": return "os quatro discípulos"
        case "animal": return "animais"
        case "vela": return "barcos e redes"
        case let s where s.hasPrefix("muro "): return "muros e telhados"
        case "": return functions[d.function] ?? "plantas e árvores"
        default: return "casas"
        }
    }

    /// The passes that draw the world; the others lay one triangle over the screen.
    private static let passes = ["Cena", "Sombra 0", "Sombra 1", "Reflexo da água"]

    /// So much of one thing, and in which direction of a turn, in degrees.
    struct Sum { let name: String, count: Int; var at = 0 }

    /// Triangles of the scene, of the shadows, of the reflection and of what is seen in all, and all calls.
    static func sums(_ tally: [Preview.Drawer: (calls: Int, triangles: Int)], at degrees: Int = 0) -> [Sum] {
        var sums = [0, 0, 0], calls = 0
        for (d, n) in tally { sums[d.pass.hasPrefix("Sombra") ? 1 : d.pass.hasPrefix("Reflexo") ? 2 : 0] += n.triangles; calls += n.calls }
        return zip(["cena", "sombras", "reflexo", "soma", "chamadas"], [sums[0], sums[1], sums[2], sums[0] + sums[2], calls]).map { Sum(name: $0, count: $1, at: degrees) }
    }

    /// Of each the larger one.
    static func dearest(_ a: [Sum], _ b: [Sum]) -> [Sum] { a.isEmpty ? b : zip(a, b).map { $0.count >= $1.count ? $0 : $1 } }

    /// Looks at the houses and the monuments of one frame after another: what stands there with less than its distance asks for, what comes in finer, and what had already stood there with more.
    struct Watch {
        private(set) var late = 0, fallen = 0
        private var told = Set<String>(), last: [String: Int] = [:]
        private static let levels = ["contorno", "parede", "pedra"]

        /// The notes of `HouseView`: "casa/fine 12", or "casa/fine 12, falta a pedra a 23 m" while something coarser stands there.
        mutating func look(_ tally: [Preview.Drawer: (calls: Int, triangles: Int)], at clock: Double) -> [String] {
            var said: [String] = [], now: [String: Int] = [:], lacks = Set<String>()
            for note in tally.keys.filter({ $0.pass == "Cena" && ($0.shown.hasPrefix("casa/") || $0.shown.hasPrefix("muro ")) }).map(\.shown).sorted() {
                let halves = note.components(separatedBy: ", falta a "), words = halves[0].split(separator: " "), who = (note.hasPrefix("muro") ? "muro " : "casa ") + words[1]
                let wants = words[0] == "casa/far" ? 0 : words[0] == "casa/plain" ? 1 : 2, stands = halves.count == 1 ? wants : halves[1].hasPrefix("pedra") ? 1 : 0
                now[who] = stands
                if stands < wants, lacks.insert(who).inserted, !told.contains(who) { said.append(String(format: "falta em %.2f s: ", clock) + who + ", " + halves[1]) }
                if let was = last[who], stands > was { said.append(String(format: "chegou em %.2f s: ", clock) + who + ", de \(Self.levels[was]) a \(Self.levels[stands])") }
                if let was = last[who], stands < min(was, wants) { fallen += 1; said.append(String(format: "voltou em %.2f s: ", clock) + who + " de \(Self.levels[was]) a \(Self.levels[stands])") }
            }
            if !lacks.isEmpty { late += 1 }
            (told, last) = (lacks, now)
            return said
        }
    }

    /// One line for a frame of a film.
    static func short(_ tally: [Preview.Drawer: (calls: Int, triangles: Int)]) -> String { sums(tally).map { "\($0.name) \($0.count)" }.joined(separator: " ") }

    /// Whether the picture stays in its budget. A limit that nobody knows is a mistake in the file, and fails.
    static func verdict(_ counted: [Sum], _ limits: [String: Int]) -> (text: String, isOver: Bool) {
        // Everything that the app holds on the card, in MB of a device.
        let sums = counted + [Sum(name: "placa", count: Preview.living.values.reduce(0, +) / 1_000_000)], over = sums.filter { $0.count > limits[$0.name] ?? .max }.map(\.name)
        guard Set(limits.keys).isSubset(of: sums.map(\.name)) else { return ("orçamento: limite desconhecido", true) }
        let list = sums.map { s in "\(s.name) \(s.count)" + (limits[s.name].map { " de \($0)" } ?? "") }.joined(separator: ", ")
        return ("orçamento: " + list + (over.isEmpty ? " · cabe" : " · PASSA em " + over.joined(separator: ", ")), !over.isEmpty)
    }

    static func lines(_ tally: [Preview.Drawer: (calls: Int, triangles: Int)], to file: String) -> [String] {
        typealias Sum = (calls: Int, triangles: Int)
        func summed(_ key: (Preview.Drawer) -> String) -> [(key: String, sum: Sum)] {
            var all: [String: Sum] = [:]
            for (d, n) in tally { let was = all[key(d)] ?? (0, 0); all[key(d)] = (was.calls + n.calls, was.triangles + n.triangles) }
            return all.map { ($0.key, $0.value) }.sorted { $0.1.triangles != $1.1.triangles ? $0.1.triangles > $1.1.triangles : $0.0 < $1.0 }
        }
        var out = summed { $0.pass + " · " + $0.function }.map { "quadro: \($0.key): \($0.sum.calls) chamadas, \($0.sum.triangles) triângulos" }
        for (pass, n) in summed(\.pass) { out.append("passe: \(pass.isEmpty ? "sem nome" : pass): \(n.calls) chamadas, \(n.triangles) triângulos") }
        for (name, n) in summed(group) {
            let parts = passes.compactMap { pass -> String? in
                let own = tally.filter { $0.key.pass == pass && group($0.key) == name }.values.reduce((0, 0)) { ($0.0 + $1.calls, $0.1 + $1.triangles) }
                return own.0 == 0 ? nil : "\(pass) \(own.1) em \(own.0)"
            }
            out.append("grupo: \(name): \(n.calls) chamadas, \(n.triangles) triângulos (\(parts.joined(separator: ", ")))")
        }
        for pass in passes {
            let vain = Preview.vain.filter { $0.key.pass == pass }.values.reduce((0, 0)) { ($0.0 + $1.calls, $0.1 + $1.triangles) }
            if vain.0 > 0 { out.append("em vão: \(pass): \(vain.0) chamadas, \(vain.1) triângulos de que nada ficou à vista") }
        }
        let list = tally.map { ["em vão": Preview.vain[$0.key]?.triangles ?? 0, "passe": $0.key.pass, "função": $0.key.function, "mostra": $0.key.shown, "grupo": group($0.key), "chamadas": $0.value.calls, "triângulos": $0.value.triangles] as [String: Any] }
        try? JSONSerialization.data(withJSONObject: list, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: file))
        return out
    }
}

// MARK: Memory

private protocol Held { var bytes: Int { get }; var isPlain: Bool { get }; var place: UnsafeRawPointer? { get } }
extension Array: Held {
    fileprivate var bytes: Int { capacity * MemoryLayout<Element>.stride }
    fileprivate var isPlain: Bool { _isPOD(Element.self) }
    fileprivate var place: UnsafeRawPointer? { withUnsafeBytes { $0.baseAddress } }
}

/// Goes through what the app holds and names each buffer, picture and list by the way to it.
enum Ledger {
    static func lines(_ roots: KeyValuePairs<String, Any>, to file: String) -> [String] {
        var card: [ObjectIdentifier: (name: String, kind: String, bytes: Int)] = [:], lists: [UnsafeRawPointer: (name: String, bytes: Int)] = [:], seen = Set<ObjectIdentifier>()
        var next: [(String, Any)] = roots.map { ($0.key, $0.value) }, at = 0
        // The nearest way first, so that a thing which two hold is named by the shorter.
        while at < next.count {
            let (name, value) = next[at]
            next[at] = ("", 0)
            at += 1
            if let t = value as? SoftPicture { let id = ObjectIdentifier(t); if card[id] == nil { card[id] = (name, t.kind, Preview.living[id] ?? 0) }; continue }
            if let b = value as? any MTLBuffer { let id = ObjectIdentifier(b); if card[id] == nil { card[id] = (name, "memória", Preview.living[id] ?? b.length) }; continue }
            if value is String || value is Int || value is Double || value is Float || value is Bool { continue }
            if let list = value as? any Held {
                if let place = list.place, list.bytes > 0 { if lists[place] != nil { continue }; lists[place] = (name, list.bytes) }
                if list.isPlain { continue }
            }
            var mirror: Mirror? = Mirror(reflecting: value)
            if mirror?.displayStyle == .class || type(of: value) is AnyClass { let id = ObjectIdentifier(value as AnyObject); if !seen.insert(id).inserted { continue } }
            let isList = mirror?.displayStyle == .collection || mirror?.displayStyle == .dictionary || mirror?.displayStyle == .set
            while let m = mirror {
                for (i, c) in m.children.enumerated() { next.append((isList ? name + "[]" : name + "." + (c.label ?? "\(i)"), c.value)) }
                mirror = m.superclassMirror
            }
        }
        func megabytes(_ n: Int) -> String { String(format: "%.2f MB", Double(n) / 1_000_000) }
        var out: [String] = []
        let all = Preview.living.values.reduce(0, +), named = card.values.reduce(0) { $0 + $1.bytes }
        out.append("memória da placa: \(megabytes(all)) em \(Preview.living.count) peças, \(megabytes(named)) com nome")
        var rows: [[String: Any]] = []
        func report(_ title: String, _ items: [(name: String, kind: String, bytes: Int)], _ most: Int) {
            var sums: [String: (pieces: Int, bytes: Int)] = [:]
            for i in items { let key = i.name + " · " + i.kind, was = sums[key] ?? (0, 0); sums[key] = (was.pieces + 1, was.bytes + i.bytes) }
            let sorted = sums.sorted { $0.value.bytes != $1.value.bytes ? $0.value.bytes > $1.value.bytes : $0.key < $1.key }
            for (k, v) in sorted { rows.append(["lista": title, "nome": k, "peças": v.pieces, "bytes": v.bytes]) }
            for (k, v) in sorted.prefix(most) { out.append("\(title): \(megabytes(v.bytes)) \(k)" + (v.pieces > 1 ? " (\(v.pieces) peças)" : "")) }
        }
        report("placa", Array(card.values), 40)
        out.append("listas no processador: \(megabytes(lists.values.reduce(0) { $0 + $1.bytes })) em \(lists.count)")
        report("lista", lists.values.map { ($0.name, "", $0.bytes) }, 15)
        try? JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: file))
        return out
    }
}

// MARK: Time on the processor

/// Times the parts of a frame between the turns that the card is told of.
final class Meter {
    private var frames: [[String: Double]] = [], now: [String: Double] = [:], last = 0.0, isOn = false
    private static var clock: Double { var t = timespec(); clock_gettime(CLOCK_MONOTONIC, &t); return Double(t.tv_sec) * 1000 + Double(t.tv_nsec) / 1_000_000 }

    init() { Preview.lap = { [weak self] in self?.lap($0) } }
    func begin() { isOn = true }
    private func lap(_ name: String) { let t = Self.clock; now[name, default: 0] += t - last; last = t }

    func frame(_ body: () -> Void) {
        now = [:]
        let start = Self.clock
        last = start
        body()
        now["quadro inteiro"] = Self.clock - start
        if isOn { frames.append(now) }
    }

    func end(to file: String) -> [String] {
        Preview.lap = nil
        let names = Set(frames.flatMap(\.keys)), n = frames.count
        var out = ["tempo de \(n) quadros no processador deste computador, em ms: mediana, 95%, pior"]
        var rows: [String: [Double]] = [:]
        for name in names { rows[name] = frames.map { $0[name] ?? 0 } }
        for (name, all) in rows.map({ ($0.key, $0.value.sorted()) }).sorted(by: { $0.1[n / 2] > $1.1[n / 2] }) {
            out.append(String(format: "tempo: %.3f %.3f %.3f  ", all[n / 2], all[min(n - 1, n * 95 / 100)], all[n - 1]) + name)
        }
        try? JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys]).write(to: URL(fileURLWithPath: file))
        return out
    }
}

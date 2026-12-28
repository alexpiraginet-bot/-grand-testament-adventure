// The six gestures as the game plays them, for the Unreal project: the hero's bones thirty times a second as one GLB for each gesture, and gestos.json with
// the times and with what the people of the street did meanwhile. Runs only on request: GESTOS=FOLDER. The bones are those of unreal/Ponte (`Figures`, `Motion`),
// so that the clips fit the skeleton that Unreal already has.
import Foundation
import XCTest
@testable import GTACore

private func xyz(_ v: Float4) -> Float3 { Float3(v.x, v.y, v.z) }
private func rigid(_ m: Mat4) -> Mat4 {
    func unit(_ c: Float4) -> Float4 { let l = (c.x * c.x + c.y * c.y + c.z * c.z).squareRoot(); return Float4(c.x / l, c.y / l, c.z / l, 0) }
    return Mat4(unit(m.c0), unit(m.c1), unit(m.c2), Float4(m.c3.x, m.c3.y, m.c3.z, 1))
}
/// Inverse of a matrix with turn, one scale and place.
/// The inverse. Not called that: on a Mac every test case already has an `inverse` from NSObject.
private func unturned(_ m: Mat4) -> Mat4 {
    let i = 1 / (m.c0.x * m.c0.x + m.c0.y * m.c0.y + m.c0.z * m.c0.z)
    let r0 = Float4(m.c0.x, m.c1.x, m.c2.x, 0) * i, r1 = Float4(m.c0.y, m.c1.y, m.c2.y, 0) * i, r2 = Float4(m.c0.z, m.c1.z, m.c2.z, 0) * i
    let t = r0 * m.c3.x + r1 * m.c3.y + r2 * m.c3.z
    return Mat4(r0, r1, r2, Float4(-t.x, -t.y, -t.z, 1))
}
private func turn(_ m: Mat4) -> Float4 {
    let a = m.c0, b = m.c1, c = m.c2, trace = a.x + b.y + c.z
    var q: Float4
    if trace > 0 { let k = 0.5 / (trace + 1).squareRoot(); q = Float4((b.z - c.y) * k, (c.x - a.z) * k, (a.y - b.x) * k, 0.25 / k) }
    else if a.x > b.y && a.x > c.z { let k = 2 * (1 + a.x - b.y - c.z).squareRoot(); q = Float4(0.25 * k, (b.x + a.y) / k, (c.x + a.z) / k, (b.z - c.y) / k) }
    else if b.y > c.z { let k = 2 * (1 + b.y - a.x - c.z).squareRoot(); q = Float4((b.x + a.y) / k, 0.25 * k, (c.y + b.z) / k, (c.x - a.z) / k) }
    else { let k = 2 * (1 + c.z - a.x - b.y).squareRoot(); q = Float4((c.x + a.z) / k, (c.y + b.z) / k, 0.25 * k, (a.y - b.x) / k) }
    return q / (q * q).sum().squareRoot()
}

final class GesturesForUnrealTests: XCTestCase {
    private struct Bone { let name: String, parent: Int, bind: Mat4 }
    private typealias Key = (at: Float3, turn: Float4, size: Float)

    func testWritesTheGestures() throws {
        guard let path = ProcessInfo.processInfo.environment["GESTOS"] else { throw XCTSkip("GESTOS=FOLDER writes them") }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let model = try SkinnedModel(glb: Repo.data("ios/PrivateAssets/jesus-4096.glb"), walk: "walk"), bones = Self.bones(model)
        var list: [[String: Any]] = []
        for (gesture, name, stay) in [(FreeGesture.pray, "orar", 12.0), (.bless, "abencoar", 0), (.sit, "sentar", 8), (.teach, "ensinar", 45), (.breakBread, "repartir", 0), (.call, "chamar", 0)] {
            let p = try WayPlayer(at: Vec2(-3.6, 77), heading: 3, missions: MissionPlayer.book()), g = p.g
            XCTAssertTrue(g.wear(model, walks: try Walks.library.get()))
            g.life.bag.bread = 1
            let crowd = try XCTUnwrap(g.people?.crowd), circle = try XCTUnwrap(g.people?.circle)
            p.run(1)
            // Some gestures need somebody near: he waits for him, as a player does.
            for _ in 0..<240 where g.gestures.refusal(gesture) != nil || gesture == .bless && !crowd.near.prefix(24).contains(where: { distance($0.pos, g.hero.pos) < 4 }) {
                if gesture == .call, let r = crowd.near.first(where: { circle.isFree($0, hour: g.people?.hour) && distance($0.pos, g.hero.pos) < 6 }) { g.hero.heading = heading(from: g.hero.pos, to: r.pos) }
                p.run(0.5)
            }
            XCTAssertNil(g.gestures.refusal(gesture), name)

            var skins: [[Mat4]] = [], street: [[String: Any]] = [], words: [[String: Any]] = [], marks: [String: Double] = [:], shares: [[Double]] = []
            var lastVerse: Fala?, lastWord: String?
            let from = g.hero.heading
            func round(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }
            p.each = {
                let t = Double(skins.count) / 30, m = g.gestures, share = gesture == .sit ? m.seat : m.weight
                skins.append(g.joints.map(\.withoutCloth))
                shares.append([round(share), round(turnBetween(from, g.hero.heading)), round(m.loaf.progress), round(m.loaf.give)])
                if share > 0, marks["comeca"] == nil { marks["comeca"] = round(t) }
                if share >= 1, marks["pleno"] == nil { marks["pleno"] = round(t) }
                if marks["pleno"] != nil, share < 1, marks["solta"] == nil { marks["solta"] = round(t) }
                if marks["solta"] != nil, share == 0, marks["fim"] == nil { marks["fim"] = round(t) }
                if let v = m.verse, v != lastVerse { lastVerse = v; words.append(["t": round(t), "versiculo": v.ref, "texto": v.texto, "rotulo": "Bíblia Livre · \(v.ref)"]) }
                if let w = g.talk.current, w.text != lastWord { lastWord = w.text; words.append(["t": round(t), "quem": w.speaker, "texto": w.text, "rotulo": "Narrativa do jogo"]) }
                guard skins.count % 6 == 1 else { return }
                // In his frame: ahead of him, and to his right.
                func seen(_ r: Resident) -> [Double] {
                    let d = Vec2(r.pos.x - g.hero.pos.x, r.pos.z - g.hero.pos.z), s = sin(g.hero.heading), c = cos(g.hero.heading)
                    return [round(d.x * s - d.z * c), round(d.x * c + d.z * s)]
                }
                let guests = circle.guests.map { a -> [String: Any] in
                    ["id": a.r.id, "por": "\(a.why)", "fase": "\(a.phase)", "frente_direita_m": seen(a.r), "olha_para_ele_rad": round(turnBetween(a.r.heading, heading(from: a.r.pos, to: g.hero.pos))), "sentado": round(a.r.seat), "passo_m_s": round(a.r.speed)]
                }
                let others = m.witnesses.map { id -> [String: Any] in
                    let r = crowd.people[id]
                    return ["id": id, "por": "viu", "frente_direita_m": seen(r), "para_s": round(r.heed), "olha_para_ele": r.heedsHim, "reverencia": round(r.reverence)]
                }
                if !guests.isEmpty || !others.isEmpty { street.append(["t": round(t), "pessoas": guests + others]) }
            }
            p.run(1.0 / 30, gesture: gesture)
            if stay > 0 {
                p.run(stay)
                if gesture == .teach { g.gestures.use(.finish) } else { p.run(1.0 / 30, gesture: gesture) }
            }
            XCTAssertTrue(p.run(40) { marks["fim"] != nil }, "\(name) does not end: \(marks)")
            p.run(gesture == .call || gesture == .teach || gesture == .breakBread ? 8 : 1)
            p.each = nil

            let film = try skins.enumerated().map { try Self.local($1, bones, "\(name), \($0)") }
            // What the file gives back is the pose of the game: no bone may stand elsewhere.
            var off: Float = 0
            for (keys, skin) in zip(film, skins) {
                let whole = Self.whole(keys, bones)
                for i in bones.indices { let d = whole[i].at - xyz((skin[i] * bones[i].bind).c3); off = max(off, dot(d, d).squareRoot()) }
            }
            XCTAssertLessThan(off, 0.0005, "\(name): a bone is \(off) m off")
            try Self.write("heroi_\(name)", bones, film, 30, to: folder.appendingPathComponent("heroi_\(name).glb"))
            list.append(["nome": "heroi_\(name)", "gesto": name, "botao": gesture.label, "figura": "heroi", "arquivo": "heroi_\(name).glb", "quadros": film.count, "taxa": 30, "frente": 0, "ossos": bones.count, "marcas_s": marks,
                         "curva_peso_giro_pao_entrega": shares, "falas": words, "rua": street, "erro_de_osso_m": Double(off)])
            print("GESTO \(name): \(film.count) quadros, \(marks), \(words.count) falas, \(Set(street.flatMap { ($0["pessoas"] as! [[String: Any]]).map { $0["id"] as! Int } }).count) pessoas, erro \(off) m")
        }
        let json: [String: Any] = ["gestos": list, "nota": "Medido no jogo, na praça (-3.6, 77) de Cafarnaum, a 30 quadros por segundo. Sem o pano da roupa. Lugares da rua: metros à frente e à direita dele."]
        try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]).write(to: folder.appendingPathComponent("gestos.json"))
    }

    // MARK: Bones, as `Motion.body` and `Bones` of unreal/Ponte have them

    private static func bones(_ m: SkinnedModel) -> [Bone] {
        let rig = m.makeRig(), own = m.joints.map { rig.joints[$0] }
        return own.enumerated().map { i, joint in
            var up = joint.parent, parent = -1
            while let p = up {
                if let k = own.firstIndex(where: { $0 === p }) { parent = k; break }
                up = p.parent
            }
            let name = m.jointNames[i], plain = name.hasPrefix("mixamorig:") ? String(name.dropFirst(10)) : name
            return Bone(name: String(format: "j%03d_", i) + String(plain.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) && $0.isASCII ? Character($0) : "_" }), parent: parent, bind: rigid(unturned(m.inverseBind[i])))
        }
    }
    private static func order(_ bones: [Bone]) -> [Int] {
        var done = Set<Int>(), out: [Int] = []
        func visit(_ i: Int) { if done.insert(i).inserted { if bones[i].parent >= 0 { visit(bones[i].parent) }; out.append(i) } }
        bones.indices.forEach(visit)
        return out
    }
    private static func times(_ a: Float4, _ b: Float4) -> Float4 {
        let u = xyz(a), v = xyz(b), w: Float = a.w * b.w - dot(u, v), way: Float3 = v * a.w + u * b.w + cross(u, v)
        return Float4(way, w)
    }
    private static func back(_ q: Float4) -> Float4 { Float4(-q.x, -q.y, -q.z, q.w) }
    private static func turned(_ v: Float3, _ q: Float4) -> Float3 { let u = xyz(q), t: Float3 = cross(u, v) * 2; return v + t * q.w + cross(u, t) }

    private static func local(_ skin: [Mat4], _ bones: [Bone], _ what: String) throws -> [Key] {
        var whole = [Key?](repeating: nil, count: bones.count), out = whole
        for i in order(bones) {
            let m = skin[i] * bones[i].bind, size = dot(xyz(m.c0), xyz(m.c0)).squareRoot()
            guard size > 0.2, size < 5, abs(dot(xyz(m.c0), xyz(m.c1))) < 1e-3 * size * size else { XCTFail("\(what): bone \(bones[i].name) shears"); return [] }
            var k: Key = (xyz(m.c3), turn(rigid(m)), size)
            if bones[i].parent >= 0, let up = whole[bones[i].parent] { k = (turned(k.at - up.at, back(up.turn)) / up.size, times(back(up.turn), k.turn), size / up.size) }
            out[i] = k
            whole[i] = bones[i].parent >= 0 ? joined(k, whole[bones[i].parent]!) : k
        }
        return out.map { $0! }
    }
    private static func joined(_ c: Key, _ up: Key) -> Key { (up.at + turned(c.at * up.size, up.turn), times(up.turn, c.turn), up.size * c.size) }
    private static func whole(_ keys: [Key], _ bones: [Bone]) -> [Key] {
        var out = keys
        for i in order(bones) where bones[i].parent >= 0 { out[i] = joined(keys[i], out[bones[i].parent]) }
        return out
    }

    // MARK: The file, with the nodes of `Motion.file`

    private static func write(_ name: String, _ bones: [Bone], _ film: [[Key]], _ rate: Int, to url: URL) throws {
        var bin = Data(), views: [[String: Any]] = [], accessors: [[String: Any]] = []
        func add<T>(_ items: [T], _ component: Int, _ type: String, _ count: Int, target: Int? = nil, low: [Double]? = nil, high: [Double]? = nil) -> Int {
            while bin.count % 4 != 0 { bin.append(0) }
            let start = bin.count
            items.withUnsafeBytes { bin.append(contentsOf: $0) }
            var v: [String: Any] = ["buffer": 0, "byteOffset": start, "byteLength": bin.count - start]
            if let target { v["target"] = target }
            views.append(v)
            var a: [String: Any] = ["bufferView": views.count - 1, "componentType": component, "type": type, "count": count]
            if let low, let high { a["min"] = low; a["max"] = high }
            accessors.append(a)
            return accessors.count - 1
        }
        func flat(_ m: Mat4) -> [Float] { [m.c0, m.c1, m.c2, m.c3].flatMap { [$0.x, $0.y, $0.z, $0.w] } }
        // One tiny triangle, because an importer finds the skeleton through a skin.
        let attributes = ["POSITION": add([0, 0, 0, 0.01, 0, 0, 0, 0.01, 0] as [Float], 5126, "VEC3", 3, target: 34962, low: [0, 0, 0], high: [0.01, 0.01, 0]), "NORMAL": add([0, 0, 1, 0, 0, 1, 0, 0, 1] as [Float], 5126, "VEC3", 3, target: 34962),
                          "JOINTS_0": add([UInt16](repeating: 0, count: 12), 5123, "VEC4", 3, target: 34962), "WEIGHTS_0": add([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0] as [Float], 5126, "VEC4", 3, target: 34962)]
        let corners = add([0, 1, 2] as [UInt32], 5125, "SCALAR", 3, target: 34963), binds = add(flat(.identity) + bones.flatMap { flat(unturned($0.bind)) }, 5126, "MAT4", bones.count + 1)
        var nodes: [[String: Any]] = [["name": name, "mesh": 0, "skin": 0], ["name": "raiz"]], children = [[Int]](repeating: [], count: bones.count), top: [Int] = []
        for (i, b) in bones.enumerated() { if b.parent < 0 { top.append(i + 2) } else { children[b.parent].append(i + 2) } }
        nodes[1]["children"] = top
        for (i, b) in bones.enumerated() {
            let m = b.parent < 0 ? b.bind : unturned(bones[b.parent].bind) * b.bind, q = turn(m)
            var n: [String: Any] = ["name": b.name, "translation": [m.c3.x, m.c3.y, m.c3.z].map(Double.init), "rotation": [q.x, q.y, q.z, q.w].map(Double.init)]
            if !children[i].isEmpty { n["children"] = children[i] }
            nodes.append(n)
        }
        let clock = film.indices.map { Float($0) / Float(rate) }, input = add(clock, 5126, "SCALAR", clock.count, low: [0], high: [Double(clock.last!)])
        var samplers: [[String: Any]] = [], channels: [[String: Any]] = []
        for i in bones.indices {
            var at: [Float] = [], turns: [Float] = [], size: [Float] = [], last = film[0][i].turn
            for k in film {
                let b = k[i], q = (b.turn * last).sum() < 0 ? -b.turn : b.turn
                last = q
                at += [b.at.x, b.at.y, b.at.z]; turns += [q.x, q.y, q.z, q.w]; size += [b.size, b.size, b.size]
            }
            for (path, output) in [("translation", add(at, 5126, "VEC3", film.count)), ("rotation", add(turns, 5126, "VEC4", film.count)), ("scale", add(size, 5126, "VEC3", film.count))] {
                channels.append(["sampler": samplers.count, "target": ["node": i + 2, "path": path] as [String: Any]])
                samplers.append(["input": input, "output": output, "interpolation": "LINEAR"])
            }
        }
        while bin.count % 4 != 0 { bin.append(0) }
        let json: [String: Any] = [
            "asset": ["version": "2.0", "generator": "GTAExport"], "buffers": [["byteLength": bin.count]], "bufferViews": views, "accessors": accessors,
            "meshes": [["name": name, "primitives": [["attributes": attributes, "indices": corners] as [String: Any]]] as [String: Any]],
            "skins": [["joints": Array(1..<bones.count + 2), "inverseBindMatrices": binds, "skeleton": 1, "name": name] as [String: Any]],
            "animations": [["name": name, "samplers": samplers, "channels": channels] as [String: Any]], "nodes": nodes, "scenes": [["nodes": [0, 1]]], "scene": 0]
        var text = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        while text.count % 4 != 0 { text.append(0x20) }
        var out = Data()
        func word(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { out.append(contentsOf: $0) } }
        word(0x4654_6C67); word(2); word(12 + 8 + text.count + 8 + bin.count)
        word(text.count); word(0x4E4F_534A); out.append(text)
        word(bin.count); word(0x004E_4942); out.append(bin)
        try out.write(to: url)
    }
}

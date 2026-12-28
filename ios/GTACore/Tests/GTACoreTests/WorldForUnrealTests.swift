// What stands in the world of the game and that the bridge to Unreal does not carry: what stops feet, eyes and the camera, the doors, the loose goods, the
// cloths of the market, the stalls, and the people of the streets with their ways, trades and hours. Runs only on request: MUNDO=FOLDER.
// All of it in the axes of the game, in metres and radians. ios/tools/unreal/tabelas.mjs makes data tables of it.
import Foundation
import XCTest
@testable import GTACore

final class WorldForUnrealTests: XCTestCase {
    private func r(_ v: Double) -> Double { v.isFinite ? (v * 10000).rounded() / 10000 : v }

    func testWritesTheWorld() throws {
        guard let path = ProcessInfo.processInfo.environment["MUNDO"] else { throw XCTSkip("MUNDO=FOLDER writes it") }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func write(_ name: String, _ rows: [[String: Any]]) throws {
            XCTAssertFalse(rows.isEmpty, name)
            try JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys]).write(to: folder.appendingPathComponent(name + ".json"))
            print("MUNDO \(name): \(rows.count)")
        }
        let p = try WayPlayer(region: true, missions: MissionPlayer.book()), g = p.g, world = g.world, physics = world.physics
        let galilee = try XCTUnwrap(world.galilee), crowd = try XCTUnwrap(g.people?.crowd)

        // Town by town, so that a thing on the edge of two windows is written once.
        var windows = [("cafarnaum", Vec2(0, 0))]
        windows += galilee.towns.map { ($0.site.id, $0.center) }
        var seen = Set<ObjectIdentifier>(), solids: [[String: Any]] = []
        let leaves = Set(physics.doors.values.map { ObjectIdentifier($0.leaf) })
        for (town, middle) in windows {
            for o in physics.surfaces(near: middle, within: 420) where !leaves.contains(ObjectIdentifier(o)) && !o.isLoose && seen.insert(ObjectIdentifier(o)).inserted {
                let ground = world.terrain.heightAt(o.x, o.z), low = o.bottom.isFinite ? o.bottom : ground - 1, high = o.top.isFinite ? o.top : ground + 6
                guard high > low else { XCTFail("\(town): a solid with nothing between bottom and top at \(o.x), \(o.z)"); continue }
                solids.append(["vila": town, "x": r(o.x), "z": r(o.z), "meio_x": r(o.hx), "meio_z": r(o.hz), "rot": r(o.rot), "base": r(low), "topo": r(high), "sem_limite": !o.bottom.isFinite || !o.top.isFinite,
                               "para_pes": physics.walkSolids(o.x, o.z).contains { $0 === o }, "para_corpo": physics.solids(at: o.x, o.z).contains { $0 === o }, "pano": o.isCloth, "poste": o.isPole])
            }
        }
        try write("obstaculos", solids)
        try write("copas", windows.flatMap { town, middle -> [[String: Any]] in
            var known = Set<String>()
            return stride(from: -420.0, through: 420, by: 3).flatMap { a in stride(from: -420.0, through: 420, by: 3).flatMap { b in physics.foliage(at: Vec2(middle.x + a, middle.z + b)) } }
                .filter { known.insert("\($0.x) \($0.y) \($0.z)").inserted }.map { ["vila": town, "x": r($0.x), "y": r($0.y), "z": r($0.z), "raio": r($0.radius)] }
        })
        try write("portas", physics.doors.values.sorted { $0.home.id < $1.home.id }.map { d in
            func pose(_ f: Double) -> [Double] { let o = doorPose(d.home, f); return [r(o.x), r(o.z), r(o.rot)] }
            let o = doorPose(d.home, 0)
            return ["casa": d.home.id, "nome": d.home.name, "e_dele": d.home.isHis, "fechada": pose(0), "aberta": pose(1), "meio_x": r(o.hx), "meio_z": r(o.hz), "base": r(o.bottom), "topo": r(o.top), "comeca_aberta": d.home.id % 13 == 7]
        })

        // Loose things: what each is, and the pieces that draw it.
        let objects = try XCTUnwrap(g.objects), layout = try ObjectLayout.everywhere(world)
        XCTAssertEqual(layout.placements.count, objects.count)
        try write("objetos", layout.placements.enumerated().map { i, o in
            let k = o.kind.goods
            return ["ligacao": i + 1, "id": o.id, "tipo": o.kind.rawValue, "nome": k.name, "centro": [r(o.center.x), r(o.center.y), r(o.center.z)], "meio": [r(o.half.x), r(o.half.y), r(o.half.z)], "angulo": r(o.angle), "massa_kg": k.mass,
                    "atrito": k.friction, "quique": k.bounce, "densidade": k.density, "empurrao": k.push, "preso": o.kind.anchored, "carrega": o.kind.carriable, "caixa": o.kind.isBox]
        })
        let file = try XCTUnwrap(SceneryTests.file).get(), first = file.instances.count / SceneryFile.instanceStride, laid = world.dressing.chunks(file, first: first)
        func piece(_ name: String, _ i: SceneryInstance, near: Float, far: Float) -> [String: Any] {
            ["forma": name, "ligacao": Int(UInt16(littleEndian: i.scale.w)), "lugar": [r(Double(i.x)), r(Double(i.y)), r(Double(i.z))], "giro": [i.rotation.x, i.rotation.y, i.rotation.z, i.rotation.w].map { r(Double($0) / 32767) },
             "escala": [i.scale.x, i.scale.y, i.scale.z].map { r(Double(halfValue($0))) }, "de_m": r(Double(near)), "ate_m": far.isFinite ? r(Double(far)) : 1e6]
        }
        // The chunks are numbered as `Scenery.village` of unreal/Ponte numbers them, and "pecas" of its vila.json leads from there to the shape. The same places are emptied.
        var places = file.body.withUnsafeBytes { raw in (0..<first).map { raw.loadUnaligned(fromByteOffset: file.instances.lowerBound + $0 * SceneryFile.instanceStride, as: SceneryInstance.self) } } + laid.instances
        for c in world.dressing.cleared(file) { places[c.index] = c.instance }
        for c in file.cleared(under: physics.halls) { places[c.0] = c.1 }
        var pieces: [[String: Any]] = [], hidden = 0
        for (n, c) in (file.chunks + laid.chunks).enumerated() where c.isMovable {
            for i in c.instanceStart..<c.instanceStart + c.instanceCount {
                guard places[i].scale.x != 0 else { hidden += 1; continue }
                pieces.append(piece(c.name, places[i], near: c.near, far: c.far).merging(["trecho": n]) { $1 })
            }
        }
        print("MUNDO peças apagadas: \(hidden)")
        let drawn = Set(pieces.map { $0["ligacao"] as! Int })
        print("MUNDO objetos sem desenho: \((1...objects.count).filter { !drawn.contains($0) }.count), peças sem objeto: \(pieces.filter { $0["ligacao"] as! Int == 0 }.count)")
        try write("pecas-soltas", pieces)
        try write("toldos", world.dressing.awnings.map { piece("Feira / toldo", $0.instance, near: 0, far: Float($0.change)) })

        // With the numbers that the people know them by: those of the village, of the towns, and then of the fairs.
        let plan = try StreetPlan(StreetPlan(StreetPlan(json: Repo.data("ios/Dados/ruas.json"), terrain: world.terrain, homes: world.homes, routes: world.routes), in: galilee), in: world)
        for a in crowd.people { if let s = a.station { XCTAssertTrue(plan.market.contains { $0.id == s.id && $0.x == s.x && $0.z == s.z }, "stall \(s.id) of \(a.id)") } }
        try write("bancas", plan.market.map { s in
            ["id": s.id, "servico": s.kind.rawValue, "lugar": [r(s.x), r(s.y), r(s.z)], "rot": r(s.rot), "vendedor": s.merchant.map { [r($0.x), r($0.z)] } ?? [], "fregues": [r(s.approach.x), r(s.approach.z)], "toldo": s.canopy, "bairro": s.district]
        })

        // The people as they are when the street begins, with the hours at which they are out.
        let costumes = try XCTUnwrap(StreetCasting.costumes(crowd.people, PersonCatalog(json: Repo.data("src/data/portraits.json"), later: JSONDecoder().decode([PersonSpec].self, from: Repo.data("ios/Dados/pessoas.json")))))
        try write("moradores", crowd.people.map { a in
            var hours: [[Double]] = []
            for k in 0..<240 {
                let h = Double(k) / 10
                guard StreetHours.isOut(a, h) else { continue }
                if let last = hours.last, h - last[1] < 0.15 { hours[hours.count - 1][1] = h } else { hours.append([h, h]) }
            }
            let w = Wardrobe.all[a.model], m = Manner.fitting(a)
            return ["id": a.id, "figura": costumes[a.id]?.figure ?? PersonCatalog.cast[a.model], "sem_tingir": costumes[a.id]?.isNatural ?? false, "guarda_roupa": a.model, "cor": a.palette, "idoso": w.senior, "mulher": w.female, "altura": r(a.height), "corpulencia": r(a.build),
                    "oficio": a.occupation, "motivo": a.purpose.rawValue, "maneira": "\(m)", "passo": r(a.pace), "mais_depressa": r(m.fastest), "banca": a.station?.id ?? -1, "conversa_com": a.partner ?? -1, "viaja_com": a.travellingWith ?? -1,
                    "no_pier": a.deck, "volta_fechada": a.loop, "ferramenta": a.tool.map { "\($0)" } ?? "", "carga": cargo(for: a).map { "\($0)" } ?? "", "lugar": [r(a.pos.x), r(a.y), r(a.pos.z)], "rumo": r(a.heading),
                    "olha_para": a.watch.map { [r($0.x), r($0.z)] } ?? [], "rota": a.route.map { [r($0.x), r($0.z)] }, "na_rua_h": hours.map { $0.map(r) }, "rotulo": StreetCrowd.label(a)]
        })
    }
}

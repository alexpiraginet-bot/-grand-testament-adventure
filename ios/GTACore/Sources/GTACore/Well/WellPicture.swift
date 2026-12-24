// The well that he uses, as the renderer draws it: port of `wellLift` in src/well-lift.ts and of the wells in src/market-scene.ts.
// The shapes come from ios/tools/cenario/poco.mjs.
import Foundation

/// The well near the hero has moving parts, also at rest. All the others stay as they were baked.
public final class WellPicture {
    /// The names of the baked shapes, without `Poço / `.
    enum Part: String, CaseIterable {
        case stone = "pedra", coping = "borda", posts = "postes", spindle = "eixo", eye = "argola", lever = "alavanca", pail = "balde"
        case rivets = "ferragens", bow = "alça", grip = "punho", knot = "nó", jar = "cantil", back = "volta", drop = "gota"
    }

    /// The baked shapes at rest, which the moving parts replace.
    static let still: Set = ["Mercado / well", "Mercado / waiting"]
    private static let main = WellRope(sides: 9, segments: 80, eye: 20), loose = WellRope(sides: 9, segments: 80, eye: 27)
    private static let atRest = Winch.frame(0)
    /// The two fixed eyes, on the arms of the posts.
    private static let outlets: [(at: Point3, turn: Rotation3)] = {
        let line = atRest.line, a = way(line[0], line[1]), b = way(line[1], line[2]), axis = unit(Point3(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z))
        return [-1.0, 1.0].map { s in
            (Point3(x: s * line[1].x, y: line[1].y, z: s * line[1].z), Rotation3(fromUp: Point3(x: s * axis.x, y: axis.y, z: s * axis.z)))
        }
    }()

    private let shapes: [Part: Int]
    private let wells: [Station]
    /// The pieces at rest of each well that give way to the moving ones.
    private let resting: [Int: [(index: Int, rest: SceneryInstance)]]
    private var last: Vec2?, side = 1.0, drawing = false, hidden: Int?
    /// The well with moving parts.
    public private(set) var well: Station?
    /// Ropes, with the material of the shape `Poço / volta`, and the surfaces of the water in the order in which they are drawn. Points are in the world.
    public private(set) var ropes = WellMesh(), water = WellMesh()
    private var frame = atRest

    /// `loose` knows the wells that are not in the file.
    public init(_ s: SceneryFile, wells: [Station], loose: LoosePieces? = nil) throws {
        var found: [Part: Int] = [:], pieces: [Int: [(Int, SceneryInstance)]] = [:]
        try s.body.withUnsafeBytes { raw in
            for (c, chunk) in s.chunks.enumerated() {
                if chunk.isPlaced, chunk.name.hasPrefix("Poço / "), let part = Part(rawValue: String(chunk.name.dropFirst(7))) { found[part] = c }
                guard Self.still.contains(chunk.name) else { continue }
                for i in chunk.instanceStart..<chunk.instanceStart + chunk.instanceCount {
                    let own = raw.loadUnaligned(fromByteOffset: s.instances.lowerBound + i * SceneryFile.instanceStride, as: SceneryInstance.self)
                    guard let w = wells.first(where: { hypot($0.x - Double(own.x), $0.z - Double(own.z)) < 0.05 }) else { throw SceneryError.damaged(chunk.name) }
                    pieces[w.id, default: []].append((i, own))
                }
            }
        }
        if let lost = Part.allCases.first(where: { found[$0] == nil }) { throw SceneryError.damaged("Poço / " + lost.rawValue) }
        for piece in loose?.wells ?? [] {
            if let w = wells.first(where: { $0.kind == .well && hypot($0.x - Double(piece.rest.x), $0.z - Double(piece.rest.z)) < 0.05 }) { pieces[w.id, default: []].append((piece.index, piece.rest)) }
        }
        (shapes, resting) = (found, pieces)
        self.wells = wells.filter { $0.kind == .well }
    }

    private func closest(_ p: Vec2) -> Station? {
        if let well, distance(p, Vec2(well.x, well.z)) < 8 { return well }
        return wells.map { ($0, distance(p, Vec2($0.x, $0.z))) }.filter { $0.1 < 6.4 }.min { $0.1 < $1.1 }?.0
    }

    /// Once per frame. `rig` is `WellDraw.rig`. Returns the instances of the baked list to write again, as `LoosePieces.follow` does.
    public func update(hero: Vec2, rig: WellDraw.Rig?) -> [(index: Int, instance: SceneryInstance)] {
        let moved = last.map { distance($0, hero) > 2.1 } ?? true, before = well
        if let rig { well = rig.station } else if moved || drawing { well = closest(hero) }
        if moved { last = hero }
        if let well, well.id != before?.id, rig == nil {
            side = (hero.x - well.x) * sin(well.rot) + (hero.z - well.z) * cos(well.rot) < 0 ? -1 : 1
        }
        if let rig { side = rig.side }
        let changed = well?.id != before?.id || rig != nil || drawing
        drawing = rig != nil
        frame = rig?.frame ?? Self.atRest
        if changed { weave() }
        guard hidden != well?.id else { return [] }
        let back = hidden.flatMap { resting[$0] } ?? [], away = well.flatMap { resting[$0.id] } ?? []
        hidden = well?.id
        return back.map { ($0.index, $0.rest) } + away.map { ($0.index, $0.rest.hidden) }
    }

    private func weave() {
        (ropes, water) = (WellMesh(), WellMesh())
        if let well { Self.weave(frame, WellPlace(well, side: side), &ropes, &water) }
    }
    static func weave(_ f: WinchFrame, _ place: WellPlace, _ ropes: inout WellMesh, _ water: inout WellMesh) {
        let passed = f.turn * Winch.drumRadius
        main.draw(f.rope, offset: passed, phase: place.yaw == place.rot ? 0 : .pi, place, into: &ropes)
        loose.draw(f.line, offset: -passed, phase: 0, place, into: &ropes)
        WellWater.draw(f, place, into: &water)
    }

    /// The pieces of the well, chunk by chunk.
    public func drawn(limit: Int) -> (instances: [SceneryInstance], runs: [LoosePieces.Run]) {
        guard let well else { return ([], []) }
        var lists: [Int: [SceneryInstance]] = [:]
        for p in Self.pieces(frame, well, side) { lists[shapes[p.part]!, default: []].append(SceneryInstance(at: p.at, p.turn, scale: p.scale)) }
        return LoosePieces.runs(lists, limit: limit)
    }

    struct Piece { let part: Part; let at: Point3; let turn: Rotation3; let scale: Float3 }
    static func pieces(_ f: WinchFrame, _ well: Station, _ side: Double) -> [Piece] {
        let place = WellPlace(well, side: side), axle = Point3(x: 0, y: Winch.beam, z: 0), foot = Point3(x: 0, y: 0, z: 0)
        // Staves, strands and timber keep their place when he comes back on the other side.
        let own = WellPlace(well, side: 1), reverse = Rotation3(yaw: side < 0 ? .pi : 0)
        var list: [Piece] = []
        func put(_ part: Part, _ p: Point3, _ turn: Rotation3, _ scale: Float3 = Float3(1, 1, 1)) {
            list.append(Piece(part: part, at: place.point(p), turn: place.turn * turn, scale: scale))
        }
        func fixed(_ part: Part, _ p: Point3, _ turn: Rotation3) { list.append(Piece(part: part, at: own.point(p), turn: own.turn * turn, scale: Float3(1, 1, 1))) }
        for part in [Part.stone, .coping, .posts] { fixed(part, foot, Rotation3()) }
        fixed(.spindle, axle, .aroundX(f.turn * side))
        for o in outlets { fixed(.eye, o.at, o.turn) }
        put(.back, foot, Rotation3(yaw: .pi))
        put(.lever, axle, .aroundX(atan2(-f.guide.z, Winch.beam - f.guide.y)) * reverse)
        let a = way(f.rope[0], f.guide), b = way(f.guide, f.rope[2])
        put(.eye, f.guide, Rotation3(fromUp: unit(Point3(x: -a.x - b.x, y: -a.y - b.y, z: -a.z - b.z))) * reverse)
        for part in [Part.pail, .rivets] { put(part, f.bucket, .aroundX(f.tilt) * reverse) }
        let hang = Rotation3.aroundX(f.bail), k = hang.turning(Point3(x: f.rope[2].x - f.pivot.x, y: Winch.bailRise, z: 0))
        for part in [Part.bow, .grip] { put(part, f.pivot, hang * reverse) }
        put(.knot, Point3(x: f.pivot.x + k.x, y: f.pivot.y + k.y, z: f.pivot.z + k.z), hang * reverse)
        // The web version fades the flask in and out within 0.13 s, while the hand covers it.
        if f.jarWeight > 0.5 { put(.jar, f.jar, Rotation3()) }
        for d in WellWater.drops(f) { put(.drop, d.at, d.turn, d.scale) }
        return list
    }

    private static func way(_ a: Point3, _ b: Point3) -> Point3 { unit(Point3(x: b.x - a.x, y: b.y - a.y, z: b.z - a.z)) }
    private static func unit(_ v: Point3) -> Point3 {
        let l = (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot()
        return Point3(x: v.x / l, y: v.y / l, z: v.z / l)
    }
}

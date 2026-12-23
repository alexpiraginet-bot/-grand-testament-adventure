// Port of src/handwork.ts and of the placing in src/handwork-art.ts: keeps the workshop between visits, moves a piece
// smoothly between the table and the hands, and says what has to be drawn where.
import Foundation

public final class Handwork {
    private struct Transfer {
        let id: Int, from: Point3, yaw: Double, toss: Bool, duration: Double
        var t = 0.0
        func place(_ end: Point3) -> Point3 {
            let u = min(1, t / duration), q = toss ? 1 - (1 - u) * (1 - u) : u * u * (3 - 2 * u)
            return Point3(x: mix(from.x, end.x, q), y: mix(from.y, end.y, q) + sin(u * .pi) * 0.078, z: mix(from.z, end.z, q))
        }
    }

    public let bench: Workshop
    private let life: Household
    private var transfer: Transfer?
    /// Between his palms, and the direction he faces.
    private var hands = Point3(x: 0, y: 0, z: 0), facing = 0.0
    private var store: KeyValueStore?
    private var key = ""
    private var writable = false

    init(_ life: Household, _ tables: [Worktop]) {
        self.life = life
        bench = Workshop(life.physics, tables)
    }

    func bind(_ save: String, _ store: KeyValueStore?) {
        self.store = store
        key = "gta.workshop.r17." + save
        transfer = nil
        bench.restore(nil)
        guard let store, let raw = try? store.getItem(key) else { writable = store != nil; return }
        writable = bench.restore(raw, delivery: delivering)
    }

    func persist() {
        guard bench.dirty || bench.pending, writable, let store else { return }
        writable = (try? store.setItem(key, bench.encode())) != nil
        bench.saved()
    }

    private var delivering: Bool { life.trade.destination >= 0 }
    /// The jar of an order, a piece of a table or one on its way to his hands.
    public var carrying: Bool { bench.held != nil || delivering || transfer != nil }

    /// What both hands hold now, and how far his arms have followed something that he throws, `dt` later.
    var inHands: WorkKind? { transfer != nil ? nil : delivering ? .jar : bench.held?.kind }
    func release(in dt: Double) -> Double? { transfer.flatMap { $0.toss ? min(1, ($0.t + dt) / $0.duration) : nil } }

    func targets(_ p: Walker, speed: Double) -> [ActionTarget] { delivering || transfer != nil ? [] : bench.targets(p, speed: speed) }

    func use(_ action: Workshop.Action, _ p: Walker, speed: Double) -> Bool {
        if transfer != nil || delivering { return false }
        let carried = bench.held != nil, result = bench.use(action, p, speed: speed)
        if !result.note.isEmpty { life.say(result.note, result.ok ? 2.3 : 3.1) }
        if result.ok, let v = result.piece {
            let toss = action == .toss
            transfer = Transfer(id: v.id, from: carried ? hands : v.point, yaw: carried ? -p.heading : v.yaw, toss: toss,
                                duration: toss ? 0.182 : v.mode == .moving ? 0.128 : 0.325)
            persist()
        }
        return result.ok
    }

    /// The potter gives the jar of an order only to free hands.
    func canTrade(_ kind: Service) -> Bool {
        guard bench.held != nil || transfer != nil, kind == .potter else { return true }
        life.say("Apoie o objeto antes de pegar o jarro da encomenda.")
        return false
    }

    /// `palms`: the point between his hands, or nil for a place in front of the chest.
    func update(_ dt: Double, _ p: Walker, feet: Double, palms: Point3? = nil) {
        facing = p.heading
        hands = palms ?? Point3(x: p.pos.x + sin(p.heading) * 0.43, y: feet + 1.045, z: p.pos.z - cos(p.heading) * 0.43)
        hands.y -= (delivering ? .jar : bench.held?.kind ?? .jar).shape.grip
        bench.advance(dt, p.pos)
        if bench.active == 0 && bench.dirty { persist() }
        if var now = transfer {
            now.t += dt
            transfer = now.t >= now.duration ? nil : now
        }
    }

    // MARK: Picture

    public struct Drawn { public let kind: WorkKind; public let instance: SceneryInstance; public let at: Point3; let resting: Bool; let normal: Vec2 }
    private static let tones: [UInt32] = [0xfff9ed, 0xd5a784, 0xebb990, 0xffdfbf, 0xe3d0b2]

    static func instance(_ kind: WorkKind, _ v: WorkPiece?, at p: Point3, yaw: Double, id: Int) -> SceneryInstance {
        let shape = kind.shape, lean = v.map { Vec2($0.leanX, $0.leanZ) } ?? Vec2(0, 0), normal = v.map { Vec2($0.normalX, $0.normalZ) } ?? Vec2(0, 0)
        var at = p, turn = Rotation3.aroundX(lean.x + normal.x) * .aroundZ(lean.z + normal.z) * Rotation3(yaw: yaw)
        at.y += shape.foot * hypot(lean.x, lean.z)
        if kind == .yarn, let v {
            // It turns around its middle.
            turn = Rotation3(axis: Point3(x: cos(v.rollAxis), y: 0, z: -sin(v.rollAxis)), v.roll) * turn
            let down = turn.turning(Point3(x: 0, y: -shape.radius, z: 0))
            at = Point3(x: at.x + down.x, y: at.y + shape.radius + down.y, z: at.z + down.z)
        }
        return SceneryInstance(at: at, turn, tone: tones[abs(id) % tones.count])
    }

    public func drawn(around hero: Vec2, within far: Double) -> [Drawn] {
        var list: [Drawn] = []
        for v in bench.items where v.mode != .broken {
            var at = v.mode == .held ? hands : v.point, yaw = v.mode == .held ? -facing : v.yaw
            if let transfer, transfer.id == v.id {
                at = transfer.place(at)
                yaw = lerpAngle(transfer.yaw, yaw, min(1, transfer.t / transfer.duration))
            }
            if hypot(at.x - hero.x, at.z - hero.z) > far { continue }
            list.append(Drawn(kind: v.kind, instance: Self.instance(v.kind, v, at: at, yaw: yaw, id: v.id), at: at,
                              resting: v.mode == .rest && transfer?.id != v.id, normal: Vec2(v.normalX, v.normalZ)))
        }
        if delivering { list.append(Drawn(kind: .jar, instance: Self.instance(.jar, nil, at: hands, yaw: -facing, id: 1), at: hands, resting: false, normal: Vec2(0, 0))) }
        return list
    }

    /// The pieces of what broke, which shrink into the ground when their time is over.
    static func shards(_ field: DebrisField, around hero: Vec2, within far: Double) -> [(kind: ClayKind, shape: Int, instance: SceneryInstance, contact: SceneryInstance?)] {
        field.breaks.filter { hypot($0.x - hero.x, $0.z - hero.z) <= far }.flatMap { b in
            let fade = ease(min(1, b.life - b.time)), kit = Clay.kits[b.kind]!
            return b.parts.map { v in
                let at = Point3(x: v.x, y: v.floor + (v.y - v.floor) * fade, z: v.z)
                let turn = Rotation3.aroundX(v.normalX) * .aroundZ(v.normalZ) * Rotation3(yaw: v.yaw) * .aroundX(v.tilt), s = Float(fade * b.scale)
                var pad = v.asleep ? Self.contact(Point3(x: v.x, y: v.floor, z: v.z), kit[v.shape].radius * 3.1 * fade * b.scale, Vec2(v.normalX, v.normalZ)) : nil
                // The water runs out on the ground and dries.
                if b.spill > 0 && v.shape == 0 {
                    pad = Self.contact(Point3(x: b.x, y: v.floor + 0.004, z: b.z), 2 * b.spill * ease(min(1, b.time / 1.6)) * ease(min(1, (b.life - b.time) / 20)), Vec2(v.normalX, v.normalZ))
                }
                return (b.kind, v.shape, SceneryInstance(at: at, turn, scale: Float3(s, s, s), tone: Self.tones[b.id % Self.tones.count]), pad)
            }
        }
    }

    static func contact(_ p: Point3, _ width: Double, _ normal: Vec2) -> SceneryInstance {
        let w = Float(width)
        return SceneryInstance(at: Point3(x: p.x, y: p.y + 0.003, z: p.z), Rotation3(xyz: normal.x, 0, normal.z), scale: Float3(w, w, w))
    }
}

/// The baked shapes of the crafts, and the lists of the renderer in every frame.
public final class CraftShapes {
    private let pieces: [WorkKind: (near: Int, far: Int)]
    private let shards: [ClayKind: [Int]]
    private let contact, float, fish: Int

    public init(_ s: SceneryFile) throws {
        var named: [String: Int] = [:]
        for (i, c) in s.chunks.enumerated() where c.isPlaced { named[c.name] = i }
        func find(_ name: String) throws -> Int {
            guard let i = named[name] else { throw SceneryError.damaged(name) }
            return i
        }
        pieces = try Dictionary(uniqueKeysWithValues: WorkKind.allCases.map { ($0, (try find("Ofício / \($0.rawValue) próximo"), try find("Ofício / \($0.rawValue) distante"))) })
        shards = try Dictionary(uniqueKeysWithValues: ClayKind.allCases.map { kind in (kind, try Clay.kits[kind]!.indices.map { try find("Caco / \(kind.rawValue) \($0)") }) })
        (contact, float, fish) = (try find("Ofício / Contato"), try find("Pesca / Flutuadores de cortiça"), try find("Pesca / Captura da rede"))
    }

    public func drawn(_ work: Handwork, _ net: NetPicture?, _ objects: ObjectPhysics? = nil, hero: Vec2, detail: Double, limit: Int) -> (instances: [SceneryInstance], runs: [LoosePieces.Run]) {
        let near = 14 * detail
        var lists: [Int: [SceneryInstance]] = [:]
        for p in work.drawn(around: hero, within: 62 * detail) {
            let away = hypot(p.at.x - hero.x, p.at.z - hero.z), shape = pieces[p.kind]!
            lists[away < near ? shape.near : shape.far, default: []].append(p.instance)
            if p.resting && away < near * 2.0.squareRoot() { lists[contact, default: []].append(Handwork.contact(p.at, p.kind.shape.radius * 3.1, p.normal)) }
        }
        let far = near * 3.0.squareRoot(), village = objects?.breaks.map { Handwork.shards($0.field, around: hero, within: far * 1.6) } ?? []
        for v in Handwork.shards(work.bench.debris, around: hero, within: far) + village {
            lists[shards[v.kind]![v.shape], default: []].append(v.instance)
            if let pad = v.contact { lists[contact, default: []].append(pad) }
        }
        if let net {
            lists[float] = net.floats
            if !net.fish.isEmpty { lists[fish] = net.fish }
        }
        return LoosePieces.runs(lists, limit: limit)
    }
}

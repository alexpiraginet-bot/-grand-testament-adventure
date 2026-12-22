// What he works with at the helm of a boat without a crew: both oars, or the tiller and the sheet of the sail, and what the
// hull leaves on the lake. Port of src/free-boat-rig.ts. The skiff has its own oars in BoatWater.
import Foundation

public struct HelmRig {
    /// Baked under "Barco / …". A piece of the other side is its mirror image.
    public enum Shape: String, CaseIterable, Sendable {
        case oar = "remo", forks = "forquetas", fittings = "cunho", tiller = "cana", shoe = "leme", pole = "varejão"
        case oarRests = "apoios dos remos", poleRest = "apoios do varejão", socket = "soquete", mirroredSocket = "soquete a bombordo"
    }
    public struct Piece: Sendable { public let shape: Shape; let at: Point3; let turn: Rotation3; let scale: Float3 }
    struct Grip { let sign: Double; var palm = Point3(x: 0, y: 0, z: 0), socket = Point3(x: 0, y: 0, z: 0), tip = Point3(x: 0, y: 0, z: 0); var isWet = false, last = -Double.infinity }

    private static let socket = Point3(x: FreeBoats.station.x + 0.493, y: 1.066, z: 0.971), head = Point3(x: -1.68, y: 1.04, z: 0.66)
    private static let block = Fleet.hull(-0.39, 1, -1), belay = Point3(x: 0.38, y: 0.542, z: -0.48), stern = Point3(x: -4.36, y: -0.22, z: 1.06)
    private static let parts = 9, color = colorBytes(0xb89059)

    private let pier: BoatRide.Site
    public private(set) var pieces: [Piece] = []
    /// The rope of the sail through its block, his hand and the cleat.
    public private(set) var sheet: [CordSegment] = []
    public private(set) var wake = BoatWake()
    private(set) var eddies: [Oars.Eddy] = []
    /// Where his wrists should be, in his own frame: right, up, back. Nil when his hands are free.
    public private(set) var wrists: [Point3]?
    private(set) var tools = PierTools()
    /// Port, then starboard, in the frame of the hull.
    private(set) var grips = [Grip(sign: -1), Grip(sign: 1)]
    private(set) var rudder = 0.0, splashes = 0
    private(set) var isRowing = false
    /// The wake is still on the lake.
    private(set) var isShown = false
    private var current: FreeBoatPilot?
    private(set) var time = 0.0
    private var lastDriven = -Double.infinity, last = Vec2(0, 0), bowAt = -Double.infinity, heardAt = -Double.infinity

    init(_ pier: BoatRide.Site) { self.pier = pier }

    /// `strike` makes rings on the lake. `isSteady` is false while he is in the air. Returns whether a splash is to be heard.
    mutating func update(_ ride: BoatRide, _ hero: Walker, isSteady: Bool = true, time t: Double, _ wave: BoatPose.Wave,
                         bed: (Double, Double) -> Double, strike: (Double, Double, Double) -> Void = { _, _, _ in }) -> Bool {
        let others = ride.others
        var boat = ride.helm.isBoarding || ride.deck.isActive ? nil : others.active, pose = others.activePose
        // He let it go: what it left behind stays while it comes to rest.
        if boat == nil, pose == nil, let old = current, old.anchored, t >= time, t - lastDriven < 5 { (boat, pose) = (old, old.pose(wave)) }
        let isNew = current !== boat || t < time || pose.map { hypot($0.x - last.x, $0.z - last.z) > 9 } == true
        (time, current, pieces, sheet, wrists, isShown) = (t, boat, [], [], nil, false)
        guard let p = boat, let pose else { return false }
        isShown = true
        if isNew {
            wake = BoatWake()
            (bowAt, heardAt) = (-.infinity, -.infinity)
            for i in grips.indices { (grips[i].isWet, grips[i].last) = (false, -.infinity) }
        }
        last = Vec2(pose.x, pose.z)
        let f = HullFrame(pose, p.plan.scale)
        wake.update(active: true, speed: p.speed, travelled: p.travelled, pose, time: t)
        if abs(p.speed) > 1.27 && t - bowAt > 0.38 {
            let lead = f.scale * (p.speed > 0 ? 3.13 : -3.29)
            strike(p.x + cos(pose.yaw) * lead, p.z - sin(pose.yaw) * lead, min(0.84, abs(p.speed) * 0.17))
            bowAt = t
        }
        if p.anchored { return false }
        lastDriven = t
        isRowing = p.plan.sail == .bare
        tools.start(p, f, others.channel, pier: pier, time: t, isNew: isNew, wave, bed: bed)
        let before = splashes
        func stir(_ at: Point3, _ power: Double) {
            eddies = (eddies + [Oars.Eddy(at: Vec2(at.x, at.z), heading: pose.yaw + 0.269 * sin(5.62 * t), begin: t)]).suffix(8)
            strike(at.x, at.z, power)
            splashes += 1
        }
        if let d = tools.dip { stir(d, 0.32) }
        let goals = grips.map { tools.wrist($0.sign, target($0.sign, p)) }, body = Rotation3(yaw: -hero.heading)
        wrists = goals
        for (i, w) in goals.enumerated() where isSteady || isNew {
            let q = body.turning(w)
            grips[i].palm = f.local(Point3(x: hero.pos.x + q.x, y: ride.seat.y + q.y - 0.031, z: hero.pos.z + q.z))
        }
        let size = Float3(repeating: Float(f.scale)), here = Point3(x: pose.x, y: pose.y, z: pose.z)
        if isRowing {
            // The forks stay low until both shafts are over the rail.
            let up = p.id == 1 ? 0.48 + 0.457 * smoothstep(tools.open, 0.36, 0.73) : 1
            pieces.append(Piece(shape: .forks, at: f.world(Point3(x: 0, y: 0.428 * (1 - up), z: 0)), turn: f.turn, scale: size * Float3(1, Float(up), 1)))
            for i in grips.indices where row(i, p, f, wave) { stir(grips[i].tip, 0.27 + 0.49 * p.effort) }
        } else {
            pieces.append(Piece(shape: .fittings, at: here, turn: f.turn, scale: size))
            let way = (tools.helm(1, grips[1].palm) - Self.head).unit
            rudder = clamp(p.turn * 0.53, -0.46, 0.46)
            pieces.append(Piece(shape: .tiller, at: f.world(Self.head), turn: f.turn * PierTools.aim(way, 0), scale: size))
            pieces.append(Piece(shape: .shoe, at: f.world(Self.stern), turn: f.turn * Rotation3(yaw: rudder), scale: size))
            let grip = tools.helm(-1, grips[0].palm), tension = clamp(p.trim)
            sheet = rope(Self.block, grip, 0.158 - 0.137 * tension, f) + rope(grip, Self.belay, 0.115 + 0.023 * tension, f)
        }
        if let pole = tools.pole {
            pieces.append(Piece(shape: .pole, at: f.world(pole.at), turn: f.turn * pole.turn, scale: Float3(1, 1, 1)))
            for shape in p.id == 1 ? [Shape.poleRest, .oarRests] : [tools.side < 0 ? .mirroredSocket : .socket] { pieces.append(Piece(shape: shape, at: here, turn: f.turn, scale: size)) }
        }
        guard splashes != before, t - heardAt > 0.32 else { return false }
        heardAt = t
        return true
    }

    /// Wrists on the oars, or one on the sheet and one on the tiller.
    private func target(_ sign: Double, _ p: FreeBoatPilot) -> Point3 {
        if p.plan.sail == .bare {
            let drive = clamp(p.speed / 1.23 - 1.32 * sign * p.turn, -1, 1), lift = p.effort * (0.41 + 0.59 * abs(drive)) * (0.5 + 0.5 * sin(p.stroke))
            return Point3(x: sign * (0.187 + 0.021 * lift), y: 1.094 + 0.227 * lift, z: -0.335 + 0.115 * cos(p.stroke) * p.effort * drive)
        }
        let turn = clamp(p.turn * 1.4, -1, 1), pull = clamp(p.trim), taut = 0.028 * sin(time * 1.61) * (0.27 + 0.73 * pull) + 0.38 * p.windHeel
        return sign < 0 ? Point3(x: -0.263 - 0.045 * pull, y: 1.106 + 0.119 * pull + taut, z: -0.338 + 0.099 * pull + taut)
            : Point3(x: 0.275 - 0.093 * turn, y: 1.07 - 0.022 * turn - taut * 0.48, z: -0.236 + 0.033 * turn)
    }

    /// True when the blade goes in.
    private mutating func row(_ i: Int, _ p: FreeBoatPilot, _ f: HullFrame, _ wave: BoatPose.Wave) -> Bool {
        let sign = grips[i].sign, palm = grips[i].palm, pin = Point3(x: Self.socket.x, y: Self.socket.y, z: Self.socket.z * sign)
        let way = (pin - palm).unit, feather = smoothstep(-sin(p.stroke), 0.02, 0.87) * p.effort * sign * 1.16
        let folded = tools.fold(sign, palm, way, feather, scale: f.scale), at = folded?.at ?? palm, turn = folded?.turn ?? PierTools.aim(way, feather)
        let shaft = Oars.shaft / f.scale, tip = f.world(at + (folded == nil ? way : turn.turning(Point3(x: 0, y: 0, z: 1))) * shaft)
        pieces.append(Piece(shape: .oar, at: f.world(at), turn: f.turn * turn, scale: Float3(1, 1, 1)))
        grips[i].socket = pin
        grips[i].tip = tip
        let wet = tip.y < wave(tip.x, tip.z), enters = wet && !grips[i].isWet && p.effort > 0.22 && time - grips[i].last > 0.32
        if enters { grips[i].last = time }
        grips[i].isWet = wet
        return enters
    }

    private func rope(_ a: Point3, _ b: Point3, _ sag: Double, _ f: HullFrame) -> [CordSegment] {
        let points = (0...Self.parts).map { i -> Point3 in
            let k = Double(i) / Double(Self.parts)
            var p = a.toward(b, k)
            p.y -= 4 * sag * k * (1 - k)
            return f.world(p)
        }
        return zip(points, points.dropFirst()).map { CordSegment($0, $1, 0.017 * f.scale, color: Self.color) }
    }
}

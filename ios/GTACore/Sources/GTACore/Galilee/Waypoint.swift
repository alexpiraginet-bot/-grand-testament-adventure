// Names of places and what the line about the marked place says: port of src/navigation.ts.
import Foundation

/// Where he is, without the houses.
public func districtName(_ p: Vec2) -> String {
    if let port = PortSite.all.first(where: { squared($0.at, p) < 68 * 68 }) { return port.label }
    if let site = GalileeSite.everywhere.first(where: { squared($0.square, p) < 330 * 330 }) { return site.name }
    if let yard = yards.first(where: { hypot($0.x - p.x, $0.z - p.z) < $0.radius * 1.5 }) { return yard.name }
    if abs(p.x) > 245 || p.z < -210 { return "Galileia" }
    if p.z > 311 { return "Mar da Galileia" }
    return p.z > 201 ? "Caminho da praia" : "Cafarnaum"
}

/// The land away from the towns: Galilee in the west, and beyond the Jordan and the lake the country of Philip in the north and the ten
/// cities in the south. The border between the last two is only about where it was.
public func landName(_ p: Vec2) -> String {
    let river = p.z < 0 ? 4300.0 : p.z < 18900 ? 6200 : 1000
    return p.x < river ? "Galileia" : p.z < 8500 ? "Gaulanítide" : "Decápole"
}

/// What the free visit tells of the country around him: the towns of the wider land by their name, and the open road beyond the lake.
func countryTale(_ p: Vec2) -> String {
    if let town = GalileeSite.beyond.first(where: { squared($0.square, p) < 330 * 330 }) { return "As bancas de \(town.name) recebem quem vem pela estrada." }
    if max(abs(p.x), abs(p.z)) > WiderField.inner { return "A estrada segue entre campos, poços e aldeias." }
    return "As bancas de Cafarnaum recebem viajantes de toda a região."
}

/// About how long it takes at the chosen pace.
public func travelTime(_ seconds: Double) -> String {
    seconds > 60 ? "≈ \(max(1, Int((seconds / 60 + 0.5).rounded(.down)))) min" : "≈ \(max(1, Int(seconds.rounded(.up)))) s"
}

/// The line at the top of the screen that leads to the marked place.
public final class Waypoint {
    public struct Line: Equatable, Sendable {
        public let name, distance: String
        /// Turn of the arrow in radians, 0 = straight ahead of the camera.
        public let turn: Double
        /// Time that is left, or "Aguarde", while he walks by himself.
        public let eta: String?
        /// The button 4× is there, and pressed.
        public let canAccelerate, isAccelerated: Bool
    }

    public private(set) var pin: MapPin?
    private var delivery: Int?
    private var eta: String?, etaLeft = 0.0, fast = false

    public init() {}

    public func mark(_ p: MapPin?) { pin = p }

    /// An order of the potter brings its own mark, but not over a route or a pier that he had chosen before the start.
    func follow(_ destination: Int, _ stations: [Station]) {
        if destination == delivery { return }
        if stations.indices.contains(destination) {
            if delivery != nil || pin == nil { pin = VillageMap.pin(stations[destination], delivery: true) }
        } else if pin?.label.hasPrefix("Entrega · ") == true { pin = nil }
        delivery = destination
    }

    /// Once a frame. `path` and `hint` come from the guide, `home` tells in which house a place is, and `hold` keeps the mark
    /// until he does something there. Nil when nothing is marked, or when he has arrived.
    public func update(_ dt: Double, at p: Vec2, yaw: Double, path: [Vec2], hint: String?, cruise: RoadCruise, home: (Vec2) -> Int?, hold: Bool = false) -> Line? {
        guard let pin else { return nil }
        let remaining = cruise.isActive ? cruise.remaining : nil
        if remaining != nil {
            etaLeft -= dt
            if fast != cruise.isAccelerated || etaLeft <= 0 || eta == nil {
                (fast, etaLeft) = (cruise.isAccelerated, 0.3)
                eta = cruise.isWaiting ? "Aguarde" : travelTime(cruise.etaSeconds)
            }
        } else { (eta, etaLeft) = (nil, 0) }
        let aim = hint != nil ? path.last ?? pin.at : pin.at, d = distance(aim, p)
        if !hold && remaining == nil && d < 1.7 && hint == nil && home(p) == home(pin.at) { self.pin = nil; return nil }
        let next = path.dropFirst().first { distance($0, p) > 0.55 } ?? pin.at
        let name = remaining == nil ? hint ?? pin.label : pin.label.components(separatedBy: " · ").last ?? pin.label
        return Line(name: name, distance: Self.metres(remaining ?? d), turn: atan2(next.x - p.x, -(next.z - p.z)) - yaw, eta: eta,
                    canAccelerate: cruise.isEligible, isAccelerated: cruise.isAccelerated)
    }

    static func metres(_ d: Double) -> String {
        guard d >= 1000 else { return "\(Int((d + 0.5).rounded(.down))) m" }
        let tenths = Int((d / 100 + 0.5).rounded(.down))
        return "\(tenths / 10),\(tenths % 10) km"
    }
}

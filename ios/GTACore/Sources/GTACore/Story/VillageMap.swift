// Places on the map that can be marked: port of the pins of src/cartography.ts and of the projection of src/worldmap.ts.
import Foundation

public struct MapPin: Equatable, Sendable {
    public let at: Vec2
    public let label: String
}

extension Fixture.Kind {
    var name: String {
        switch self {
        case .grain: return "Cesto de grãos"
        case .water: return "Jarro de água"
        case .mill: return "Moinho"
        case .oven: return "Forno"
        case .lamp: return "Lamparina"
        case .mat: return "Esteira"
        }
    }
}

public enum VillageMap {
    /// The playable side of a counter.
    static func pin(_ s: Station, delivery: Bool = false) -> MapPin { MapPin(at: Vec2(s.approach.x, s.approach.z), label: (delivery ? "Entrega · " : "") + s.name) }
    static func pin(_ h: Dwelling) -> MapPin { MapPin(at: buildingPoint(h.plan, h.gate.x, h.plan.d / 2 + 0.62), label: h.name) }
    static func pin(_ h: Dwelling, _ f: Fixture) -> MapPin { MapPin(at: buildingPoint(h.plan, f.x, f.z), label: "\(h.isHis && f.kind == .mat ? "Mesa" : f.kind.name) · \(h.name)") }

    /// The house of a tapped roof, the stall or the ground.
    public static func pick(_ p: Vec2, _ game: GameSimulation, pointsPerMetre: Double) -> MapPin? {
        let world = game.world
        guard p.x.isFinite, p.z.isFinite, world.terrain.inside(p.x, p.z, margin: GameSimulation.margin) else { return nil }
        if pointsPerMetre >= 1 {
            for h in world.physics.homesNear(p) {
                let q = localPoint(h.plan, p.x, p.z)
                if abs(q.x) <= h.plan.w / 2 && abs(q.z) <= h.plan.d / 2 { return pin(h) }
            }
            if let s = game.market?.stations.first(where: { $0.colliders.contains { insideObstacle(p.x, p.z, $0, margin: 0.14) } }) { return pin(s) }
        }
        if world.physics.blocked(p.x, p.z) || world.terrain.heightAt(p) < -0.4 && world.deck(p.x, p.z) == nil { return nil }
        return MapPin(at: p, label: "Meu destino")
    }

    /// The nearest place for the next step of a craft.
    public static func pin(_ to: VillageTasks.Destination, _ game: GameSimulation) -> MapPin? {
        let here = game.hero.pos
        func nearest(_ list: [MapPin]) -> MapPin? { list.min { distance($0.at, here) < distance($1.at, here) } }
        func stall(_ kind: Service) -> MapPin? { nearest((game.market?.stations ?? []).filter { $0.kind == kind }.map { pin($0) }) }
        func fixture(_ kind: Fixture.Kind) -> MapPin? { nearest(game.world.physics.homes.flatMap { h in h.fixtures.filter { $0.kind == kind && !(kind == .mat && h.isHis) }.map { pin(h, $0) } }) }
        switch to {
        case .grains: return stall(.grains)
        case .well: return stall(.well)
        case .potter: return stall(.potter)
        case .fruit: return stall(.fruit)
        case .bakery: return stall(.bakery)
        case .delivery: return game.market?.destination.map { pin($0, delivery: true) }
        case .mill: return fixture(.mill)
        case .oven: return fixture(.oven)
        case .mat: return fixture(.mat)
        case .lamp: return fixture(.lamp)
        case .worktable: return nearest((game.people?.tables ?? []).map { MapPin(at: $0, label: "Mesa de artesanato") })
        case .pier: return nearest((game.world.quay?.entrances ?? []).map { MapPin(at: $0, label: "Cais") })
        case .chicken: return game.animals?.pin(.chicken, near: here)
        case .donkey: return game.animals?.pin(.donkey, near: here)
        }
    }
}

/// A north-up picture of the square of land, in points. x is east and z is south.
public struct MapFrame: Equatable, Sendable {
    public var width, height, size: Double
    public var zoom = 1.0
    public var center = Vec2(0, 0)
    static let padding = 24.0
    public init(width: Double, height: Double, size: Double) { (self.width, self.height, self.size) = (width, height, size) }

    public var pointsPerMetre: Double { max(1, min(width, height) - Self.padding * 2) / size * zoom }
    public func screen(_ p: Vec2) -> ScreenPoint { ScreenPoint(x: width / 2 + (p.x - center.x) * pointsPerMetre, y: height / 2 + (p.z - center.z) * pointsPerMetre) }
    public func world(_ x: Double, _ y: Double) -> Vec2 { Vec2(center.x + (x - width / 2) / pointsPerMetre, center.z + (y - height / 2) / pointsPerMetre) }

    public mutating func constrain() {
        zoom = clamp(zoom, 1, max(8, size / 12))
        let rx = max(0, size / 2 - (width - Self.padding * 2) / (2 * pointsPerMetre)), rz = max(0, size / 2 - (height - Self.padding * 2) / (2 * pointsPerMetre))
        center = Vec2(clamp(center.x, -rx, rx), clamp(center.z, -rz, rz))
    }
    /// Around a point of the screen, so that it stays under the fingers.
    public mutating func zoom(to next: Double, x: Double, y: Double) {
        let before = world(x, y)
        zoom = clamp(next, 1, max(8, size / 12))
        let after = world(x, y)
        center = Vec2(center.x + before.x - after.x, center.z + before.z - after.z)
        constrain()
    }
    public mutating func pan(_ dx: Double, _ dy: Double) {
        center = Vec2(center.x - dx / pointsPerMetre, center.z - dy / pointsPerMetre)
        constrain()
    }
    /// The whole of a way, with its bends: `itineraryView` of src/worldmap.ts. A short one stays at the scale of the streets.
    public mutating func fit(_ from: Vec2, _ to: Vec2, _ line: [Vec2] = []) {
        let xs = [from.x, to.x] + line.map(\.x), zs = [from.z, to.z] + line.map(\.z)
        let left = xs.min()!, right = xs.max()!, top = zs.min()!, bottom = zs.max()!
        let w = max(1, width - 2 * Self.padding), h = max(1, height - 2 * Self.padding), span = min(w, h)
        let fraction = min(0.84, max(0.58, 1 - 88 / span)), room = min(w / max(right - left, 1), h / max(bottom - top, 1))
        zoom = min(size / 117, fraction * size / span * room)
        center = Vec2((left + right) / 2, (top + bottom) / 2)
        constrain()
    }
    /// The streets around a place, about 117 m across.
    public mutating func street(_ p: Vec2) { zoom = size / 117; center = p; constrain() }
}

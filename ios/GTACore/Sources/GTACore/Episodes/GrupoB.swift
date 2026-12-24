// Scene code of the missions of group B: Marcos 2:13 a 5:20: mc-levi, mc-mao, mc-semeador, mc-tempestade, mc-sepulcros.
// A mission that its data can tell alone needs no line here: ios/Dados/missoes/<id>.json is enough. See ios/MISSOES.md.
import Foundation

enum GrupoB {
    /// Which class plays which mission.
    static let scenes: [String: EpisodeScene.Type] = [
        "mc-levi": TollByTheRoad.self, "mc-mao": WitheredHand.self, "mc-semeador": SowerOnTheShore.self, "mc-tempestade": CrossingAtEvening.self,
        "mc-sepulcros": AmongTheTombs.self,
    ]
    /// Those who live beside the missions: whoever goes out in the boat with him gets off with him, also when the mission is over.
    static let streets: [StreetScene.Type] = [BoatCrew.self]
}

extension Furnisher {
    /// The places of these missions stand in the world for everybody, also before and after they are played.
    mutating func placesOfGroupB(_ homes: [Dwelling]) {
        tollByTheRoad(homes)
        wallOfTheYard()
        fieldOfTheSower()
        tombsOfTheEast()
    }

    /// A bench of a scene, its boards 0.5 m high. `y` is the ground or the floor under it.
    mutating func bench(_ p: Vec2, _ yaw: Double, y: Double, far: Double = 60) {
        dressing.lay("Mercado / seat", at: Point3(p, y: y), Rotation3(yaw: yaw), far: far)
        dressing.stop(Obstacle(x: p.x, z: p.z, hx: 0.86, hz: 0.24, rot: yaw, bottom: y - 0.1, top: y + 0.5))
        shade(p, yaw, 2.1, 0.8)
    }
}

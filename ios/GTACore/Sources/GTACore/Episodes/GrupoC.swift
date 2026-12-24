// Scene code of the missions of group C: Marcos 5:24 a 8:26: mc-manto, mc-paes, mc-sobre-o-mar, mc-decapolis, mc-betsaida.
// A mission that its data can tell alone needs no line here: ios/Dados/missoes/<id>.json is enough. See ios/MISSOES.md.
import Foundation

enum GrupoC {
    /// Which class plays which mission.
    static let scenes: [String: EpisodeScene.Type] = ["mc-manto": GarmentInTheCrowd.self, "mc-paes": LoavesOnTheGrass.self,
                                                         "mc-sobre-o-mar": WalkingOnTheLake.self, "mc-decapolis": DeafManOfDecapolis.self, "mc-betsaida": ManOfBethsaida.self]
}

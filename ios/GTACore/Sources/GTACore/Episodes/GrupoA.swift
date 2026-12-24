// Scene code of the missions of group A: Marcos 1:21 a 2:12: mc-sinagoga, mc-sogra, mc-deserto, mc-leproso, mc-telhado, and 3:13-19: mc-monte.
// A mission that its data can tell alone needs no line here: ios/Dados/missoes/<id>.json is enough. See ios/MISSOES.md.
import Foundation

enum GrupoA {
    /// Which class plays which mission.
    static let scenes: [String: EpisodeScene.Type] = ["mc-sinagoga": SabbathInTheHall.self, "mc-sogra": HouseOfSimon.self,
                                                    "mc-deserto": BeforeDawn.self, "mc-leproso": OutsideTheTown.self, "mc-telhado": ThroughTheRoof.self,
                                                    "mc-monte": TheTwelve.self]
}

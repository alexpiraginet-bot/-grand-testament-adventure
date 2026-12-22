// What he can do at the first pier, on the plank and in the marked water: port of src/first-pier-helm.ts.
import Foundation

final class PierHelm {
    let gangway: PierGangway
    private let boats: FreeBoats
    /// The way that goes on by itself until he moves the stick.
    private var assist: PierChannel?

    init(_ pier: BoatRide.Site, _ boats: FreeBoats) {
        self.boats = boats
        gangway = PierGangway(pier, boats)
    }

    private var isAutomatic: Bool { assist != nil && assist === boats.channel }
    private var isLanding: Bool { boats.channel?.stage == .tied }
    /// He walks on the plank, or waits to do it.
    var isBoarding: Bool { gangway.isActive || isLanding }

    func targets(_ p: Vec2) -> [(action: BoatRide.Action, label: String)] {
        if isBoarding { return [] }
        guard boats.active != nil else { return gangway.target(p).map { [(.pier($0), "Embarcar · " + FirstPier.names[$0])] } ?? [] }
        if let way = boats.channel {
            var list: [(BoatRide.Action, String)] = []
            if way.stage != .blocked { list.append(isAutomatic ? (.hold, "Parar manobra") : (.assist, way.isFromLake ? "Concluir atracação" : "Concluir saída")) }
            if way.isAtStart { list.append((.abort, way.isFromLake ? "Manter no lago" : "Descer no cais")) }
            return list
        }
        var list: [(BoatRide.Action, String)] = boats.landing.map { [(.off($0.side), $0.mode == .swim ? "Saltar na água" : "Desembarcar")] } ?? []
        if boats.capture?.isReady == true { list.insert((.moor, "Atracar no cais"), at: 0) }
        return list
    }

    func use(_ action: BoatRide.Action, _ hero: Walker, loaded: Bool) -> String? {
        if gangway.isActive { return nil }
        if let way = boats.channel, !way.isFinished {
            switch action {
            case .abort where way.isAtStart && boats.cancel():
                assist = nil
                return way.isFromLake ? "Leme livre." : "Amarras presas. Voltando ao cais."
            case .hold where isAutomatic:
                assist = nil
                return "Manobra em pausa. Use o movimento para continuar."
            case .assist where way.stage != .blocked:
                assist = way
                return "Remando pelo canal. Mova-se para assumir o leme."
            default: return nil
            }
        }
        switch action {
        case .moor:
            guard boats.dock() else { return "Aproxime-se da entrada do canal e reduza a velocidade." }
            assist = nil
            return "Canal de entrada. A manobra pode ser interrompida ou invertida."
        case .pier(let id): return gangway.board(id, hero, loaded: loaded)
        default: return nil
        }
    }

    func tick(_ hero: Walker, _ yaw: inout Double, _ input: Helm, follows: Bool, _ dt: Double, time: Double, _ wave: @escaping BoatPose.Wave) {
        guard dt > 0 else { return }
        let way = boats.channel
        if assist !== way || hypot(input.x, input.y) > 0.1 { assist = nil }
        let drive = assist.map { Helm(x: 0, y: $0.inputSign) } ?? input
        if boats.active != nil { boats.tick(hero, &yaw, drive, follows: follows && !isBoarding, dt, time: time, wave) }
        if boats.channel !== way || way?.hit != nil || way?.isFinished == true { assist = nil }
        if isBoarding { gangway.tick(hero, dt) }
    }
    func reset() {
        assist = nil
        gangway.reset()
    }

    var hint: BoatRide.Hint? {
        if let id = gangway.vessel ?? (isLanding ? boats.channel?.id : nil) {
            let trip = gangway.progress, back = trip?.isBack ?? true
            let help = trip?.isBlocked ?? true ? "Aguardando espaço livre na passarela." : back ? "Aguarde o fim da travessia para seguir a pé." : "A prancha acompanha o movimento do barco."
            return .init(title: back ? "Voltando ao cais" : "Embarcando", message: help, distance: nil, activity: Fleet.name(id))
        }
        if let way = boats.channel {
            let share = Int((100 * (way.isFromLake ? 1 - way.ratio : way.ratio)).rounded()), ahead = way.inputSign > 0
            let help: String
            if way.stage == .blocked { help = way.isAtStart ? "Aguarde ou cancele a manobra." : "Inverta o movimento para voltar pelo canal." }
            else if isAutomatic { help = "Use o movimento para assumir ou pare a manobra." }
            else { help = "Segure o analógico para " + (ahead ? "cima para avançar." : "baixo para dar ré.") + " Solte para parar." }
            return .init(title: way.stage == .blocked ? "Canal ocupado" : way.isFromLake ? "Atracando" : "Saindo do cais", message: help, distance: nil,
                         activity: "\(FirstPier.names[way.id]) · \(share)%")
        }
        guard let gate = boats.capture, let p = boats.active else { return nil }
        if gate.range <= 2 {
            return .init(title: gate.isReady ? "Entrada do canal" : "Reduza para atracar",
                         message: gate.isReady ? "Escolha Atracar no cais para retornar à passarela." : "Solte o movimento até o casco perder o embalo.",
                         distance: nil, activity: Fleet.name(p.id))
        }
        guard gate.range < 13, p.hit == nil else { return nil }
        return .init(title: "Leme livre", message: "Aproxime-se devagar da marca do canal para atracar. Para nadar, salte para a lateral livre.",
                     distance: gate.range.rounded(), activity: Fleet.name(p.id))
    }

    /// For the map: where the boats of the pier are boarded, or the way back to it.
    var tasks: [(at: Vec2, label: String, isDock: Bool)] {
        if gangway.isActive || boats.channel != nil { return [] }
        if let p = boats.active, Fleet.tied.contains(p.id) { return [(FirstPier.gate(p.id).at, "Canal · " + FirstPier.names[p.id], true)] }
        return Fleet.tied.filter(boats.canBoard).map { let s = gangway.spot($0); return (Vec2(s.x, s.z), "Embarque · " + FirstPier.names[$0], false) }
    }
}

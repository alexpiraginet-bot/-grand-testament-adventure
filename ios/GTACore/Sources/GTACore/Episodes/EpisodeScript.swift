// A mission as data: ios/Dados/missoes/<id>.json. Its steps, who is there and what they do. Scene code is only needed for what
// no step can say. The keys are in Portuguese, because those who write missions read them next to the text of the game.
import Foundation

public struct EpisodeScript: Decodable, Sendable {
    public struct Start: Decodable, Sendable { public let x, z, rumo: Double; public var at: Vec2 { Vec2(x, z) } }
    public struct Ending: Decodable, Sendable {
        /// What the end page says, words of the game.
        public let texto: String
        public let versiculo: String?
        public let trecho: String?
    }
    public let id, titulo, ref: String
    /// The town or the place, for the list.
    public let lugar: String
    /// Two lines of the game for the list.
    public let resumo: String
    /// Its place in the list, which follows the order of the Gospel.
    public let ordem: Double
    /// Somebody is healed in it, and the town talks about that as about the healings of the streets.
    public let cura: Bool
    public let inicio: Start
    public let hora: SunPeriod?
    /// fair, windy, rain or squall. Without it the sky stays as it is.
    public let tempo: String?
    /// Names for places, in metres: x east, z south.
    public let lugares: [String: [Double]]
    public let abertura: [EpisodeLine]
    public let passos: [EpisodeStep]
    public let fim: Ending
    /// Who stays in the world, and how, once the mission is done.
    public let permanece: [EpisodeMark]

    private enum Key: String, CodingKey { case id, titulo, ref, lugar, resumo, ordem, cura, inicio, hora, tempo, lugares, abertura, passos, fim, permanece }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        id = try c.decode(String.self, forKey: .id)
        titulo = try c.decode(String.self, forKey: .titulo)
        ref = try c.decode(String.self, forKey: .ref)
        lugar = try c.decode(String.self, forKey: .lugar)
        resumo = try c.decode(String.self, forKey: .resumo)
        ordem = try c.decode(Double.self, forKey: .ordem)
        cura = try c.decodeIfPresent(Bool.self, forKey: .cura) ?? false
        inicio = try c.decode(Start.self, forKey: .inicio)
        hora = try c.decodeIfPresent(SunPeriod.self, forKey: .hora)
        tempo = try c.decodeIfPresent(String.self, forKey: .tempo)
        lugares = try c.decodeIfPresent([String: [Double]].self, forKey: .lugares) ?? [:]
        abertura = try c.decodeIfPresent([EpisodeLine].self, forKey: .abertura) ?? []
        passos = try c.decode([EpisodeStep].self, forKey: .passos)
        fim = try c.decode(Ending.self, forKey: .fim)
        permanece = try c.decodeIfPresent([EpisodeMark].self, forKey: .permanece) ?? []
    }
}

public struct EpisodeStep: Decodable, Sendable {
    public enum Kind: String, Decodable, Sendable, CaseIterable {
        /// Reach a place, perhaps before `limite` seconds are over.
        case ir
        /// Walk with somebody at his pace: he waits when he is left behind.
        case acompanhar
        /// Lead a group or somebody to a place.
        case conduzir
        /// Find somebody among others. The mark shows only where to look.
        case procurar
        /// Make a way through a crowd to a place.
        case abrir
        /// Lay hands on somebody or free him with a word; take his hand and raise him; a gesture of its own.
        case cuidar, levantar, gesto
        /// Take `coisa` from `de` and set it down at `ate`, or give it to `quem`.
        case levar
        /// Stay near and listen until all is said.
        case escutar
        /// Choose what to do.
        case escolher
        /// Reach a place on the lake with a boat; reach a roof.
        case navegar, subir
        /// Care for each of several people, in any order.
        case cada
        /// Let time pass.
        case esperar
        /// The scene code says when it is done.
        case cena
    }
    /// `mao` and `maos` rest on `parte`; `erguer` takes a hand and raises whoever lies or sits; `ordem` is the arm that commands,
    /// `convite` the open hand that calls somebody; with `ensinar` his open hand goes with his words.
    public enum Gesture: String, Decodable, Sendable { case mao, maos, erguer, ordem, convite, bencao, partir, orar, ensinar }
    /// Somebody of `cada` or of `procurar`.
    public struct Target: Decodable, Sendable {
        public let quem: String
        public let botao: String?
        public let gesto: Gesture?
        public let parte: String?
        public let segundos: Double?
        public let fica: EpisodeMark?
        public let depois: [EpisodeLine]?
    }
    public struct Option: Decodable, Sendable {
        public let id, botao: String
        /// What follows from it, words of the game.
        public let falas: [EpisodeLine]?
        /// False: something comes of it, but the step goes on.
        public let segue: Bool?
    }
    public let id: String
    public let tipo: Kind
    public let objetivo: String
    public let detalhe: String
    /// Somebody of the scene, a group, or simao, andre, tiago, joao.
    public let quem: String?
    /// The name of a place, and how near is near enough. `de` is where the thing of `levar` waits.
    public let ate, de: String?
    public let raio: Double?
    public let falas, depois: [EpisodeLine]
    public let hora: SunPeriod?
    public let tempo: String?
    public let botao: String?
    /// cesto, jarro, pao, peixe, frutas, graos, corda or saco.
    public let coisa: String?
    public let gesto: Gesture?
    /// cabeca, testa, ombro, olhos, ouvido, boca, mao-esquerda, mao-direita or peito.
    public let parte: String?
    public let segundos, limite, passo: Double?
    /// What the game says when the time is over. The step begins again where he stands.
    public let falhou: String?
    public let fica: EpisodeMark?
    public let alvos: [Target]
    public let opcoes: [Option]
    /// Who is there from this step on, and what they do.
    public let quadro: [EpisodeMark]
    /// Which of the four go with him from here on. Without it nothing changes.
    public let discipulos: [String]?

    private enum Key: String, CodingKey {
        case id, tipo, objetivo, detalhe, quem, ate, de, coisa, raio, falas, depois, hora, tempo, botao, gesto, parte, segundos, limite, passo, falhou, fica, alvos, opcoes, quadro, discipulos
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        id = try c.decode(String.self, forKey: .id)
        tipo = try c.decode(Kind.self, forKey: .tipo)
        objetivo = try c.decode(String.self, forKey: .objetivo)
        detalhe = try c.decodeIfPresent(String.self, forKey: .detalhe) ?? ""
        quem = try c.decodeIfPresent(String.self, forKey: .quem)
        ate = try c.decodeIfPresent(String.self, forKey: .ate)
        de = try c.decodeIfPresent(String.self, forKey: .de)
        coisa = try c.decodeIfPresent(String.self, forKey: .coisa)
        raio = try c.decodeIfPresent(Double.self, forKey: .raio)
        falas = try c.decodeIfPresent([EpisodeLine].self, forKey: .falas) ?? []
        depois = try c.decodeIfPresent([EpisodeLine].self, forKey: .depois) ?? []
        hora = try c.decodeIfPresent(SunPeriod.self, forKey: .hora)
        tempo = try c.decodeIfPresent(String.self, forKey: .tempo)
        botao = try c.decodeIfPresent(String.self, forKey: .botao)
        gesto = try c.decodeIfPresent(Gesture.self, forKey: .gesto)
        parte = try c.decodeIfPresent(String.self, forKey: .parte)
        segundos = try c.decodeIfPresent(Double.self, forKey: .segundos)
        limite = try c.decodeIfPresent(Double.self, forKey: .limite)
        passo = try c.decodeIfPresent(Double.self, forKey: .passo)
        falhou = try c.decodeIfPresent(String.self, forKey: .falhou)
        fica = try c.decodeIfPresent(EpisodeMark.self, forKey: .fica)
        alvos = try c.decodeIfPresent([Target].self, forKey: .alvos) ?? []
        opcoes = try c.decodeIfPresent([Option].self, forKey: .opcoes) ?? []
        quadro = try c.decodeIfPresent([EpisodeMark].self, forKey: .quadro) ?? []
        discipulos = try c.decodeIfPresent([String].self, forKey: .discipulos)
    }
}

/// What somebody or a group does from a moment on. Everything that is not said stays as it was.
public struct EpisodeMark: Decodable, Sendable {
    /// One person, one of the four, a group with `quantos` people of its own, or a stretcher with four who carry it.
    public let nome, grupo, maca: String?
    /// A burning lamp on its stand, at `em`. `sai` takes it away.
    public let lampada: String?
    /// Who lies on the stretcher. He has a mark of his own before it.
    public let doente: String?
    /// Keys of the figures, the best one first. A person needs them the first time.
    public let figura: [String]?
    public let cor: Int?
    public let altura: Double?
    public let quantos: Int?
    /// The first number for the faces and colours of a group, so that two groups are not the same people.
    public let elenco: Int?
    /// Where he is. Somebody new walks there from `de`, and somebody who is already there walks there from where he stands.
    public let em, de: String?
    public let rumo: Double?
    /// "ele" is Jesus; otherwise the name of a person or of a place.
    public let olha: String?
    public let postura: String?
    public let bracos: String?
    public let tremor: Double?
    public let cajado: Bool?
    public let passo: Double?
    /// Of a group: roda, segue, fila, livre. Of a stretcher: livre sets it down.
    public let ordem: String?
    public let raio: Double?
    /// Of a group around a place: the heading where nobody stands.
    public let aberto: Double?
    /// He goes away: to `em` if it is given, and out of the world.
    public let sai: Bool?
    /// What he says when he is greeted afterwards, and how the game calls him. Only in `permanece`.
    public let fala, rotulo: String?
    /// He is still there in the dark, beside a fire or on watch. The others who stay go home at night. Only in `permanece`.
    public let noite: Bool?

    var poses: Posture? { postura.flatMap(Posture.init(named:)) }
    var arms: Bearings? { bracos.flatMap(Bearings.init(named:)) }
}

public extension Posture {
    /// The names that scripts use. `banco` is a seat of 42 cm, `banco:0.5` another one.
    init?(named name: String) {
        if name.hasPrefix("banco") {
            let bits = name.split(separator: ":")
            self = .seated(bits.count == 2 ? Double(bits[1]) ?? 0.42 : 0.42)
            return
        }
        let all: [String: Posture] = ["de-pe": .standing, "curvado": .stooped, "agachado": .crouching, "um-joelho": .oneKnee, "de-joelhos": .kneeling, "sobre-calcanhares": .onHeels,
                                      "prostrado": .bowed, "sentado": .sitting, "deitado": .lying, "recostado": .propped]
        guard let p = all[name] else { return nil }
        self = p
    }
}

public extension Bearings {
    init?(named name: String) {
        let all: [String: Bearings] = ["soltos": .rest, "braco-doente": .sickArm, "cobre-rosto": .coverFace, "cobre-ouvido": .coverEar, "dor": .pain, "suplica": .plead, "gratidao": .thanks,
                                       "louvor": .praise, "encolhido": .wrapped, "cajado": .staff, "aponta": .point, "oferece": .offer, "cruzados": .folded,
                                       "esconde-mao": .hiddenHand, "estende-mao": .stretch, "mostra-maos": .bothHands, "assenta": .lay, "baixa-olhos": .ashamed]
        guard let b = all[name] else { return nil }
        self = b
    }
}

public extension StagedPerson.Part {
    init?(named name: String) {
        let all: [String: StagedPerson.Part] = ["cabeca": .head, "testa": .brow, "ombro": .shoulder, "olhos": .eyes, "ouvido": .ear, "boca": .mouth, "mao-esquerda": .leftHand, "mao-direita": .rightHand, "peito": .chest]
        guard let p = all[name] else { return nil }
        self = p
    }
}

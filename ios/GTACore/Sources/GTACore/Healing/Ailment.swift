// What somebody suffers whom he meets in the open world, how it shows in the body, and what the hands of Jesus do for it.
import Foundation

public enum Ailment: String, CaseIterable, Codable, Sendable {
    case blind, lame, fever, withered, bent, skin, deaf, tormented

    /// Who one meets on the way, one after the other. The tormented are the rarest to be met twice, and two of the same never follow.
    static let order: [Ailment] = [.blind, .bent, .tormented, .fever, .lame, .skin, .deaf, .tormented, .withered]

    /// One thing that he does for somebody.
    struct Step: Equatable {
        let act: Care.Act
        let label: String
        /// Seconds of the hand at rest, or of the word. 0: they rise together, and the bodies say when it is done.
        let hold: Double
        var isBoth = false
        var symbol = "hand.raised.fill"
    }

    func steps(isDown: Bool) -> [Step] {
        switch self {
        case .blind: return [Step(act: .lay(.eyes), label: "Tocar os olhos", hold: 3)]
        case .lame: return isDown ? [Step(act: .raise, label: "Tomar pela mão", hold: 0, symbol: "figure.stand")] : [Step(act: .lay(.shoulder), label: "Impor a mão", hold: 2.8)]
        case .fever: return [Step(act: .lay(.brow), label: "Pôr a mão na testa", hold: 2.6), Step(act: .raise, label: "Tomar pela mão", hold: 0, symbol: "figure.stand")]
        case .withered: return [Step(act: .lay(.leftHand), label: "Tomar a mão ferida", hold: 2.8)]
        case .bent: return [Step(act: .lay(.shoulder), label: "Impor as mãos", hold: 3.2, isBoth: true)]
        case .skin: return [Step(act: .lay(.shoulder), label: "Estender a mão e tocar", hold: 3)]
        case .deaf: return [Step(act: .lay(.ear), label: "Tocar o ouvido", hold: 2.8)]
        case .tormented: return [Step(act: .command, label: "Ordenar com autoridade", hold: 6.6, symbol: "hand.raised.fill")]
        }
    }

    /// How far from the middle of the way he keeps, beside the edge that everybody keeps.
    var apart: ClosedRange<Double> {
        switch self {
        case .skin: return 2.6...5.5
        case .tormented: return 2.2...6
        default: return 0...1.1
        }
    }

    /// What it has left on the body.
    var marks: BodyMarks {
        switch self {
        case .blind: return BodyMarks(dirt: 0.55, torn: 0.2)
        case .lame: return BodyMarks(dirt: 0.7, torn: 0.3)
        case .fever, .deaf: return BodyMarks(dirt: 0.1)
        case .withered: return BodyMarks(dirt: 0.25)
        case .bent: return BodyMarks(dirt: 0.35, torn: 0.15)
        case .skin: return BodyMarks(dirt: 0.5, sores: 1, torn: 0.6)
        case .tormented: return BodyMarks(gloom: 1, dirt: 0.95, torn: 1)
        }
    }

    /// The verse that this healing rests on, and the part of it that is read.
    var verse: (key: String, part: String?) {
        switch self {
        case .blind: return ("Matt.11.5", "Os cegos veem")
        case .lame: return ("Matt.11.5", "os mancos andam")
        case .skin: return ("Matt.11.5", "os leprosos são limpos")
        case .deaf: return ("Matt.11.5", "os surdos ouvem")
        case .fever: return ("Matt.8.17", "Ele tomou sobre si as nossas enfermidades, e levou as nossas doenças.")
        case .withered: return ("Matt.4.23", "curando toda enfermidade e toda doença no povo.")
        case .bent: return ("Mark.6.56", "todos os que o tocavam ficavam sarados.")
        case .tormented: return ("Matt.8.16", "Ele expulsou-lhes os espíritos com a palavra, e curou todos os que estavam doentes")
        }
    }

    /// What the game says at the moment of the change.
    func change(isWoman: Bool) -> String {
        switch self {
        case .blind: return isWoman ? "A luz entra devagar. Ela olha as próprias mãos, depois o rosto que tem à frente." : "A luz entra devagar. Ele olha as próprias mãos, depois o rosto que tem à frente."
        case .lame: return isWoman ? "Os pés encontram o chão e o chão sustenta. Ela dá um passo, e mais um." : "Os pés encontram o chão e o chão sustenta. Ele dá um passo, e mais um."
        case .fever: return "A febre cede. A respiração se acalma e a cor volta ao rosto."
        case .withered: return "Os dedos se abrem um por um, como se acordassem."
        case .bent: return isWoman ? "As costas se endireitam. Ela vê de novo o alto das casas e o céu." : "As costas se endireitam. Ele vê de novo o alto das casas e o céu."
        case .skin: return "A pele fica limpa. A mão que cobria a boca desce, sem medo."
        case .deaf: return "Primeiro o vento. Depois as vozes da rua, uma a uma."
        case .tormented: return isWoman ? "O tormento a deixou. O tremor passa, e ela fica de pé, em paz." : "O tormento o deixou. O tremor passa, e ele fica de pé, em paz."
        }
    }
}

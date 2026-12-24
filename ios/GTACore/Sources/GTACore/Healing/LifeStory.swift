// The lives of the people whom he meets. Each has a name, somebody who knows them, and one or two things to say. All of it is
// written for the game and shown as "Narrativa do jogo": none of these people is in the Bible.
import Foundation

struct LifeStory: Sendable {
    /// Somebody who is with him: he speaks where the sick one cannot.
    struct Kin: Sendable {
        let label: String, isWoman: Bool
        init(_ label: String, woman: Bool) { (self.label, isWoman) = (label, woman) }
    }
    struct Words: Equatable, Sendable {
        let isKin: Bool, text: String
        static func own(_ t: String) -> Words { Words(isKin: false, text: t) }
        static func kin(_ t: String) -> Words { Words(isKin: true, text: t) }
    }
    let kind: Ailment, name: String, isWoman: Bool, isOld: Bool
    /// As one sees him before one knows his name.
    let seen: String
    var kin: Kin?
    /// Heard from some steps away, once.
    let call: Words
    let says: [Words]
    let thanks: Words
    /// On other days.
    let later: [String]
    /// Lies or sits on a mat until he is raised.
    var isDown: Bool { kind == .fever || kind == .lame && !seen.contains("muleta") }
}

extension LifeStory {
    private static func one(_ kind: Ailment, _ name: String, woman: Bool = false, old: Bool = false, _ seen: String, kin: Kin? = nil, call: Words, _ says: [Words], thanks: Words, later: [String]) -> LifeStory {
        LifeStory(kind: kind, name: name, isWoman: woman, isOld: old, seen: seen, kin: kin, call: call, says: says, thanks: thanks, later: later)
    }

    static let all: [Ailment: [LifeStory]] = [
        .blind: [
            one(.blind, "Eliabe", old: true, "o velho cego", call: .own("Quem vem aí? Conheço o passo de todos desta rua, e o seu eu não conheço."),
                [.own("Eu remendava redes. Um inverno os olhos se fecharam, e as mãos ainda procuram o fio."), .own("Sei que é manhã pelo cheiro do forno. O resto eu imagino.")],
                thanks: .own("Então é assim o lago… É maior do que eu lembrava."), later: ["Voltei às redes. Hoje remendei uma inteira antes do sol subir.", "Fico olhando o lago até escurecer. Minha filha ri de mim."]),
            one(.blind, "Hulda", woman: true, "a mulher cega", call: .own("Cuidado com o degrau, está solto. Eu já o conheço de cor."),
                [.own("Fiava lã para metade da rua. Faz nove anos que não vejo a cor dela."), .own("As vizinhas me dizem que o tempo está bonito. Eu digo que sim.")],
                thanks: .own("Azul. O pano daquela porta é azul!"), later: ["Tingi lã de três cores, só para ver secar.", "Já sei o rosto de cada vizinha. Algumas eu imaginava bem diferentes."]),
            one(.blind, "Tobias", "o homem cego", call: .own("Se vai para o poço, é seguindo a parede. Conte vinte passos."),
                [.own("Foi a poeira da pedreira, dizem. Eu cortava pedra desde rapaz."), .own("O pior não é o escuro. É ouvir a festa passar e ninguém lembrar de parar.")],
                thanks: .own("Vejo a sua mão. Vejo a rua. Vejo gente!"), later: ["Subi o morro só para ver o caminho por onde andei às cegas.", "Agora sou eu que levo os outros pela parede até o poço."]),
            one(.blind, "Zacarias", old: true, "o ancião cego", call: .own("Ouço muitas sandálias. Alguém pode me dizer que horas são do dia?"),
                [.own("Meus netos cresceram, e eu só conheço deles a voz."), .own("Não peço muito. Queria saber com quem se parecem.")],
                thanks: .own("Eles têm os olhos da avó. Eu preciso ir contar para ela."), later: ["O mais novo tem o meu nariz, coitado.", "Sente-se um pouco. Hoje eu conto as horas pela sombra."]),
        ],
        .lame: [
            one(.lame, "Natã", "o homem que não anda", call: .own("Uma ajuda, por favor. Daqui eu não saio sozinho."),
                [.own("Caí do telhado quando fazia o barro. As pernas nunca mais responderam."), .own("De manhã um primo me traz, à noite ele me busca. É um bom homem, e está cansado.")],
                thanks: .own("Estou de pé. Vou eu mesmo buscar o meu primo!"), later: ["Terminei o telhado. Desta vez amarrei a escada.", "Hoje carreguei meu primo nas costas, só por graça."]),
            one(.lame, "Rúben", "o homem da muleta", call: .own("Pode passar. Eu demoro, mas a rua é larga."),
                [.own("Uma carroça me quebrou a perna, e ela soldou torta."), .own("Fui pastor. Agora as cabras do vizinho andam mais depressa do que eu.")],
                thanks: .own("Olhe! Sem ela. Sem ela!"), later: ["Fui a pé até o alto e voltei antes do almoço.", "Guardei a muleta atrás da porta. Serve para tirar figo do galho."]),
            one(.lame, "Lia", woman: true, "a mulher da esteira", call: .own("Bom dia. Se tiver um pouco de água, eu agradeço."),
                [.own("Uma doença de moça me tirou as pernas. Faço cestos, porque as mãos ficaram."), .own("Queria ir uma vez até a praia. Dizem que não é longe.")],
                thanks: .own("Eu vou até a praia. Agora. Não me espere!"), later: ["Fui à praia. É mais longe do que diziam, e melhor.", "Dancei no casamento da minha sobrinha. Dancei mal, mas dancei."]),
            one(.lame, "Baruque", old: true, "o velho da muleta", call: .own("Devagar, amigo. O chão aqui engana."),
                [.own("Remei quarenta anos. O joelho ficou no lago, eu costumo dizer."), .own("Moro no fim da ladeira. Descer é fácil. Para subir, eu espero alguém.")],
                thanks: .own("Vou subir a ladeira sozinho. Quero ver a cara da vizinhança."), later: ["Subo e desço três vezes por dia. Já nem preciso, é gosto.", "Quem sabe volto a remar. O joelho deixou."]),
        ],
        .fever: [
            one(.fever, "Noemi", woman: true, old: true, "a mulher com febre", kin: Kin("Filha de Noemi", woman: true), call: .kin("Mestre! Minha mãe arde em febre. Entre, por favor."),
                [.kin("Começou anteontem. Ela já não reconhece a casa."), .own("Tenho frio… e o forno ainda está aceso?")],
                thanks: .own("Quem deixou esta casa sem pão? Sentem-se, eu já vou ver o forno."), later: ["Entre quando quiser. Nesta casa agora sempre há pão.", "Minha filha ainda me põe a mão na testa toda manhã."]),
            one(.fever, "Joel", "o homem com febre", kin: Kin("Mulher de Joel", woman: true), call: .kin("Senhor, meu marido não se levanta há três dias. Venha vê-lo."),
                [.kin("Ele voltou do brejo tremendo. Nem a água fica."), .own("Diga aos homens que amanhã eu vou para o campo… amanhã.")],
                thanks: .own("Passou. Como um fogo que alguém apaga. Mulher, estou com fome!"), later: ["A cevada está em pé, e eu também.", "Minha mulher conta a história para quem passa. Cada dia fica maior."]),
            one(.fever, "Débora", woman: true, "a mulher com febre", kin: Kin("Irmão de Débora", woman: false), call: .kin("O senhor é o mestre de quem falam? Minha irmã está muito mal."),
                [.kin("Ela cuidou da casa inteira doente. Quando todos sararam, ela caiu."), .own("Não se incomode comigo. Veja primeiro os outros.")],
                thanks: .own("Estou bem. Estou bem mesmo! Venham cá, vocês dois."), later: ["Agora são eles que cuidam da casa. Mal, mas cuidam.", "Levei sopa à vizinha. Sei como é ficar deitada olhando o teto."]),
            one(.fever, "Amós", old: true, "o velho com febre", kin: Kin("Neta de Amós", woman: true), call: .kin("Por aqui, por favor. Meu avô não abre os olhos desde ontem."),
                [.kin("Ele me criou. Eu não sei fazer mais nada além de trocar o pano molhado."), .own("É você, menina? Está tão quente este verão.")],
                thanks: .own("Que cara é essa? Vá buscar água, que hoje quem cozinha sou eu."), later: ["Cozinhei. Ela disse que estava bom. É uma boa mentirosa.", "Na minha idade, cada manhã é visita. Seja bem-vindo."]),
        ],
        .withered: [
            one(.withered, "Asa", "o homem da mão ferida", call: .own("Procura cordas? Já não faço. Mas sei quem faz."),
                [.own("Esta mão secou aos poucos. Um cordoeiro de uma mão só faz meio fio."), .own("Escondo na manga. As pessoas olham primeiro para ela, depois para mim.")],
                thanks: .own("Ela fecha. Veja, ela fecha! Dê-me uma corda, qualquer uma."), later: ["Trancei doze braças ontem. Doze!", "Esta corda é para o seu barco. Não aceito pagamento."]),
            one(.withered, "Raquel", woman: true, "a mulher da mão ferida", call: .own("Bom dia. Não repare, eu faço tudo com uma mão só."),
                [.own("Queimei no forno, e a mão nunca mais abriu."), .own("Amasso o pão com a outra. Leva o dobro do tempo, e o pão percebe.")],
                thanks: .own("Os cinco dedos. Eu tinha esquecido como era ter cinco."), later: ["Hoje fiz massa com as duas mãos. Leve um pão.", "Aprendi a tecer. Sempre quis, e não podia."]),
            one(.withered, "Menaém", old: true, "o velho da mão ferida", call: .own("Boa jornada. Desculpe não acenar, a mão não obedece."),
                [.own("Eu escrevia cartas para quem não sabe escrever. Cartas de filho para mãe."), .own("Agora eles trazem a carta, e eu só posso ler.")],
                thanks: .own("Tragam-me tinta. Há onze cartas esperando."), later: ["Escrevi as onze. Uma era minha.", "Se um dia quiser mandar recado para longe, eu escrevo."]),
            one(.withered, "Obede", "o oleiro da mão ferida", call: .own("Se procura o oleiro, sou eu. Era eu."),
                [.own("O barro precisa de duas mãos. A direita segura, a esquerda pensa. A minha parou de pensar."), .own("O torno está parado no canto. Minha mulher já o cobriu com um pano.")],
                thanks: .own("Vou tirar o pano do torno."), later: ["O primeiro vaso saiu torto. Guardei esse.", "Há barro até no teto. Minha mulher está feliz e zangada."]),
        ],
        .bent: [
            one(.bent, "Abigail", woman: true, old: true, "a mulher encurvada", call: .own("Bons pés os seus. Eu conheço as pessoas pelos pés."),
                [.own("Faz tantos anos que só vejo o chão, que sei onde cada pedra desta rua mudou de lugar."), .own("As moças me cumprimentam, e eu respondo para as sandálias.")],
                thanks: .own("Então este é o seu rosto. Bendito seja Deus!"), later: ["Hoje contei as andorinhas do telhado. São sete.", "Descobri que a vizinha é mais baixa do que eu!"]),
            one(.bent, "Hananias", old: true, "o homem encurvado", call: .own("Pode ir na frente. Eu carrego o mundo, vou devagar."),
                [.own("Carreguei sacos de trigo desde moço. Um dia as costas não voltaram."), .own("Durmo sentado. Deitar, eu já esqueci como é.")],
                thanks: .own("Que altura tem o céu! Eu tinha esquecido."), later: ["Dormi deitado. Dormi até o sol bater no rosto.", "Carrego meio saco, e só quando quero."]),
            one(.bent, "Rode", woman: true, "a mulher encurvada", call: .own("Se vir uma moeda no chão, foi minha. Eu acho todas."),
                [.own("Começou como uma dor. Depois a dor foi embora, e as costas ficaram."), .own("Meu marido diz que não se importa. Eu me importo.")],
                thanks: .own("Marido! Marido, venha ver! Sou mais alta que você!"), later: ["Colhi figos do galho de cima. Só eu alcanço.", "Meu marido mandou fazer a porta mais alta. Exagerado."]),
            one(.bent, "Ezequias", old: true, "o velho encurvado", call: .own("Não se preocupe, eu paro sempre aqui. É a única sombra da minha altura."),
                [.own("Fui plantador de videiras. Elas crescem para cima. Eu cresci para baixo."), .own("Queria ver uma vez mais a encosta em flor, sem precisar me deitar no chão.")],
                thanks: .own("Está em flor. Está tudo em flor."), later: ["Podei a videira velha. Ela e eu voltamos a dar trabalho.", "Venha na colheita. Eu lhe mostro o melhor cacho."]),
        ],
        .skin: [
            one(.skin, "Jônatas", "o homem que fica longe", call: .own("Não chegue perto! Estou doente. Passe pelo outro lado."),
                [.own("Moro fora das casas. Minha mulher deixa a comida sobre a pedra e se afasta."), .own("Há quatro anos ninguém me toca. Nem por engano.")],
                thanks: .own("O senhor me tocou… Posso ir para casa. Posso ir para casa!"), later: ["Ontem jantei à mesa. À mesa, com todos.", "Aquela pedra ainda está lá. Agora sou eu que deixo pão nela, para quem passa."]),
            one(.skin, "Quéren", woman: true, "a mulher do véu", call: .own("Afaste-se, por favor. É para o seu bem."),
                [.own("Eu vendia pano na feira. As mãos mancharam primeiro, e a feira fez silêncio."), .own("Ando ao entardecer, quando há menos gente para assustar.")],
                thanks: .own("Está lisa. Está limpa! Preciso me mostrar ao sacerdote. Preciso contar em casa!"), later: ["Voltei à feira. Venderam-me fiado, de alegria.", "Ando ao meio-dia agora. No meio da rua."]),
            one(.skin, "Levi de Naim", "o homem do pano no rosto", call: .own("Fique aí! Eu falo daqui mesmo."),
                [.own("Eu era o que mais cantava nos casamentos. Agora ouço de longe e canto baixo."), .own("Se puder, leve notícias minhas à minha mãe. Diga que como bem.")],
                thanks: .own("Eu mesmo levo a notícia. Eu mesmo!"), later: ["Minha mãe não me solta o braço. Ainda bem.", "Na próxima lua há casamento. Adivinhe quem vai cantar."]),
            one(.skin, "Ana de Caná", woman: true, "a mulher que ficou à parte", call: .own("Não, não venha! Eu já estou indo para o lado."),
                [.own("Quando adoeci, dei minhas coisas à minha irmã. Achei que era para sempre."), .own("O pior foi parar de assar pão para os outros. Ninguém aceitaria.")],
                thanks: .own("Alguém me dê farinha. Vou assar pão para a rua inteira."), later: ["Este é para o senhor. Ainda está quente.", "Minha irmã devolveu tudo, menos o colar. Deixei com ela."]),
        ],
        .deaf: [
            one(.deaf, "Matias", "o homem que não ouve", kin: Kin("Mulher de Matias", woman: true), call: .kin("Não adianta chamar, senhor. Ele não ouve."),
                [.kin("Foi uma febre. Primeiro ele parou de ouvir, depois parou de falar."), .kin("Ele põe a mão no meu ombro quando eu canto. É assim que ele escuta.")],
                thanks: .own("Diga outra vez. O meu nome. Diga outra vez."), later: ["Não sabia que o lago fazia tanto barulho à noite.", "Minha mulher canta mais alto agora. Eu não reclamo."]),
            one(.deaf, "Tabita", woman: true, "a mulher que não ouve", kin: Kin("Irmã de Tabita", woman: true), call: .kin("Venha pela frente dela, senhor, para que ela não se assuste."),
                [.kin("Ela lê os lábios de quem tem paciência. Pouca gente tem."), .kin("Quando a roda do vizinho bate, eu grito e ela sorri para mim, sem saber.")],
                thanks: .own("É a sua voz? Você tem uma voz tão bonita, minha irmã."), later: ["Descobri que ronco. Minha irmã já sabia.", "Fico na porta só para ouvir as crianças da outra rua."]),
            one(.deaf, "Eleazar", old: true, "o velho que não ouve", kin: Kin("Vizinho de Eleazar", woman: false), call: .kin("O velho Eleazar não ouve, mestre, mas entende tudo pelos olhos."),
                [.kin("Foi ferreiro a vida inteira. O martelo levou os ouvidos dele."), .kin("Ele ainda conta histórias. Só não sabe quando a gente ri.")],
                thanks: .own("Vocês riem assim? Então vou contar outra."), later: ["Contei a mesma história três vezes, para ouvir a risada.", "O martelo agora eu uso com um pano. Aprendi."]),
            one(.deaf, "Mical", woman: true, "a mulher que não ouve", kin: Kin("Marido de Mical", woman: false), call: .kin("Ela não ouviu o senhor chegar. Espere, eu mostro a ela."),
                [.kin("Nasceu assim. Inventamos sinais. Temos um para pão, um para chuva e um para nós dois."), .kin("Eu aprendi com ela a prestar atenção.")],
                thanks: .own("Isto é som? Isto… é você?"), later: ["Aprendo uma palavra por dia. Hoje foi andorinha.", "Ainda usamos o nosso sinal. Esse nós guardamos."]),
        ],
        .tormented: [
            one(.tormented, "Joaquim", "o homem atormentado", kin: Kin("Irmão de Joaquim", woman: false), call: .kin("Não vá por ali, mestre. Meu irmão não tem paz há meses."),
                [.kin("Ele era o mais alegre da casa. Agora anda sem parar e foge de quem gosta dele."), .kin("À noite ouvimos os passos dele em volta da casa. De manhã ele não sabe onde esteve.")],
                thanks: .own("Está quieto. Aqui dentro está quieto… Irmão, você esperou esse tempo todo?"), later: ["Durmo a noite inteira. Meu irmão também.", "Trabalho na eira com os outros. Eles me chamam pelo nome."]),
            one(.tormented, "Sara", woman: true, "a mulher atormentada", kin: Kin("Mãe de Sara", woman: true), call: .kin("Senhor, tenha pena da minha filha. Ninguém mais se aproxima dela."),
                [.kin("Rasga a roupa que eu costuro. Eu costuro outra."), .kin("Às vezes ela me olha, e por um instante é ela. Depois se vai.")],
                thanks: .own("Mãe. Sou eu. Sou eu mesma."), later: ["Minha mãe me ensina a costurar. Diz que já treinou bastante.", "Penteei o cabelo na porta de casa, sem pressa nenhuma."]),
            one(.tormented, "Natanias", "o homem que não para", kin: Kin("Amigo de Natanias", woman: false), call: .kin("Cuidado, senhor. Ele não machuca ninguém, só a si mesmo."),
                [.kin("Pescávamos juntos. Um dia ele largou o remo no meio do lago e não voltou a ser ele."), .kin("Eu trago comida e deixo perto. Ele só vem buscar quando eu me afasto.")],
                thanks: .own("Eu me lembro de você. Lembro do barco. Você guardou o meu remo?"), later: ["Voltei para o barco. O remo estava no lugar.", "Meu amigo diz que pesco melhor agora. É mentira, mas eu gosto."]),
            one(.tormented, "Berenice", woman: true, "a mulher que treme", kin: Kin("Marido de Berenice", woman: false), call: .kin("Mestre, dizem que o senhor pode ajudar. É a minha mulher."),
                [.kin("Ela não suporta que chamem o nome dela. Fecha os ouvidos e anda."), .kin("Eu fico por perto. Quem mais ficaria?")],
                thanks: .own("Pode me chamar pelo nome. Agora pode."), later: ["Ele me chama da rua, só para eu responder.", "Plantamos uma figueira naquele lugar onde eu andava."]),
            one(.tormented, "Simri", "o homem do caminho", kin: Kin("Pastor vizinho", woman: false), call: .kin("As cabras não passam perto dele. Eu também dou a volta."),
                [.kin("Ninguém sabe de onde ele veio. Chegou uma noite, falando com o vento."), .kin("Deixei um manto para ele. No outro dia estava rasgado.")],
                thanks: .own("Que lugar é este? Tenho casa. Eu… eu tenho casa. Sei o caminho."), later: ["Fui para casa e voltei para agradecer ao pastor.", "Dei um manto ao pastor. Este, ninguém rasga."]),
            one(.tormented, "Atália", woman: true, "a mulher sem sossego", kin: Kin("Irmã de Atália", woman: true), call: .kin("Por favor, sem gritos. Os gritos pioram tudo."),
                [.kin("Quiseram amarrá-la. Eu não deixei."), .kin("Ela cuidou de mim quando a nossa mãe morreu. Agora é a minha vez.")],
                thanks: .own("Você não deixou que me amarrassem. Eu lembro. Eu ouvia tudo."), later: ["Minha irmã descansa. Hoje quem cuida sou eu.", "Sento aqui de tarde. O silêncio já não me assusta."]),
        ],
    ]

    /// Other names for the same trouble, when he has met all of them.
    private static let men = ["Eliseu", "Jotão", "Malaquias", "Omri", "Selum", "Peleg", "Gera", "Uzias", "Abner", "Zabdi", "Hadade", "Neri"]
    private static let women = ["Milca", "Jemima", "Zilpa", "Ada", "Quetura", "Tirza", "Naamá", "Penina", "Serah", "Dina", "Orfa", "Safira"]

    /// The n-th whom he meets. The same number is always the same person.
    static func number(_ n: Int) -> (story: LifeStory, name: String) {
        let kind = Ailment.order[n % Ailment.order.count], cycle = n / Ailment.order.count, before = Ailment.order[..<(n % Ailment.order.count)].filter { $0 == kind }.count
        let each = Ailment.order.filter { $0 == kind }.count, k = cycle * each + before, list = all[kind]!, s = list[k % list.count], again = k / list.count
        if again == 0 { return (s, s.name) }
        let names = s.isWoman ? women : men
        return (s, names[(n * 7 + again * 5) % names.count])
    }
}

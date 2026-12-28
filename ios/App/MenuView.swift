import GTACore
import SwiftUI

enum MenuPage: String, CaseIterable, Identifiable {
    case journey = "Jornada", missions = "Missões", map = "Mapa", bible = "Bíblia", crafts = "Ofícios", settings = "Ajustes"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .journey: return "figure.walk"
        case .missions: return "flag.fill"
        case .map: return "map.fill"
        case .bible: return "book.fill"
        case .crafts: return "basket.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

/// Everything outside the walk, on ivory. The world waits while it is open.
struct MenuView: View {
    @Bindable var model: GameModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(model.page.rawValue).font(.system(.title, design: .serif).weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.5)
                Spacer()
                Button("Voltar ao jogo", action: model.closeMenu)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.onAction).multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 6).frame(minHeight: 44)
                    .background(Theme.action, in: RoundedRectangle(cornerRadius: 22))
                    .accessibilityIdentifier("fechar")
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            Rectangle().fill(Theme.gold.opacity(0.6)).frame(height: 1)
            Group {
                switch model.page {
                case .journey: scroll { JourneyPage(model: model) }
                case .missions: scroll { MissionsPage(model: model) }
                case .map: if let sheet = model.sheet { MapPage(model: model, sheet: sheet).padding(16) }
                case .bible: scroll { BiblePage(model: model) }
                case .crafts: scroll { CraftsPage(model: model) }
                case .settings: scroll { SettingsPage(model: model) }
                }
            }
            .frame(maxWidth: 620, maxHeight: .infinity)
            tabs
        }
        .background(Theme.ground.ignoresSafeArea())
    }

    private func scroll<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView { content().frame(maxWidth: .infinity, alignment: .leading).padding(20) }
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(MenuPage.allCases) { page in
                let chosen = model.page == page
                Button { model.page = page } label: {
                    VStack(spacing: 3) {
                        Image(systemName: page.symbol).font(.body)
                        Text(page.rawValue).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(chosen ? Theme.onAction : Theme.secondary)
                    .background(chosen ? Theme.action : .clear, in: RoundedRectangle(cornerRadius: 12))
                }
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("aba-\(page.rawValue)")
            }
        }
        // Six names share one row. The pages above them scroll and keep the large text.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(6)
        .frame(maxWidth: 620)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 12).padding(.vertical, 8)
    }
}

/// A block of the menu.
private struct Panel<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.line))
    }
}

private struct Eyebrow: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text.uppercased()).font(.caption2.weight(.bold)).kerning(0.8).foregroundStyle(Theme.accent) }
}

private struct JourneyPage: View {
    let model: GameModel
    @Environment(\.dynamicTypeSize) private var letters

    var body: some View {
        let j = model.journal
        VStack(alignment: .leading, spacing: 14) {
            Panel {
                Eyebrow("Agora")
                Text(j.objective).font(.system(.title2, design: .serif).weight(.semibold)).foregroundStyle(Theme.ink)
                if !j.guidance.isEmpty { Text(j.guidance).font(.callout).foregroundStyle(Theme.secondary) }
                HStack(spacing: 10) {
                    Button("Abrir mapa") { model.page = .map }.buttonStyle(PrimaryButton())
                    Button("Ler a passagem") { model.page = .bible }.buttonStyle(SecondaryButton())
                }
            }
            if let route = j.errand { errand(route) }
            Panel {
                Eyebrow("Missões")
                Text("\(model.missions.filter(\.isLived).count) de \(model.missions.count) passagens vividas").font(.headline).foregroundStyle(Theme.ink)
                if let next = model.missions.first(where: { !$0.isLived }) { Text("Ainda por viver: \(next.title) · \(next.reference)").font(.callout).foregroundStyle(Theme.secondary) }
                Button("Ver todas as missões") { model.page = .missions }.buttonStyle(SecondaryButton()).accessibilityIdentifier("ver-missoes")
            }
            if letters.isAccessibilitySize { VStack(spacing: 10) { facts(j) } } else { HStack(spacing: 10) { facts(j) } }
            if !model.foundPlaces.isEmpty {
                Panel {
                    Eyebrow("Lugares da região")
                    ForEach(model.foundPlaces, id: \.id) { p in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                            Text([p.origin.label, p.ref].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
            Panel {
                Eyebrow("Ficou preso?")
                Text("Você volta ao último ponto em terra firme sem perder o progresso.").font(.callout).foregroundStyle(Theme.secondary)
                Button("Voltar a lugar seguro", action: model.recover).buttonStyle(SecondaryButton()).accessibilityIdentifier("lugar-seguro")
            }
            if model.savingWorks { Text("O progresso fica salvo neste aparelho.").font(.footnote).foregroundStyle(Theme.muted) }
            else if !Diagnostics.isActive { Text("O progresso não está sendo salvo neste aparelho.").font(.footnote.weight(.semibold)).foregroundStyle(Theme.danger) }
        }
    }

    /// The errands between the towns, only while he explores freely.
    private func errand(_ r: JourneyView) -> some View {
        Panel {
            Eyebrow(r.isActive ? "Rota · etapa \(r.leg) de \(r.total)" : "Rota entre as cidades")
            Text(r.title).font(.headline).foregroundStyle(Theme.ink)
            Text(r.story).font(.callout).foregroundStyle(Theme.secondary)
            Text("Narrativa do jogo").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            Text("\(r.from) → \(r.to) · \(r.goods) · \(r.reward) \(r.reward == 1 ? "moeda" : "moedas")").font(.footnote).foregroundStyle(Theme.secondary)
            if r.isActive { Button("Pausar a rota", action: model.pauseErrands).buttonStyle(SecondaryButton()).accessibilityIdentifier("pausar-rota") }
            else { Button(r.isStarted ? "Retomar a rota" : "Começar a rota", action: model.startErrands).buttonStyle(PrimaryButton()).accessibilityIdentifier("comecar-rota") }
        }
    }

    @ViewBuilder private func facts(_ j: Journal) -> some View {
        fact("\(model.foundPlaces.count) de \(j.places)", "Lugares encontrados")
        fact("\(j.delivered)", j.delivered == 1 ? "Jarro entregue" : "Jarros entregues")
        fact(j.period, "Cafarnaum")
    }

    private func fact(_ value: String, _ name: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline).foregroundStyle(Theme.ink)
            Text(name).font(.caption2).foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 6)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
    }
}

private struct BiblePage: View {
    let model: GameModel

    var body: some View {
        if let book = model.reading {
            let current = model.readingStep, states = book.states(current), texts = Dictionary(uniqueKeysWithValues: book.verses.map { ($0.key, $0) })
            VStack(alignment: .leading, spacing: 14) {
                Panel {
                    Eyebrow(current < book.steps.count ? "Próximo passo" : "Passagem vivida")
                    if current < book.steps.count {
                        let step = book.steps[current]
                        Text(step.ref).font(.headline).foregroundStyle(Theme.accent)
                        ForEach(step.verses, id: \.self) { k in if let v = texts[k] { verse(v.number, v.text) } }
                        Text("No jogo: \(PlayerText.settled(step.objective))").font(.callout.weight(.semibold)).foregroundStyle(Theme.action)
                    } else {
                        Text("Esta passagem foi vivida até o fim.").font(.callout).foregroundStyle(Theme.secondary)
                    }
                    Text("Bíblia Livre").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                }
                Text("A história em ordem").font(.system(.title2, design: .serif).weight(.semibold)).foregroundStyle(Theme.ink)
                Text(order(book)).font(.footnote).foregroundStyle(Theme.muted)
                ForEach(Array(book.entries.enumerated()), id: \.offset) { _, entry in
                    switch entry {
                    case .episode(let title, let place, let ref):
                        Panel {
                            Eyebrow(current < book.steps.count ? "Você está aqui" : "Vivida")
                            Text(title).font(.headline).foregroundStyle(Theme.ink)
                            Text("\(place) · \(ref)").font(.caption).foregroundStyle(Theme.muted)
                            ForEach(book.verses, id: \.key) { v in
                                if let state = states[v.key] {
                                    verse(v.number, v.text, faded: state == .ahead)
                                    Text(state.label).font(.caption2.weight(.bold)).foregroundStyle(state == .now ? Theme.action : Theme.accent)
                                }
                            }
                        }
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.gold, lineWidth: 2))
                    case .moment(let m, let before):
                        Panel {
                            DisclosureGroup {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(m.versiculos, id: \.n) { verse($0.n, $0.texto) }
                                    if !m.others.isEmpty { Text("Também em: \(m.others.joined(separator: " · ")).").font(.caption).foregroundStyle(Theme.muted) }
                                }
                                .padding(.top, 8)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Eyebrow(before ? "Antes desta passagem" : "Para ler")
                                    Text(m.titulo).font(.headline).foregroundStyle(Theme.ink)
                                    Text("\(m.fase) · \(m.lugar) · \(m.ref)").font(.caption).foregroundStyle(Theme.muted)
                                }
                                .multilineTextAlignment(.leading)
                            }
                            .tint(Theme.action)
                        }
                        // The passage that follows the arrival in Jerusalem has a phase of its own.
                        if m.id == "entrada", let passage = model.templePassage { temple(passage) }
                    }
                }
                Text(model.bibleNotice).font(.caption2).foregroundStyle(Theme.muted)
            }
        }
    }

    private func temple(_ passage: TempleData) -> some View {
        Panel {
            Eyebrow("Episódio jogável")
            Text(passage.titulo).font(.headline).foregroundStyle(Theme.ink)
            Text("Jerusalém · \(passage.ref_pt)").font(.caption).foregroundStyle(Theme.muted)
            ForEach([12, 13], id: \.self) { n in if let text = passage.versiculos["Matt.21.\(n)"] { verse(n, text) } }
            Text("Bíblia Livre · \(passage.ref_pt.unbroken)").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            if model.isTempleDone { Text("Esta passagem foi vivida até o fim.").font(.callout).foregroundStyle(Theme.secondary) }
            Button("Jogar episódio", action: model.enterTemple).buttonStyle(SecondaryButton())
        }
    }

    private func order(_ book: BibleReading) -> String {
        let why = book.after.flatMap { after in book.gospel.map { " Esta passagem aparece depois de “\(after)” pela ordem de \($0); a relação exata com os relatos dos outros evangelhos não é fixada." } } ?? ""
        return "Roteiro de leitura do Bíblia Conectada: uma ordem editorial ampla, não uma cronologia histórica harmonizada." + why
    }

    private func verse(_ n: Int, _ text: String, faded: Bool = false) -> some View {
        (Text("\(n) ").font(.caption.weight(.bold)).foregroundStyle(Theme.accent) + Text(text).font(.system(.body, design: .serif)).foregroundStyle(faded ? Theme.muted : Theme.ink))
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct CraftsPage: View {
    let model: GameModel
    @Environment(\.dynamicTypeSize) private var letters

    var body: some View {
        let done = model.crafts.filter { $0.next == nil }.count
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow("Bolsa")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: letters.isAccessibilitySize ? 1 : 3), spacing: 10) {
                ForEach(model.journal.bag) { item in
                    // In the largest letters a row: the name has the whole width beside the picture, and the six things fit on one page and a half.
                    let place = letters.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(spacing: 4))
                    place {
                        if let picture = UIImage(contentsOfFile: Bundle.main.bundleURL.appendingPathComponent("inventory/\(item.id).webp").path) {
                            Image(uiImage: picture).resizable().scaledToFit().frame(height: 58).opacity(item.count == 0 ? 0.5 : 1)
                        }
                        Text(item.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink).multilineTextAlignment(letters.isAccessibilitySize ? .leading : .center)
                            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: letters.isAccessibilitySize ? .infinity : nil, alignment: .leading)
                        // A line of its own: in the largest letters the number was cut off behind the name.
                        Text("× \(item.count)").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.ink).fixedSize()
                    }
                    .frame(maxWidth: .infinity).padding(8)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(item.name), \(item.count)")
                }
            }
            HStack {
                Text("Ofícios da vila").font(.system(.title2, design: .serif).weight(.semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Text("\(done) de \(model.crafts.count)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            }
            ForEach(model.crafts, id: \.id) { craft in
                Panel {
                    HStack {
                        Image(systemName: craft.symbol).foregroundStyle(Theme.accent).accessibilityHidden(true)
                        Text(craft.title).font(.headline).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(craft.count) / \(craft.total)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.muted)
                    }
                    ProgressView(value: Double(craft.count), total: Double(craft.total)).tint(Theme.action).accessibilityHidden(true)
                    Text(craft.next?.tip ?? craft.outcome).font(.callout).foregroundStyle(Theme.secondary)
                    if let place = craft.next?.place, model.canMark(place) {
                        Button("Marcar no mapa: \(place.label)") { model.mark(place) }.buttonStyle(SecondaryButton())
                    } else if craft.next == nil {
                        Label("Concluído", systemImage: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                    }
                }
            }
        }
    }
}

private struct SettingsPage: View {
    @Bindable var model: GameModel
    @State private var showsCredits = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Panel {
                Toggle("Som do jogo", isOn: $model.soundOn).tint(Theme.action).accessibilityIdentifier("som")
                Text("O jogo respeita a chave de silêncio do iPhone e não interrompe a sua música.").font(.footnote).foregroundStyle(Theme.muted)
            }
            if model.hasOpening {
                Panel {
                    Button("Ver a abertura", action: model.watchOpening).buttonStyle(SecondaryButton()).accessibilityIdentifier("ver-abertura")
                    Text("Do nascimento até a manhã junto ao lago, pelas passagens. Dura menos de um minuto.").font(.footnote).foregroundStyle(Theme.muted)
                }
            }
            Panel {
                Text("Sensibilidade da câmera: \(Int(model.sensitivity))%").monospacedDigit()
                Slider(value: $model.sensitivity, in: 40...200, step: 5).tint(Theme.action)
            }
            Panel {
                Toggle("O dia passa enquanto você joga", isOn: $model.dayPasses).tint(Theme.action).accessibilityIdentifier("dia")
                Text("Manhã, tarde e noite se sucedem, e a vila acompanha a hora. Desligado, a luz fica parada e só muda quando você descansa.").font(.footnote).foregroundStyle(Theme.muted)
            }
            Panel {
                Toggle("Desfoque de movimento", isOn: $model.drawsOut).tint(Theme.action).accessibilityIdentifier("desfoque")
                Text("Na corrida e nas viradas, o que passa depressa pela câmera se borra um pouco, como no cinema. Ele não existe na qualidade Essencial nem com Reduzir Movimento ligado no aparelho.").font(.footnote).foregroundStyle(Theme.muted)
            }
            Panel {
                Text("Tempo em Cafarnaum")
                Picker("Tempo em Cafarnaum", selection: $model.weather) {
                    Text("Muda sozinho").tag("")
                    ForEach(Weather.allCases, id: \.rawValue) { Text($0.label).tag($0.rawValue) }
                }
                .pickerStyle(.menu).tint(Theme.action).accessibilityIdentifier("tempo")
                Text("O vento move os panos, as árvores e o lago. No temporal há clarões suaves dentro das nuvens.").font(.footnote).foregroundStyle(Theme.muted)
            }
            Panel {
                Text("Qualidade gráfica")
                Picker("Qualidade gráfica", selection: $model.quality) {
                    Text("Automática").tag(-1)
                    ForEach(QualityTier.allCases, id: \.rawValue) { Text(Self.name($0)).tag($0.rawValue) }
                }
                .pickerStyle(.menu).tint(Theme.action)
                Text("A nitidez e a fluidez mudam na hora; as texturas, na próxima vez que o jogo abrir. A automática escolhe pelo processador do aparelho. Com o aparelho quente ou em Pouca Energia, o jogo desenha menos.").font(.footnote).foregroundStyle(Theme.muted)
            }
            #if !LOJA || TESTE
            Panel {
                Toggle("Mostrar medidas", isOn: $model.showsMeasures).tint(Theme.action).accessibilityIdentifier("medidas")
                Text("Para testes: quadros por segundo, tempo da placa, memória livre e calor, no pé da tela do jogo.").font(.footnote).foregroundStyle(Theme.muted)
            }
            #endif
            Panel {
                Text("Ajuda e contato").font(.headline).foregroundStyle(Theme.ink)
                Text("Dúvida, problema ou sugestão? Escreva para a gente.").font(.footnote)
                if let url = URL(string: "mailto:" + Support.mail) {
                    Link(destination: url) { Text(Support.mail).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
                        .tint(Theme.action).accessibilityLabel("Escrever para a equipe do jogo").accessibilityIdentifier("contato")
                }
            }
            Panel {
                Text("Privacidade").font(.headline).foregroundStyle(Theme.ink)
                Text("O jogo não coleta dados, não usa a internet e não tem anúncios nem rastreadores. O progresso e os ajustes ficam neste aparelho e, se você faz backup do iPhone, também na sua cópia de segurança. Se você apagar o jogo, eles saem do aparelho junto.")
                    .font(.footnote).accessibilityIdentifier("privacidade")
                if let url = Support.privacyPolicy {
                    Link(destination: url) { Text("Política de privacidade").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
                        .tint(Theme.action).accessibilityHint("Abre a página no navegador").accessibilityIdentifier("politica")
                }
            }
            Button(showsCredits ? "Fechar créditos" : "Créditos e licenças") { showsCredits.toggle() }
                .buttonStyle(SecondaryButton()).accessibilityIdentifier("creditos")
            if showsCredits {
                ForEach(Credits.sections) { s in
                    Panel {
                        Text(s.id).font(.headline).foregroundStyle(Theme.ink)
                        if s.id == "Texto bíblico" { Text(model.bibleNotice).font(.footnote.italic()) }
                        ForEach(s.text, id: \.self) { Text($0).font(.footnote) }
                    }
                }
                Panel {
                    Text("Jolt Physics").font(.headline).foregroundStyle(Theme.ink)
                    Text(model.joltNotice).font(.caption2)
                }
            }
        }
        .font(.callout.weight(.medium))
        .foregroundStyle(Theme.secondary)
    }

    static func name(_ tier: QualityTier) -> String {
        switch tier {
        case .essencial: return "Essencial"
        case .alto: return "Alta"
        case .ultra: return "Ultra"
        case .maximo: return "Máxima"
        }
    }
}

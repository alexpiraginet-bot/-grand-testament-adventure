import GTACore
import SwiftUI

/// The court, its interface and its cards.
struct TempleView: View {
    let model: TempleModel
    @State private var failure: String?

    var body: some View {
        ZStack {
            if let failure { failed(failure) }
            else {
                switch model.stage {
                case .loading:
                    VStack(spacing: 14) {
                        ProgressView().tint(Theme.action)
                        Text("Preparando o pátio…").foregroundStyle(Theme.secondary)
                    }
                case .failed(let message): failed(message)
                case .start, .playing, .over: if let assets = model.assets, let data = model.data { court(assets, data) }
                }
            }
        }
        .task { await model.load() }
    }

    @ViewBuilder private func court(_ assets: TempleAssets, _ data: TempleData) -> some View {
        WorldView(device: assets.device, label: "Templo de Deus, em Jerusalém", thumbs: model, renderer: model.renderer) { failure = $0 }.ignoresSafeArea()
        if model.stage == .playing {
            if model.question == nil { StickOverlay(model: model) }
            TempleHUD(model: model, data: data)
        }
        if model.stage == .start { start(data) }
        if let question = model.question { journey(question, data) }
        if model.stage == .over { end(data) }
    }

    private func start(_ data: TempleData) -> some View {
        Card(title: data.titulo, subtitle: data.ref_pt) {
            Text("Jerusalém · \(data.lugar)").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            Text("Ande à esquerda e arraste à direita para olhar. Toque na seta para localizar o objetivo.").font(.callout).foregroundStyle(Theme.secondary)
            Text("Passe pelo portão sul para entrar no pátio. A saída para a Galileia fica no portão leste.").font(.callout).foregroundStyle(Theme.secondary)
            Button("Entrar no Templo", action: model.begin).buttonStyle(PrimaryButton()).accessibilityIdentifier("entrar-templo")
            Button("Episódios") { model.go(.episodes) }.buttonStyle(SecondaryButton())
            Text("Recriação histórica · arte conceitual").font(.caption2).foregroundStyle(Theme.muted)
        }
    }

    private func journey(_ question: TempleSimulation.Journey, _ data: TempleData) -> some View {
        Card(title: question == .gate ? "Portão leste" : data.titulo, subtitle: "Jerusalém · \(data.ref_pt)") {
            Text(question == .gate ? "Você chegou à saída do Templo. A viagem leva de Jerusalém de volta à Galileia."
                 : "Você está em Jerusalém, na Judeia. A viagem de volta começa no portão leste.").font(.callout).foregroundStyle(Theme.secondary)
            Text("Ao voltar à Galileia, você retoma \(model.isVisiting ? "a exploração" : "a jornada") no último ponto seguro.").font(.callout).foregroundStyle(Theme.secondary)
            Button(question == .gate ? "Ficar no Templo" : "Continuar", action: model.stay).buttonStyle(PrimaryButton()).accessibilityIdentifier("ficar-templo")
            Button("Voltar à Galileia") { model.go(.galilee) }.buttonStyle(SecondaryButton()).accessibilityIdentifier("voltar-galileia")
            Button("Ver episódios") { model.go(.episodes) }.buttonStyle(SecondaryButton())
            Text("Ao sair antes da conclusão, você recomeça esta passagem na próxima visita.").font(.caption2).foregroundStyle(Theme.muted)
        }
    }

    private func end(_ data: TempleData) -> some View {
        Card(title: data.titulo, subtitle: "Missão concluída") {
            verse(data, "Matt.21.12", "Mateus 21:12")
            verse(data, "Matt.21.13", "Mateus 21:13")
            Text("Bíblia Livre (BLIVRE), CC BY 4.0 BR").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            Text("O mesmo momento em \(data.paralelos.joined(separator: " · ")).").font(.footnote).foregroundStyle(Theme.secondary)
            Text(data.nivel.nota).font(.caption).foregroundStyle(Theme.muted)
            Text(model.isSaved ? "Passagem concluída e salva neste aparelho." : "Este aparelho não pôde salvar a conclusão.")
                .font(.footnote.weight(.semibold)).foregroundStyle(model.isSaved ? Theme.secondary : Theme.danger)
            Button("Voltar à Galileia") { model.go(.galilee) }.buttonStyle(PrimaryButton())
            Button("Jogar de novo", action: model.playAgain).buttonStyle(SecondaryButton())
            Button("Episódios") { model.go(.episodes) }.buttonStyle(SecondaryButton())
        }
    }

    @ViewBuilder private func verse(_ data: TempleData, _ key: String, _ ref: String) -> some View {
        if let text = data.versiculos[key] {
            VStack(spacing: 3) {
                Text(text).font(.system(.body, design: .serif)).foregroundStyle(Theme.ink)
                Text(ref).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            }
        }
    }

    private func failed(_ message: String) -> some View {
        Card(title: "O Templo não abriu", subtitle: "Nada foi perdido.") {
            Text(message).font(.callout).foregroundStyle(Theme.danger)
            Button("Voltar à Galileia") { model.go(.galilee) }.buttonStyle(PrimaryButton())
        }
    }
}

private struct TempleHUD: View {
    let model: TempleModel
    let data: TempleData

    var body: some View {
        let hud = model.hud
        ZStack {
            VStack(spacing: 8) {
                HStack(alignment: .top) {
                    goal(hud)
                    Spacer(minLength: 60)
                    Button(action: model.askToLeave) { MenuSymbol() }.accessibilityLabel("Menu do Templo").accessibilityIdentifier("menu")
                }
                if let line = hud.line { Caption(line.texto, source: line.citation).allowsHitTesting(false) }
                Spacer()
                if !model.measure.isEmpty { Text(model.measure).font(.caption2.monospaced()).background(.black.opacity(0.5)) }
                Text("Recriação histórica · arte conceitual").font(.caption2).opacity(0.85).allowsHitTesting(false)
            }
            if let action = hud.action {
                VStack {
                    Spacer()
                    RoundButton(action, symbol: hud.symbol, id: "acao", press: model.act)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.bottom, 40)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
    }

    private func goal(_ hud: TempleModel.HUD) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(data.ref_pt) · \(data.lugar)").font(.caption.weight(.semibold)).foregroundStyle(Theme.onAction)
            Text(hud.objective).font(.headline)
            if !hud.counter.isEmpty { Text(hud.counter).font(.subheadline.weight(.semibold)).monospacedDigit() }
            if !hud.guide.isEmpty {
                Button(action: model.faceGuide) {
                    HStack(spacing: 6) {
                        Image(systemName: "location.north.fill").rotationEffect(.degrees(Double(hud.bearing)))
                        Text(hud.guide).monospacedDigit()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.onAction)
                    .frame(minHeight: 44)
                }
                .accessibilityLabel("Olhar para o objetivo: \(hud.guide)").accessibilityIdentifier("guia")
            }
        }
        .padding(12)
        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))
        .frame(maxWidth: 270, alignment: .leading)
    }
}

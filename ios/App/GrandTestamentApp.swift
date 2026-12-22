import SwiftUI

@main
struct GrandTestamentApp: App {
    @State private var model = GameModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .persistentSystemOverlays(.hidden)
                .statusBarHidden()
                .onChange(of: scenePhase) { _, phase in if phase == .active { model.returning() } else { model.leaving() } }
        }
    }
}

struct RootView: View {
    @Bindable var model: GameModel
    @State private var renderFailure: String?

    var body: some View {
        ZStack {
            Theme.ground.ignoresSafeArea()
            if let failure = renderFailure { failed(failure) }
            else {
                switch model.stage {
                case .loading:
                    VStack(spacing: 14) {
                        ProgressView().tint(Theme.action)
                        Text("Preparando Cafarnaum…").foregroundStyle(Theme.secondary)
                    }
                case .failed(let message): failed(message)
                case .start, .playing: play
                }
            }
        }
        .task { await model.load() }
    }

    @ViewBuilder private var play: some View {
        if let assets = model.assets {
            GameView(model: model, assets: assets) { renderFailure = $0 }.ignoresSafeArea()
            if model.stage == .playing {
                StickOverlay(model: model)
                HUDView(model: model)
            }
            if model.stage == .start { start }
            if model.hud.finished && !model.endDismissed { end }
            if model.menuOpen { MenuView(model: model) }
        }
    }

    private var start: some View {
        Card(title: model.episodeTitle, subtitle: model.episodeReference) {
            Text(model.finishedBefore ? "Você já viveu este episódio. A vila, os ofícios e os lugares da região continuam abertos."
                 : "Desça até o lago, em Cafarnaum. O lado esquerdo da tela anda; o direito olha em volta.")
                .font(.callout).foregroundStyle(Theme.secondary)
            Button(model.finishedBefore ? "Explorar a região" : model.resumable ? "Continuar" : "Começar", action: model.begin).buttonStyle(PrimaryButton())
            if model.resumable { Button(model.finishedBefore ? "Jogar de novo" : "Começar do zero", action: model.startOver).buttonStyle(SecondaryButton()) }
            if model.canResumeVisit { Button("Retomar exploração") { model.visit(resume: true) }.buttonStyle(SecondaryButton()).accessibilityIdentifier("retomar-visita") }
            Button(model.canResumeVisit ? "Explorar a partir da praça" : model.hasRegion ? "Explorar a Galileia" : "Explorar Cafarnaum") { model.visit(resume: false) }
                .buttonStyle(SecondaryButton()).accessibilityIdentifier("explorar")
            Text("Grand Testament Adventure · versão em desenvolvimento. Texto bíblico: Bíblia Livre (BLIVRE), CC BY 4.0 BR.")
                .font(.caption2).foregroundStyle(Theme.muted)
        }
    }

    private var end: some View {
        Card(title: model.episodeTitle, subtitle: model.episodeReference) {
            Text("Simão, André, Tiago e João deixaram as redes. Os personagens ainda estão em preparação.")
                .font(.callout).foregroundStyle(Theme.secondary)
            Text("Narrativa do jogo").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            Button("Continuar explorando", action: model.explore).buttonStyle(PrimaryButton())
            Button("Jogar de novo", action: model.startOver).buttonStyle(SecondaryButton())
        }
    }

    private func failed(_ message: String) -> some View {
        Card(title: "O jogo não abriu", subtitle: "Nada foi perdido.") {
            Text(message).font(.callout).foregroundStyle(Theme.danger)
            Button("Tentar novamente") {
                renderFailure = nil
                Task { await model.load() }
            }.buttonStyle(PrimaryButton())
        }
    }
}

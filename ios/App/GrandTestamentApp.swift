import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

@main
struct GrandTestamentApp: App {
    @State private var model = GameModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .persistentSystemOverlays(.hidden)
                // A thumb that starts at the rim walks or looks round. Leaving the game takes a second swipe.
                .defersSystemGestures(on: .all)
                .statusBarHidden()
                .onChange(of: model.staysAwake, initial: true) { _, awake in
                    #if canImport(UIKit)
                    UIApplication.shared.isIdleTimerDisabled = awake
                    #endif
                }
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
            if let temple = model.temple { TempleView(model: temple) }
            else if let failure = renderFailure { failed(failure) }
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
            WorldView(device: assets.device, label: "Cafarnaum", thumbs: model, renderer: model.renderer) { renderFailure = $0 }.ignoresSafeArea()
                .accessibilityHidden(model.isCovered)
            // Behind a page there is nothing of the play: words that were only transparent were still found by whoever searches the screen.
            if model.stage == .playing, model.prologue == nil, !model.menuOpen {
                ZStack {
                    if model.isArriving {
                        SkipButton(label: "Pular a chegada", action: model.hurryArrival).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    } else {
                        ZStack {
                            StickOverlay(model: model)
                            HUDView(model: model)
                        }
                        .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.6), value: model.isArriving)
                // At the end of a mission it is still drawn, but whoever listens to the screen must not land on its buttons.
                .accessibilityHidden(model.isCovered)
            }
            if model.stage == .start { start }
            if model.hud.finished && !model.endDismissed { MissionEnd(model: model) }
            if let end = model.hud.ending, !model.menuOpen { EpisodeEnd(model: model, end: end) }
            if model.menuOpen { MenuView(model: model) }
            if let show = model.prologue { PrologueView(show: show).id(ObjectIdentifier(show)) }
        }
    }

    private var start: some View {
        Card(title: model.episodeTitle, subtitle: model.episodeReference) {
            Text(model.finishedBefore ? "Você já viveu este episódio. A vila, os ofícios e os lugares da região continuam abertos."
                 : "Desça até o lago, em Cafarnaum. O lado esquerdo da tela anda; o direito olha em volta.")
                .font(.callout).foregroundStyle(Theme.secondary)
            Button(model.finishedBefore ? "Explorar a região" : model.resumable ? "Continuar" : "Começar", action: model.begin).buttonStyle(PrimaryButton()).inOneLine()
            if model.resumable { Button(model.finishedBefore ? "Jogar de novo" : "Começar do zero", action: model.startOver).buttonStyle(SecondaryButton()) }
            if model.canResumeVisit { Button("Retomar exploração") { model.visit(resume: true) }.buttonStyle(SecondaryButton()).accessibilityIdentifier("retomar-visita") }
            Button(model.canResumeVisit ? "Explorar a partir da praça" : model.hasRegion ? "Explorar a Galileia" : "Explorar Cafarnaum") { model.visit(resume: false) }
                .buttonStyle(SecondaryButton()).accessibilityIdentifier("explorar")
            Button("Escolher uma missão", action: model.chooseMission).buttonStyle(SecondaryButton()).accessibilityIdentifier("missoes")
            Text("Texto bíblico: Bíblia Livre (BLIVRE), CC BY 4.0 BR.")
                .font(.caption2).foregroundStyle(Theme.muted)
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

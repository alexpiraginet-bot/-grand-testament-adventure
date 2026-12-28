import GTACore
import SwiftUI

/// Every passage that can be played, in the order of the Gospel. All of them are open from the first day.
struct MissionsPage: View {
    let model: GameModel
    /// In the largest letters what stood side by side stands in a column: a title of its own width was cut into syllables.
    @Environment(\.dynamicTypeSize) private var letters

    var body: some View {
        let list = model.missions, lived = list.filter(\.isLived).count
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(lived) de \(list.count) vividas").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent).monospacedDigit()
                Text("Jogue na ordem que quiser. No mapa, cada losango dourado é o começo de uma delas.").font(.callout).foregroundStyle(Theme.secondary)
            }
            if let now = model.runningMission { running(now) }
            ForEach(list) { card($0) }
            Text("O jogo é inspirado nas passagens. O texto bíblico aparece com a etiqueta “Bíblia Livre” e a referência; o resto é “Narrativa do jogo”.")
                .font(.footnote).foregroundStyle(Theme.muted)
        }
    }

    /// The mission that waits behind the menu.
    private func running(_ m: MissionCard) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("AGORA").font(.caption2.weight(.bold)).kerning(0.8).foregroundStyle(Theme.onAction)
            Text(m.title).font(.system(.title3, design: .serif).weight(.semibold)).foregroundStyle(.white)
            Text(model.journal.objective).font(.callout).foregroundStyle(Theme.onAction)
            row {
                Button("Continuar", action: model.closeMenu).buttonStyle(SecondaryButton()).inOneLine().accessibilityIdentifier("continuar-missao")
                Button("Deixar para depois", action: model.leaveMission).buttonStyle(SecondaryButton()).accessibilityIdentifier("deixar-missao")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.action, in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if letters.isAccessibilitySize { VStack(spacing: 10) { content() } } else { HStack(spacing: 10) { content() } }
    }

    private func names(_ m: MissionCard) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(m.title).font(.system(.headline, design: .serif)).foregroundStyle(Theme.ink)
            Text("\(m.place) · \(m.reference)").font(.caption).foregroundStyle(Theme.muted)
        }
    }

    @ViewBuilder private func state(_ m: MissionCard) -> some View {
        if m.isLived { Text("Vivida").font(.caption.weight(.bold)).foregroundStyle(Theme.accent) }
        else if m.isOpen { Text("\(m.step) de \(m.steps)").font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(Theme.action) }
    }

    private func card(_ m: MissionCard) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if letters.isAccessibilitySize {
                names(m)
                state(m)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: m.isLived ? "checkmark.circle.fill" : "circle").foregroundStyle(m.isLived ? Theme.accent : Theme.line).accessibilityHidden(true)
                    names(m)
                    Spacer(minLength: 0)
                    state(m)
                }
            }
            Text(m.summary).font(.callout).foregroundStyle(Theme.secondary)
            row {
                if m.isOpen { Button("Continuar") { model.play(m, resumes: true) }.buttonStyle(PrimaryButton()).inOneLine().accessibilityIdentifier("continuar-\(m.id)") }
                let again = m.isLived ? "Viver de novo" : m.isOpen ? "Do começo" : "Jogar"
                if m.isLived || m.isOpen { Button(again) { model.play(m, resumes: false) }.buttonStyle(SecondaryButton()).accessibilityIdentifier("jogar-\(m.id)") }
                else { Button(again) { model.play(m, resumes: false) }.buttonStyle(PrimaryButton()).accessibilityIdentifier("jogar-\(m.id)") }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(m.isLived ? Theme.gold : Theme.line))
    }
}

/// What he can choose in a scene, over the button of the action.
struct ChoiceList: View {
    let choices: [HUDState.Choice]
    let choose: @MainActor (String) -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            ForEach(choices) { c in
                Button { choose(c.id) } label: {
                    Text(c.label).font(.callout.weight(.semibold)).multilineTextAlignment(.trailing)
                        .padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 46)
                        .background(Theme.playBox, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.playGold.opacity(0.9)))
                }
                .accessibilityIdentifier("escolha-\(c.id)")
            }
        }
        .frame(maxWidth: 260, alignment: .trailing)
    }
}

/// The page at the end of a mission of the open world: what changed, the verse, and the way to the next one.
struct EpisodeEnd: View {
    let model: GameModel
    let end: EpisodeEnding

    var body: some View {
        ZStack {
            Rectangle().fill(.black.opacity(0.5)).ignoresSafeArea()
            // It only scrolls where it is taller than the screen, as when the phone lies on its side.
            ViewThatFits(in: .vertical) {
                page
                ScrollView { page }
            }
            .frame(maxWidth: 400)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var page: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark").font(.system(size: 26, weight: .bold)).foregroundStyle(Theme.playGold)
                .frame(width: 62, height: 62)
                .background(.black.opacity(0.45), in: Circle())
                .overlay(Circle().stroke(Theme.playGold, lineWidth: 3))
                .accessibilityHidden(true)
            Text("MISSÃO CONCLUÍDA").font(.system(.title2).weight(.heavy)).foregroundStyle(.white).outlined().accessibilityAddTraits(.isHeader)
            Text("\(end.title) · \(end.reference)".uppercased())
                .font(.system(.footnote, design: .monospaced).weight(.bold)).foregroundStyle(Theme.playGold).outlined()
            if let verse = end.verse { Verse(line: verse).foregroundStyle(.white) }
            Rectangle().fill(Theme.playGold).frame(width: 48, height: 3)
            Text(end.text).font(.callout).foregroundStyle(.white).outlined()
            Text("Narrativa do jogo").font(.caption.weight(.semibold)).foregroundStyle(Theme.onAction).outlined()
            if let next = end.next {
                Button("Próxima: \(next.title)", action: model.playNext).buttonStyle(PrimaryButton()).accessibilityIdentifier("proxima-missao")
                Button("Continuar explorando", action: model.closeEnding).buttonStyle(SecondaryButton()).accessibilityIdentifier("explorar-depois")
            } else {
                Button("Continuar explorando", action: model.closeEnding).buttonStyle(PrimaryButton()).accessibilityIdentifier("explorar-depois")
            }
            Button("Ver todas as missões", action: model.showMissions).buttonStyle(SecondaryButton()).accessibilityIdentifier("ver-missoes")
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
    }
}

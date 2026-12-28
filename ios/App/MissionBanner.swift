import GTACore
import SwiftUI

/// The mission as the panel of the play tells it: its number, how far it is, and the two moments when it opens and when it is done.
@MainActor
struct MissionPanel {
    private var opening = 0.0, ticked = 0.0, mission = -1, start = 1.0

    /// He begins or comes back: the title of the passage is shown.
    mutating func open() { (opening, ticked, mission) = (4.6, 0, -1) }

    mutating func fill(_ h: inout HUDState, _ game: GameSimulation, _ dt: Double) {
        let s = game.missions, episode = game.world.episode
        h.coordinates = Geography(game.hero.pos).text
        h.place = Self.place(game)
        (opening, ticked) = (max(0, opening - dt), max(0, ticked - dt))
        if let play = game.episodes?.play, play.phase != .done {
            // The boat, the nets and what else he does by the way keep their own words.
            guard h.objective == play.step.objetivo else { return }
            (h.title, h.reference) = (play.episode.title, play.episode.reference)
            (h.step, h.steps, h.isDone) = (play.number, play.count, play.phase == .after)
            h.progress = Double(play.number - 1) + (play.progress * 50).rounded() / 50
            if play.isOpening { (h.isOpening, h.narrative, h.line) = (true, "", nil) }
            return
        }
        guard !game.isVisiting, s.phase == .play || s.phase == .line else { return }
        let away = game.distanceToGoal ?? 0
        if mission != s.mission {
            // A mission without words of the passage has its own moment of being done.
            if mission >= 0, s.mission == mission + 1, episode.missoes[mission].fala == nil { ticked = 1.8 }
            (mission, start) = (s.mission, max(away, 1))
        }
        start = max(start, away)
        h.steps = episode.missoes.count
        let near = s.phase == .line ? 1 : 0.96 * clamp(1 - away / start)
        h.progress = Double(s.mission) + (near * 50).rounded() / 50
        h.disciples = game.disciples
        h.reference = episode.ref_pt
        // Something else that he does now has its own words.
        guard h.objective == episode.missoes[s.mission].objetivo else { return }
        h.step = s.mission + 1
        h.isDone = s.phase == .line
        if ticked > 0 { (h.step, h.isDone, h.objective) = (s.mission, true, episode.missoes[s.mission - 1].objetivo) }
        if opening > 0 { (h.isOpening, h.narrative, h.title) = (true, "", episode.titulo) }
    }

    private static func place(_ game: GameSimulation) -> String {
        let p = game.hero.pos, lake = game.world.episode.lugar
        if hypot(p.x, p.z) < 1200 || game.world.terrain.heightAt(p) < -0.5 { return lake }
        return GalileeSite.everywhere.first { hypot($0.square.x - p.x, $0.square.z - p.z) < 900 }?.name ?? landName(p)
    }
}

/// Number of the mission, what he goes to do, who goes with him and how far it is.
struct MissionBanner: View {
    let hud: HUDState
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if hud.step > 0 { label(hud.title.isEmpty || hud.isOpening ? "Missão \(hud.step) de \(hud.steps)" : "\(hud.title) · \(hud.step) de \(hud.steps)") } else if !hud.activity.isEmpty { label(hud.activity) }
            objective
            if !hud.counter.isEmpty && !hud.disciples.isEmpty { disciples }
            if let metres = hud.distance {
                HStack(spacing: 6) {
                    Image(systemName: "location.north.fill").rotationEffect(.degrees(Double(hud.bearing))).accessibilityHidden(true)
                    Text("\(metres) m").accessibilityIdentifier("distancia")
                }
                .font(.system(.footnote, design: .monospaced).weight(.bold)).foregroundStyle(Theme.playGold).outlined()
            }
            if !hud.hint.isEmpty { Text(hud.hint).font(.footnote.weight(.medium)).outlined().fixedSize(horizontal: false, vertical: true) }
            if !hud.mark.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "mappin").accessibilityHidden(true)
                    Image(systemName: "location.north.fill").rotationEffect(.degrees(Double(hud.markBearing))).accessibilityHidden(true)
                    Text("\(hud.mark) · \(hud.markDistance) m").monospacedDigit().lineLimit(1)
                }
                .font(.caption.weight(.semibold)).outlined()
            }
        }
        .veiled()
    }

    private func label(_ text: String) -> some View {
        Text(text.uppercased()).font(.system(.caption, design: .monospaced).weight(.bold)).kerning(1).foregroundStyle(Theme.playGold).outlined()
            .fixedSize(horizontal: false, vertical: true)
    }

    private var objective: some View {
        HStack(spacing: 0) {
            Rectangle().fill(Theme.playGold).frame(width: 3)
            HStack(spacing: 8) {
                Image(systemName: hud.isDone ? "checkmark" : "diamond.fill").font(.caption2.weight(.heavy)).foregroundStyle(Theme.playGold)
                Text(hud.objective.uppercased()).font(.headline).kerning(0.4).lineLimit(3).minimumScaleFactor(0.8)
            }
            .padding(.leading, 8).padding(.trailing, 11).padding(.vertical, 8)
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(Theme.playBox, in: RoundedRectangle(cornerRadius: 5))
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.playGold.opacity(hud.isDone ? 1 : 0), lineWidth: 1.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hud.isDone ? "\(hud.objective), feito" : hud.objective).accessibilityAddTraits(.isStaticText)
    }

    private var disciples: some View {
        HStack(spacing: 7) {
            Text("DISCÍPULOS").font(.system(.caption, design: .monospaced).weight(.bold)).kerning(1)
            HStack(spacing: 5) {
                ForEach(Array(hud.disciples.enumerated()), id: \.offset) { _, isWithHim in
                    ZStack {
                        Circle().fill(isWithHim ? Theme.playGold : .black.opacity(0.55))
                        Circle().stroke(isWithHim ? .black.opacity(0.6) : .white, lineWidth: 1.3)
                    }
                    .frame(width: 10, height: 10)
                }
            }
            .animation(isStill ? nil : .easeOut(duration: 0.35), value: hud.disciples)
        }
        .outlined()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hud.counter).accessibilityAddTraits(.isStaticText)
    }
}

/// The name of the passage when it begins.
struct OpeningTitle: View {
    let title, reference: String

    var body: some View {
        VStack(spacing: 10) {
            Text(title.uppercased()).font(.system(.largeTitle).weight(.heavy)).lineLimit(2).minimumScaleFactor(0.6)
            Rectangle().fill(Theme.playGold).frame(width: 48, height: 3)
            Text(reference.uppercased().unbroken).font(.system(.callout, design: .monospaced).weight(.bold)).kerning(1.4).foregroundStyle(Theme.playGold)
        }
        .multilineTextAlignment(.center)
        .outlined()
        .veiled(0.42, reach: 40)
        .frame(maxWidth: 420)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The literal words of the passage, over the world itself.
struct Verse: View {
    let line: Fala
    /// Smaller where the space is short.
    var letters = Font.TextStyle.title3

    var body: some View {
        VStack(spacing: 6) {
            Text("“\(line.texto)”").font(.system(letters).weight(.medium)).minimumScaleFactor(letters == .footnote ? 0.6 : 1)
            Text("Bíblia Livre · \(line.ref.unbroken)").font(.system(.caption, design: .monospaced).weight(.bold)).foregroundStyle(Theme.playGold)
                .fixedSize(horizontal: false, vertical: true).layoutPriority(1)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: letters != .footnote)
        .outlined()
        .frame(maxWidth: 520)
        .padding(.horizontal, 6)
        .accessibilityElement(children: .combine)
    }
}

/// After the last mission.
struct MissionEnd: View {
    let model: GameModel

    var body: some View {
        ZStack {
            Rectangle().fill(.black.opacity(0.5)).ignoresSafeArea()
            // It only scrolls where it is taller than the screen, as when the phone lies on its side.
            ViewThatFits(in: .vertical) {
                page
                ScrollView { page }
            }
            .frame(maxWidth: 380)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var page: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark").font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.playGold)
                .frame(width: 72, height: 72)
                .background(.black.opacity(0.45), in: Circle())
                .overlay(Circle().stroke(Theme.playGold, lineWidth: 3))
                .accessibilityHidden(true)
            Text("MISSÃO CONCLUÍDA").font(.system(.title).weight(.heavy)).foregroundStyle(.white).outlined().accessibilityAddTraits(.isHeader)
            Rectangle().fill(Theme.playGold).frame(width: 48, height: 3)
            Text("\(model.episodeTitle) · \(model.episodeReference)".uppercased())
                .font(.system(.footnote, design: .monospaced).weight(.bold)).foregroundStyle(Theme.playGold).outlined()
            Text("Simão, André, Tiago e João deixaram as redes.").font(.callout).foregroundStyle(.white).outlined()
            Text("Narrativa do jogo").font(.caption.weight(.semibold)).foregroundStyle(Theme.onAction).outlined()
            Button("Continuar explorando", action: model.explore).buttonStyle(PrimaryButton())
            Button("Jogar de novo", action: model.startOver).buttonStyle(SecondaryButton())
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
    }
}

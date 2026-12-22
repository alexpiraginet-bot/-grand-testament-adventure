import GTACore
import SwiftUI

struct HUDView: View {
    let model: GameModel
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        let hud = model.hud, isWide = height == .compact
        ZStack {
            VStack(spacing: 8) {
                HStack(alignment: .top) {
                    if !hud.objective.isEmpty { objective(hud) }
                    Spacer(minLength: 118)
                }
                .frame(minHeight: 158, alignment: .top)
                if !hud.found.isEmpty { found(hud.found) }
                if !hud.narrative.isEmpty { caption(hud.narrative, source: "Narrativa do jogo") }
                // Upright, the stick and the buttons take the whole width at the bottom.
                if !isWide { speech(hud) }
                if !hud.house.isEmpty { household(hud) }
                if !hud.notice.isEmpty {
                    Text(hud.notice).font(.footnote)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.black.opacity(0.45), in: Capsule())
                }
                if !model.savingWorks && !Diagnostics.isActive {
                    Text("O progresso não está sendo salvo neste aparelho.").font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Theme.danger.opacity(0.9), in: Capsule())
                }
                if Diagnostics.withoutHero {
                    Text("Diagnóstico · mundo sem o herói").font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Theme.action.opacity(0.85), in: Capsule())
                }
                Spacer()
                if isWide { speech(hud).padding(.horizontal, 150) }
                if !model.measure.isEmpty { Text(model.measure).font(.caption2.monospaced()).background(.black.opacity(0.5)) }
            }
            .allowsHitTesting(false)
            corner(hud)
            buttons(hud)
        }
        .foregroundStyle(.white)
        .padding(16)
    }

    @ViewBuilder private func speech(_ hud: HUDState) -> some View {
        if let line = hud.line { caption(line.texto, source: "Bíblia Livre · \(line.ref)") }
        else if let said = hud.talk { caption("\(said.speaker): \(said.text)", source: "Narrativa do jogo") }
    }

    private func objective(_ hud: HUDState) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if !hud.activity.isEmpty { Text(hud.activity).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.onAction) }
            Text(hud.objective).font(.headline)
            if let metres = hud.distance {
                HStack(spacing: 6) {
                    Image(systemName: "location.north.fill").rotationEffect(.degrees(Double(hud.bearing)))
                    Text("\(metres) m").monospacedDigit().accessibilityIdentifier("distancia")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.onAction)
            }
            if !hud.hint.isEmpty { Text(hud.hint).font(.footnote) }
            if !hud.mark.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "mappin")
                    Image(systemName: "location.north.fill").rotationEffect(.degrees(Double(hud.markBearing)))
                    Text("\(hud.mark) · \(hud.markDistance) m").monospacedDigit().lineLimit(1)
                }
                .font(.caption.weight(.semibold)).foregroundStyle(Theme.onAction)
            }
        }
        .padding(12)
        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))
        .frame(maxWidth: 260, alignment: .leading)
    }

    private func found(_ name: String) -> some View {
        VStack(spacing: 1) {
            Text("Lugar encontrado").font(.caption.weight(.semibold)).foregroundStyle(Theme.onAction)
            Text(name).font(.system(.title3, design: .serif).weight(.semibold))
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(Theme.action.opacity(0.9), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.gold))
        .accessibilityElement(children: .combine)
    }

    /// Map, menu and the count of those who were called.
    private func corner(_ hud: HUDState) -> some View {
        VStack(alignment: .trailing, spacing: 8) {
            if let sheet = model.sheet {
                Button { model.openMenu(.map) } label: {
                    RadarView(sheet: sheet, state: model.radar).frame(width: 106, height: 106)
                }
                .accessibilityLabel("Abrir o mapa").accessibilityIdentifier("radar")
            }
            HStack(spacing: 8) {
                if !hud.counter.isEmpty {
                    Text(hud.counter)
                        .font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1)
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(.black.opacity(0.45), in: Capsule())
                        .allowsHitTesting(false)
                }
                if hud.canHaste {
                    Button(hud.isHasty ? "1×" : "4×", action: model.togglePace)
                        .font(.body.weight(.bold)).monospacedDigit()
                        .frame(width: 52, height: 44)
                        .background((hud.isHasty ? Theme.gold : Theme.action).opacity(0.85), in: Capsule())
                        .overlay(Capsule().stroke(Theme.gold.opacity(0.8)))
                        .accessibilityLabel(hud.isHasty ? "Voltar ao passo normal" : "Acelerar a viagem")
                        .accessibilityIdentifier("ritmo")
                }
                Button { model.openMenu(.journey) } label: {
                    Image(systemName: "line.3.horizontal").font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(Theme.action.opacity(0.78), in: Circle())
                        .overlay(Circle().stroke(Theme.gold.opacity(0.8)))
                }
                .accessibilityLabel("Menu").accessibilityIdentifier("menu")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }

    private func household(_ hud: HUDState) -> some View {
        VStack(spacing: 3) {
            Text(hud.house).font(.footnote.weight(.semibold))
            Text(hud.bag).font(.caption).monospacedDigit().accessibilityIdentifier("bolsa")
            if let metres = hud.delivery {
                HStack(spacing: 6) {
                    Image(systemName: "location.north.fill").rotationEffect(.degrees(Double(hud.deliveryBearing)))
                    Text("Entrega do jarro · \(metres) m").monospacedDigit()
                }
                .font(.caption.weight(.semibold)).foregroundStyle(Theme.onAction)
            }
            if !hud.work.isEmpty {
                ProgressView(value: hud.workDone) { Text(hud.work).font(.caption) }
                    .tint(Theme.gold).frame(width: 180)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))
    }

    private func caption(_ text: String, source: String) -> some View {
        VStack(spacing: 4) {
            Text(text).font(.system(.body, design: .serif))
            Text(source).font(.caption.weight(.semibold)).foregroundStyle(Theme.onAction)
        }
        .multilineTextAlignment(.center)
        .padding(12)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
        .frame(maxWidth: 520)
        .padding(.bottom, 4)
    }

    private func buttons(_ hud: HUDState) -> some View {
        VStack(alignment: .trailing, spacing: 14) {
            Spacer()
            if let action = hud.action {
                round(action, symbol: hud.actionSymbol, id: "acao", press: {})
                    .accessibilityAction { model.act() }
                    .buttonStyle(HoldButton(hold: model.holdAction, press: model.act))
                    // The button can go away under the finger.
                    .onDisappear { model.holdAction(false) }
            }
            if hud.hasChoice {
                Button("Trocar ação", action: model.switchAction)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(.black.opacity(0.5), in: Capsule())
                    .overlay(Capsule().stroke(Theme.gold.opacity(0.7)))
                    .accessibilityIdentifier("trocar")
            }
            if !hud.jump.isEmpty {
                round(hud.jump, symbol: hud.jump == "Nadar" ? "figure.pool.swim" : "arrow.up", id: "pular", press: model.jump)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.bottom, 40)
    }

    private func round(_ label: String, symbol: String, id: String, press: @escaping () -> Void) -> some View {
        Button(action: press) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.title3)
                Text(label).font(.caption2.weight(.semibold)).multilineTextAlignment(.center).minimumScaleFactor(0.7).lineLimit(2)
            }
            // The circle is narrower where the second line is.
            .padding(.horizontal, 9)
            .frame(width: 82, height: 82)
            .background(Theme.action.opacity(0.78), in: Circle())
            .overlay(Circle().stroke(Theme.gold.opacity(0.8)))
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

/// Acts when the finger arrives, not when it leaves, because holding the button throws what he carries.
private struct HoldButton: ButtonStyle {
    let hold: (Bool) -> Void
    let press: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .onChange(of: configuration.isPressed) { _, down in
                hold(down)
                if down { press() }
            }
    }
}

/// Drawn in the coordinates of the whole screen, the same as the touches.
struct StickOverlay: View {
    let model: GameModel

    var body: some View {
        let active = model.stick != nil
        ZStack {
            Circle().stroke(.white.opacity(active ? 0.7 : 0.35), lineWidth: 2)
                .frame(width: Joystick.radius * 2, height: Joystick.radius * 2)
            Circle().fill(.white.opacity(active ? 0.6 : 0.25))
                .frame(width: 48, height: 48)
                .offset(model.stick?.knob ?? .zero)
        }
        .position(model.stick?.origin ?? model.stickRest)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

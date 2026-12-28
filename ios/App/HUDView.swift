import GTACore
import SwiftUI

struct HUDView: View {
    let model: GameModel
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        GeometryReader { box in play(model.hud, PanelLayout(width: box.size.width, height: box.size.height, isWide: height == .compact)) }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func play(_ hud: HUDState, _ layout: PanelLayout) -> some View {
        ZStack {
            if hud.isAsleep { NightView(veil: hud.veil, hour: hud.night, day: hud.day) } else { awake(hud, layout) }
        }
        .foregroundStyle(.white)
    }

    private func awake(_ hud: HUDState, _ layout: PanelLayout) -> some View {
        ZStack {
            VStack(spacing: 8) {
                if !hud.objective.isEmpty, !model.isChoosingGesture || !layout.isWide && hud.line == nil {
                    MissionBanner(hud: hud).frame(maxWidth: layout.bannerWidth(hasHaste: hud.canHaste), alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    // The first line belongs to the menu, or to the fan. The mission steps back so that the words have room below it.
                    Spacer().frame(height: layout.firstLine(isChoosing: model.isChoosingGesture))
                }
                if hud.isOpening { OpeningTitle(title: hud.title, reference: hud.reference).padding(.top, 10).transition(.opacity) }
                if !hud.found.isEmpty { found(hud.found) }
                if !hud.narrative.isEmpty { Caption(hud.narrative, source: "Narrativa do jogo") }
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
                Spacer(minLength: 0)
                // On its side, the words stand between the stick and the buttons.
                speech(hud).padding(.leading, layout.isWide ? PanelLayout.speechStart : 0).padding(.trailing, layout.isWide ? layout.speechEnd : 0)
                    .layoutPriority(1)
                if !model.measure.isEmpty { Text(model.measure).font(.caption2.monospaced()).background(.black.opacity(0.5)) }
            }
            .padding(.bottom, layout.reserve(isChoosing: model.isChoosingGesture))
            .animation(.easeInOut(duration: 0.5), value: hud.isOpening)
            .allowsHitTesting(false)
            .padding(PanelLayout.margin)
            // The fan opens where the map is.
            if !model.isChoosingGesture { map(hud, layout) }
            corner(hud).padding(PanelLayout.margin)
            buttons(hud).padding(PanelLayout.margin)
            if hud.canGesture { gestures(hud, layout) }
        }
    }

    @ViewBuilder private func speech(_ hud: HUDState) -> some View {
        if let line = hud.line { Verse(line: line, isTight: model.isChoosingGesture) }
        else if let said = hud.talk { Caption("\(said.speaker): \(said.text)", source: "Narrativa do jogo") }
    }

    /// Above the stick, or at the top when the phone lies on its side.
    @ViewBuilder private func map(_ hud: HUDState, _ layout: PanelLayout) -> some View {
        if let sheet = model.sheet {
            MiniMap(sheet: sheet, state: model.radar, hud: hud, layout: layout, open: model.openMap)
                .padding(.leading, layout.isWide ? 0 : PanelLayout.margin).padding(.bottom, layout.isWide ? 0 : layout.below)
                .padding(.trailing, layout.isWide ? layout.beside : 0).padding(.top, layout.isWide ? PanelLayout.margin : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: layout.isWide ? .topTrailing : .bottomLeading)
        }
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

    /// The pace of a long journey and the menu.
    private func corner(_ hud: HUDState) -> some View {
        HStack(spacing: PanelLayout.near) {
            if hud.canHaste {
                Button(hud.isHasty ? "1×" : "4×", action: model.togglePace)
                    .font(.body.weight(.bold)).monospacedDigit()
                    .frame(width: PanelLayout.haste, height: PanelLayout.small)
                    .background((hud.isHasty ? Theme.gold : Theme.action).opacity(0.85), in: Capsule())
                    .overlay(Capsule().stroke(Theme.gold.opacity(0.8)))
                    .accessibilityLabel(hud.isHasty ? "Voltar ao passo normal" : "Acelerar a viagem")
                    .accessibilityIdentifier("ritmo")
            }
            Button { model.openMenu(.journey) } label: {
                MenuSymbol()
            }
            .accessibilityLabel("Menu").accessibilityIdentifier("menu")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }

    private func household(_ hud: HUDState) -> some View {
        VStack(spacing: 3) {
            Text(hud.house).font(.footnote.weight(.semibold))
            Text(hud.bag).font(.caption).monospacedDigit().accessibilityIdentifier("bolsa")
            if let metres = hud.delivery {
                HStack(spacing: 6) {
                    Image(systemName: "location.north.fill").rotationEffect(.degrees(Double(hud.deliveryBearing))).accessibilityHidden(true)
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

    /// What he can do anywhere: one button, and beside it the fan with the names.
    private func gestures(_ hud: HUDState, _ layout: PanelLayout) -> some View {
        ZStack {
            if model.isChoosingGesture {
                ForEach(hud.gestures) { g in
                    let box = layout.fan[FreeGesture.allCases.firstIndex(of: g.id) ?? 0]
                    GestureButton(gesture: g, size: box.width) { model.choose(g) }
                        .position(box.middle)
                }
            }
            let box = layout.gesture
            Button(action: model.toggleGestures) {
                VStack(spacing: 1) {
                    Image(systemName: model.isChoosingGesture ? "xmark" : "figure.arms.open").font(.body)
                    Text(model.isChoosingGesture ? "Fechar" : "Gestos").font(.caption2.weight(.semibold)).minimumScaleFactor(0.7).lineLimit(1)
                }
                .padding(.horizontal, 6)
                .frame(width: box.width, height: box.height)
                .background(Theme.action.opacity(0.78), in: Circle())
                .overlay(Circle().stroke(Theme.gold.opacity(0.8)))
            }
            .accessibilityLabel(model.isChoosingGesture ? "Fechar os gestos" : "Gestos")
            .accessibilityIdentifier("gestos")
            .position(box.middle)
        }
    }

    private func buttons(_ hud: HUDState) -> some View {
        VStack(alignment: .trailing, spacing: PanelLayout.gap) {
            Spacer()
            if !hud.choices.isEmpty { ChoiceList(choices: hud.choices, choose: model.choose) }
            if let action = hud.action {
                RoundButton(action, symbol: hud.actionSymbol, id: "acao", press: {})
                    .accessibilityAction { model.act() }
                    .buttonStyle(HoldButton(hold: model.holdAction, press: model.act))
                    // The button can go away under the finger.
                    .onDisappear { model.holdAction(false) }
            }
            if hud.hasChoice {
                Button("Trocar ação", action: model.switchAction)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12).frame(minHeight: PanelLayout.small)
                    .background(.black.opacity(0.5), in: Capsule())
                    .overlay(Capsule().stroke(Theme.gold.opacity(0.7)))
                    .accessibilityIdentifier("trocar")
            }
            if !hud.jump.isEmpty {
                RoundButton(hud.jump, symbol: hud.jump == "Nadar" ? "figure.pool.swim" : "arrow.up", id: "pular", press: model.jump)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.bottom, PanelLayout.lift)
    }
}

/// Words that somebody says, or that the game tells, with where they come from.
struct Caption: View {
    private let text, source: String
    init(_ text: String, source: String) { (self.text, self.source) = (text, source) }

    var body: some View {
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
}

struct RoundButton: View {
    private let label, symbol, id: String, press: @MainActor () -> Void
    init(_ label: String, symbol: String, id: String, press: @escaping @MainActor () -> Void) { (self.label, self.symbol, self.id, self.press) = (label, symbol, id, press) }

    var body: some View {
        Button(action: press) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.title3)
                Text(label).font(.caption2.weight(.semibold)).multilineTextAlignment(.center).minimumScaleFactor(0.7).lineLimit(2)
            }
            // The circle is narrower where the second line is.
            .padding(.horizontal, 9)
            .frame(width: PanelLayout.button, height: PanelLayout.button)
            .background(Theme.action.opacity(0.78), in: Circle())
            .overlay(Circle().stroke(Theme.gold.opacity(0.8)))
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

/// One gesture in the fan. What he cannot do now is pale, and says why.
private struct GestureButton: View {
    let gesture: HUDState.Gesture, size: Double, press: @MainActor () -> Void

    var body: some View {
        let isFree = gesture.refusal.isEmpty
        Button(action: press) {
            VStack(spacing: 2) {
                Image(systemName: gesture.isOn ? "xmark" : gesture.id.symbol).font(.body)
                Text(gesture.id.label).font(.caption2.weight(.semibold)).multilineTextAlignment(.center).minimumScaleFactor(0.7).lineLimit(2)
            }
            .padding(.horizontal, 4)
            .frame(width: size, height: size)
            .opacity(isFree ? 1 : 0.55)
            .background(Theme.action.opacity(isFree ? 0.88 : 0.42), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.gold.opacity(isFree ? 0.9 : 0.35)))
        }
        .accessibilityLabel(gesture.isOn ? "Terminar: \(gesture.id.label)" : gesture.id.label)
        .accessibilityValue(isFree ? "" : "Agora não. \(gesture.refusal)")
        .accessibilityIdentifier("gesto-\(gesture.id.rawValue)")
    }
}

private extension PanelLayout.Box {
    var middle: CGPoint { CGPoint(x: x + width / 2, y: y + height / 2) }
}

struct MenuSymbol: View {
    var body: some View {
        Image(systemName: "line.3.horizontal").font(.body.weight(.semibold))
            .frame(width: 44, height: 44)
            .background(Theme.action.opacity(0.78), in: Circle())
            .overlay(Circle().stroke(Theme.gold.opacity(0.8)))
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
    let model: any Thumbs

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

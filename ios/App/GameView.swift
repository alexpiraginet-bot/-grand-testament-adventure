import GTACore
import MetalKit
import SwiftUI

/// The rendered world and the two thumbs: left side walks, the rest looks around.
struct GameView: UIViewRepresentable {
    let model: GameModel
    let assets: SceneAssets
    let failed: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView(frame: .zero, device: assets.device)
        view.model = model
        do {
            let renderer = try Renderer(view: view, assets: assets) { [weak model] dt, portrait in model?.frame(dt, portrait: portrait) }
            if Diagnostics.measures {
                renderer.onMeasure = { [weak model, weak renderer] gpu, fps in
                    guard let model, let renderer else { return }
                    model.measured(gpu: gpu, fps: fps, size: renderer.renderSize, tier: renderer.tier)
                }
            }
            context.coordinator.renderer = renderer
        } catch {
            let text = error.localizedDescription
            DispatchQueue.main.async { failed(text) }
        }
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {}

    @MainActor final class Coordinator { var renderer: Renderer? }
}

final class TouchView: MTKView {
    weak var model: GameModel?
    private var walking: (touch: UITouch, origin: ScreenPoint)?
    private var looking: (touch: UITouch, last: CGPoint)?

    override init(frame: CGRect, device: MTLDevice?) {
        super.init(frame: frame, device: device)
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityIdentifier = "mundo"
        accessibilityLabel = "Cafarnaum"
        accessibilityTraits = .allowsDirectInteraction
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Clear of the home indicator.
        let rest = CGPoint(x: safeAreaInsets.left + 88, y: bounds.height - safeAreaInsets.bottom - 96)
        DispatchQueue.main.async { [weak model] in if model?.stickRest != rest { model?.stickRest = rest } }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            if walking == nil && p.x < bounds.width * 0.45 && p.y > bounds.height * 0.35 {
                let rest = model?.stickRest ?? p
                let origin = Joystick.origin(rest: ScreenPoint(x: rest.x, y: rest.y), touch: ScreenPoint(x: p.x, y: p.y))
                walking = (t, origin)
                model?.moveStick(origin: origin, touch: ScreenPoint(x: p.x, y: p.y))
            } else if looking == nil {
                looking = (t, p)
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            if let walking, walking.touch === t {
                model?.moveStick(origin: walking.origin, touch: ScreenPoint(x: p.x, y: p.y))
            } else if let last = looking?.last, looking?.touch === t {
                model?.look(p.x - last.x, p.y - last.y)
                looking?.last = p
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }

    private func lift(_ touches: Set<UITouch>) {
        for t in touches {
            if walking?.touch === t { walking = nil; model?.release() }
            if looking?.touch === t { looking = nil }
        }
    }
}

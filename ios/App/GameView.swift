import AVFoundation
import GTACore
import MetalKit
import SwiftUI

/// A rendered world and the two thumbs: left side walks, the rest looks around.
struct WorldView: UIViewRepresentable {
    let device: MTLDevice
    let label: String
    let thumbs: any Thumbs
    /// Makes what draws in the view. It lives as long as the view does.
    let renderer: @MainActor (MTKView) throws -> AnyObject
    let failed: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView(frame: .zero, device: device)
        view.accessibilityLabel = label
        view.model = thumbs
        do { context.coordinator.renderer = try renderer(view) }
        catch {
            let text = error.localizedDescription
            DispatchQueue.main.async { failed(text) }
        }
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {}

    @MainActor final class Coordinator { var renderer: AnyObject? }
}

final class TouchView: MTKView {
    weak var model: (any Thumbs)?
    private var walking: (touch: UITouch, origin: ScreenPoint)?
    private var looking: (touch: UITouch, last: CGPoint)?

    override init(frame: CGRect, device: MTLDevice?) {
        super.init(frame: frame, device: device)
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityIdentifier = "mundo"
        accessibilityTraits = .allowsDirectInteraction
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Clear of the home indicator.
        let rest = CGPoint(x: safeAreaInsets.left + 88, y: bounds.height - safeAreaInsets.bottom - 96)
        DispatchQueue.main.async { [weak model] in if let model, model.stickRest != rest { model.stickRest = rest } }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        model?.touchedWorld()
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

/// The picture of a film.
struct FilmLayer: UIViewRepresentable {
    let player: AVPlayer
    let fills: Bool

    func makeUIView(context: Context) -> FilmView {
        let view = FilmView()
        view.isUserInteractionEnabled = false
        view.film?.player = player
        return view
    }

    func updateUIView(_ view: FilmView, context: Context) { view.film?.videoGravity = fills ? .resizeAspectFill : .resizeAspect }
}

final class FilmView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var film: AVPlayerLayer? { layer as? AVPlayerLayer }
}

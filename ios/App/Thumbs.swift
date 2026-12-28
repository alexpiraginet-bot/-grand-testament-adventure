import CoreGraphics
import GTACore

/// What the two thumbs move: the hero in Galilee or in the court of the Temple.
@MainActor protocol Thumbs: AnyObject {
    /// Centre of the resting stick, from the bottom left corner of the safe area.
    var stickRest: CGPoint { get set }
    var stick: StickView? { get set }
    var input: GameInput { get set }
    func look(_ dx: Double, _ dy: Double)
    /// A finger came down on the world, beside every button.
    func touchedWorld()
}

struct StickView: Equatable {
    var origin: CGPoint
    var knob: CGSize
}

extension Thumbs {
    func touchedWorld() {}

    func moveStick(origin: ScreenPoint, touch: ScreenPoint) {
        let s = Joystick.vector(origin: origin, touch: touch)
        input.moveX = s.x
        input.moveY = s.y
        input.run = s.run
        stick = StickView(origin: CGPoint(x: origin.x, y: origin.y), knob: CGSize(width: s.knob.x, height: s.knob.y))
    }

    func release() {
        input.moveX = 0
        input.moveY = 0
        input.run = false
        if stick != nil { stick = nil }
    }
}

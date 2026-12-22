// Port of src/joystick.ts. Screen points, y grows down.
import Foundation

public struct ScreenPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

public struct Stick: Equatable, Sendable {
    /// x right, y forward (screen up), length at most 1.
    public var x: Double
    public var y: Double
    public var run: Bool
    public var knob: ScreenPoint
    public static let zero = Stick(x: 0, y: 0, run: false, knob: ScreenPoint(x: 0, y: 0))
}

public enum Joystick {
    public static let radius = 56.0
    public static let captureRatio = 1.6
    public static let capture = radius * captureRatio
    public static let runRatio = 0.95

    public static func origin(rest: ScreenPoint, touch: ScreenPoint, capture: Double = capture) -> ScreenPoint {
        hypot(touch.x - rest.x, touch.y - rest.y) <= capture ? rest : touch
    }

    public static func vector(origin: ScreenPoint, touch: ScreenPoint, radius: Double = radius) -> Stick {
        var dx = touch.x - origin.x
        var dy = touch.y - origin.y
        let l = hypot(dx, dy)
        if l > radius { dx *= radius / l; dy *= radius / l }
        return Stick(x: dx / radius, y: -dy / radius, run: l > radius * runRatio, knob: ScreenPoint(x: dx, y: dy))
    }
}

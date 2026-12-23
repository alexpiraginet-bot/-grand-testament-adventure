// The light of the court: the sun and the two halves of the sky of src/templo/main.ts, with what its photographed
// surroundings add from above and from below.
import Foundation

public struct TempleLight: Sendable {
    public static let toSun = normalized(Float3(0.52, 0.82, 0.56))
    public static let sun = linearColor(0xfff0d4) * 2.9
    /// How far the photograph is turned about the vertical, and how much of its light counts.
    public static let turn: Float = 0.38, share: Float = 0.6

    public let sky, ground: Float3

    /// `pixels` is the photograph of everything around, RGBA in sRGB, from the zenith down.
    public init(around pixels: [UInt8], width: Int, height: Int) {
        let (above, below) = Self.falling(pixels, width: width, height: height)
        sky = linearColor(0xcfe0f5) * 1.15 + above * Self.share
        ground = linearColor(0x9c8a66) * 1.15 + below * Self.share
    }

    /// The light that falls on a level floor and on a level ceiling. Where everything is white it is π.
    static func falling(_ pixels: [UInt8], width: Int, height: Int) -> (above: Float3, below: Float3) {
        let linear = (0...255).map { linearColor(UInt32($0)).z }
        var above = Float3(0, 0, 0), below = Float3(0, 0, 0)
        for row in 0..<height {
            var sum = Float3(0, 0, 0)
            for i in stride(from: row * width * 4, to: (row + 1) * width * 4, by: 4) { sum += Float3(linear[Int(pixels[i])], linear[Int(pixels[i + 1])], linear[Int(pixels[i + 2])]) }
            // The whole ring of this height, seen at its angle: the integral of cos·sin over the row.
            let top = Float.pi * Float(row) / Float(height), bottom = Float.pi * Float(row + 1) / Float(height)
            let weight = Float.pi * abs(sin(bottom) * sin(bottom) - sin(top) * sin(top))
            if top + bottom < .pi { above += sum / Float(width) * weight } else { below += sum / Float(width) * weight }
        }
        return (above, below)
    }
}

// What people build with: black basalt around the lake and on its plateaus, pale limestone in the hills of Nazareth, Cana, Tabor and
// Nain. The photographs in ios/Materiais are of basalt, so the pale stone is that picture made lighter and warmer.
import Foundation

enum Bedrock {
    /// The hills west of the plain of Golani. Nobody builds near this line.
    static func isPale(_ x: Double, _ z: Double) -> Bool { x < -17_000 && z > 2000 }

    static func pale(_ tint: Triple) -> Triple { Triple(min(tint.x * 3.6, 4.8), min(tint.y * 3.2, 4.3), min(tint.z * 2.55, 3.5)) }
    /// The same for the dry walls and the boulders, whose own colours cannot grow above white.
    static let wallLight: Float = 3.2
    static func isStone(_ shape: String) -> Bool { shape.hasPrefix("Feira / muro") || shape.hasPrefix("Feira / rocha") }
    static let wallTone: UInt32 = 0xfff0d6
}

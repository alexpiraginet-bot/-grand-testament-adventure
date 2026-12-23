// The colours of the clothes in the streets. The textures of five of the ten figures are cloth so dark that any dye left them
// black; here the texture keeps only its folds and its weave, and the colour is that of wool or linen, undyed or dyed with madder,
// weld, woad, walnut and what they give together. Not in the web version.
import Foundation

/// What the painter needs for the clothes of one person.
public struct ClothLook: Sendable {
    /// Multiplies the texture where there is cloth, linear.
    public let gain: Float3
    /// Of the cloth in the texture: the share of red, green and blue, and the mean brightness. What differs much from them is something
    /// else, such as a leather belt or a white veil.
    public let hue: Float3, mean: Float
    /// Colour of the two bands from the shoulders to the hem, as a texture multiplied by `gain` gives it, and 0 or 1.
    public let band: Float3
    public let hasBands: Bool
    /// The scarf that one figure wears in red: its colour, and its mean brightness in the texture or 0 for the others.
    public let scarf: Float3, scarfMean: Float
}

/// Mean linear colour of the dyed part of each texture, measured with ios/tools/oficina/roupas.py.
private let woven: [String: Float3] = [
    "padeira": [0.1012, 0.0579, 0.0295], "pescador": [0.3677, 0.3243, 0.2363], "oleiro": [0.0644, 0.0559, 0.0507], "feirante": [0.2774, 0.24, 0.1883],
    "cordoeiro": [0.2649, 0.1331, 0.0639], "tecela": [0.0224, 0.0257, 0.0179], "escriba": [0.3623, 0.2892, 0.2111], "viajante": [0.0476, 0.0568, 0.0733],
    "hortela": [0.295, 0.177, 0.0791], "anciao": [0.0724, 0.0212, 0.012],
]
private let forMen = [0xDDD0B4, 0xA27860, 0x9AA388, 0xB98A72, 0x8797A3, 0xCDBF9F, 0x90644E, 0xC4A062].map { linearColor(UInt32($0)) }
private let forWomen = [0xD09C8A, 0xA0B5BD, 0xD8AE66, 0xB88A6E, 0xAEBA95, 0xE0D2B4, 0xB08E9C, 0xA0A375].map { linearColor(UInt32($0)) }
private let scarves = [0xE2D5B8, 0x8F4C3E, 0xC99A55, 0x7C93A6, 0xD9C6A0, 0x8E6F55].map { linearColor(UInt32($0)) }
/// Madder, woad and walnut, for the bands.
private let bands = [0x6E2F2A, 0x34465E, 0x4E3524].map { linearColor(UInt32($0)) }

/// The clothes of somebody: `palette` is `DrawnPerson.palette`, and `id` tells apart those who share it.
public func clothLook(figure: String, palette: Int, male: Bool, id: Int) -> ClothLook {
    let base = woven[figure] ?? Float3(repeating: 0.25), seed = UInt32(truncatingIfNeeded: id &* 2_654_435_761)
    var dice = SeededRandom(seed)
    // Washed and worn differently.
    let worn = Float(0.84 + 0.26 * dice.next()), goal = (male ? forMen : forWomen)[palette % 8] * worn
    let gain = goal / base, band = bands[Int(dice.next() * 2.999)]
    let light = base.x * 0.2126 + base.y * 0.7152 + base.z * 0.0722
    let hasBands = dice.next() < (male ? 0.62 : 0.4), scarf = scarves[Int(dice.next() * 5.999)]
    return ClothLook(gain: gain, hue: base / (base.x + base.y + base.z), mean: light, band: band, hasBands: hasBands, scarf: scarf, scarfMean: figure == "hortela" ? 0.0441 : 0)
}

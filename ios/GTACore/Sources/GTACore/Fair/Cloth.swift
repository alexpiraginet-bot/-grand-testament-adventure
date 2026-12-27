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
    /// Ten faces walk the streets many times over. Each person has a skin of their own, as a factor on the texture, and hair from as it
    /// is, 0, to grey, 1.
    public let skin: Float, grey: Float
    /// Arms and legs are two to five times darker than the face in these textures. `limb` is their middle brightness and `lift` what
    /// brings that to the brightness of the face.
    public let limb: Float, lift: Float
}

/// Mean linear colour of the dyed part of each texture, measured with ios/tools/oficina/roupas.py.
private let woven: [String: Float3] = [
    "padeira": [0.1012, 0.0579, 0.0295], "pescador": [0.3677, 0.3243, 0.2363], "oleiro": [0.0644, 0.0559, 0.0507], "feirante": [0.2774, 0.24, 0.1883],
    "cordoeiro": [0.2649, 0.1331, 0.0639], "tecela": [0.0224, 0.0257, 0.0179], "escriba": [0.3623, 0.2892, 0.2111], "viajante": [0.0476, 0.0568, 0.0733],
    "hortela": [0.295, 0.177, 0.0791], "anciao": [0.0724, 0.0212, 0.012],
]
/// Middle brightness of the skin of the limbs and of the face, measured with ios/tools/oficina/pele.py.
private let bare: [String: (limb: Float, face: Float)] = [
    "padeira": (0.15, 0.228), "pescador": (0.09, 0.196), "oleiro": (0.085, 0.189), "feirante": (0.085, 0.135), "cordoeiro": (0.09, 0.213),
    "tecela": (0.13, 0.205), "escriba": (0.095, 0.197), "viajante": (0.065, 0.146), "hortela": (0.21, 0.256), "anciao": (0.036, 0.187),
]
/// None of them near the colour of skin, which made somebody look undressed from afar.
/// Mostly wool as the sheep gives it, greys and browns, worn and dusty: a dye cost more than the cloth. Of eight, one wears woad and
/// one madder, both faded.
let forMen = [0xB9AC93, 0x70675C, 0x7B7C6A, 0x7A464B, 0x51677A, 0x9D917B, 0x5E5748, 0x8E7D58].map { linearColor(UInt32($0)) }
let forWomen = [0x8A5358, 0x6F8592, 0xA28C5E, 0x786F62, 0x7E8770, 0xBBAE93, 0x7F6A72, 0x77775E].map { linearColor(UInt32($0)) }
/// The shepherd wears a sheepskin, and nobody dyes that: his wool has the colours of the flock.
let fleeces = [0xDDD0B4, 0xA98F6E, 0x8A7660, 0xCDBF9F, 0xB9A58A, 0xE0D2B4, 0x9A8468, 0xC7B48F].map { linearColor(UInt32($0)) }
/// No weld yellow here: over the head it looked like fair hair.
private let scarves = [0xCDC2A8, 0x7B473B, 0x6B755B, 0x647A8D, 0xBDAC8B, 0x78614E].map { linearColor(UInt32($0)) }
/// Madder, woad and walnut, for the bands.
private let bands = [0x6E2F2A, 0x34465E, 0x4E3524].map { linearColor(UInt32($0)) }

/// The clothes of somebody: `palette` is `DrawnPerson.palette`, and `id` tells apart those who share it.
public func clothLook(figure: String, palette: Int, male: Bool, id: Int, tones: PersonTones? = nil) -> ClothLook {
    if palette < 0 {
        return ClothLook(gain: Float3(1, 1, 1), hue: Float3(0, 0, 0), mean: 0, band: Float3(0, 0, 0), hasBands: false, scarf: Float3(0, 0, 0), scarfMean: 0,
                         skin: 1, grey: 0, limb: 1, lift: 1)
    }
    let own = tones?.tunic.flatMap { $0.count == 3 && $0.min()! > 0 ? Float3($0[0], $0[1], $0[2]) : nil }
    let measured = woven[figure] ?? own, base = measured ?? Float3(repeating: 0.25), seed = UInt32(truncatingIfNeeded: id &* 2_654_435_761)
    var dice = SeededRandom(seed)
    // Washed and worn differently.
    let worn = Float(0.84 + 0.26 * dice.next()), goal = (figure == "pastor" ? fleeces : male ? forMen : forWomen)[palette % 8] * worn
    let gain = goal / base, band = bands[Int(dice.next() * 2.999)]
    let light = base.x * 0.2126 + base.y * 0.7152 + base.z * 0.0722
    // The later figures have their own ornaments and belts, and a painted band would cross them.
    let hasBands = dice.next() < (male ? 0.62 : 0.4) && tones == nil, scarf = scarves[Int(dice.next() * 5.999)]
    // These come last, so the clothes of everybody stay as they were.
    let tone = Float(dice.next()), aged = dice.next(), lightest: Float = figure == "viajante" ? 1.05 : 1.2
    let skin = 0.7 + (lightest - 0.7) * tone, grey = aged > 0.72 ? Float(0.3 + 0.55 * (aged - 0.72) / 0.28) : 0
    // A little under the face: the sun and the work are on them.
    let skins = tones.flatMap { t -> (limb: Float, face: Float)? in
        guard let limb = t.skin.arms ?? t.skin.shins ?? t.skin.hands, limb.count > 1, t.skin.face.count > 1, limb[1] > 0 else { return nil }
        return (limb[1], t.skin.face[1])
    }
    let bare = bare[figure] ?? skins, limb = bare?.limb ?? 1, lift = bare.map { max(1, 0.86 * $0.face / $0.limb) } ?? 1
    // Who was never measured keeps the clothes of the texture: with mean 0 the painter dyes nothing.
    return ClothLook(gain: gain, hue: base / (base.x + base.y + base.z), mean: measured == nil || bare == nil ? 0 : light, band: band, hasBands: hasBands, scarf: scarf, scarfMean: figure == "hortela" ? 0.0441 : 0, skin: skin, grey: grey, limb: limb, lift: lift)
}

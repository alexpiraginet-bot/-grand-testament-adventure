// What suffering leaves on a body, for the painter: nothing here is a wound or a creature. The dust of the ground in the cloth, a
// torn hem, pale and red patches of the skin, and for those who are tormented a cold shade that the sun does not lift.
import Foundation

/// All from 0 to 1.
public struct BodyMarks: Equatable, Sendable {
    public var gloom = 0.0, dirt = 0.0, sores = 0.0, torn = 0.0
    public init(gloom: Double = 0, dirt: Double = 0, sores: Double = 0, torn: Double = 0) {
        (self.gloom, self.dirt, self.sores, self.torn) = (gloom, dirt, sores, torn)
    }
    public static let none = BodyMarks()
    public var isNone: Bool { self == .none }
    /// As `personVertex` of Shaders.metal reads it.
    public var packed: SIMD4<Float> { SIMD4(Float(gloom), Float(dirt), Float(sores), Float(torn)) }
    func mixed(with b: BodyMarks, _ t: Double) -> BodyMarks {
        func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
        return BodyMarks(gloom: m(gloom, b.gloom), dirt: m(dirt, b.dirt), sores: m(sores, b.sores), torn: m(torn, b.torn))
    }
}

/// The shade on the ground around somebody who is tormented and the dust that goes round his feet. Same layout as `Gloom` in Shaders.metal.
public struct Gloom: Sendable {
    /// His feet, and how strong it is.
    public var at: SIMD4<Float>
    /// How the ground rises to the east and to the south, a number of his own, and his height.
    public var ground: SIMD4<Float>

    init(of p: StagedPerson, _ g: StageGround) {
        let x = p.pos.x, z = p.pos.z, d = 0.7
        at = SIMD4(Float(x), Float(p.y), Float(z), Float(p.marks.gloom * p.fade))
        let east = (g.floor(x + d, z) - g.floor(x - d, z)) / (2 * d), south = (g.floor(x, z + d) - g.floor(x, z - d)) / (2 * d)
        ground = SIMD4(Float(clamp(east, -0.3, 0.3)), Float(clamp(south, -0.3, 0.3)), Float(abs(p.id) % 97), Float(p.height))
    }
}
